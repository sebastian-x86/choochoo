local _, ns = ...
local L = ns.L

local panel = CreateFrame("Frame")
panel.name = "ChooChoo"
local controls = {}
-- every tab is its own scroll frame; the builders below add to the current one
local pages, tabs = {}, {}
local content, y

local function selectTab(index)
    for i, tab in ipairs(tabs) do
        local active = i == index
        pages[i]:SetShown(active)
        if tab.isPanelTab then
            pcall(active and PanelTemplates_SelectTab or PanelTemplates_DeselectTab, tab)
        elseif active then
            tab:LockHighlight()
        else
            tab:UnlockHighlight()
        end
    end
    panel.selectedTab = index
end

-- CreateFrame with an unknown template may only log an error and return a bare frame
local function hasTemplate(template)
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
        return C_XMLUtil.GetTemplateInfo(template) ~= nil
    end
    return true
end

local function finishPage()
    if content then content:SetHeight(-y + 16) end
end

local function page(title)
    finishPage()
    local index = #pages + 1
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -72)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(600, 1)
    scroll:SetScrollChild(content)
    local pageContent = content
    scroll:SetScript("OnSizeChanged", function(_, width) pageContent:SetWidth(width) end)
    pages[index] = scroll
    y = -8

    -- Blizzard's top tab template where available, a plain panel button otherwise
    local name = "ChooChooOptionsTab" .. index
    local tab
    if hasTemplate("PanelTopTabButtonTemplate") then
        local ok, t = pcall(CreateFrame, "Button", name, panel, "PanelTopTabButtonTemplate")
        if ok then tab = t end
    end
    if tab then
        tab.isPanelTab = true
        tab:SetText(title)
        pcall(PanelTemplates_TabResize, tab, 0)
    else
        tab = CreateFrame("Button", name .. "Plain", panel, "UIPanelButtonTemplate")
        tab:SetText(title)
        tab:SetSize(tab:GetFontString():GetStringWidth() + 32, 24)
    end
    if index == 1 then
        tab:SetPoint("TOPLEFT", 16, -42)
    else
        tab:SetPoint("LEFT", tabs[index - 1], "RIGHT", tab.isPanelTab and 4 or 6, 0)
    end
    tab:SetScript("OnClick", function() selectTab(index) end)
    tabs[index] = tab
end

local function refreshAll()
    for _, c in ipairs(controls) do c.refresh() end
end

local function header(text)
    y = y - 8
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    y = y - 20
end

