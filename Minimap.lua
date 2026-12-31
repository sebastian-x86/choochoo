local ADDON, ns = ...
local L = ns.L

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)

function ns.SetMinimapShown(show)
    ns.db.minimap.hide = not show
    if not DBIcon then return end
    if show then DBIcon:Show(ADDON) else DBIcon:Hide(ADDON) end
end

-- Addon compartment: the numbered button below the calendar (handled by LibDBIcon).
function ns.CompartmentAvailable()
    return DBIcon ~= nil and DBIcon.IsButtonCompartmentAvailable ~= nil and DBIcon:IsButtonCompartmentAvailable()
end

function ns.SetCompartmentShown(show)
    ns.db.minimap.showInCompartment = show
    if not ns.CompartmentAvailable() then return end
    if show then DBIcon:AddButtonToCompartment(ADDON) else DBIcon:RemoveButtonFromCompartment(ADDON) end
end

local function init()
    if not (LDB and DBIcon) then return end
    local launcher = LDB:NewDataObject(ADDON, {
        type = "launcher",
        text = "ChooChoo",
        icon = "Interface\\Icons\\inv_misc_toy_10",
        OnClick = function() ns.OpenOptions() end,
        OnTooltipShow = function(tt)
            tt:AddLine("ChooChoo")
            tt:AddLine(L["Click: open options"], 1, 1, 1)
        end,
    })
    DBIcon:Register(ADDON, launcher, ns.db.minimap)
end

table.insert(ns.inits, init)
