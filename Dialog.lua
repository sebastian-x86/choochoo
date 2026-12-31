local _, ns = ...
local L = ns.L

-- Secure "/follow" button: FollowUnit is protected, but a click on a SecureActionButton
-- (or its key binding / "/click ChooChooFollowButton") may run a /follow macro.
-- Attributes and visibility of secure frames cannot change in combat, so updates are deferred.

local DIALOG_TIMEOUT = 60

local dialog, text, followButton, stopButton
local queued, hideQueued
-- secure buttons whose /follow target tracks ns.DesiredFollowTarget()
local desiredButtons = {}

-- Prefer unit tokens (party1, raid3, target): the client rejects some name formats
-- ("Unknown unit"). Fall back to the bare character name.
local function macroTarget(full)
    local unit = ns.UnitForName(full)
    if unit and unit ~= "player" then return unit end
    return ns.Short(full)
end

function ns.UpdateFollowButton()
    if InCombatLockdown() then return end
    local target, blocked = ns.DesiredFollowTarget()
    local macro = target and ("/follow " .. macroTarget(target)) or ""
    for _, b in ipairs(desiredButtons) do
        b.target = target
        b.blocked = blocked
        b:SetAttribute("macrotext", macro)
    end
end

local function firstClick(self)
    -- registered for up and down; only react once per click
    local now = GetTime()
    if self.lastClick and now - self.lastClick < 0.3 then return false end
    self.lastClick = now
    return true
end

ns.FirstClick = firstClick
ns.MacroTarget = macroTarget

local function onEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.mode == "target" then
        GameTooltip:AddLine(L["Follow your current target"])
    elseif self.mode == "stop" then
        GameTooltip:AddLine(L["Stop following"])
    else
        GameTooltip:AddLine(self.target and L["Follow %s"]:format(ns.Short(self.target)) or L["Nobody to follow."])
    end
    GameTooltip:Show()
end

-- mode "desired": follows the pending request / last target; mode "target": follows the current target;
-- mode "stop": "/follow player" ends the current follow (verified in the Forever client).
function ns.CreateFollowButton(name, parent, mode)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    b.mode = mode
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    if mode == "stop" then
        b:SetAttribute("macrotext", "/follow player")
        b:SetScript("PostClick", function(self)
            if not firstClick(self) then return end
            ns.Debug("click: /follow player")
            ns.HideDialog()
        end)
    elseif mode == "target" then
        b:SetAttribute("macrotext", "/follow target")
        b:SetScript("PostClick", function(self)
            if not firstClick(self) then return end
            if not UnitIsPlayer("target") or UnitIsUnit("target", "player") then
                ns.Print(L["Target a player first."])
                return
            end
            ns.OnFollowClicked(ns.UnitFull("target"), self:GetAttribute("macrotext"))
        end)
    else
        b:SetAttribute("macrotext", "")
        b:SetScript("PostClick", function(self)
            if not firstClick(self) then return end
            if not self.target then
                if self.blocked then
                    ns.Print(L["%s is already behind you in the train. They must stop following first."]:format(ns.Short(self.blocked)))
                else
                    ns.Print(L["Nobody to follow."])
                end
                return
            end
            ns.OnFollowClicked(self.target, self:GetAttribute("macrotext"))
            ns.HideDialog()
        end)
        desiredButtons[#desiredButtons + 1] = b
    end
    b:SetScript("OnEnter", onEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

-- stop = true shows "Stop" (/follow player) instead of the follow button
function ns.ShowDialog(msg, buttonText, stop)
    if not dialog then return end
    if InCombatLockdown() then
        queued = { msg, buttonText, stop }
        ns.Print(msg .. " " .. L["(dialog appears after combat)"])
        return
    end
    queued, hideQueued = nil, nil
    ns.UpdateFollowButton()
    text:SetText(msg)
    dialog:SetHeight(48 + math.max(text:GetStringHeight() or 0, 14) + 50)
    followButton:SetShown(not stop)
    stopButton:SetShown(stop and true or false)
    if not stop then followButton:SetText(buttonText) end
    dialog.shownAt = GetTime()
    dialog:Show()
end

function ns.HideDialog()
    if not dialog then return end
    queued = nil
    if InCombatLockdown() then
        hideQueued = true
    else
        dialog:Hide()
    end
end

-- Same look as the default StaticPopup: dialog box border/background via backdrop.
local DIALOG_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

-- Grey variant of the red default button (there is no grey stock template in every client).
local function desaturate(button)
    local regions = { button:GetRegions() }
    for _, r in ipairs(regions) do
        if r.SetDesaturated and r:GetObjectType() == "Texture" then r:SetDesaturated(true) end
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local t = button[getter] and button[getter](button)
        if t and t.SetDesaturated then t:SetDesaturated(true) end
    end
end

local function create()
    dialog = CreateFrame("Frame", "ChooChooDialog", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    dialog:SetSize(320, 112)
    dialog:SetPoint("TOP", UIParent, "TOP", 0, -135)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetToplevel(true)
    dialog:EnableMouse(true)
    dialog:Hide()

    if dialog.SetBackdrop then
        dialog:SetBackdrop(DIALOG_BACKDROP)
    else
        local bg = dialog:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", 11, -12)
        bg:SetPoint("BOTTOMRIGHT", -12, 11)
        bg:SetColorTexture(0, 0, 0, 0.85)
    end

    local icon = dialog:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 20, -18)
    icon:SetTexture("Interface\\Icons\\inv_misc_toy_10")

    local title = dialog:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("ChooChoo")

    text = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOP", 0, -48)
    text:SetWidth(280)

    followButton = ns.CreateFollowButton("ChooChooFollowButton", dialog, "desired")
    followButton:SetSize(128, 21)
    followButton:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -6, 16)

    stopButton = ns.CreateFollowButton("ChooChooStopButton", dialog, "stop")
    stopButton:SetSize(128, 21)
    stopButton:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -6, 16)
    stopButton:SetText(L["Stop"])
    stopButton:Hide()

    local closeButton = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
    closeButton:SetSize(128, 21)
    closeButton:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 6, 16)
    desaturate(closeButton)
    closeButton:SetText(L["Close"])
    closeButton:SetScript("OnClick", function()
        ns.pending = nil
        ns.HideDialog()
        ns.UpdateFollowButton()
    end)

    dialog:SetScript("OnUpdate", function(self)
        if self.shownAt and GetTime() - self.shownAt > DIALOG_TIMEOUT and not InCombatLockdown() then
            self:Hide()
        end
    end)

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        if queued then
            ns.ShowDialog(queued[1], queued[2], queued[3])
        elseif hideQueued then
            hideQueued = nil
            dialog:Hide()
        end
        ns.Refresh()
    end)

    ns.UpdateFollowButton()
end

table.insert(ns.inits, create)