local function checkbox(label, get, set, indent)
    local cb = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 16 + (indent or 0), y)
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        refreshAll()
    end)
    cb.refresh = function() cb:SetChecked(get() and true or false) end
    controls[#controls + 1] = cb
    y = y - 26
    return cb
end

local function slider(label, minV, maxV, get, set)
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 20, y)
    y = y - 20

    local s = CreateFrame("Slider", nil, content)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(220, 16)
    s:SetPoint("TOPLEFT", 24, y)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouse(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(6)
    track:SetColorTexture(0.3, 0.3, 0.3, 0.8)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")

    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        set(v)
        fs:SetText(label:format(v))
    end)
    s.refresh = function()
        s:SetValue(get())
        fs:SetText(label:format(get()))
    end
    controls[#controls + 1] = s
    y = y - 28
end

local function note(text)
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", 20, y)
    fs:SetWidth(560)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    y = y - fs:GetStringHeight() - 10
end

local function build()
    local db = ns.db

    local titleText = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    titleText:SetPoint("TOPLEFT", 16, -16)
    titleText:SetText("ChooChoo")

    page(L["General"])
    header(L["Minimap"])
    checkbox(L["Show minimap button"], function() return not db.minimap.hide end,
        function(v) ns.SetMinimapShown(v) end)
    if ns.CompartmentAvailable() then
        checkbox(L["Show in the addon compartment (below the calendar)"], function() return db.minimap.showInCompartment end,
            function(v) ns.SetCompartmentShown(v) end)
    end

    header(L["Follow requests"])
    note(L["Accept follow requests from:"])
    -- any combination; "Nobody" is simply none of them and clears the others
    for _, kind in ipairs({ { "group", L["Group members"] }, { "guild", L["Guild members"] },
        { "friends", L["Friends"] } }) do
        checkbox(kind[2], function() return db.accept[kind[1]] end,
            function(v) db.accept[kind[1]] = v end, 16)
    end
    checkbox(L["Nobody (disabled)"], function() return not (db.accept.group or db.accept.guild or db.accept.friends) end,
        function() db.accept.group, db.accept.guild, db.accept.friends = false, false, false end, 16)
    checkbox(L["Chain mode: follow the last wagon instead of the locomotive"], function() return db.chain end,
        function(v) db.chain = v end)
    note(L["WoW only lets addons start following through a protected button. Accept with one click on \"Follow\" in the ChooChoo dialog, the key binding \"Accept request / follow again\" (Key Bindings → AddOns) or a macro with /click ChooChooFollowButton."])

    header(L["Debug"])
    checkbox(L["Debug output in chat"], function() return db.debug end,
        function(v) db.debug = v end)

    local reset = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    reset:SetPoint("TOPLEFT", 20, y)
    reset:SetSize(200, 22)
    reset:SetText(L["Reset all options"])
    reset:SetScript("OnClick", function() StaticPopup_Show("CHOOCHOO_RESET_OPTIONS") end)
    y = y - 30

    page(L["Train display"])
    checkbox(L["Show train display"], function() return db.showTrain end,
        function(v)
            db.showTrain = v; ns.UpdateTrain()
            if InCombatLockdown() then ns.Print(L["Takes effect after combat."]) end
        end)
    note(L["Disabling hides the display, not following or alerts. Normally shown in a group or while following."])
    checkbox(L["Always show train display"], function() return db.alwaysShowTrain end,
        function(v)
            db.alwaysShowTrain = v; ns.UpdateTrain()
            if InCombatLockdown() then ns.Print(L["Takes effect after combat."]) end
        end)
    note(L["Also show outside a group. Requires the train display to be enabled; hide in combat still applies."])
    checkbox(L["Lock train display"], function() return db.trainLocked end,
        function(v) db.trainLocked = v end)
    checkbox(L["Hide in combat"], function() return db.hideInCombat end,
        function(v)
            db.hideInCombat = v
            ns.UpdateTrain()
            if InCombatLockdown() then ns.Print(L["Takes effect after combat."]) end
        end)

    header(L["Train style:"])
    for _, style in ipairs({ { "train", L["Train (locomotive and wagons)"] }, { "boxes", L["Boxes with names"] },
        { "mini", L["Minimal (initials only, one row)"] } }) do
        checkbox(style[2], function() return db.trainStyle == style[1] end,
            function() db.trainStyle = style[1]; ns.UpdateTrain() end)
    end
    checkbox(L["Class colours"], function() return db.classColors end,
        function(v) db.classColors = v; ns.UpdateTrain() end)
    slider(L["Minimal: show at most %d wagons"], 5, 20, function() return db.miniMax end,
        function(v) db.miniMax = v; ns.UpdateTrain() end)

    header(L["Growth direction"])
    for _, direction in ipairs({ { "right", L["Grow right"] }, { "left", L["Grow left"] },
        { "center", L["Grow from the centre"] } }) do
        checkbox(direction[2], function() return db.growthDirection == direction[1] end,
            function() db.growthDirection = direction[1]; ns.UpdateTrain() end)
    end

    header(L["Mouse bindings"])
    note(L["Click a button to choose a mouse button and modifier. Follow and request may share a binding."])
    for _, action in ipairs({ { "follow", L["Follow wagon"] }, { "request", L["Follow me!"] },
        { "decouple", L["Decouple"] } }) do
        local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        b:SetPoint("TOPLEFT", 20, y)
        b:SetSize(300, 22)
        b:SetScript("OnClick", function()
            ns.CycleClickBinding(action[1])
            refreshAll()
        end)
        b.refresh = function() b:SetText(action[2] .. ": " .. ns.ClickLabel(db.clicks[action[1]])) end
        controls[#controls + 1] = b
        y = y - 26
    end
    note(L["Key bindings are available under Key Bindings → AddOns → ChooChoo."])

    header(L["Frame"])
    checkbox(L["Show border and background"], function() return db.trainFrame end,
        function(v) db.trainFrame = v; ns.ApplyTrainLayout() end)
    checkbox(L["Show train length"], function() return db.trainTitle end,
        function(v) db.trainTitle = v; ns.ApplyTrainLayout() end)
    checkbox(L["Show buttons (Decouple, Follow me!, ...)"], function() return db.trainButtons end,
        function(v)
            db.trainButtons = v
            ns.ApplyTrainLayout()
            if InCombatLockdown() then ns.Print(L["Buttons change after combat."]) end
        end)

    page(L["Alerts"])
    checkbox(L["Alert when the train breaks"], function() return db.alertBreak end,
        function(v) db.alertBreak = v end)
    checkbox(L["Alert when I fall behind or lose the train myself"], function() return db.alertSelf end,
        function(v) db.alertSelf = v end)
    checkbox(L["Play sounds"], function() return db.sound end,
        function(v) db.sound = v end)
    checkbox(L["Train emote (/train) when somebody couples on behind you"], function() return db.trainEmote end,
        function(v) db.trainEmote = v end)
    slider(L["Distance warning at %d yards"], 10, 30, function() return db.warnDistance end,
        function(v) db.warnDistance = v end)
    note(L["WoW stops following at about 28 yards."])

    finishPage()
    selectTab(1)
    StaticPopupDialogs["CHOOCHOO_RESET_OPTIONS"] = {
        text = L["Reset all ChooChoo options to their defaults? Positions are kept."],
        button1 = YES,
        button2 = NO,
        OnAccept = function()
            if InCombatLockdown() then
                ns.Print(L["Options cannot be reset during combat."])
                return
            end
            ns.ResetOptions()
            refreshAll()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    panel:SetScript("OnShow", refreshAll)
    refreshAll()

    if Settings and Settings.RegisterCanvasLayoutCategory then
        ns.category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(ns.category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function ns.OpenOptions()
    if Settings and Settings.OpenToCategory and ns.category then
        Settings.OpenToCategory(ns.category.GetID and ns.category:GetID() or ns.category.ID)
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

table.insert(ns.inits, build)
