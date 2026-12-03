-- Friends List Forever: a movable panel listing your online friends.
local ADDON_NAME = ...

local HEADER_HEIGHT = 18 -- FriendGroups group heading rows
local GROUP_INDENT  = 16 -- how far friends under a group heading are indented
local HEADING_X     = 9  -- where heading text starts: row padding plus the start marker's gap
local LINE_HEIGHT   = 13 -- each text line in a friend row
local PANEL_WIDTH  = 240
local TITLE_HEIGHT = 22
local PADDING      = 6
local MAX_ROWS     = 40
local ICON_SIZE    = 12 -- game, ruleset, faction and class icons on the name line
local ICON_GAP     = 1

local defaults = {
    shown  = true,
    locked = false,
    useGroups = true, -- group by FriendGroups groups when that addon is loaded
    showGuild = false, -- online guild members under their own group
    groupLimit = 0,    -- most members shown per group before "Show N more"; 0 = all
    -- Filters (see the *_FILTERS choice lists); every default shows everyone.
    friendType    = "all",
    gameFilter    = "all",
    rulesetFilter = "all",
    factionFilter = "all",
    levelFilter   = "all",
    statusFilter  = "all",
    showLevel = false,       -- level after each friend's name, as "Name [60]"
    showGameIcon = false,    -- icons at the right end of the name line
    showRulesetIcon = false,
    showFactionIcon = false,
    showClassIcon = false,
    width = PANEL_WIDTH,     -- set by dragging the resize grip
    height = 300,            -- used only when autoHeight is off
    autoHeight = true,       -- grow and shrink with the list instead of a fixed height
    autoWidth = true,      -- as wide as the longest line instead of a fixed width
    bgOpacity = 100,         -- background layer, in percent
    fgOpacity = 100,         -- text, rows and buttons, in percent
    -- Text colors (see the *_COLORS choice lists and AdjustColor); defaults are the
    -- original look.
    nameBrightness = 100,    -- names, group headings and their counts, in percent
    subColor = "grey",       -- second line
    subBrightness = 100,
    headingColor = "default",
    leftClick  = "inspect", -- what clicking a friend does (see CLICK_ACTIONS)
    rightClick = "menu",
    headingField = "character", -- top line of each friend row: first choice...
    headingField2 = "none",     -- ...then these if the friend doesn't have it,
    headingField3 = "none",     -- ...and finally the character name
    subField     = "location",  -- second line of each friend row ("none" = one line)
    subExtraField = "none",     -- shown after the second line as "<second line> - <this>"
    point  = { "CENTER", "CENTER", 0, 0 },
}

