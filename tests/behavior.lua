-- Run from the project root: lua5.1 tests/behavior.lua
local frames = {}
local function frame()
    local f = { scripts = {}, shown = true, attrs = {} }
    function f:SetScript(name, cb) self.scripts[name] = cb end
    function f:GetScript(name) return self.scripts[name] end
    function f:Show()
        local changed = not self.shown
        self.shown = true
        if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function f:Hide() self.shown = false end
    function f:SetShown(value) if value then self:Show() else self:Hide() end end
    function f:IsShown() return self.shown end
    function f:GetLeft() return self.left or 100 end
    function f:GetTop() return self.top or 100 end
    function f:SetPoint(point, relative, relativePoint, x, y)
        if point == "TOPLEFT" and relative == _G.UIParent and relativePoint == "BOTTOMLEFT" then
            self.left, self.top = x, y
        end
    end
    function f:SetAttribute(name, value) self.attrs[name] = value end
    function f:GetAttribute(name) return self.attrs[name] end
    function f:SetWidth(width) self.width = width end
    function f:SetHeight(height) self.height = height end
    function f:SetSize(width, height) self.width, self.height = width, height end
    function f:GetWidth() return self.width or 300 end
    f.GetFrameLevel = function() return 1 end
    f.CreateFontString = function() return frame() end
    f.CreateTexture = function() return frame() end
    return setmetatable(f, { __index = function(_, key)
        if key == "link" or key == "hiddenNames" or key == "target" or key == "blocked" or key == "lastClick" then
            return nil
        end
        return function() end
    end })
end

_G.CreateFrame = function(_, name, parent, template)
    local f = frame()
    f.parent, f.template = parent, template
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
_G.SlashCmdList = {}
_G.UIParent = frame()
_G.UIParent.GetCenter = function() return 500, 500 end
local tooltip = {}
function tooltip:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
function tooltip:ClearAllPoints() self.point = nil end
function tooltip:SetPoint(...) self.point = { ... } end
tooltip.AddLine = function() end
tooltip.Show = function() end
_G.GameTooltip = tooltip
_G.UnitClass = function() return "Rogue", "ROGUE" end
_G.RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 1, b = 0 } }
_G.IsInRaid = function() return false end
_G.GetNumSubgroupMembers = function() return 0 end
_G.UnitExists = function() return false end
_G.tContains = function(items, value)
    for _, item in ipairs(items) do if item == value then return true end end
    return false
