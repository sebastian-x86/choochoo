local ADDON, ns = ...
local L = ns.L

-- WoW breaks auto-follow at roughly this distance (yards).
local FOLLOW_RANGE = 28
ns.REQUEST_TIMEOUT = 120
local STALE_FOLLOWING = 10
local STALE_BROKEN = 60
-- No distance warning right after following starts (catching up) and at most one per cooldown.
local WARN_GRACE = 6
local WARN_COOLDOWN = 20
local WARN_HYSTERESIS = 5
-- a follow that ends this long after a decouple signal counts as decoupled
local DECOUPLE_WINDOW = 60
local TRAIN_EMOTE_COOLDOWN = 10

ns.SOUND_ALERT = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
ns.SOUND_REQUEST = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
ns.SOUND_SENT_FOLLOW = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856
ns.SOUND_SENT_DECOUPLE = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) or 857

local defaults = {
    minimap = { hide = false, showInCompartment = true }, -- LibDBIcon settings
    -- accept requests from any enabled group; none enabled = nobody
    accept = { group = false, guild = false, friends = true },
    chain = true,
    showTrain = true,
    alwaysShowTrain = false,
    trainLocked = false,
    trainFrame = true,
    trainButtons = true,
    trainTitle = true,
    trainStyle = "boxes", -- "train" | "boxes" | "mini"
    growthDirection = "right",
    clicks = { follow = "LeftButton", request = "LeftButton", decouple = "RightButton" },
    miniMax = 5,
    hideInCombat = false,
    classColors = true,
    alertSelf = true,
    sound = true,
    alertBreak = true,
    warnDistance = 22,
    debug = false,
    trainEmote = true,
}

-- decoupleReq[fullName] = { by = fullName, time = number, all = bool }: asked to stop, not stopped yet
ns.decoupleReq = {}
-- states[fullName] = { target = fullName, following = bool, dist = number|nil, reason = string|nil, time = number }
ns.states = {}
ns.inits = {}

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = type(dst[k]) == "table" and dst[k] or {}
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function restoreDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            restoreDefaults(v, dst[k])
        else
            dst[k] = v
        end
    end
end

function ns.ResetOptions()
    restoreDefaults(defaults, ns.db)
    ns.SetMinimapShown(not ns.db.minimap.hide)
    ns.SetCompartmentShown(ns.db.minimap.showInCompartment)
    ns.ApplyTrainLayout()
end

function ns.Print(...)
    print("|cffffcc00ChooChoo|r:", ...)
end

function ns.Debug(fmt, ...)
    if ns.db and ns.db.debug then
        print("|cff888888ChooChoo debug:|r", select("#", ...) > 0 and fmt:format(...) or fmt)
    end
end

function ns.Alert(msg, sound)
    ns.Print(msg)
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
    if sound and ns.db.sound then
        PlaySound(sound, "Master")
    end
end

-- Names ------------------------------------------------------------------

local function playerRealm()
    local _, realm = UnitFullName("player")
    if (not realm or realm == "") and GetNormalizedRealmName then
        realm = GetNormalizedRealmName()
    end
    if not realm or realm == "" then
        realm = (GetRealmName() or ""):gsub("[%s%-]", "")
    end
    return realm
end

function ns.UnitFull(unit)
    local name, realm = UnitName(unit)
    if not name then return nil end
    if not realm or realm == "" then realm = playerRealm() end
    return name .. "-" .. realm
end

function ns.Short(full)
    return full and full:match("^[^%s%-\194]+") or "?"
end

function ns.GroupUnits()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
    else
        for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
    end
    return units
end

