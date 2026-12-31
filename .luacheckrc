std = "lua51"
max_line_length = false
exclude_files = { "Libs/", "tools/" }

globals = {
    "ChooChooDB",
    "ChooChoo_RequestFollow", "ChooChoo_Decouple",
    "BINDING_NAME_CHOOCHOO_DECOUPLE",
    "BINDING_HEADER_CHOOCHOO",
    "BINDING_NAME_CHOOCHOO_REQUEST",
    "SLASH_CHOOCHOO1",
    "SLASH_CHOOCHOO2",
    "SlashCmdList", "StaticPopupDialogs",
}

read_globals = {
    "C_XMLUtil", "StaticPopup_Show", "YES", "NO",
    "PanelTemplates_SelectTab", "PanelTemplates_DeselectTab", "PanelTemplates_TabResize",
    "C_ChatInfo", "C_FriendList", "ChatTypeInfo", "CheckInteractDistance", "CreateFrame",
    "FollowUnit", "GameTooltip", "GameTooltip_Hide", "GetLocale", "GetNormalizedRealmName",
    "GetNumGroupMembers", "GetNumSubgroupMembers", "GetRealmName", "GetTime",
    "InterfaceOptionsFrame_OpenToCategory", "InterfaceOptions_AddCategory", "IsInGroup",
    "IsInRaid", "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "LibStub", "PlaySound", "RaidNotice_AddMessage",
    "RaidWarningFrame", "BackdropTemplateMixin", "Settings", "SOUNDKIT", "InCombatLockdown",
    "tContains", "UIParent", "UnitExists", "UnitFullName", "UnitGUID", "UnitIsPlayer", "UnitIsUnit", "DoEmote",
    "UnitName", "UnitPosition", "UnitIsInMyGuild", "RegisterStateDriver", "UnitClass", "RAID_CLASS_COLORS", "CUSTOM_CLASS_COLORS",
}