end
local now = 0
_G.GetTime = function() return now end
local sounds = {}
_G.PlaySound = function(id) sounds[#sounds + 1] = id end
local combat, group = false, false
local shift, ctrl, alt = false, false, false
_G.IsShiftKeyDown = function() return shift end
_G.IsControlKeyDown = function() return ctrl end
_G.IsAltKeyDown = function() return alt end
_G.InCombatLockdown = function() return combat end
_G.IsInGroup = function() return group end
local driver
_G.RegisterStateDriver = function(f, _, state)
    assert(not combat, "state driver changed in combat")
    driver = state
    f:SetShown(state ~= "hide" and not (state == "[combat] hide; show" and combat))
end
local launcher, registeredDB, iconShown, compartmentShown
local ldb = { NewDataObject = function(_, _, object) launcher = object; return object end }
local dbicon = {
    Register = function(_, _, _, db) registeredDB = db end,
    IsButtonCompartmentAvailable = function() return true end,
    Show = function() iconShown = true end,
    Hide = function() iconShown = false end,
    AddButtonToCompartment = function() compartmentShown = true end,
    RemoveButtonFromCompartment = function() compartmentShown = false end,
}
_G.LibStub = function(name)
    if name == "LibDataBroker-1.1" then return ldb end
    if name == "LibDBIcon-1.0" then return dbicon end
end
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
assert(loadfile("Core.lua"))("ChooChoo", ns)
_G.ChooChooDB = { trainPos = { "TOPLEFT", "BOTTOMLEFT", 20, 40 }, minimap = { minimapPos = 88 } }
ns.frame.scripts.OnEvent(ns.frame, "ADDON_LOADED", "ChooChoo")
local db = ns.db
assert(db.showTrain and not db.alwaysShowTrain)

assert(loadfile("Minimap.lua"))("ChooChoo", ns)
assert(loadfile("Train.lua"))("ChooChoo", ns)
local optionsOpened = 0
ns.OpenOptions = function() optionsOpened = optionsOpened + 1 end
ns.CreateFollowButton = function() return frame() end
ns.HasWagons = function() return false end
ns.MacroTarget = function(name) return name end
ns.UpdateFollowButton = function() end
ns.FirstClick = function() return true end
ns.me = "Me-R"
for _, init in ipairs(ns.inits) do init() end

assert(registeredDB == db.minimap)
for _, button in ipairs({ "LeftButton", "RightButton", "MiddleButton" }) do launcher.OnClick(nil, button) end
assert(optionsOpened == 3, "all launcher clicks must open options")
assert(driver == "hide" and not ns.TrainShown(), "solo train should initially be hidden")
db.alwaysShowTrain = true
ns.UpdateTrain()
assert(driver == "show" and ns.TrainShown(), "always show must work solo")
db.showTrain = false
ns.UpdateTrain()
assert(driver == "hide" and not ns.TrainShown(), "main switch must override always show")
db.showTrain, db.hideInCombat = true, true
ns.UpdateTrain()
assert(driver == "[combat] hide; show", "combat visibility driver missing")
combat = true
db.alwaysShowTrain = false
ns.UpdateTrain()
assert(driver == "[combat] hide; show", "visibility should wait until combat ends")
combat = false
for _, f in ipairs(frames) do
    if f.scripts.OnEvent and f ~= ns.frame then f.scripts.OnEvent(f, "PLAYER_REGEN_ENABLED") end
end
assert(driver == "hide", "deferred visibility not applied")
group = true
ns.UpdateTrain()
assert(driver == "[combat] hide; show", "group visibility changed")

local sent = {}
ns.Send = function(message) sent[#sent + 1] = message end
ns.Print = function() end
group = false
ns.RequestFollow()
assert(#sounds == 0, "failed request must be silent")
group = true
ns.RequestFollow()
assert(sent[1] == "R" and sounds[1] == ns.SOUND_SENT_FOLLOW)
ns.Decouple()
assert(#sounds == 1, "decouple without wagons must be silent")
ns.states["Other-R"] = { target = ns.me, following = true, time = 0 }
ns.Decouple()
assert(sent[2] == "U" and sounds[2] == ns.SOUND_SENT_DECOUPLE)
db.sound = false
ns.RequestFollow()
assert(#sounds == 2, "sound option must mute confirmation")
db.sound = true
ns.states["Other-R"], ns.decoupleReq["Other-R"] = nil, nil
ns.UpdateTrain()

local bar = _G.ChooChooTrainFrame
local function displayedWagons()
    local result = {}
    for _, f in ipairs(frames) do
        if f.template == "SecureActionButtonTemplate" and f:IsShown() then result[#result + 1] = f end
    end
    return result
end
for _, style in ipairs({ "train", "boxes", "mini" }) do
    db.trainStyle = style
    ns.UpdateTrain()
    local wagons = displayedWagons()
    assert(#wagons == 1 and wagons[1].name == ns.me and wagons[1].isLok)
    assert(bar.width == (style == "mini" and 32 or 76) and bar.height == 6, "empty state must be compact")
end
local requests = 0
ns.RequestFollow = function() requests = requests + 1 end
local solo = displayedWagons()[1]
solo.scripts.PostClick(solo, "LeftButton")
assert(requests == 1, "solo wagon must still request followers")
bar.GetCenter = function() return 500, 100 end
solo.scripts.OnEnter(solo)
assert(tooltip.owner == solo and tooltip.anchor == "ANCHOR_NONE")
assert(tooltip.point[1] == "BOTTOMLEFT" and tooltip.point[2] == bar and tooltip.point[3] == "TOPLEFT")
bar.GetCenter = function() return 500, 900 end
solo.scripts.OnEnter(solo)
assert(tooltip.point[1] == "TOPLEFT" and tooltip.point[2] == solo.parent and tooltip.point[3] == "BOTTOMLEFT")
bar.scripts.OnEnter(bar)
assert(tooltip.owner == bar and tooltip.point[2] == solo.parent)
db.trainFrame = false
tooltip.owner = nil
bar.scripts.OnEnter(bar)
assert(tooltip.owner == nil, "hidden header must not show a tooltip")
solo.parent.scripts.OnEnter(solo.parent)
assert(tooltip.owner == nil, "hidden frame must not show a tooltip")
solo.scripts.OnEnter(solo)
assert(tooltip.owner == solo, "wagon tooltip must remain available without a frame")
db.trainFrame = true
db.trainStyle = "boxes"
ns.states["Other-R"] = { target = ns.me, following = true, time = 0 }
combat = true
ns.UpdateTrain()
assert(#displayedWagons() == 1, "combat must defer secure layout changes")
combat = false
for _, f in ipairs(frames) do
    if f.scripts.OnEvent and f ~= ns.frame then f.scripts.OnEvent(f, "PLAYER_REGEN_ENABLED") end
end
ns.UpdateTrain()
assert(#displayedWagons() == 2 and bar.width == 400 and bar.height == 26, "train layout must expand")
ns.states["Other-R"] = { target = ns.me, following = false, time = 0 }
ns.UpdateTrain()
assert(#displayedWagons() == 2, "recent broken wagon must remain visible")
now = 61
ns.frame.scripts.OnUpdate(ns.frame, 3)
local remaining = displayedWagons()
assert(ns.states["Other-R"] == nil and #remaining == 1 and remaining[1].name == ns.me
    and bar.width == 76 and bar.height == 6, "expired wagon must return to the compact solo layout")

local start = bar:GetLeft()
for _, direction in ipairs({ "right", "left", "center" }) do
    db.growthDirection = direction
    ns.states["Other-R"] = { target = ns.me, following = true, time = now }
    ns.UpdateTrain()
    local expected = direction == "right" and start or (direction == "left" and start - 324 or start - 162)
    assert(bar:GetLeft() == expected, "wrong growth anchor: " .. direction)
    ns.states["Other-R"] = nil
    ns.UpdateTrain()
    assert(bar:GetLeft() == start, "shrinking must restore the original anchor")
end

ns.states[ns.me] = { target = "Other-R", following = true, time = now }
db.clicks.follow, db.clicks.request, db.clicks.decouple = "shift-RightButton", "LeftButton", "RightButton"
ns.UpdateTrain()
local other = displayedWagons()[1]
assert(other.name == "Other-R" and other.canFollow)
assert(other:GetAttribute("shift-type2") == "macro" and other:GetAttribute("shift-macrotext2") == "/follow Other-R")
assert(other:GetAttribute("type1") == "" and other:GetAttribute("type2") == "" and
    other:GetAttribute("ctrl-shift-type2") == "", "other modifier combinations must not follow")
local followed
ns.OnFollowClicked = function(name) followed = name end
shift = true
other.scripts.PostClick(other, "RightButton")
shift = false
assert(followed == "Other-R", "modified follow click must use its own binding")
local oldRequest = requests
other.scripts.PostClick(other, "LeftButton")
assert(requests == oldRequest + 1, "separate request binding must work on another wagon")
local oldFollow = db.clicks.follow
combat = true
ns.CycleClickBinding("follow")
assert(db.clicks.follow == oldFollow, "combat must not change secure bindings")
combat = false
db.clicks.follow = "LeftButton"
ns.CycleClickBinding("follow")
assert(db.clicks.follow == "MiddleButton", "binding must skip the conflicting decouple action")
assert(other:GetAttribute("type1") == "" and other:GetAttribute("type3") == "macro",
    "binding changes must reconfigure the secure button")
ns.states[ns.me] = nil
ns.UpdateTrain()
ns.states["Other-R"] = { target = ns.me, following = true, time = now }
db.clicks.decouple = "shift-LeftButton"
ns.UpdateTrain()
local wagon = displayedWagons()[2]
local decoupled
ns.Decouple = function(name) decoupled = name end
shift = true
wagon.scripts.PostClick(wagon, "LeftButton")
shift = false
assert(decoupled == "Other-R", "modified decouple binding must target the clicked wagon")
ns.states["Other-R"] = nil
ns.UpdateTrain()

local minimap, accept = db.minimap, db.accept
local x, y = db.trainPos[3], db.trainPos[4]
db.minimap.hide, db.minimap.showInCompartment = true, false
db.accept.friends, db.accept.group = false, true
db.showTrain, db.alwaysShowTrain, db.trainStyle, db.hideInCombat = false, true, "mini", true
ns.ResetOptions()
assert(ns.db == db and db.minimap == minimap and db.accept == accept and registeredDB == minimap)
assert(not db.minimap.hide and db.minimap.showInCompartment and db.minimap.minimapPos == 88)
assert(iconShown and compartmentShown, "reset must restore both launchers")
assert(db.accept.friends and not db.accept.group and db.showTrain and not db.alwaysShowTrain)
assert(db.trainStyle == "boxes" and not db.hideInCombat and db.trainPos[3] == x and db.trainPos[4] == y)
assert(db.growthDirection == "right" and db.clicks.follow == "LeftButton" and db.clicks.decouple == "RightButton")
assert(driver == "show", "reset must apply train layout")

ns.states["Other-R"] = { target = ns.me, following = true, time = now }
ns.UpdateTrain()
local left = bar:GetLeft()
db.trainButtons = false
ns.ApplyTrainLayout()
assert(bar:GetLeft() == left, "hiding buttons must not move the train in the default direction")
db.trainButtons = true
ns.ApplyTrainLayout()
assert(bar:GetLeft() == left, "restoring buttons must not move the train in the default direction")
ns.states["Other-R"] = nil

local units = { ["Friend-R"] = "friend", ["Guild-R"] = "guild", ["Both-R"] = "both", ["Other-R"] = "other" }
ns.UnitForName = function(name) return units[name] end
_G.UnitGUID = function(unit) return unit end
_G.UnitIsInMyGuild = function(unit) return unit == "guild" or unit == "both" end
_G.C_FriendList = { IsFriend = function(guid) return guid == "friend" or guid == "both" end }
local dialogs = 0
ns.ShowDialog = function() dialogs = dialogs + 1 end
db.sound = false
local function allowed(name, groupAllowed, guildAllowed, friendAllowed)
    db.accept.group, db.accept.guild, db.accept.friends = groupAllowed, guildAllowed, friendAllowed
    ns.pending = nil
    local before = dialogs
    ns.OnFollowRequest(name)
    return ns.pending ~= nil and dialogs == before + 1
end
assert(allowed("Friend-R", false, false, true))
assert(not allowed("Guild-R", false, false, true))
assert(allowed("Guild-R", false, true, false))
assert(not allowed("Friend-R", false, true, false))
assert(allowed("Friend-R", false, true, true) and allowed("Guild-R", false, true, true))
assert(not allowed("Other-R", false, true, true))
assert(allowed("Other-R", true, false, false))
assert(not allowed("Both-R", false, false, false))
assert(not allowed("Stranger-R", true, true, true), "non-group senders must be rejected")

local alerts, messages = {}, {}
ns.Alert = function(message, sound) alerts[#alerts + 1] = { message, sound } end
ns.Print = function(message) messages[#messages + 1] = message end
ns.Distance = function() return 25, false end
ns.followTarget, ns.followStart, ns.warned, ns.lastWarn = "Friend-R", 0, nil, 0
ns.states[ns.me] = { target = "Friend-R", following = true, time = now }
now, db.alertSelf = 100, true
ns.frame.scripts.OnUpdate(ns.frame, 0.5)
assert(#alerts == 1 and alerts[1][2] == ns.SOUND_ALERT, "distance warning must alert when enabled")
ns.warned, ns.lastWarn, now, db.alertSelf = nil, 0, 130, false
ns.frame.scripts.OnUpdate(ns.frame, 0.5)
assert(#alerts == 1 and #messages == 1, "disabled self-alert must print without an alert")
ns.Distance = function() return 30, true end
db.alertSelf = true
ns.frame.scripts.OnEvent(ns.frame, "AUTOFOLLOW_END")
assert(#alerts == 2 and ns.states[ns.me].reason == "range", "lost follow must alert when enabled")
ns.followTarget, db.alertSelf = "Friend-R", false
ns.frame.scripts.OnEvent(ns.frame, "AUTOFOLLOW_END")
assert(#alerts == 2 and #messages == 2, "disabled self-alert must print on follow end")
local dialogMessage
ns.ShowDialog = function(message) dialogMessage = message end
ns.followTarget = "Friend-R"
ns.states[ns.me] = { target = "Friend-R", following = true, time = now }
ns.OnDecouple("Friend-R", ns.me)
assert(alerts[#alerts][1] == "Friend wants to decouple you – please stop following.")
assert(dialogMessage == alerts[#alerts][1], "decouple alert and dialog must agree")
_G.GetLocale = function() return "deDE" end
local localized = {}
assert(loadfile("Locales.lua"))("ChooChoo", localized)
assert(localized.L["%s wants to decouple you – please stop following."]:format("Friend") ==
    "Friend möchte dich abkoppeln – bitte beende das Folgen.")

ns.states, ns.pending, ns.lastTarget = {}, nil, nil
db.accept.group = true
ns.states["Friend-R"] = { target = ns.me, following = true, time = now }
local beforeDialogs, beforeMessages = dialogs, #messages
ns.OnFollowRequest("Friend-R")
assert(ns.pending == nil and dialogs == beforeDialogs, "a follower's request must not be accepted")
assert(#messages == beforeMessages + 1 and
    messages[#messages] == "Friend is already behind you in the train. They must stop following first.")
ns.states["Friend-R"] = { target = "Guild-R", following = true, time = now }
ns.states["Guild-R"] = { target = ns.me, following = true, time = now }
assert(ns.IsFollowingBehind("Friend-R", ns.me), "indirect followers must be detected")
ns.OnFollowRequest("Friend-R")
assert(ns.pending == nil, "indirect follower's request must be rejected")
ns.states["Friend-R"].following = false
assert(not ns.IsFollowingBehind("Friend-R", ns.me), "a stopped follower must no longer be blocked")
ns.OnFollowRequest("Friend-R")
assert(ns.pending and ns.pending.from == "Friend-R", "a stopped follower may request again")
ns.states["Friend-R"].following = true
local desired, blocked = ns.DesiredFollowTarget()
assert(not desired and blocked == "Friend-R", "a pending request must become blocked if its sender follows")
ns.pending, ns.lastTarget = nil, "Friend-R"
desired, blocked = ns.DesiredFollowTarget()
assert(not desired and blocked == "Friend-R", "follow-again must not create a cycle")
ns.states["Guild-R"].following = false
assert(not ns.IsFollowingBehind("Friend-R", ns.me), "a broken intermediate link must not count")
ns.states["Guild-R"] = { target = "Friend-R", following = true, time = now }
assert(not ns.IsFollowingBehind("Friend-R", ns.me), "unrelated cycles must terminate")

assert(loadfile("Dialog.lua"))("ChooChoo", ns)
local followButton = ns.CreateFollowButton("TestFollow", frame(), "desired")
ns.states, ns.lastTarget = {}, nil
ns.pending = { from = "Friend-R", time = now }
ns.UpdateFollowButton()
assert(followButton:GetAttribute("macrotext") == "/follow friend")
ns.states["Friend-R"] = { target = ns.me, following = true, time = now }
ns.UpdateFollowButton()
assert(followButton:GetAttribute("macrotext") == "" and followButton.blocked == "Friend-R")
beforeMessages = #messages
followButton.scripts.PostClick(followButton)
assert(#messages == beforeMessages + 1 and messages[#messages]:find("must stop following first", 1, true))
print("behavior OK")
