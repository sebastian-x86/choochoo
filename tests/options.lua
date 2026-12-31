-- Mock test for Options.lua: builds the panel with and without Blizzard's tab template.
-- Run from the repository root: lua5.1 tests/options.lua
local frames = {}
local function mk()
    local frame = { scripts = {} }
    frames[#frames + 1] = frame
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    function frame:SetText(text) self.text = text end
    function frame:SetChecked(value) self.checked = value end
    function frame:GetChecked() return self.checked end
    function frame:CreateFontString()
        local child = mk()
        child.owner = self
        return child
    end
    return setmetatable(frame, { __index = function(_, k)
        if k == "GetStringWidth" or k == "GetStringHeight" then return function() return 40 end end
        return function() return mk() end
    end })
end

local function run(withTemplate)
    frames = {}
    for k in pairs(_G) do
        if type(k) == "string" and k:match("^ChooChooOptionsTab") then _G[k] = nil end
    end
    _G.CreateFrame = function(_, name)
        local f = mk()
        if name then _G[name] = f end
        return f
    end
    _G.C_XMLUtil = { GetTemplateInfo = function(t) return withTemplate and { t } or nil end }
    _G.PanelTemplates_SelectTab = function() end
    _G.PanelTemplates_DeselectTab = function() end
    _G.PanelTemplates_TabResize = function() end
    _G.InCombatLockdown = function() return false end
    _G.StaticPopupDialogs = {}
    _G.YES, _G.NO = "Yes", "No"
    local popup
    _G.StaticPopup_Show = function(name) popup = name end
    _G.Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end }
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        inits = {},
        db = { minimap = {}, accept = { friends = true }, miniMax = 5, warnDistance = 22,
            clicks = { follow = "LeftButton", request = "LeftButton", decouple = "RightButton" } },
        CompartmentAvailable = function() return true end,
        ClickLabel = function(key) return key end,
    }
    assert(loadfile("Options.lua"))("ChooChoo", ns)
    ns.inits[1]()
    local n = 0
    local suffix = withTemplate and "" or "Plain"
    while _G["ChooChooOptionsTab" .. (n + 1) .. suffix] do n = n + 1 end
    assert(n == 3, "expected 3 tabs, got " .. n)
    local function byText(text)
        for _, f in ipairs(frames) do
            if f.text == text then return rawget(f, "owner") or f end
        end
        error("missing control: " .. text)
    end
    local updates = 0
    ns.UpdateTrain = function() updates = updates + 1 end
    ns.CycleClickBinding = function(action) ns.db.clicks[action] = "MiddleButton" end
    local always = byText("Always show train display")
    always.checked = true
    always.scripts.OnClick(always)
    assert(ns.db.alwaysShowTrain and updates == 1, "always show option did not update")
    local centre = byText("Grow from the centre")
    centre.checked = true
    centre.scripts.OnClick(centre)
    assert(ns.db.growthDirection == "center" and updates == 2, "growth option did not update")
    local follow = byText("Follow wagon: LeftButton")
    follow.scripts.OnClick(follow)
    assert(ns.db.clicks.follow == "MiddleButton" and follow.text == "Follow wagon: MiddleButton")
    local group = byText("Group members")
    local guild = byText("Guild members")
    local nobody = byText("Nobody (disabled)")
    group.checked = true
    group.scripts.OnClick(group)
    guild.checked = true
    guild.scripts.OnClick(guild)
    assert(ns.db.accept.group and ns.db.accept.guild and ns.db.accept.friends and not nobody.checked)
    nobody.checked = true
    nobody.scripts.OnClick(nobody)
    assert(not ns.db.accept.group and not ns.db.accept.guild and not ns.db.accept.friends and nobody.checked)
    group.checked = true
    group.scripts.OnClick(group)
    assert(ns.db.accept.group and not nobody.checked)
    local resetButton = byText("Reset all options")
    resetButton.scripts.OnClick(resetButton)
    assert(popup == "CHOOCHOO_RESET_OPTIONS", "reset must ask for confirmation")
    local reset = 0
    ns.ResetOptions = function() reset = reset + 1 end
    ns.Print = function() end
    local dialog = assert(_G.StaticPopupDialogs.CHOOCHOO_RESET_OPTIONS)
    dialog.OnAccept()
    assert(reset == 1, "reset confirmation did not apply")
    _G.InCombatLockdown = function() return true end
    dialog.OnAccept()
    assert(reset == 1, "reset must not run in combat")
end

run(true)
run(false)
print("options OK")
