local ADDON = ...
local PREFIX = "FLWTEST"

local RegisterPrefix = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
local SendAddon = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage

local function out(...)
    print("|cff33ff99FollowTest|r", ...)
end

local function has(name)
    local v = _G
    for part in name:gmatch("[^%.]+") do
        v = v and v[part]
    end
    return v ~= nil
end

local f = CreateFrame("Frame")
f:RegisterEvent("AUTOFOLLOW_BEGIN")
f:RegisterEvent("AUTOFOLLOW_END")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("ADDON_ACTION_BLOCKED")
f:RegisterEvent("ADDON_ACTION_FORBIDDEN")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "AUTOFOLLOW_BEGIN" then
        out("AUTOFOLLOW_BEGIN ->", tostring((...)))
    elseif event == "AUTOFOLLOW_END" then
        out("AUTOFOLLOW_END")
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, msg, channel, sender = ...
        if prefix == PREFIX then
            out("Addon-Nachricht empfangen:", msg, "| Kanal:", channel, "| von:", sender)
        end
    else
        local addon, func = ...
        if addon == ADDON then
            out("|cffff3333" .. event .. "|r", tostring(func))
        end
    end
end)

local function info()
    local version, build, date, toc = GetBuildInfo()
    out("Client:", version, build, date, "TOC:", toc)
    for _, name in ipairs({
        "FollowUnit", "C_Timer.After", "C_ChatInfo.SendAddonMessage", "SendAddonMessage",
        "UnitPosition", "CheckInteractDistance", "C_FriendList.IsFriend", "GetFriendInfo",
        "Settings.RegisterCanvasLayoutCategory", "InterfaceOptions_AddCategory",
    }) do
        out(name, has(name) and "|cff33ff33ja|r" or "|cffff3333nein|r")
    end
end

local function checkTarget()
    if not UnitExists("target") or not UnitIsPlayer("target") or not UnitIsFriend("player", "target") then
        out("Bitte einen freundlichen Spieler anvisieren.")
        return false
    end
    return true
end

local function followNow()
    if checkTarget() then
        out("FollowUnit(target) direkt (Hardware-Event)...")
        FollowUnit("target")
    end
end

local function followDelayed(sec)
    if not checkTarget() then return end
    local name = UnitName("target")
    out(("FollowUnit in %d s ohne Hardware-Event auf %s ..."):format(sec, name))
    C_Timer.After(sec, function()
        local ok, err = pcall(FollowUnit, name)
        out("FollowUnit(name) aufgerufen, pcall:", ok, err or "")
    end)
end

local function comm()
    out("RegisterPrefix:", tostring(RegisterPrefix(PREFIX)))
    local name, realm = UnitFullName("player")
    local me = (realm and realm ~= "") and (name .. "-" .. realm) or name
    local ok, res = pcall(SendAddon, PREFIX, "ping-whisper", "WHISPER", me)
    out("Sende WHISPER an mich selbst:", ok, tostring(res))
    if IsInGuild() then
        ok, res = pcall(SendAddon, PREFIX, "ping-guild", "GUILD")
        out("Sende GUILD:", ok, tostring(res))
    end
end

local function dist()
    if not UnitExists("target") then
        out("Kein Ziel.")
        return
    end
    for i = 1, 4 do
        out("CheckInteractDistance", i, tostring(CheckInteractDistance("target", i)))
    end
    if UnitPosition then
        out("UnitPosition(player):", UnitPosition("player"))
        out("UnitPosition(target):", UnitPosition("target"))
    end
end

local button
local function makeButton()
    if button then
        button:SetShown(not button:IsShown())
        return
    end
    button = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
    button:SetSize(140, 28)
    button:SetPoint("CENTER", 0, 200)
    button:SetText("Follow Ziel")
    button:SetScript("OnClick", followNow)
end

SLASH_FOLLOWTEST1 = "/ft"
SlashCmdList.FOLLOWTEST = function(arg)
    local cmd, rest = arg:match("^(%S*)%s*(.-)$")
    if cmd == "info" then info()
    elseif cmd == "now" then followNow()
    elseif cmd == "delay" then followDelayed(tonumber(rest) or 3)
    elseif cmd == "comm" then comm()
    elseif cmd == "dist" then dist()
    elseif cmd == "button" then makeButton()
    else
        out("/ft info | now | delay [s] | button | comm | dist")
    end
end