-- Choices for the two lines of a friend row. Order here is the order in the dropdowns.
local NAME_FIELDS = {
    { "character", "Character name" },
    { "realname",  "Real name" },
    { "nickname",  "Nickname (FriendGroups)" },
    { "battletag", "BattleTag" },
}
-- Fallback steps for the name line; "none" skips straight to the character name.
local NAME_FALLBACKS = { { "none", "None (use character name)" } }
for _, choice in ipairs(NAME_FIELDS) do NAME_FALLBACKS[#NAME_FALLBACKS + 1] = choice end
local SUB_FIELDS = {
    { "none",      "Nothing (single line)" },
    { "character", "Character name" },
    { "realname",  "Real name" },
    { "nickname",  "Nickname (FriendGroups)" },
    { "battletag", "BattleTag" },
    { "location",  "Location" },
    { "levelraceclass", "Level, race and class" },
    { "levelclass", "Level and class" },
    { "level",     "Level" },
    { "class",     "Class" },
    { "groups",    "Other FriendGroups groups" },
}
-- Same choices for the second line's additional info, where "none" just adds nothing.
local SUB_EXTRA_FIELDS = { { "none", "Nothing" } }
for i = 2, #SUB_FIELDS do SUB_EXTRA_FIELDS[#SUB_EXTRA_FIELDS + 1] = SUB_FIELDS[i] end
-- Filter choices. "all" never hides anyone. A filter only judges friends it knows
-- about: someone in the Battle.net app has no ruleset, faction or level, so only the
-- friend type and game filters can hide them.
local FRIEND_TYPE_FILTERS = {
    { "all",       "All" },
    { "character", "Character friends only" },
    { "bnet",      "Battle.net friends only" },
}
local GAME_FILTERS = {
    { "all",      "All" },
    { "nomobile", "All except mobile" },
    { "wow",      "Any WoW" },
    { "same",     "Same as me" },
}
local SAME_FILTERS = {
    { "all",  "All" },
    { "same", "Same as me" },
}
local LEVEL_FILTERS = {
    { "all", "All" },
    { "max", "Max level only" },
}
local STATUS_FILTERS = {
    { "all",      "Show everyone" },
    { "noafk",    "Hide AFK" },
    { "nodnd",    "Hide DND" },
    { "noafkdnd", "Hide AFK and DND" },
}
local SUB_COLORS = {
    { "grey",      "Grey" },
    { "lightgrey", "Light grey" },
    { "white",     "White" },
    { "name",      "Same as name" },
}
local HEADING_COLORS = {
    { "default", "Default (gold, or EllesmereUI accent)" },
    { "white",   "White" },
    { "class",   "Your class color" },
    { "name",    "Same as names" },
}
local CLICK_ACTIONS = {
    { "inspect", "Inspect" },
    { "whisper", "Whisper" },
    { "invite",  "Invite to group" },
    { "menu",    "Open menu" },
    { "none",    "Do nothing" },
}

-- FriendGroups stores group membership in friend notes: "note text#Group A#Group B".
local FG_NO_GROUP  = "[No Group]"
local FG_FAVORITES = "[Favorites]"
-- Our own group for online guild members (the showGuild setting), always listed last.
local GUILD_GROUP = "[Guild]"

-- What a group's heading says: the guild's name for the guild group.
local function GroupLabel(group)
    if group == GUILD_GROUP then
        local name = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
        return (type(name) == "string" and name ~= "") and name or "Guild"
    end
    return group
end

-- Ask the server for a fresh guild roster; GUILD_ROSTER_UPDATE follows.
local function RequestGuildRoster()
    if not (db and db.showGuild and IsInGuild and IsInGuild()) then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

local db
local rows = {}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Map localized class names ("Paladin") to class tokens ("PALADIN") for colors.
local classTokenByName = {}
local function BuildClassLookup()
    for token, name in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do
        classTokenByName[name] = token
    end
    for token, name in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do
        classTokenByName[name] = token
    end
end

local function ClassColor(className)
    local token = className and classTokenByName[className]
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = token and colors and colors[token]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- A color at a brightness in percent: below 100 darkens it, above 100 blends it
-- towards white (150 is halfway), so class colors stay recognisable as they lighten.
local function AdjustColor(r, g, b, brightness)
    local f = (brightness or 100) / 100
    if f <= 1 then return r * f, g * f, b * f end
    local t = math.min(f - 1, 1)
    return r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
end

local function ColorCode(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function StatusTag(afk, dnd)
    if afk then return " |cffffcc00<AFK>|r" end
    if dnd then return " |cffff4040<DND>|r" end
    return ""
end

local function SendWhisper(target, isBNet)
    if isBNet then
        if ChatFrame_SendBNetTell then
            ChatFrame_SendBNetTell(target)
        elseif ChatFrameUtil and ChatFrameUtil.SendBNetTell then
            ChatFrameUtil.SendBNetTell(target)
        end
    else
        if ChatFrame_SendTell then
            ChatFrame_SendTell(target)
        elseif ChatFrameUtil and ChatFrameUtil.SendTell then
            ChatFrameUtil.SendTell(target)
        end
    end
end

local function IsFriendGroupsLoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded("FriendGroups")
    end
    return IsAddOnLoaded and IsAddOnLoaded("FriendGroups")
end

local function UsingGroups()
    return db.useGroups and IsFriendGroupsLoaded()
end

-- Same parsing FriendGroups uses: everything after the first "#", split on "#".
local function ParseGroups(note)
    local groups = {}
    if type(note) == "string" then
        local tail = note:match("#.*")
        if tail then
            for g in tail:gmatch("[^#]+") do
                groups[#groups + 1] = g
            end
        end
    end
    return groups
end

-- FriendGroups nicknames live in the note as "@[Nickname]" (Battle.net friends only).
local function ParseNickname(note)
    if type(note) ~= "string" then return nil end
    local nick = note:match("@%[([^%]]*)%]")
    if not nick then return nil end
    nick = nick:gsub("[#<>@%[%]|%c]", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return nick ~= "" and nick or nil
end

local CLIENT_LABELS = {
    App  = "Battle.net app",
    BSAp = "Battle.net mobile",
}

local function NonEmpty(s)
    return type(s) == "string" and s ~= "" and s or nil
end

local function IsWoWAccount(game)
    return game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW
end

-- True when a WoW game account is on the same version/ruleset as us (so you can group).
-- Same test FriendGroups uses: trust wowProjectID, else a filled-in realm means same project.
local function IsSameProject(game)
    if not IsWoWAccount(game) then return false end
    local pid = game.wowProjectID
    if type(pid) == "number" and pid > 0 then
        return pid == WOW_PROJECT_ID
    end
    return (type(game.realmID) == "number" and game.realmID > 0)
        or (type(game.realmName) == "string" and game.realmName ~= "")
end

-- A Battle.net friend can be logged into several clients at once (the app plus WoW).
-- Prefer a WoW account on our ruleset, then any WoW account, then whatever Blizzard picked.
local function PickGameAccount(index, acct)
    local best = acct.gameAccountInfo
    if IsSameProject(best) then return best end
    local getNum = C_BattleNet.GetFriendNumGameAccounts
    local getGame = C_BattleNet.GetFriendGameAccountInfo
    if getNum and getGame then
        for j = 1, getNum(index) or 0 do
            local g = getGame(index, j)
            if IsSameProject(g) then return g end
            if IsWoWAccount(g) and not IsWoWAccount(best) then best = g end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- Game, ruleset and faction, for the icons at the end of the name line
---------------------------------------------------------------------------

local FOREVER_PROJECT = WOW_PROJECT_CAMELOT or 18
local TEXTURE_PATH = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\"

-- On Retail, some Battle.net fields can be "secret values" that addons mustn't read.
-- Treat those as missing.
local function Plain(v)
    if v ~= nil and issecretvalue and issecretvalue(v) then return nil end
    return v
end

local RULESET_CODES = { PVE = "NORMAL", NORMAL = "NORMAL", PVP = "PVP", RP = "RP", RPPVP = "RPPVP", RPVP = "RPPVP" }
local RULESET_LABELS = { NORMAL = "Normal", PVP = "PvP", RP = "RP", RPPVP = "RP-PvP" }
local RULESET_ICONS = { PVP = "PvP", RP = "RP", RPPVP = "RPPvP" } -- Normal has no icon

local function Flatten(s)
    return (s:gsub("[%s%p]", "")):upper()
end

-- WoW Forever has no realms you pick. Each region's ruleset runs on hidden servers
-- named like "CAMWOW US1 Realm 3 PVP", so the ruleset is the last word. Returns a
-- ruleset code ("PVP"), or nil when this isn't a Forever server name.
local function RulesetFromRealm(realm)
    realm = Plain(realm)
    if type(realm) ~= "string" or realm == "" then return nil end
    local word = Flatten(realm):match("^CAMWOW%a%a%d*REALM%d+(%a+)$")
    return word and RULESET_CODES[word]
end

-- A Forever friend's Battle.net status reads "Forever - <ruleset> - <zone>".
local function RulesetFromPresence(presence)
    presence = Plain(presence)
    if type(presence) ~= "string" then return nil end
    local word = presence:match("^.-%s%-%s(.-)%s%-%s") or presence:match("^.-%s%-%s(.+)$")
    return word and RULESET_CODES[Flatten(word)]
end

local function IsForeverGame(game)
    if Plain(game.subIcon) == "WoWF" then return true end -- Blizzard's own marker
    if Plain(game.clientProgram) ~= BNET_CLIENT_WOW then return false end
    local pid = Plain(game.wowProjectID)
    if type(pid) == "number" and pid > 0 then return pid == FOREVER_PROJECT end
    return RulesetFromRealm(game.realmName) ~= nil
end

local WOW_LABELS = {
    [WOW_PROJECT_MAINLINE or 1] = "World of Warcraft",
    [WOW_PROJECT_CLASSIC or 2] = "WoW Classic Era",
    [FOREVER_PROJECT] = "WoW Forever",
}

-- Our own game and ruleset, for character friends (who are always on our server).
local ownGame, ownRuleset
local function OwnGameInfo()
    if not ownGame then
        local forever = WOW_PROJECT_ID == FOREVER_PROJECT
        ownGame = {
            client = BNET_CLIENT_WOW,
            forever = forever,
            label = WOW_LABELS[WOW_PROJECT_ID] or "World of Warcraft",
        }
        if forever then
            local realm = GetRealmName and GetRealmName()
            ownRuleset = RulesetFromRealm(realm)
                or (type(realm) == "string" and RULESET_CODES[Flatten(realm)])
        end
    end
    return ownGame, ownRuleset
end

-- Game, ruleset and faction of a Battle.net friend's game account.
local function BNetGameInfo(game)
    local client = Plain(game.clientProgram)
    if not client then return nil end
    local info = { client = client, subIcon = Plain(game.subIcon) }
    local ruleset
    if IsForeverGame(game) then
        info.forever, info.label = true, "WoW Forever"
        ruleset = RulesetFromRealm(game.realmName) or RulesetFromPresence(game.richPresence)
    elseif client == BNET_CLIENT_WOW then
        info.label = WOW_LABELS[Plain(game.wowProjectID)] or "World of Warcraft"
    else
        info.label = CLIENT_LABELS[client] or client
    end
    local faction = Plain(game.factionName)
    if faction ~= "Horde" and faction ~= "Alliance" then faction = nil end
    return info, ruleset, faction
end

local function PlayerFaction()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return (faction == "Horde" or faction == "Alliance") and faction or nil
end

-- Character friend info has no race, but the client often knows it from the GUID.
-- Returns nil when it doesn't (e.g. a friend you haven't seen this session).
local function RaceFromGUID(guid)
    if not guid or not GetPlayerInfoByGUID then return nil end
    local ok, _, _, race = pcall(GetPlayerInfoByGUID, guid)
    return ok and race or nil
end

-- Text for one of the configurable fields; nil when this friend has no such value.
-- `group` is the FriendGroups group the row is listed under (for "other groups").
local function FieldText(d, field, group)
    if field == "character" then return d.charName end
    if field == "realname"  then return d.realName end
    if field == "nickname"  then return d.nickname end
    if field == "battletag" then return d.battleTag end
    if field == "location"  then return d.location end
    if field == "level" then
        return d.level and d.level > 0 and ("Level " .. d.level) or nil
    end
    if field == "class" then return NonEmpty(d.className) end
    if field == "levelraceclass" or field == "levelclass" then
        -- "60 Night Elf Druid" (or "60 Druid"), leaving out whatever this friend
        -- doesn't have.
        local parts = {}
        if d.level and d.level > 0 then parts[#parts + 1] = tostring(d.level) end
        if field == "levelraceclass" then parts[#parts + 1] = NonEmpty(d.raceName) end
        parts[#parts + 1] = NonEmpty(d.className)
        if #parts == 0 then return nil end
        return table.concat(parts, " ")
    end
    if field == "groups" then
        local others = {}
        for _, g in ipairs(d.groups) do
            if g ~= group then others[#others + 1] = g end
        end
        if #others == 0 then return nil end
        return (group and "Also in: " or "Groups: ") .. table.concat(others, ", ")
    end
    return nil
end

-- Top line: the first of the user's up to three choices this friend has, then the
-- character name. Battle.net friends who aren't in WoW have no character name, so
-- after that comes whatever name they do have.
local HEADING_KEYS = { "headingField", "headingField2", "headingField3" }

local function HeadingText(d)
    for _, key in ipairs(HEADING_KEYS) do
        local field = db[key]
        if field and field ~= "none" then
            local text = FieldText(d, field)
            if text then return text end
        end
    end
    return d.charName or d.nickname or d.realName or d.battleTag or "?"
end

-- Second line: the chosen field, or nil to show a single line. Skipped when it would
-- just repeat the heading (e.g. heading fell back to the character name).
-- The second line is "<second line> - <additional info>". Either part is left out
-- when the friend doesn't have it or it would just repeat the name line (or the
-- other part); with neither, the friend gets a single line.
local function SubText(d, group)
    local heading = HeadingText(d)
    local function part(field)
        if not field or field == "none" then return nil end
        local text = FieldText(d, field, group)
        if text == heading then return nil end
        return text
    end
    local main, extra = part(db.subField), part(db.subExtraField)
    if extra == main then extra = nil end
    if main and extra then return main .. " - " .. extra end
    return main or extra
end

local function Print(msg)
    print("|cff82c5ffFriends List Forever|r: " .. msg)
end

local function Invite(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then
        InviteUnit(name)
    end
end

-- WoW can only inspect a unit (target, focus, mouseover, party or raid member), not a
-- name, so look for the friend among those.
local function FindUnitForName(name)
    if not name then return nil end
    local base = name:match("^[^-]+")
    local units = { "target", "focus", "mouseover" }
    if IsInRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        if UnitExists(unit) and UnitIsPlayer(unit) then
            local n, realm = UnitName(unit)
            local full = (realm and realm ~= "") and (n .. "-" .. realm) or n
            if full == name or (n == base and not name:find("-", 1, true)) then
                return unit
            end
        end
    end
end

local function InspectFriend(d)
    if not d.charName then
        Print(HeadingText(d) .. " isn't logged into WoW, so there's nothing to inspect.")
        return
    end
    local unit = FindUnitForName(d.inviteTo or d.charName)
    if unit and CanInspect(unit) then
        InspectUnit(unit)
    else
        Print(("Can't inspect %s. WoW only allows inspecting players who are nearby and in your group, targeted or focused."):format(d.charName))
    end
end

local function WhisperFriend(d)
    if d.whisperTo then SendWhisper(d.whisperTo, d.isBNet) end
end

local function InviteFriend(d)
    if d.inviteTo then
        Invite(d.inviteTo)
    else
        Print(("Can't invite %s: they aren't playing your version of WoW."):format(HeadingText(d)))
    end
end

local menuFrame -- fallback dropdown for clients without MenuUtil

local function OpenFriendMenu(owner, d)
    local title = HeadingText(d)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(title)
            root:CreateButton("Whisper", function() WhisperFriend(d) end)
            local invite = root:CreateButton("Invite to group", function() InviteFriend(d) end)
            if not d.inviteTo then invite:SetEnabled(false) end
            local inspect = root:CreateButton("Inspect", function() InspectFriend(d) end)
            if not d.charName then inspect:SetEnabled(false) end
        end)
    elseif UIDropDownMenu_Initialize then
        menuFrame = menuFrame or CreateFrame("Frame", "FriendsListForeverMenu", UIParent, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(menuFrame, function()
            local function add(text, func, disabled, isTitle)
                local info = UIDropDownMenu_CreateInfo()
                info.text, info.func, info.notCheckable = text, func, true
                info.disabled, info.isTitle = disabled, isTitle
                UIDropDownMenu_AddButton(info)
            end
            add(title, nil, nil, true)
            add("Whisper", function() WhisperFriend(d) end)
            add("Invite to group", function() InviteFriend(d) end, not d.inviteTo)
            add("Inspect", function() InspectFriend(d) end, not d.charName)
        end, "MENU")
        ToggleDropDownMenu(1, nil, menuFrame, "cursor", 0, 0)
    else
        WhisperFriend(d)
    end
end

local function RunClickAction(action, owner, d)
    if action == "inspect" then InspectFriend(d)
    elseif action == "whisper" then WhisperFriend(d)
    elseif action == "invite" then InviteFriend(d)
    elseif action == "menu" then OpenFriendMenu(owner, d)
    end
end

local function ActionLabel(action)
    for _, choice in ipairs(CLICK_ACTIONS) do
        if choice[1] == action then return choice[2] end
    end
end

---------------------------------------------------------------------------
-- Data collection
---------------------------------------------------------------------------

local function MaxLevel()
    if GetMaxPlayerLevel then return GetMaxPlayerLevel() end
    return MAX_PLAYER_LEVEL
end

-- True when the friend should be listed under the current filter settings.
-- Each filter leaves alone friends it has nothing to judge them by (see the
-- *_FILTERS lists).
local function PassesFilters(d)
    -- Guild members aren't a kind of friend, so the friend type filter leaves them be.
    local friendType = db.friendType
    if friendType == "character" and d.isBNet then return false end
    if friendType == "bnet" and not d.isBNet and not d.isGuild then return false end

    local gameFilter = db.gameFilter
    if gameFilter == "nomobile" and d.mobile then return false end
    if gameFilter == "wow" and not d.inWoW then return false end
    if gameFilter == "same" and not d.sameProject then return false end

    if db.rulesetFilter == "same" then
        -- Only Forever has rulesets; elsewhere this does nothing.
        local _, mine = OwnGameInfo()
        if mine and d.ruleset and d.ruleset ~= mine then return false end
    end

    if db.factionFilter == "same" then
        local mine = PlayerFaction()
        if mine and d.faction and d.faction ~= mine then return false end
    end

    if db.levelFilter == "max" and d.sameProject then
        -- Max level differs between WoW versions, so only friends on yours are judged.
        local max = MaxLevel()
        if max and d.level and d.level > 0 and d.level < max then return false end
    end

    local status = db.statusFilter
    if d.afk and (status == "noafk" or status == "noafkdnd") then return false end
    if d.dnd and (status == "nodnd" or status == "noafkdnd") then return false end
    return true
end

local function CollectFriends()
    local list = {}

    -- Character (in-game) friends
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and info.connected then
                local game, ruleset = OwnGameInfo()
                list[#list + 1] = {
                    game      = game,
                    ruleset   = ruleset,
                    faction   = PlayerFaction(), -- character friends are on your side
                    charName  = info.name,
                    nickname  = ParseNickname(info.notes),
                    whisperTo = info.name,
                    inviteTo  = info.name,
                    level     = info.level,
                    className = info.className,
                    raceName  = RaceFromGUID(info.guid),
                    location  = NonEmpty(info.area),
                    afk       = info.afk,
                    dnd       = info.dnd,
                    groups    = ParseGroups(info.notes),
                    inWoW       = true, -- character friends are always on your server
                    sameProject = true,
                }
            end
        end
    end

    -- Battle.net friends (only those currently playing WoW are invitable)
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
        local numBNet = BNGetNumFriends() or 0
        for i = 1, numBNet do
            local acct = C_BattleNet.GetFriendAccountInfo(i)
            local game = acct and PickGameAccount(i, acct)
            local inWoW = IsWoWAccount(game)
            if game and game.isOnline then
                local charName = game.characterName
                local entry = {
                    isBNet    = true,
                    inWoW     = inWoW,
                    sameProject = IsSameProject(game),
                    mobile    = Plain(game.clientProgram) == "BSAp" or Plain(game.isWowMobile) == true,
                    realName  = NonEmpty(acct.accountName),
                    battleTag = NonEmpty(acct.battleTag),
                    nickname  = ParseNickname(acct.note),
                    whisperTo = acct.accountName,
                    afk       = acct.isAFK or game.isGameAFK,
                    dnd       = acct.isDND or game.isGameBusy,
                    groups    = ParseGroups(acct.note),
                    favorite  = acct.isFavorite,
                }
                entry.game, entry.ruleset, entry.faction = BNetGameInfo(game)
                if inWoW and NonEmpty(charName) then
                    local full = charName
                    if not IsSameProject(game) then
                        full = nil -- different WoW version: can't invite across rulesets
                    elseif NonEmpty(game.realmName) and game.realmName ~= GetRealmName() then
                        full = charName .. "-" .. game.realmName
                    end
                    entry.charName  = charName
                    entry.inviteTo  = full
                    entry.level     = game.characterLevel
                    entry.className = game.className
                    entry.raceName  = game.raceName
                    entry.location  = NonEmpty(game.areaName) or NonEmpty(game.richPresence)
                else
                    entry.location = NonEmpty(game.richPresence)
                        or CLIENT_LABELS[game.clientProgram] or game.clientProgram
                end
                list[#list + 1] = entry
            end
        end
    end

    -- Online guild members, for the guild group. Someone who's also a friend shows
    -- in both places, as with friends in several groups.
    if db.showGuild and IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local me = UnitName("player")
        local game, ruleset = OwnGameInfo()
        for i = 1, GetNumGuildMembers() or 0 do
            local name, rank, _, level, className, zone, _, _, online, status, _, _, _, isMobile = GetGuildRosterInfo(i)
            if type(name) == "string" and online and not isMobile then
                name = name:gsub("%-$", "") -- realmless servers can leave a bare "-"
                local short = name:match("^[^-]+") or name
                if short ~= me then
                    list[#list + 1] = {
                        isGuild   = true,
                        game      = game,
                        ruleset   = ruleset,
                        faction   = PlayerFaction(),
                        charName  = short,
                        guildRank = NonEmpty(rank),
                        whisperTo = name,
                        inviteTo  = name,
                        level     = level,
                        className = className,
                        location  = NonEmpty(zone),
                        afk       = status == 1 or status == "<AFK>",
                        dnd       = status == 2 or status == "<DND>",
                        groups    = {},
                        inWoW       = true,
                        sameProject = true,
                    }
                end
            end
        end
    end

    local kept = {}
    for _, d in ipairs(list) do
        if PassesFilters(d) then kept[#kept + 1] = d end
    end
    list = kept

    for _, d in ipairs(list) do
        d.sortKey = HeadingText(d):lower()
    end
    table.sort(list, function(a, b) return a.sortKey < b.sortKey end)
    return list
end

-- Order groups like FriendGroups: Favorites first, then the user's manual order
-- (FriendGroups_SavedVars.group_order) or alphabetical, with [No Group] last.
local function CompareGroups(a, b)
    if a == b then return false end
    if a == GUILD_GROUP then return false end
    if b == GUILD_GROUP then return true end
    if a == FG_FAVORITES then return true end
    if b == FG_FAVORITES then return false end
    if a == FG_NO_GROUP then return false end
    if b == FG_NO_GROUP then return true end
    local order = FriendGroups_SavedVars and FriendGroups_SavedVars.group_order
    local ra, rb = order and order[a], order and order[b]
    if ra and rb and ra ~= rb then return ra < rb end
    if ra and not rb then return true end
    if rb and not ra then return false end
    return a < b
end

-- Every group any friend is in, online or not, plus any hidden ones (so they can be
-- unhidden even when nobody's in them now), in FriendGroups order. Used to list
-- groups in the settings.
local function AllGroups()
    local seen, names = {}, {}
    local function add(g)
        if not seen[g] then seen[g] = true; names[#names + 1] = g end
    end
    local function addNote(note)
        local groups = ParseGroups(note)
        if #groups == 0 then add(FG_NO_GROUP) end
        for _, g in ipairs(groups) do add(g) end
    end
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info then addNote(info.notes) end
        end
    end
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends then
        local showFavorites = FriendGroups_SavedVars and FriendGroups_SavedVars.add_favorite_group
        for i = 1, BNGetNumFriends() or 0 do
            local acct = C_BattleNet.GetFriendAccountInfo(i)
            if acct then
                addNote(acct.note)
                if showFavorites and acct.isFavorite then add(FG_FAVORITES) end
            end
        end
    end
    if db.showGuild and IsInGuild and IsInGuild() then add(GUILD_GROUP) end
    for g in pairs(db.hiddenGroups) do add(g) end
    table.sort(names, CompareGroups)
    return names
end

-- Groups showing all their members past the groupLimit setting ("Show N more"
-- clicked). Kept for the session only.
local expandedGroups = {}

-- Turns the friend list into display entries: either plain friends, or
-- group headers each followed by their (possibly collapsed) members. Guild members
-- always go under the guild group, last. The count returned is friends only.
local function BuildDisplayList(list)
    local entries = {}
    local members, names = {}, {}
    local function add(group, d)
        if not members[group] then
            members[group] = {}
            names[#names + 1] = group
        end
        local m = members[group]
        m[#m + 1] = d
    end

    local grouped = UsingGroups()
    local showFavorites = FriendGroups_SavedVars and FriendGroups_SavedVars.add_favorite_group
    local shown = 0
    for _, d in ipairs(list) do
        if d.isGuild then
            add(GUILD_GROUP, d)
        elseif not grouped then
            -- Flat list: hidden groups don't apply, so turning grouping off shows everyone.
            entries[#entries + 1] = { friend = d }
            shown = shown + 1
        else
            if d.favorite and showFavorites then add(FG_FAVORITES, d) end
            if #d.groups == 0 then
                add(FG_NO_GROUP, d)
            else
                for _, g in ipairs(d.groups) do add(g, d) end
            end
        end
    end

    -- Hidden groups are left out entirely. A friend in several groups still shows
    -- under the others; `shown` counts friends left in at least one group.
    table.sort(names, CompareGroups)
    local seen = {}
    for _, g in ipairs(names) do
        if not db.hiddenGroups[g] then
            local collapsed = db.collapsed[g]
            local total = #members[g]
            entries[#entries + 1] = { header = g, count = total, collapsed = collapsed }
            -- Past the groupLimit setting, the rest wait behind a "Show N more" row.
            local limit = db.groupLimit or 0
            local limited = limit > 0 and total > limit
            local showAll = not limited or expandedGroups[g]
            for i, d in ipairs(members[g]) do
                if not seen[d] and not d.isGuild then seen[d], shown = true, shown + 1 end
                if not collapsed and (showAll or i <= limit) then
                    entries[#entries + 1] = { friend = d, indent = true, group = g }
                end
            end
            if limited and not collapsed then
                entries[#entries + 1] = { more = g, hidden = showAll and 0 or total - limit }
            end
        end
    end
    return entries, shown
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------

local panel = CreateFrame("Frame", "FriendsListForeverPanel", UIParent)
panel:SetSize(PANEL_WIDTH, TITLE_HEIGHT + PADDING * 2 + HEADER_HEIGHT)
panel:SetFrameStrata("MEDIUM")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:SetResizable(true)
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:Hide()

-- The panel is two layers so each can have its own opacity: `bg` holds the
-- backdrop (or EllesmereUI's themed shell), `fg` holds the title, rows and buttons.
-- Neither takes the mouse, so dragging and the mouse wheel still reach the panel.
local bg = CreateFrame("Frame", nil, panel, BackdropTemplateMixin and "BackdropTemplate" or nil)
bg:SetAllPoints()
bg:SetFrameLevel(panel:GetFrameLevel())

local fg = CreateFrame("Frame", nil, panel)
fg:SetAllPoints()
fg:SetFrameLevel(panel:GetFrameLevel() + 2)

if bg.SetBackdrop then
    bg:SetBackdrop({
        bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    bg:SetBackdropColor(0, 0, 0, 0.75)
    bg:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
end

panel:SetScript("OnDragStart", function(self)
    if not db.locked then self:StartMoving() end
end)
panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.point = { point, relPoint, x, y }
end)

local title = fg:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PADDING + 2, -PADDING)
title:SetText("Friends Online")

local closeBtn = CreateFrame("Button", nil, fg, "UIPanelCloseButton")
closeBtn:SetSize(16, 16)
closeBtn:SetPoint("TOPRIGHT", -5, -5)
closeBtn:SetScript("OnClick", function()
    db.shown = false
    panel:Hide()
end)

local OpenOptions -- defined with the options below

-- Gear button beside the close button: opens the settings.
local settingsBtn = CreateFrame("Button", nil, fg)
settingsBtn:SetSize(14, 14)
settingsBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)
settingsBtn:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
settingsBtn:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton", "ADD")
settingsBtn:SetScript("OnClick", function() OpenOptions() end)
settingsBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Settings")
    GameTooltip:Show()
end)
settingsBtn:SetScript("OnLeave", GameTooltip_Hide)

local emptyText = fg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
emptyText:SetPoint("TOPLEFT", PADDING + 2, -(TITLE_HEIGHT + PADDING))
emptyText:SetText("No friends online")

-- Rows live in a clipped area under the title, so a panel shorter than the list
-- cuts the list off cleanly and can be scrolled with the mouse wheel.
local content = CreateFrame("Frame", nil, fg)
content:SetPoint("TOPLEFT", 0, -TITLE_HEIGHT)
content:SetPoint("BOTTOMRIGHT", 0, PADDING)
content:SetClipsChildren(true)

local MIN_WIDTH, MAX_WIDTH = 160, 600
local MIN_HEIGHT, MAX_HEIGHT = TITLE_HEIGHT + PADDING * 2 + HEADER_HEIGHT, 1000

local function SetResizeLimits(minW, minH, maxW, maxH)
    if panel.SetResizeBounds then
        panel:SetResizeBounds(minW, minH, maxW, maxH)
    else -- older clients
        panel:SetMinResize(minW, minH)
        panel:SetMaxResize(maxW, maxH)
    end
end

local function SavePosition()
    local point, _, relPoint, x, y = panel:GetPoint()
    db.point = { point, relPoint, x, y }
end

local grip = CreateFrame("Button", nil, fg)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", -2, 2)
grip:SetFrameLevel(fg:GetFrameLevel() + 10) -- above the rows
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")

local Refresh -- defined below; header clicks need it
local Layout

-- EllesmereUI's skin facade, set when EUI is installed and skinning is on for us.
-- Rows are created lazily, so each new row is skinned as it's built.
local euiSkin

local function SkinRow(row)
    if not euiSkin then return end
    euiSkin.Font(row.name)
    euiSkin.Font(row.heading)
    euiSkin.Font(row.sub)
end

local function Row_OnEnter(self)
    if self.header then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(GroupLabel(self.header))
        GameTooltip:AddLine(self.collapsed and "Click to expand" or "Click to collapse", 0.5, 0.8, 1)
        GameTooltip:AddLine("Right-click to hide the group", 0.5, 0.8, 1)
        GameTooltip:Show()
        return
    end
    local d = self.data
    if not d then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(HeadingText(d))
    if d.charName then GameTooltip:AddDoubleLine("Character", d.charName, 0.7, 0.7, 0.7, 1, 1, 1) end
    if d.nickname then GameTooltip:AddDoubleLine("Nickname", d.nickname, 0.7, 0.7, 0.7, 1, 1, 1) end
    if d.realName then GameTooltip:AddDoubleLine("Real name", d.realName, 0.7, 0.7, 0.7, 1, 1, 1) end
    if d.battleTag then GameTooltip:AddDoubleLine("BattleTag", d.battleTag, 0.7, 0.7, 0.7, 1, 1, 1) end
    if d.guildRank then GameTooltip:AddDoubleLine("Guild rank", d.guildRank, 0.7, 0.7, 0.7, 1, 1, 1) end
    if #d.groups > 0 then
        GameTooltip:AddLine("Groups: " .. table.concat(d.groups, ", "), 1, 0.82, 0)
    end
    if d.level and d.level > 0 then
        GameTooltip:AddLine("Level " .. FieldText(d, "levelraceclass"), 1, 1, 1)
    end
    if d.location then
        GameTooltip:AddLine(d.location, 0.8, 0.8, 0.8)
    end
    -- With any name-line icons on, spell out what they stand for.
    if db.showGameIcon or db.showRulesetIcon or db.showFactionIcon then
        local parts = {}
        if d.game then parts[#parts + 1] = d.game.label end
        if d.ruleset then parts[#parts + 1] = RULESET_LABELS[d.ruleset] end
        if d.faction then parts[#parts + 1] = d.faction end
        if #parts > 0 then GameTooltip:AddLine(table.concat(parts, ", "), 0.8, 0.8, 0.8) end
    end
    local left, right = ActionLabel(db.leftClick), ActionLabel(db.rightClick)
    if db.leftClick ~= "none" or db.rightClick ~= "none" then
        GameTooltip:AddLine(" ")
        if db.leftClick ~= "none" and left then
            GameTooltip:AddLine("Left-click: " .. left:lower(), 0.5, 0.8, 1)
        end
        if db.rightClick ~= "none" and right then
            GameTooltip:AddLine("Right-click: " .. right:lower(), 0.5, 0.8, 1)
        end
    end
    GameTooltip:Show()
end

local function ToggleCollapsed(group)
    db.collapsed[group] = not db.collapsed[group] or nil
    Refresh()
end

local function HideGroup(group)
    db.hiddenGroups[group] = true
    Refresh()
    Print(("Hid %s. Type /flf unhide to show hidden groups again."):format(GroupLabel(group)))
end

-- Unhides one group (matched ignoring case) or, with no name, all of them.
-- Returns how many were unhidden.
local function UnhideGroups(name)
    local count = 0
    for g in pairs(db.hiddenGroups) do
        if not name or g:lower() == name:lower() or GroupLabel(g):lower() == name:lower() then
            db.hiddenGroups[g] = nil
            count = count + 1
        end
    end
    Refresh()
    return count
end

-- Right-click menu on a group heading.
local function OpenGroupMenu(owner, group)
    local collapseText = db.collapsed[group] and "Expand" or "Collapse"
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(GroupLabel(group))
            root:CreateButton(collapseText, function() ToggleCollapsed(group) end)
            root:CreateButton("Hide group", function() HideGroup(group) end)
        end)
    elseif UIDropDownMenu_Initialize then
        menuFrame = menuFrame or CreateFrame("Frame", "FriendsListForeverMenu", UIParent, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(menuFrame, function()
            local function add(text, func, isTitle)
                local info = UIDropDownMenu_CreateInfo()
                info.text, info.func, info.notCheckable, info.isTitle = text, func, true, isTitle
                UIDropDownMenu_AddButton(info)
            end
            add(GroupLabel(group), nil, true)
            add(collapseText, function() ToggleCollapsed(group) end)
            add("Hide group", function() HideGroup(group) end)
        end, "MENU")
        ToggleDropDownMenu(1, nil, menuFrame, "cursor", 0, 0)
    end
end

local function Row_OnClick(self, button)
    if self.more then
        expandedGroups[self.more] = not expandedGroups[self.more] or nil
        Refresh()
        return
    end
    if self.header then
        GameTooltip:Hide()
        if button == "RightButton" then
            OpenGroupMenu(self, self.header)
        else
            ToggleCollapsed(self.header)
            if self:IsMouseOver() then Row_OnEnter(self) end
        end
        return
    end
    local d = self.data
    if not d then return end
    GameTooltip:Hide()
    RunClickAction(button == "RightButton" and db.rightClick or db.leftClick, self, d)
end

-- Each icon setter puts this friend's icon in `tex` and returns true, or returns
-- false when the friend has nothing to show there.
local function SetGameIcon(tex, d)
    local g = d.game
    if not g then return false end
    tex:SetTexCoord(0, 1, 0, 1)
    if g.forever then
        -- Blizzard's own Forever icon is blank on Forever, so we ship one.
        tex:SetTexture(TEXTURE_PATH .. "Forever")
        return true
    end
    if C_Texture and C_Texture.SetTitleIconTexture and Enum and Enum.TitleIconVersion then
        if pcall(C_Texture.SetTitleIconTexture, tex, g.client, Enum.TitleIconVersion.Medium, g.subIcon) then
            return true
        end
    end
    local path = BNet_GetClientTexture and BNet_GetClientTexture(g.client)
    if path then
        tex:SetTexture(path)
        return true
    end
    return false
end

local function SetRulesetIcon(tex, d)
    local name = d.ruleset and RULESET_ICONS[d.ruleset]
    if not name then return false end
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetTexture(TEXTURE_PATH .. name)
    return true
end

local function SetFactionIcon(tex, d)
    if not d.faction then return false end
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetTexture("Interface\\FriendsFrame\\PlusManz-" .. d.faction)
    return true
end

local function SetClassIcon(tex, d)
    local token = d.className and classTokenByName[d.className]
    if not token then return false end
    local atlas = GetClassAtlas and GetClassAtlas(token)
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        tex:SetAtlas(atlas)
        return true
    end
    -- Classic-style clients: one texture with every class in a grid.
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if not coords then return false end
    tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    tex:SetTexCoord(unpack(coords))
    return true
end

-- Icons on the name line, left to right, with the setting that turns each on.
local ICON_KINDS = {
    { "showGameIcon",    SetGameIcon },
    { "showRulesetIcon", SetRulesetIcon },
    { "showFactionIcon", SetFactionIcon },
    { "showClassIcon",   SetClassIcon },
}

local function GetRow(i)
    local row = rows[i]
    if row then return row end

    -- Rows vary in height (headings, one-line and two-line friends), so Refresh
    -- positions them; here we only build the parts.
    row = CreateFrame("Button", nil, content)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    -- Invisible marker for where the name line starts; moved for indented friends
    -- and to centre one-line group headings.
    row.start = row:CreateTexture(nil, "BACKGROUND")
    row.start:SetSize(1, LINE_HEIGHT)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetHeight(LINE_HEIGHT)
    row.name:SetPoint("LEFT", row.start, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", -2, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.sub:SetHeight(LINE_HEIGHT)
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, 0)
    row.sub:SetPoint("RIGHT", -2, 0)
    row.sub:SetJustifyH("LEFT")
    row.sub:SetWordWrap(false)

    -- Group headings use their own, larger text.
    row.heading = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.heading:SetPoint("LEFT", row.start, "RIGHT", 6, 0)
    row.heading:SetPoint("RIGHT", -2, 0)
    row.heading:SetJustifyH("LEFT")
    row.heading:SetWordWrap(false)

    -- A grouped friend's piece of a thin line in the indent; the pieces join into
    -- one line running down from the group heading.
    row.groupLine = row:CreateTexture(nil, "ARTWORK")
    row.groupLine:SetColorTexture(0.85, 0.85, 0.85, 0.35)
    -- Snapped to the screen's pixels, so a one-pixel width stays exactly one pixel.
    if row.groupLine.SetSnapToPixelGrid then
        row.groupLine:SetSnapToPixelGrid(true)
        row.groupLine:SetTexelSnappingBias(0.5)
    end
    row.groupLine:Hide() -- placed by SetupFriendRow, under its heading's first letter

    row.icons = {}
    for k = 1, #ICON_KINDS do
        local tex = row:CreateTexture(nil, "ARTWORK")
        tex:SetSize(ICON_SIZE, ICON_SIZE)
        tex:Hide()
        row.icons[k] = tex
    end
    row.iconWidth = 0

    row:SetScript("OnEnter", Row_OnEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", Row_OnClick)
    -- Let the panel still be dragged by grabbing a row.
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function() panel:GetScript("OnDragStart")(panel) end)
    row:SetScript("OnDragStop", function() panel:GetScript("OnDragStop")(panel) end)

    SkinRow(row)
    rows[i] = row
    return row
end

-- Shows the friend's icons right-aligned on the name line (none for `d == nil`) and
-- stops the name short of them.
local function SetupIcons(row, d)
    local shown = {}
    for k, kind in ipairs(ICON_KINDS) do
        local tex = row.icons[k]
        tex:ClearAllPoints()
        if d and db[kind[1]] and kind[2](tex, d) then
            shown[#shown + 1] = tex
        else
            tex:Hide()
        end
    end
    for k = #shown, 1, -1 do
        local tex = shown[k]
        if k == #shown then
            tex:SetPoint("RIGHT", row, "TOPRIGHT", -2, -(2 + LINE_HEIGHT / 2)) -- middle of the name line
        else
            tex:SetPoint("RIGHT", shown[k + 1], "LEFT", -ICON_GAP, 0)
        end
        tex:Show()
    end
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.start, "RIGHT", 6, 0)
    if shown[1] then
        row.name:SetPoint("RIGHT", shown[1], "LEFT", -2, 0)
        row.iconWidth = #shown * (ICON_SIZE + ICON_GAP) - ICON_GAP + 2
    else
        row.name:SetPoint("RIGHT", -2, 0)
        row.iconWidth = 0
    end
end

-- Group heading color, before brightness: by default EllesmereUI's accent when
-- themed, else gold.
local function HeaderColor()
    local choice = db.headingColor
    if choice == "white" or choice == "name" then return 1, 1, 1 end
    if choice == "class" then
        local _, token = UnitClass("player")
        local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
        local c = token and colors and colors[token]
        if c then return c.r, c.g, c.b end
        return 1, 1, 1
    end
    if euiSkin and euiSkin.IsEnabled() then return euiSkin.GetAccentColor() end
    return 1, 0.82, 0
end

-- Second line color for a friend whose name is r, g, b.
local SUB_GREYS = { grey = 0.5, lightgrey = 0.75, white = 1 }
local function SubColor(r, g, b)
    local choice = db.subColor
    if choice == "name" then
        r, g, b = r * 0.75, g * 0.75, b * 0.75
    else
        local v = SUB_GREYS[choice] or 0.5
        r, g, b = v, v, v
    end
    return AdjustColor(r, g, b, db.subBrightness)
end

-- Set by each group heading for the friends listed after it (rows are set up in order).
local groupLineX = HEADING_X + 8

-- The thin line beside a group's rows, under the first letter of its name.
local function PlaceGroupLine(row, show)
    if not show then
        row.groupLine:Hide()
        return
    end
    local x = math.floor(groupLineX + 0.5)
    -- One screen pixel wide. A UI unit is usually more than one pixel, so 1
    -- would look thick; this converts a pixel into the row's units.
    local _, screenHeight = GetPhysicalScreenSize()
    local onePixel = (768 / screenHeight) / row:GetEffectiveScale()
    row.groupLine:SetWidth(onePixel)
    row.groupLine:ClearAllPoints()
    row.groupLine:SetPoint("TOP", row, "TOPLEFT", x, 0)
    row.groupLine:SetPoint("BOTTOM", row, "BOTTOMLEFT", x, 0)
    row.groupLine:Show()
end

-- Each Setup function fills a row and returns its height.
local function SetupHeaderRow(row, e)
    row.data, row.header, row.collapsed, row.more = nil, e.header, e.collapsed, nil
    row.start:ClearAllPoints()
    row.start:SetPoint("LEFT", 2, 0)
    SetupIcons(row, nil)
    row.name:SetText("")
    row.name:Hide()
    -- Measure the "- " before the group name, so the friends' line below can run
    -- under the name's first letter.
    -- (Unbounded width, since a long name is cut short to fit.)
    local fs = row.heading
    local function width()
        return fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    end
    local countColor = ColorCode(AdjustColor(0.6, 0.6, 0.6, db.nameBrightness))
    local rest = ("%s %s(%d)|r"):format(GroupLabel(e.header), countColor, e.count)
    fs:SetText(rest)
    local restWidth = width()
    fs:SetText((e.collapsed and "+ " or "- ") .. rest)
    groupLineX = HEADING_X + (width() - restWidth) + 2
    local hr, hg, hb = HeaderColor()
    row.heading:SetTextColor(AdjustColor(hr, hg, hb, db.nameBrightness))
    row.heading:Show()
    row.groupLine:Hide()
    row.sub:Hide()
    return HEADER_HEIGHT
end

local function SetupFriendRow(row, e)
    local d = e.friend
    row.data, row.header, row.collapsed, row.more = d, nil, nil, nil

    local sub = SubText(d, e.group)
    local height = sub and (LINE_HEIGHT * 2 + 3) or (LINE_HEIGHT + 3)

    -- Grouped friends are indented, and far enough that their names (7 pixels past
    -- the start) keep a gap from the group's line.
    row.left = e.indent and math.max(GROUP_INDENT, math.floor(groupLineX + 0.5) - 1) or 2
    row.start:ClearAllPoints()
    row.start:SetPoint("TOPLEFT", row.left, -2)
    SetupIcons(row, d)

    -- "Name [60]", with the level as part of the name when that setting is on.
    local suffix = ""
    if db.showLevel and d.level and d.level > 0 then suffix = (" [%d]"):format(d.level) end
    row.name:SetText(HeadingText(d) .. suffix .. StatusTag(d.afk, d.dnd))
    local r, g, b = 1, 1, 1
    if d.className then
        r, g, b = ClassColor(d.className)
    elseif d.isBNet then
        r, g, b = 0.51, 0.77, 1 -- Battle.net blue: online, but not in WoW
    end
    row.name:SetTextColor(AdjustColor(r, g, b, db.nameBrightness))

    row.sub:SetTextColor(SubColor(r, g, b))
    row.sub:SetText(sub or "")
    row.sub:SetShown(sub ~= nil)

    row.heading:Hide()
    row.name:Show()
    PlaceGroupLine(row, e.indent)
    return height
end

-- "Show 5 more" (or "Show less") at the end of a group longer than the limit.
local function SetupMoreRow(row, e)
    row.data, row.header, row.collapsed, row.more = nil, nil, nil, e.more
    row.left = math.max(GROUP_INDENT, math.floor(groupLineX + 0.5) - 1)
    row.start:ClearAllPoints()
    row.start:SetPoint("TOPLEFT", row.left, -2)
    SetupIcons(row, nil)
    row.name:SetText(e.hidden > 0 and ("Show %d more"):format(e.hidden) or "Show less")
    row.name:SetTextColor(AdjustColor(0.5, 0.8, 1, db.nameBrightness))
    row.sub:Hide()
    row.heading:Hide()
    row.name:Show()
    PlaceGroupLine(row, true)
    return LINE_HEIGHT + 3
end

-- Full width of a FontString's text, even when it's cut off to fit its row.
local function TextWidth(fs)
    if fs.GetUnboundedStringWidth then return fs:GetUnboundedStringWidth() end
    return fs:GetStringWidth()
end

local entries = {} -- what's on display, kept so scrolling and resizing don't re-query friends
local scroll = 0   -- pixels scrolled down when the panel is shorter than the list
local inLayout = false

-- Positions the rows for the current size and scroll. Cheap; runs while resizing.
function Layout()
    if not db or inLayout then return end
    inLayout = true

    local count = math.min(#entries, MAX_ROWS)
    local heights, total = {}, PADDING
    for i = 1, count do
        local e = entries[i]
        local row = GetRow(i)
        if e.header then
            heights[i] = SetupHeaderRow(row, e)
        elseif e.more then
            heights[i] = SetupMoreRow(row, e)
        else
            heights[i] = SetupFriendRow(row, e)
        end
        total = total + heights[i]
    end
    if count == 0 then total = total + HEADER_HEIGHT end

    if db.autoWidth then
        -- Widest of the title (plus close button) and every row's text, counting
        -- where that text starts: row padding, indent and the start marker.
        local widest = TextWidth(title) + 2 + 42 -- room for the gear and close buttons
        for i = 1, count do
            local e, row = entries[i], rows[i]
            local left = (e.header and 2 or row.left) + 1 + 6
            local text = e.header and TextWidth(row.heading) or (TextWidth(row.name) + row.iconWidth)
            if row.sub:IsShown() then text = math.max(text, TextWidth(row.sub)) end
            widest = math.max(widest, left + text + 2)
        end
        if count == 0 then widest = math.max(widest, TextWidth(emptyText) + 2) end
        widest = math.ceil(widest + PADDING * 2)
        panel:SetWidth(math.max(MIN_WIDTH, math.min(MAX_WIDTH, widest)))
    end

    -- With "fit height" on, the panel is exactly as tall as its list; otherwise it
    -- keeps the size the user dragged it to and the list scrolls.
    local visible
    if db.autoHeight then
        panel:SetHeight(TITLE_HEIGHT + total + PADDING)
        visible, scroll = total, 0
    else
        visible = panel:GetHeight() - TITLE_HEIGHT - PADDING
        scroll = math.max(0, math.min(scroll, total - visible))
    end

    local y = PADDING
    for i = 1, count do
        local row = rows[i]
        local top = y - scroll
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -top)
        row:SetPoint("RIGHT", content, "RIGHT", -PADDING, 0)
        row:SetHeight(heights[i])
        -- Rows wholly out of view are hidden so they can't catch clicks.
        row:SetShown(top + heights[i] > 0 and top < visible)
        y = y + heights[i]
    end
    for i = count + 1, #rows do
        rows[i].data, rows[i].header, rows[i].more = nil, nil, nil
        rows[i]:Hide()
    end

    emptyText:SetShown(count == 0)
    -- Nothing to drag when both sizes follow the content.
    grip:SetShown(not db.locked and not (db.autoWidth and db.autoHeight))
    inLayout = false
end

function Refresh()
    if not db or not panel:IsShown() then return end
    local list = CollectFriends()
    local shown
    entries, shown = BuildDisplayList(list)
    title:SetText(("Friends Online (%d)"):format(shown))
    Layout()
end

panel:EnableMouseWheel(true)
panel:SetScript("OnMouseWheel", function(_, delta)
    if db.autoHeight then return end
    scroll = scroll - delta * LINE_HEIGHT * 3
    Layout() -- clamps scroll to the list
end)

panel:SetScript("OnSizeChanged", function() Layout() end)

grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" or db.locked then return end
    -- A size that follows the content is pinned, so only the other one can be dragged.
    local w, h = panel:GetWidth(), panel:GetHeight()
    SetResizeLimits(db.autoWidth and w or MIN_WIDTH, db.autoHeight and h or MIN_HEIGHT,
        db.autoWidth and w or MAX_WIDTH, db.autoHeight and h or MAX_HEIGHT)
    panel:StartSizing("BOTTOMRIGHT")
end)
grip:SetScript("OnMouseUp", function()
    panel:StopMovingOrSizing()
    if not db.autoWidth then db.width = math.floor(panel:GetWidth() + 0.5) end
    if not db.autoHeight then db.height = math.floor(panel:GetHeight() + 0.5) end
    SavePosition()
    Layout()
end)

-- Size and opacity from saved settings.
local function ApplySize()
    if not db.autoWidth then panel:SetWidth(db.width or PANEL_WIDTH) end
    if not db.autoHeight then panel:SetHeight(db.height or defaults.height) end
    bg:SetAlpha((db.bgOpacity or 100) / 100)
    fg:SetAlpha((db.fgOpacity or 100) / 100)
    Layout()
end

local function ApplyPosition()
    local p = db.point or defaults.point
    panel:ClearAllPoints()
    panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function SetShown(show)
    db.shown = show
    if show then
        panel:Show()
        if C_FriendList and C_FriendList.ShowFriends then
            C_FriendList.ShowFriends() -- ask the server for fresh data
        end
        RequestGuildRoster()
        Refresh()
    else
        panel:Hide()
    end
end

panel:SetScript("OnShow", Refresh)

---------------------------------------------------------------------------
-- EllesmereUI skin (see EllesmereUI's SKINNING_API.md). EUI runs this once at
-- login, only if the user has third-party skinning on for this addon, and keeps
-- the skinned frames in sync with theme changes by itself.
---------------------------------------------------------------------------

if EllesmereUI and EllesmereUI.RegisterSkin then
    EllesmereUI.RegisterSkin(ADDON_NAME, function(S)
        euiSkin = S
        S.Shell(bg) -- the background layer, so the theme fades with Background opacity
        S.CloseButton(closeBtn)
        S.Font(title)
        S.Font(emptyText)
        for _, row in ipairs(rows) do SkinRow(row) end
        -- Group headings use the accent color directly, so repaint on live recolors.
        S.OnLooksChanged(function() Refresh() end)
        Refresh()
    end)
end

---------------------------------------------------------------------------
-- Options (Game Menu > Options > AddOns > Friends List Forever)
---------------------------------------------------------------------------

-- One list of settings drives both the game's options page and the EllesmereUI
-- plugin page, so they always offer the same things. `page` is the EllesmereUI tab.
local OPTIONS = {
    { page = "Display", key = "shown", kind = "toggle", label = "Show panel",
      tooltip = "Show the Friends List Forever panel. Same as typing /flf.",
      onChange = function(value) SetShown(value) end },
    { page = "Display", key = "locked", kind = "toggle", label = "Lock panel position",
      tooltip = "Stop the panel from being dragged or resized.",
      onChange = function() Layout() end }, -- shows or hides the resize grip
    { page = "Display", key = "autoHeight", kind = "toggle", label = "Fit height to friends list",
      tooltip = "The panel grows and shrinks with the number of friends online. Turn this off to set the height yourself with the resize grip in the bottom-right corner; the list then scrolls with the mouse wheel.",
      onChange = function() ApplySize() end },
    { page = "Display", key = "autoWidth", kind = "toggle", label = "Fit width to longest line",
      tooltip = "The panel is just wide enough for the longest name or second line showing. Turn this off to set the width yourself with the resize grip.",
      onChange = function() ApplySize() end },
    { page = "Display", key = "bgOpacity", kind = "slider", min = 0, max = 100, step = 5, label = "Background opacity",
      tooltip = "How solid the panel's background and border are, in percent. 0 leaves just the text.",
      onChange = function() ApplySize() end },
    { page = "Display", key = "fgOpacity", kind = "slider", min = 20, max = 100, step = 5, label = "Text opacity",
      tooltip = "How solid the title, names and buttons are, in percent.",
      onChange = function() ApplySize() end },
    { page = "Display", key = "nameBrightness", kind = "slider", min = 50, max = 150, step = 5, label = "Name brightness",
      tooltip = "Brightness of friends' names and the group headings, in percent. Below 100 darkens them; above 100 blends them towards white, so class colors stay recognisable." },
    { page = "Display", key = "subColor", kind = "choice", choices = SUB_COLORS, label = "Second line color",
      tooltip = "Color of the line under each friend's name. \"Same as name\" uses a dimmer version of the friend's name color." },
    { page = "Display", key = "subBrightness", kind = "slider", min = 50, max = 150, step = 5, label = "Second line brightness",
      tooltip = "Brightness of the second line, in percent, applied to the color chosen above. Above 100 blends it towards white." },
    { page = "Display", key = "headingColor", kind = "choice", choices = HEADING_COLORS, label = "Group heading color",
      tooltip = "Color of the FriendGroups group headings. Default is gold, or your EllesmereUI accent color. Name brightness applies to headings too." },
    { page = "Display", key = "headingField", kind = "choice", choices = NAME_FIELDS, label = "Name line",
      tooltip = "What to show on the first line of each friend. If a friend doesn't have it (character friends have no real name or BattleTag), the fallbacks below are tried, and then the character name." },
    { page = "Display", key = "headingField2", kind = "choice", choices = NAME_FALLBACKS, label = "Name line fallback",
      tooltip = "Shown when a friend doesn't have the name line's first choice. The character name is always the last fallback." },
    { page = "Display", key = "headingField3", kind = "choice", choices = NAME_FALLBACKS, label = "Name line second fallback",
      tooltip = "Shown when a friend has neither of the choices above. The character name is always the last fallback." },
    { page = "Display", key = "subField", kind = "choice", choices = SUB_FIELDS, label = "Second line",
      tooltip = "What to show under each friend's name. \"Other FriendGroups groups\" lists the friend's other groups besides the one they're shown under." },
    { page = "Display", key = "subExtraField", kind = "choice", choices = SUB_EXTRA_FIELDS, label = "Second line additional info",
      tooltip = "Added after the second line, as \"<second line> - <additional info>\". Shown on its own if the friend has nothing for the second line." },
    { page = "Display", key = "showLevel", kind = "toggle", label = "Show level in name",
      tooltip = "Put each friend's level after their name, as \"Name [60]\"." },
    { page = "Display", key = "showGameIcon", kind = "toggle", label = "Show game icon",
      tooltip = "Show which game each friend is playing (WoW Forever, Retail, Classic, the Battle.net app or another Blizzard game) as an icon at the end of their name." },
    { page = "Display", key = "showRulesetIcon", kind = "toggle", label = "Show ruleset icon",
      tooltip = "Show a WoW Forever friend's ruleset as an icon at the end of their name: swords for PvP, a scroll for RP, both for RP-PvP. Normal shows no icon." },
    { page = "Display", key = "showFactionIcon", kind = "toggle", label = "Show faction icon",
      tooltip = "Show each friend's faction, Horde or Alliance, as an icon at the end of their name. Character friends are always on your own faction." },
    { page = "Display", key = "showClassIcon", kind = "toggle", label = "Show class icon",
      tooltip = "Show each friend's class as an icon at the end of their name." },

    { page = "Groups", key = "useGroups", kind = "toggle", label = "Group by FriendGroups",
      tooltip = "Show friends under the groups you set up in the FriendGroups addon. Has no effect if FriendGroups isn't loaded." },
    { page = "Groups", key = "showGuild", kind = "toggle", label = "Show guild as a group",
      tooltip = "List your online guild members under a group named after your guild, after your friends. Works with or without FriendGroups. A guild member who's also your friend shows in both places.",
      onChange = function() RequestGuildRoster(); Refresh() end },
    { page = "Groups", key = "groupLimit", kind = "slider", min = 0, max = 50, step = 1, label = "Max members per group",
      format = function(value) return value == 0 and "No limit" or tostring(value) end,
      tooltip = "The most members a group lists before a \"Show N more\" line, which you can click to show the rest (and \"Show less\" to hide them again). 0 shows everyone." },    -- Not a stored value: a "Show hidden groups" button in the game's Options, and a
    -- checkbox per group on the EllesmereUI page (groups change, so it's built on open).
    { page = "Groups", key = "hiddenGroups", kind = "hiddenGroups", label = "Hidden groups",
      tooltip = "Groups you've hidden from the panel by right-clicking their heading. A friend in a hidden group still shows under their other groups. Hidden groups don't apply when grouping is off." },

    { page = "Filters", key = "friendType", kind = "choice", choices = FRIEND_TYPE_FILTERS, label = "Friend type",
      tooltip = "Which friends to list: character friends (added by character name), Battle.net friends (added by BattleTag), or both." },
    { page = "Filters", key = "gameFilter", kind = "choice", choices = GAME_FILTERS, label = "Game",
      tooltip = "\"All except mobile\" hides Battle.net friends who are only on the mobile app. \"Any WoW\" also hides friends in the Battle.net app or another game. \"Same as me\" shows only friends playing your version of WoW, the ones you can group with." },
    { page = "Filters", key = "rulesetFilter", kind = "choice", choices = SAME_FILTERS, label = "Ruleset",
      tooltip = "\"Same as me\" hides WoW Forever friends on a different ruleset (Normal, PvP, RP or RP-PvP) than you. Friends who aren't on WoW Forever are left to the Game filter." },
    { page = "Filters", key = "factionFilter", kind = "choice", choices = SAME_FILTERS, label = "Faction",
      tooltip = "\"Same as me\" hides friends on the other faction. Friends who aren't in WoW have no faction and are left to the Game filter." },
    { page = "Filters", key = "levelFilter", kind = "choice", choices = LEVEL_FILTERS, label = "Level",
      tooltip = "\"Max level only\" hides friends below the maximum level. Only friends playing your version of WoW are checked, since the maximum differs between versions." },
    { page = "Filters", key = "statusFilter", kind = "choice", choices = STATUS_FILTERS, label = "Status",
      tooltip = "Hide friends who are marked AFK or DND (busy), in game or in the Battle.net app." },

    { page = "Clicks", key = "leftClick", kind = "choice", choices = CLICK_ACTIONS, label = "Left-click a friend",
      tooltip = "What happens when you left-click a friend. Inspect only works on players who are nearby and in your group, targeted or focused." },
    { page = "Clicks", key = "rightClick", kind = "choice", choices = CLICK_ACTIONS, label = "Right-click a friend",
      tooltip = "What happens when you right-click a friend. \"Open menu\" shows Whisper, Invite and Inspect." },
}
local OPTION_PAGES = { "Display", "Groups", "Filters", "Clicks" }

local function ShowHiddenGroups()
    local n = UnhideGroups()
    Print(n == 0 and "No groups are hidden." or ("Showing %d hidden group%s again."):format(n, n == 1 and "" or "s"))
end

local function OptionChanged(opt, value)
    if opt.onChange then opt.onChange(value) else Refresh() end
end

local settingsCategory

local function RegisterOptions()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then
        return -- older client without the Settings API; slash commands still work
    end
    local category, layout = Settings.RegisterVerticalLayoutCategory("Friends List Forever")
    local createDropdown = Settings.CreateDropdown or Settings.CreateDropDown
    -- Filters get their own page nested under ours, where the client supports it.
    local subcategories = {}
    if Settings.RegisterVerticalLayoutSubcategory then
        subcategories.Filters = Settings.RegisterVerticalLayoutSubcategory(category, "Filters")
    end

    local VAR_TYPES = {
        toggle = Settings.VarType.Boolean,
        choice = Settings.VarType.String,
        slider = Settings.VarType.Number,
    }
    for _, opt in ipairs(OPTIONS) do
        if opt.kind == "hiddenGroups" and layout and CreateSettingsButtonInitializer then
            -- The game's settings are fixed at load, before groups are known, so here
            -- it's one button that unhides them all.
            layout:AddInitializer(CreateSettingsButtonInitializer(opt.label, "Show hidden groups",
                ShowHiddenGroups, opt.tooltip, true))
        end
        local isToggle = opt.kind == "toggle"
        local supported = isToggle
            or (opt.kind == "choice" and createDropdown and Settings.CreateControlTextContainer)
            or (opt.kind == "slider" and Settings.CreateSlider and Settings.CreateSliderOptions)
        if supported then
            local cat = subcategories[opt.page] or category
            local setting = Settings.RegisterAddOnSetting(cat, "FRIENDSLISTFOREVER_" .. opt.key:upper(), opt.key,
                db, VAR_TYPES[opt.kind], opt.label, defaults[opt.key])
            setting:SetValueChangedCallback(function(_, value) OptionChanged(opt, value) end)
            if isToggle then
                Settings.CreateCheckbox(cat, setting, opt.tooltip)
            elseif opt.kind == "slider" then
                local options = Settings.CreateSliderOptions(opt.min, opt.max, opt.step)
                if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
                        opt.format or function(value) return ("%d%%"):format(value) end)
                end
                Settings.CreateSlider(cat, setting, options, opt.tooltip)
            else
                createDropdown(cat, setting, function()
                    local container = Settings.CreateControlTextContainer()
                    for _, choice in ipairs(opt.choices) do
                        container:Add(choice[1], choice[2])
                    end
                    return container:GetData()
                end, opt.tooltip)
            end
        end
    end

    Settings.RegisterAddOnCategory(category)
    settingsCategory = category
end

---------------------------------------------------------------------------
-- EllesmereUI plugin page (see EllesmereUI's PLUGINS_API.md): a "Friends List Forever"
-- section in the EllesmereUI options sidebar with the same settings.
---------------------------------------------------------------------------

local function BuildEUIPage(pageName, parent, yOffset)
    local W = EllesmereUI.Widgets
    local y = yOffset
    local _, h
    _, h = W:SectionHeader(parent, pageName:upper(), y); y = y - h
    for _, opt in ipairs(OPTIONS) do
        if opt.page == pageName then
            local get = function() return db[opt.key] end
            local set = function(value)
                db[opt.key] = value
                OptionChanged(opt, value)
            end
            if opt.kind == "hiddenGroups" then
                -- One checkbox per group; ticked means hidden.
                _, h = W:SectionHeader(parent, "HIDE GROUPS", y); y = y - h
                h = 0
                for _, g in ipairs(AllGroups()) do
                    local gh
                    _, gh = W:Toggle(parent, GroupLabel(g), y,
                        function() return db.hiddenGroups[g] == true end,
                        function(value)
                            db.hiddenGroups[g] = value or nil
                            Refresh()
                        end,
                        opt.tooltip)
                    y = y - gh
                end
            elseif opt.kind == "toggle" then
                _, h = W:Toggle(parent, opt.label, y, get, set, opt.tooltip)
            elseif opt.kind == "slider" then
                _, h = W:Slider(parent, opt.label, y, opt.min, opt.max, opt.step, get, set, opt.tooltip)
            else
                local values, order = {}, {}
                for _, choice in ipairs(opt.choices) do
                    values[choice[1]] = choice[2]
                    order[#order + 1] = choice[1]
                end
                _, h = W:Dropdown(parent, opt.label, y, values, get, set, order, opt.tooltip)
            end
            y = y - h
        end
    end
    return math.abs(y)
end

local function RegisterEUIPlugin()
    if not (EllesmereUI and EllesmereUI.RegisterPlugin) then return end
    EllesmereUI.RegisterPlugin(ADDON_NAME, {
        label   = "Friends List Forever",
        modules = {
            {
                key         = "General",
                title       = "Friends List Forever",
                description = "Your online friends in a movable panel.",
                pages       = OPTION_PAGES,
                buildPage   = BuildEUIPage,
                onReset     = function()
                    for _, opt in ipairs(OPTIONS) do
                        if opt.kind == "hiddenGroups" then
                            wipe(db.hiddenGroups)
                        else
                            db[opt.key] = defaults[opt.key]
                        end
                    end
                    SetShown(db.shown)
                    ApplySize()
                    Refresh()
                    if EllesmereUI.RefreshPage then EllesmereUI:RefreshPage(true) end
                end,
            },
        },
    })
end

function OpenOptions()
    -- Prefer EllesmereUI's panel when it's installed; it refuses to open in combat.
    if EllesmereUI and EllesmereUI.IsPluginRegistered and EllesmereUI.IsPluginRegistered(ADDON_NAME)
        and EllesmereUI.OpenPlugin(ADDON_NAME) then
        return
    end
    if settingsCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(settingsCategory:GetID())
    else
        print("|cff82c5ffFriends List Forever|r: options panel isn't available on this client. Use /flf help.")
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("FRIENDLIST_UPDATE")
events:RegisterEvent("BN_FRIEND_INFO_CHANGED")
events:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
events:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
events:RegisterEvent("BN_CONNECTED")
events:RegisterEvent("BN_DISCONNECTED")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_GUILD_UPDATE")

-- Coalesce bursts of friend events into a single refresh.
local pending = false
local function QueueRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        Refresh()
    end)
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        FriendsListForeverDB = FriendsListForeverDB or {}
        db = FriendsListForeverDB
        if db.opacity then -- the single opacity setting became two
            db.bgOpacity, db.fgOpacity, db.opacity = db.opacity, db.opacity, nil
        end
        -- The on/off filters became dropdowns (1.4.0).
        if db.showBNet == false and db.friendType == nil then db.friendType = "character" end
        if db.gameFilter == nil then
            if db.sameProjectOnly then db.gameFilter = "same"
            elseif db.inGameOnly then db.gameFilter = "wow" end
        end
        if db.statusFilter == nil and (db.hideAFK or db.hideDND) then
            db.statusFilter = (db.hideAFK and db.hideDND) and "noafkdnd" or (db.hideAFK and "noafk" or "nodnd")
        end
        db.showBNet, db.inGameOnly, db.sameProjectOnly, db.hideAFK, db.hideDND = nil, nil, nil, nil, nil
        for k, v in pairs(defaults) do
            if db[k] == nil then db[k] = v end
        end
        db.collapsed = db.collapsed or {}
        db.hiddenGroups = db.hiddenGroups or {}
        RegisterOptions()
        RegisterEUIPlugin()
        BuildClassLookup()
        ApplyPosition()
        ApplySize()
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_ENTERING_WORLD" then
        if db then SetShown(db.shown) end
    else
        QueueRefresh()
    end
end)

-- Periodically nudge the server so in-game friend data (zones, levels) stays fresh.
C_Timer.NewTicker(30, function()
    if db and panel:IsShown() and C_FriendList and C_FriendList.ShowFriends then
        C_FriendList.ShowFriends()
    end
    if db and panel:IsShown() then RequestGuildRoster() end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

SLASH_FRIENDSLISTFOREVER1 = "/flf"
SLASH_FRIENDSLISTFOREVER2 = "/friendslistforever"
SlashCmdList.FRIENDSLISTFOREVER = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" or msg == "toggle" then
        SetShown(not panel:IsShown())
    elseif msg == "show" then
        SetShown(true)
    elseif msg == "hide" then
        SetShown(false)
    elseif msg == "lock" then
        db.locked = true
        Layout()
        print("|cff82c5ffFriends List Forever|r: panel locked.")
    elseif msg == "unlock" then
        db.locked = false
        Layout()
        print("|cff82c5ffFriends List Forever|r: panel unlocked.")
    elseif msg == "bnet" then
        -- Switches between all friends and character friends only.
        db.friendType = db.friendType == "character" and "all" or "character"
        print("|cff82c5ffFriends List Forever|r: Battle.net friends " .. (db.friendType == "all" and "shown." or "hidden."))
        Refresh()
    elseif msg == "groups" then
        db.useGroups = not db.useGroups
        local state = db.useGroups and "on" or "off"
        if db.useGroups and not IsFriendGroupsLoaded() then
            state = state .. " (FriendGroups is not loaded, so the list stays flat)"
        end
        print("|cff82c5ffFriends List Forever|r: FriendGroups grouping " .. state .. ".")
        Refresh()
    elseif msg == "options" or msg == "config" then
        OpenOptions()
    elseif msg == "unhide" then
        ShowHiddenGroups()
    elseif msg:match("^unhide%s") then
        local name = msg:match("^unhide%s+(.+)$")
        if UnhideGroups(name) > 0 then
            Print(("Showing %s again."):format(name))
        else
            Print(("No hidden group called %s."):format(name))
        end
    elseif msg == "reset" then
        db.point = { unpack(defaults.point) }
        db.width, db.height = defaults.width, defaults.height
        ApplyPosition()
        ApplySize()
        SetShown(true)
    else
        print("|cff82c5ffFriends List Forever|r commands:")
        print("  /flf - toggle the panel")
        print("  /flf options - open the settings panel")
        print("  /flf unhide [group] - show hidden groups again (all, or one)")
        print("  /flf show | hide | lock | unlock | bnet | groups | reset")
    end
end