-- The Forever client does not always separate name and realm with "-" (e.g. addon message
-- senders arrive as "Name Realm"), so match "<name><1-3 byte separator><realm>" as well.
local function matchesUnit(str, unit)
    local name, realm = UnitName(unit)
    if not name then return false end
    if str == name then return true end
    if not realm or realm == "" then realm = playerRealm() end
    local sepLen = #str - #name - #realm
    return sepLen >= 1 and sepLen <= 3 and str:sub(1, #name) == name and str:sub(-#realm) == realm
end

-- Normalizes any player name representation to "Name-Realm".
function ns.FullName(name)
    if not name or name == "" then return nil end
    if matchesUnit(name, "player") then return ns.UnitFull("player") end
    for _, unit in ipairs(ns.GroupUnits()) do
        if matchesUnit(name, unit) then return ns.UnitFull(unit) end
    end
    if name:find("-", 1, true) then return name end
    return name .. "-" .. playerRealm()
end

function ns.UnitForName(full)
    if not full then return nil end
    if full == ns.me then return "player" end
    for _, unit in ipairs(ns.GroupUnits()) do
        if ns.UnitFull(unit) == full then return unit end
    end
    if UnitExists("target") and UnitIsPlayer("target") and ns.UnitFull("target") == full then
        return "target"
    end
end

-- Distance ---------------------------------------------------------------

-- Returns distance in yards, or nil plus a "far" flag when no position is available.
-- Third value names the source (for debug output).
function ns.Distance(unit)
    if not unit or not UnitExists(unit) then return nil, true, "no unit" end
    local y1, x1, _, i1 = UnitPosition("player")
    local y2, x2, _, i2 = UnitPosition(unit)
    if y1 and y2 and i1 == i2 then
        return math.sqrt((y1 - y2) ^ 2 + (x1 - x2) ^ 2), false, "position"
    end
    local ok, near = pcall(CheckInteractDistance, unit, 4)
    return nil, not (ok and near), ok and "interact" or "none"
end

function ns.FormatDistance(d)
    return d and L["%d yd"]:format(d) or L["out of range"]
end

function ns.InFollowRange(unit)
    local d, far = ns.Distance(unit)
    if d then return d < FOLLOW_RANGE end
    return not far
end
local inFollowRange = ns.InFollowRange

-- Following --------------------------------------------------------------
-- FollowUnit is protected in the Forever client (blocked for addons even on click),
-- so the actual follow happens through a secure "/follow" macro button (Dialog.lua).

-- Whom the follow button should follow right now: the pending request (chain tail) or the last target.
function ns.DesiredFollowTarget()
    local p = ns.pending
    if p and GetTime() - p.time < ns.REQUEST_TIMEOUT then
        if ns.IsFollowingBehind(p.from, ns.me) then return nil, p.from end
        local target = ns.db.chain and ns.TrainTail(p.from) or p.from
        if target ~= p.from and not inFollowRange(ns.UnitForName(target)) then
            target = p.from
        end
        if ns.IsFollowingBehind(target, ns.me) then return nil, target end
        return target
    end
    if ns.lastTarget and ns.IsFollowingBehind(ns.lastTarget, ns.me) then return nil, ns.lastTarget end
    return ns.lastTarget
end

-- Called after the secure button ran "/follow".
function ns.OnFollowClicked(full, macro)
    ns.pending = nil
    ns.Debug("click: %s (following: %s)", tostring(macro), tostring(ns.followTarget))
    -- AUTOFOLLOW_BEGIN usually fires during the click, i.e. before PostClick runs
    if ns.followTarget then return end
    local unit = ns.UnitForName(full)
    if unit and not inFollowRange(unit) then
        ns.Alert(L["%s is probably too far away to follow (%s). Get closer."]:format(ns.Short(full), ns.FormatDistance(ns.Distance(unit))), ns.SOUND_ALERT)
    end
    ns.Print(L["Following %s …"]:format(ns.Short(full)))
    ns.followAttempt = { target = full, time = GetTime() }
end

-- Last wagon of the train behind `leader`, so new followers form a chain.
function ns.TrainTail(leader)
    local cur, seen = leader, { [leader] = true }
    while true do
        local nextName
        for name, st in pairs(ns.states) do
            if st.following and st.target == cur and name ~= ns.me and not seen[name]
                and (not nextName or name < nextName) then
                nextName = name
            end
        end
        if not nextName then return cur end
        seen[nextName] = true
        cur = nextName
    end
end

function ns.RootOf(name)
    local seen = {}
    while ns.states[name] and ns.states[name].target and not seen[name] do
        seen[name] = true
        name = ns.states[name].target
    end
    return name
end

-- true if `name` is (directly or through other wagons) following `leader`
function ns.IsBehind(name, leader)
    local seen = {}
    local st = ns.states[name]
    while st and st.target and not seen[name] do
        if st.target == leader then return true end
        seen[name] = true
        name = st.target
        st = ns.states[name]
    end
    return false
end

function ns.IsFollowingBehind(name, leader)
    local seen = {}
    while name and not seen[name] do
        local st = ns.states[name]
        if not (st and st.following and st.target) then return false end
        if st.target == leader then return true end
        seen[name] = true
        name = st.target
    end
    return false
end

-- Decouple: nobody can stop someone else's follow, so wagons get asked to stop.
-- `wagon` nil = everybody behind me.
-- Marks the wagons a decouple request from `by` applies to; returns how many.
local function markDecouple(by, wagon)
    local now, n = GetTime(), 0
    for name, st in pairs(ns.states) do
        if st.following and (name == wagon or (not wagon and ns.IsBehind(name, by))) then
            ns.decoupleReq[name] = { by = by, time = now, all = not wagon }
            n = n + 1
        end
    end
    return n
end

function ns.Decouple(wagon)
    if wagon then
        local st = ns.states[wagon]
        if not (st and st.following and ns.IsBehind(wagon, ns.me)) then return end
        markDecouple(ns.me, wagon)
        ns.Send("U:" .. wagon)
        ns.Print(L["Decouple request sent to %s – waiting for them to stop."]:format(ns.Short(wagon)))
    else
        local n = markDecouple(ns.me)
        if n == 0 then
            ns.Print(L["Nobody is following you."])
            return
        end
        ns.Send("U")
        ns.Print(L["Decouple request sent to %d wagons – waiting for them to stop."]:format(n))
    end
    if ns.db.sound then PlaySound(ns.SOUND_SENT_DECOUPLE, "Master") end
    ns.Refresh()
end

-- A wagon with an open decouple request stopped.
local function decoupleDone(name)
    local req = ns.decoupleReq[name]
    if not req then return end
    ns.decoupleReq[name] = nil
    if req.by ~= ns.me then return end
    ns.Print(L["%s has decoupled."]:format(ns.Short(name)))
    if req.all then
        for _, r in pairs(ns.decoupleReq) do
            if r.by == ns.me and r.all then return end
        end
        ns.Print(L["All wagons have decoupled."])
    end
end

function ns.HasWagons()
    for name, st in pairs(ns.states) do
        if st.following and ns.IsBehind(name, ns.me) then return true end
    end
    return false
end

function ns.OnDecouple(sender, wagon)
    markDecouple(sender, wagon)
    ns.Refresh()
    if not ns.followTarget then return end
    if wagon then
        if wagon ~= ns.me then return end
    elseif not ns.IsBehind(ns.me, sender) then
        return
    end
    ns.decoupled = { by = sender, time = GetTime() }
    local msg = L["%s wants to decouple you – please stop following."]:format(ns.Short(sender))
    ns.Alert(msg, ns.SOUND_ALERT)
    ns.ShowDialog(msg, nil, true)
end

function ns.SendState()
    local st = ns.states[ns.me]
    if st and st.following then
        local unit = ns.UnitForName(st.target)
        local d, far, src = ns.Distance(unit)
        st.dist = d
        ns.Debug("distance to %s (%s): %s, far=%s, source=%s", ns.Short(st.target), tostring(unit),
            d and ("%.1f"):format(d) or "?", tostring(far), src)
        ns.Send(("F:%s:%s"):format(st.target, d and math.floor(d + 0.5) or ""))
    end
end

function ns.Refresh()
    ns.UpdateFollowButton()
    ns.UpdateTrain()
end

local function onFollowBegin(name)
    local target = ns.FullName(name)
    -- "/follow player" (Stop button) must not count as following yourself
    if not target or target == ns.me then return end
    ns.followTarget, ns.lastTarget, ns.warned = target, target, false
    ns.followStart = GetTime()
    ns.Debug("AUTOFOLLOW_BEGIN %s -> %s", tostring(name), target)
    ns.followAttempt, ns.pending, ns.decoupled = nil, nil, nil
    ns.decoupleReq[ns.me] = nil
    ns.states[ns.me] = { target = target, following = true, time = GetTime() }
    ns.SendState()
    ns.HideDialog()
    ns.Refresh()
end

local function onFollowEnd()
    local target = ns.followTarget
    ns.followTarget = nil
    if not target then return end
    local unit = ns.UnitForName(target)
    local reason = (unit and inFollowRange(unit)) and "manual" or "range"
    local dec = ns.decoupled
    ns.decoupled = nil
    ns.decoupleReq[ns.me] = nil
    if dec and GetTime() - dec.time < DECOUPLE_WINDOW then
        reason = "decoupled"
    end
    ns.states[ns.me] = { target = target, following = false, reason = reason, time = GetTime() }
    ns.Send(("S:%s:%s"):format(target, reason))
    if reason == "decoupled" then
        -- intended end: "Follow again" must not lead back to the locomotive
        ns.lastTarget = nil
        ns.Print(L["Decoupled – you stopped following %s."]:format(ns.Short(target)))
        ns.HideDialog()
        ns.Refresh()
        return
    end
    local msg
    if reason == "range" then
        msg = L["You lost %s – too far away!"]:format(ns.Short(target))
    else
        msg = L["You stopped following %s."]:format(ns.Short(target))
    end
    if not ns.db.alertSelf then
        ns.Print(msg)
    else
        ns.Alert(msg, reason == "range" and ns.SOUND_ALERT or nil)
    end
    ns.Refresh()
    -- the train display has its own "Follow again" button
    if not ns.TrainShown() then
        ns.ShowDialog(msg, L["Follow again"])
    end
end

local function checkDistance()
    local attempt = ns.followAttempt
    if attempt and ns.followTarget then
        ns.followAttempt = nil
    elseif attempt and GetTime() - attempt.time > 2 then
        ns.followAttempt = nil
        ns.Alert(L["Following %s did not start – too far away or blocked by WoW?"]:format(ns.Short(attempt.target)), ns.SOUND_ALERT)
    end
    if not ns.followTarget then return end
    local d, far = ns.Distance(ns.UnitForName(ns.followTarget))
    local st = ns.states[ns.me]
    if st then st.dist = d end
    local now = GetTime()
    local tooFar = (d and d >= ns.db.warnDistance) or (not d and far)
    if tooFar and not ns.warned then
        if now - (ns.followStart or 0) > WARN_GRACE and now - (ns.lastWarn or 0) > WARN_COOLDOWN then
            ns.warned, ns.lastWarn = true, now
            local msg = L["Distance to %s: %s – catch up!"]:format(ns.Short(ns.followTarget), ns.FormatDistance(d))
            if ns.db.alertSelf then ns.Alert(msg, ns.SOUND_ALERT) else ns.Print(msg) end
        end
    elseif ns.warned and not far and (not d or d < ns.db.warnDistance - WARN_HYSTERESIS) then
        ns.warned = false
    end
end

-- Remote states ----------------------------------------------------------

-- "/train" emote when somebody couples on directly behind you (audible for players nearby)
local lastTrainEmote = 0
local function trainEmote()
    if not ns.db.trainEmote or not DoEmote then return end
    local now = GetTime()
    if now - lastTrainEmote < TRAIN_EMOTE_COOLDOWN then return end
    lastTrainEmote = now
    DoEmote("TRAIN")
end

function ns.OnRemoteState(sender, following, target, extra)
    local prev = ns.states[sender]
    local now = GetTime()
    if following and target == ns.me and not (prev and prev.following and prev.target == ns.me) then
        trainEmote()
    end
    if following then
        ns.states[sender] = { target = target, following = true, dist = tonumber(extra), time = now }
    else
        ns.states[sender] = { target = target, following = false, reason = extra, time = now }
        local requested = ns.decoupleReq[sender] ~= nil
        decoupleDone(sender)
        if ns.db.alertBreak and extra ~= "decoupled" and not requested and prev and prev.following and ns.RootOf(sender) == ns.RootOf(ns.me) then
            local why = extra == "range" and L["too far"] or L["stopped"]
            ns.Alert(L["Train broken: %s lost %s (%s)."]:format(ns.Short(sender), ns.Short(target), why), ns.SOUND_ALERT)
        end
    end
    ns.Refresh()
end

local function prune()
    local now = GetTime()
    for name, st in pairs(ns.states) do
        local age = now - st.time
        if st.following then
            if name ~= ns.me and age > STALE_FOLLOWING then ns.states[name] = nil end
        elseif age > STALE_BROKEN then
            ns.states[name] = nil
        end
    end
    for name, req in pairs(ns.decoupleReq) do
        if now - req.time > DECOUPLE_WINDOW then
            ns.decoupleReq[name] = nil
            local st = ns.states[name]
            if req.by == ns.me and st and st.following then
                ns.Print(L["%s did not decouple and is still following."]:format(ns.Short(name)))
            end
        end
    end
end

local function onRoster()
    if not IsInGroup() then
        for name in pairs(ns.states) do
            if name ~= ns.me then ns.states[name] = nil end
        end
        ns.inGroup = false
        ns.Refresh()
        return
    end
    local present = { [ns.me] = true }
    for _, unit in ipairs(ns.GroupUnits()) do
        local full = ns.UnitFull(unit)
        if full then present[full] = true end
    end
    for name in pairs(ns.states) do
        if not present[name] then ns.states[name] = nil end
    end
    if not ns.inGroup then
        ns.inGroup = true
        ns.Send("Q")
        ns.SendState()
    end
    ns.Refresh()
end

-- Requests ---------------------------------------------------------------

local function isFriend(full)
    local unit = ns.UnitForName(full)
    local guid = unit and UnitGUID(unit)
    if not C_FriendList then return false end
    if guid and C_FriendList.IsFriend then
        local ok, res = pcall(C_FriendList.IsFriend, guid)
        if ok and res then return true end
    end
    if C_FriendList.GetFriendInfo then
        for _, n in ipairs({ ns.Short(full), full }) do
            local ok, info = pcall(C_FriendList.GetFriendInfo, n)
            if ok and info then return true end
        end
    end
    return false
end

local function isAllowed(full)
    local unit = ns.UnitForName(full)
    if not unit then return false end
    local accept = ns.db.accept
    if accept.group then return true end
    if accept.guild and UnitIsInMyGuild(unit) then return true end
    if accept.friends and isFriend(full) then return true end
    return false
end

function ns.RequestFollow(name)
    if not IsInGroup() then
        ns.Print(L["You are not in a group."])
        return
    end
    local target = name and name ~= "" and ns.FullName(name) or nil
    if target and not ns.UnitForName(target) then
        ns.Print(L["%s is not in your group."]:format(ns.Short(target)))
        return
    end
    ns.Send("R", target)
    ns.Print(L["Follow request sent."])
    if ns.db.sound then PlaySound(ns.SOUND_SENT_FOLLOW, "Master") end
end

function ns.OnFollowRequest(sender)
    if not ns.UnitForName(sender) then
        ns.Print(L["%s asks you to follow, but is not recognized as a group member."]:format(sender))
        return
    end
    if not isAllowed(sender) then
        ns.Print(L["%s asks you to follow (ignored by your settings)."]:format(ns.Short(sender)))
        return
    end
    if ns.IsFollowingBehind(sender, ns.me) then
        ns.Print(L["%s is already behind you in the train. They must stop following first."]:format(ns.Short(sender)))
        return
    end
    ns.pending = { from = sender, time = GetTime() }
    if ns.db.sound then PlaySound(ns.SOUND_REQUEST, "Master") end
    ns.ShowDialog(L["%s asks you to follow. Join the train?"]:format(ns.Short(sender)), L["Follow"])
end

-- Key bindings (Bindings.xml) --------------------------------------------

BINDING_HEADER_CHOOCHOO = "ChooChoo"
BINDING_NAME_CHOOCHOO_REQUEST = L["Request follow (Follow me!)"]
_G["BINDING_NAME_CLICK ChooChooFollowButton:LeftButton"] = L["Accept request / follow again"]
_G["BINDING_NAME_CLICK ChooChooStopButton:LeftButton"] = L["Stop following"]
_G["BINDING_NAME_CLICK ChooChooFollowTargetButton:LeftButton"] = L["Follow your current target"]
BINDING_NAME_CHOOCHOO_DECOUPLE = L["Ask all wagons behind you to stop following"]

function ChooChoo_RequestFollow() ns.RequestFollow() end
function ChooChoo_Decouple() ns.Decouple() end

-- Slash commands ---------------------------------------------------------

SLASH_CHOOCHOO1 = "/choochoo"
SLASH_CHOOCHOO2 = "/choo"
SlashCmdList.CHOOCHOO = function(input)
    local cmd, rest = (input or ""):match("^(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "req" or cmd == "request" then
        ns.RequestFollow(rest)
    elseif cmd == "accept" then
        ns.Print(L["Slash commands cannot start following. Use the Follow button, the key binding or a macro with: /click ChooChooFollowButton"])
    elseif cmd == "train" then
        ns.db.showTrain = not ns.db.showTrain
        ns.Refresh()
    elseif cmd == "decouple" then
        ns.Decouple(rest ~= "" and ns.FullName(rest) or nil)
    elseif cmd == "debug" then
        ns.db.debug = not ns.db.debug
        ns.Print(ns.db.debug and L["Debug output on."] or L["Debug output off."])
    elseif cmd == "options" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "status" then
        local any = false
        for name, st in pairs(ns.states) do
            any = true
            ns.Print(("%s -> %s %s %s"):format(ns.Short(name), ns.Short(st.target),
                st.following and L["following"] or (st.reason or L["stopped"]),
                st.following and ns.FormatDistance(st.dist) or ""))
        end
        if not any then ns.Print(L["No train."]) end
    else
        ns.Print(L["Commands:"])
        ns.Print("/choo req [" .. L["name"] .. "] – " .. L["Request follow (Follow me!)"])
        ns.Print("/choo accept – " .. L["Accept request / follow again"])
        ns.Print("/choo train – " .. L["Show/hide train display"])
        ns.Print("/choo options – " .. L["Open options"])
        ns.Print("/choo status – " .. L["Show known follow states"])
        ns.Print("/choo decouple [" .. L["name"] .. "] – " .. L["Ask all wagons behind you to stop following"])
        ns.Print("/choo debug – " .. L["Toggle debug output in chat"])
    end
end

-- Events -----------------------------------------------------------------

local frame = CreateFrame("Frame")
ns.frame = frame
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON then
            ChooChooDB = ChooChooDB or {}
            -- older versions stored a single acceptMode
            local old = ChooChooDB.acceptMode
            if old then
                ChooChooDB.accept = { group = old == "group", guild = old == "guild", friends = old == "friends" }
                ChooChooDB.acceptMode = nil
            end
            copyDefaults(defaults, ChooChooDB)
            ns.db = ChooChooDB
            self:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "PLAYER_LOGIN" then
        ns.me = ns.UnitFull("player")
        for _, init in ipairs(ns.inits) do init() end
        self:RegisterEvent("AUTOFOLLOW_BEGIN")
        self:RegisterEvent("AUTOFOLLOW_END")
        self:RegisterEvent("CHAT_MSG_ADDON")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("ADDON_ACTION_BLOCKED")
        self:RegisterEvent("ADDON_ACTION_FORBIDDEN")
        onRoster()
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        local addon, func = ...
        if addon == ADDON then
            ns.followAttempt = nil
            ns.Alert(L["WoW blocked %s (needs a click or key press)."]:format(tostring(func)), ns.SOUND_ALERT)
        end
    elseif event == "AUTOFOLLOW_BEGIN" then
        onFollowBegin(...)
    elseif event == "AUTOFOLLOW_END" then
        onFollowEnd()
    elseif event == "CHAT_MSG_ADDON" then
        ns.OnAddonMessage(...)
    elseif event == "GROUP_ROSTER_UPDATE" then
        onRoster()
    end
end)

local fastTimer, slowTimer = 0, 0
frame:SetScript("OnUpdate", function(_, elapsed)
    if not ns.me then return end
    fastTimer = fastTimer + elapsed
    if fastTimer >= 0.5 then
        fastTimer = 0
        checkDistance()
    end
    slowTimer = slowTimer + elapsed
    if slowTimer >= 3 then
        slowTimer = 0
        ns.SendState()
        prune()
        ns.Refresh()
    end
end)
