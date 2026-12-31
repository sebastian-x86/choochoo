local _, ns = ...

-- Protocol (fields separated by ":"):
--   R                    request: "follow me" (group or whisper)
--   F:<target>:<dist>    I am following <target>, heartbeat with distance in yards
--   S:<target>:<reason>  I stopped following <target> (reason: range | manual)
--   S reason "decoupled": stopped after a decouple signal (no break alert)
--   U[:<wagon>]          decouple: everybody behind the sender, or only <wagon>, should stop
--   Q                    query: everybody re-sends their state
local PREFIX = "ChooChoo"

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

function ns.Send(msg, whisperTo)
    ns.Debug("send %s %s", whisperTo or (IsInGroup() and "group" or "-"), msg)
    if whisperTo then
        C_ChatInfo.SendAddonMessage(PREFIX, msg, "WHISPER", whisperTo)
    elseif IsInGroup() then
        C_ChatInfo.SendAddonMessage(PREFIX, msg, IsInRaid() and "RAID" or "PARTY")
    end
end

function ns.OnAddonMessage(prefix, msg, _, sender)
    if prefix ~= PREFIX then return end
    ns.Debug("recv %q from %q", msg, tostring(sender))
    sender = ns.FullName(sender)
    if not sender or sender == ns.me then return end

    local cmd, a, b = msg:match("^(%a)%:?([^:]*)%:?(.*)$")
    if a == "" then a = nil end
    if b == "" then b = nil end

    if cmd == "R" then
        ns.OnFollowRequest(sender)
    elseif cmd == "F" and a then
        ns.OnRemoteState(sender, true, ns.FullName(a), b)
    elseif cmd == "S" and a then
        ns.OnRemoteState(sender, false, ns.FullName(a), b)
    elseif cmd == "U" then
        ns.OnDecouple(sender, a and ns.FullName(a))
    elseif cmd == "Q" then
        ns.SendState()
    end
end
