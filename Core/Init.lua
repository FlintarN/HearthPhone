-- HearthPhone shared core: the namespace every HearthPhone file can reach
-- with `local _, ns = ...`. Grown from Wowstagram's Core\Init.lua:
--   * who is who (player ids that work on Retail and WoW Forever),
--   * an event bus (several handlers per event),
--   * a change bus (ns.Changed() -> one redraw a moment later),
--   * the Social network's saved data (ns.db, and ns.my per character).
local ADDON, ns = ...

ns.TITLE = "HearthPhone"

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ccff[Phone]|r " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Game events: several handlers per event
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do fn(...) end
end)

---------------------------------------------------------------------------
-- Change bus: anything that alters posts, likes or profiles calls
-- ns.Changed(); listeners run once, a moment later, at most four times a
-- second however busy the channel is.
---------------------------------------------------------------------------
local listeners = {}
local pending = false
local lastFire = -1
ns.REDRAW_GAP = 0.25

function ns.OnChange(fn)
    table.insert(listeners, fn)
end

local function Clock() return GetTime and GetTime() or 0 end

local function FireChange()
    pending = false
    lastFire = Clock()
    for _, fn in ipairs(listeners) do fn() end
end

function ns.Changed()
    if pending then return end
    pending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(math.max(0, lastFire + ns.REDRAW_GAP - Clock()), FireChange)
    else
        FireChange()
    end
end

function ns.After(seconds, fn)
    if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end

---------------------------------------------------------------------------
-- Which game: WoW Forever runs on the Retail engine but reports its own
-- interface version (1.60.x: 16001); Retail is 12.x (120001+).
---------------------------------------------------------------------------
ns.FOREVER = ((select(4, GetBuildInfo())) or 0) < 100000

---------------------------------------------------------------------------
-- Who is who. Every player is known by one id.
--   Retail:  name, "-", realm without spaces or dashes, the way WoW writes
--            it ("Bob-Silvermoon", "Bob-ArgentDawn").
--   Forever: just the name. There are no realms (only rulesets), and names
--            are two words ("First Last").
--
-- Never take a name apart, or cut it at a space or a dash: names can have
-- both. The parts always come separately (UnitName gives name and realm),
-- and a sender writes their own id into every message (Core\Net.lua). On
-- Retail the only safe split is at the LAST dash, because a realm name never
-- has one; on Forever, ids are never split at all.
---------------------------------------------------------------------------
local myRealm
function ns.Realm()
    if ns.FOREVER then return "" end
    if myRealm then return myRealm end
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if r and r ~= "" then
        myRealm = r -- (nil early in the login on Retail: don't keep the guess)
        return r
    end
    return ((GetRealmName and GetRealmName() or ""):gsub("[%s%-]", ""))
end

-- An id from a name and realm (no realm or "": your realm).
function ns.Id(name, realm)
    if not name or name == "" then return nil end
    if ns.FOREVER then return name end
    realm = realm and realm ~= "" and realm:gsub("[%s%-]", "") or ns.Realm()
    if realm == "" then return name end
    return name .. "-" .. realm
end

-- The id of whoever is on a unit ("target", "party1"), or nil.
function ns.UnitId(unit)
    local name, realm = UnitName(unit)
    return ns.Id(name, realm)
end

function ns.Me()
    return ns.UnitId("player")
end

-- How to show an id: on Retail the name alone for your own realm and
-- "Name-Realm" for another; on Forever the id is the name.
function ns.Display(id)
    if not id then return "?" end
    if ns.FOREVER then return id end
    local name, realm = id:match("^(.+)%-([^%-]+)$")
    if name and realm == ns.Realm() then return name end
    return id
end

-- The id behind a name string WoW gives us: a chat or addon-message sender,
-- a friend-list or guild-roster name, or what a player typed. On Forever the
-- whole string is the name (never cut). On Retail "Name-Realm" is split at
-- the LAST dash, and a bare "Name" is on your own realm.
function ns.SenderId(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    if ns.FOREVER then return raw end
    local name, realm = raw:match("^(.+)%-([^%-]+)$")
    if name then return ns.Id(name, realm) end
    return ns.Id(raw)
end

-- Is this sender string me? (WoW writes your own name with or without the realm.)
function ns.IsMe(raw)
    return raw ~= nil and ns.SenderId(raw) == ns.Me()
end

-- Do two name strings mean the same player?
function ns.SameId(a, b)
    local x = ns.SenderId(a)
    return x ~= nil and x == ns.SenderId(b)
end

-- A friend's id from a character name and a realm name (friend list,
-- Battle.net). On Forever the realm is a ruleset and never part of the id.
function ns.FriendId(charName, realmName)
    if not charName or charName == "" then return nil end
    if ns.FOREVER then return charName end
    return ns.Id(charName, realmName)
end

-- A Battle.net game account in the same game as us (not Retail seen from
-- Forever, Classic, or another Blizzard game).
function ns.SameGame(game)
    if type(game) ~= "table" or not game.characterName or game.characterName == "" then return false end
    if game.clientProgram and BNET_CLIENT_WOW and game.clientProgram ~= BNET_CLIENT_WOW then return false end
    if game.wowProjectID and WOW_PROJECT_ID and game.wowProjectID ~= WOW_PROJECT_ID then return false end
    return true
end

-- Chat: the C_ChatInfo version where the client has it.
function ns.SendChat(msg, chatType, language, target)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then return send(msg, chatType, language, target) end
end

-- Register an event the client might not have (no error if it doesn't).
function ns.TryRegister(frame, event)
    return pcall(frame.RegisterEvent, frame, event)
end

-- A chat filter, where the client offers them.
function ns.AddChatFilter(event, fn)
    local add = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
    if add then pcall(add, event, fn) end
end

---------------------------------------------------------------------------
-- Game keys. Keyboard capture and override bindings are protected in
-- combat: these leave them alone there (the mouse still works), and a
-- binding that can't be cleared in combat is cleared as soon as combat ends,
-- so a game never keeps your movement keys.
---------------------------------------------------------------------------
local function InCombat() return InCombatLockdown and InCombatLockdown() end

function ns.KeyProp(frame, propagate)
    if not InCombat() and frame.SetPropagateKeyboardInput then frame:SetPropagateKeyboardInput(propagate) end
end

function ns.KeyEnable(frame, on)
    if not InCombat() and frame.EnableKeyboard then frame:EnableKeyboard(on) end
end

-- A "?" button that opens a how-to-play card over `host` (the game's view).
-- rows: { { "Walk", "Arrows / WASD" }, ... }; note: a line or two of rules.
-- The caller places the returned button. A click anywhere closes the card.
function ns.HelpButton(host, title, rows, note)
    local btn = CreateFrame("Button", nil, host)
    btn:SetSize(16, 14)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.25, 0.27, 0.33, 1)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    local q = btn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    q:SetPoint("CENTER", 0, 0)
    q:SetText("?")

    local card = CreateFrame("Button", nil, host)
    card:SetAllPoints(host)
    card:SetFrameStrata("DIALOG") -- (above every part of the game)
    card:Hide()
    local cbg = card:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints()
    cbg:SetColorTexture(0.05, 0.05, 0.07, 1)
    local width = (host:GetWidth() > 0 and host:GetWidth() or 189) - 16
    local head = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    head:SetPoint("TOP", 0, -12)
    head:SetText(title)
    head:SetTextColor(1, 0.82, 0.3)
    -- Each row one line ("Aim  Mouse over the island"), stacked under the last.
    local prev = head
    for i, r in ipairs(rows or {}) do
        local l = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        if i == 1 then l:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -34)
        else l:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -5) end
        l:SetWidth(width)
        l:SetJustifyH("LEFT")
        l:SetText("|cffffd04d" .. r[1] .. "|r   " .. r[2])
        l:SetTextColor(0.92, 0.92, 0.95)
        prev = l
    end
    if note then
        local n = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        if prev == head then n:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -34)
        else n:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10) end
        n:SetWidth(width)
        n:SetJustifyH("LEFT")
        n:SetText(note)
        n:SetTextColor(0.7, 0.72, 0.8)
    end
    local close = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    close:SetPoint("BOTTOM", 0, 6)
    close:SetText("Click to close")
    close:SetTextColor(0.5, 0.9, 0.5)
    card:SetScript("OnClick", function() card:Hide() end)
    btn:SetScript("OnClick", function() card:SetShown(not card:IsShown()) end)
    host:HookScript("OnHide", function() card:Hide() end)
    btn.card = card
    return btn
end

-- { "A", "B" } -> { A = true, B = true }
function ns.Set(list)
    local out = {}
    for _, v in ipairs(list) do out[v] = true end
    return out
end

-- A key-down handler that takes only `keys` (a set) while they're held;
-- every other key (chat, movement, action bars) reaches the game.
function ns.OwnKeys(frame, keys, down, up)
    frame:SetScript("OnKeyDown", function(self, key)
        local mine = keys[key] == true
        ns.KeyProp(self, not mine)
        if mine and down then down(key) end
    end)
    frame:SetScript("OnKeyUp", function(self, key)
        ns.KeyProp(self, true)
        if keys[key] and up then up(key) end
    end)
end

function ns.Bind(btn, key)
    if InCombat() or not SetOverrideBindingClick then return false end
    SetOverrideBindingClick(btn, false, key, btn:GetName(), "LeftButton")
    return true
end

local unbindLater = {}
function ns.Unbind(btn)
    if not ClearOverrideBindings then return end
    if InCombat() then unbindLater[btn] = true else ClearOverrideBindings(btn) end
end
ns.On("PLAYER_REGEN_ENABLED", function()
    for btn in pairs(unbindLater) do ClearOverrideBindings(btn) end
    wipe(unbindLater)
end)

-- The toy box (Retail; WoW Forever may not have one).
function ns.HasToyBox()
    return C_ToyBox ~= nil and C_ToyBox.GetToyInfo ~= nil and PlayerHasToy ~= nil
end

function ns.Now()
    return time and time() or 0
end

-- "just now", "5m ago", "3h ago", "2d ago".
function ns.Ago(t)
    local d = ns.Now() - (t or 0)
    if d < 60 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end

-- Class colour as a |c code ("ffc79c6e"), grey when unknown.
function ns.ClassHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and c.colorStr then return c.colorStr end
    if c then return string.format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5)) end
    return "ffcccccc"
end

-- A name from the network, as a name: 2 to 64 bytes, no control
-- characters, no "|" (WoW's colour, texture and link codes) and none of the
-- characters messages are built with. (WoW's own names never have them.)
function ns.ValidName(name)
    return type(name) == "string" and #name >= 2 and #name <= 64 and not name:find("[%c|,=;:]")
        and not name:find("^%s") and not name:find("%s$") and not name:find("%s%s")
end

-- A class token from the network: a real class, or nothing.
function ns.ValidClass(class)
    if type(class) ~= "string" or #class > 16 or not class:match("^%u+$") then return nil end
    if RAID_CLASS_COLORS and not RAID_CLASS_COLORS[class] then return nil end
    return class
end

-- Text from anyone, for a chat line or a plain label: "|" doubled.
function ns.Plain(text)
    return (tostring(text or ""):gsub("|", "||"))
end

function ns.ColorName(id, class)
    return "|c" .. ns.ClassHex(class) .. ns.Display(id) .. "|r"
end

-- Numbers in base 36 (ids, fingerprints).
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function ns.B36(n)
    n = math.floor(math.abs(tonumber(n) or 0))
    if n == 0 then return "0" end
    local out = ""
    while n > 0 do
        local d = n % 36
        out = DIGITS:sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    end
    return out
end

-- A fingerprint of a string: two 32-bit hashes in base 36. Not
-- cryptographic; with a secret salt it keeps a game board sealed against
-- casual cheating (Battleship).
function ns.Hash(s)
    local h1, h2 = 5381, 52711
    for i = 1, #s do
        local b = s:byte(i)
        h1 = (h1 * 33 + b) % 4294967296
        h2 = (h2 * 31 + b) % 4294967296
    end
    return ns.B36(h1) .. ns.B36(h2)
end

---------------------------------------------------------------------------
-- Saved data for the Social network: HearthPhoneDB.socialNet, shared by all
-- your characters, and ns.my = socialNet.chars[id] for this character.
---------------------------------------------------------------------------
local DEFAULTS = {
    posts = {},       -- newest first; see Core\Social.lua for the shape
    tombs = {},       -- deleted posts and comments, so a sync can't bring them back
    profiles = {},    -- id -> { class, race, level, guild, bio, t }
    blocked = {},     -- id -> when: shut out for faking (Social's strikes)
    strikes = {},     -- id -> { n = points, t = when }
    softTombs = {},   -- "p:id" / "c:id:author:t" -> { t, from }: a deletion passed on by someone else
    network = true,   -- join the hidden realm channel and share posts
}

local CHAR_DEFAULTS = {
    me = { bio = "", t = 0 },
    myComments = {},  -- "post id:time" -> fingerprint of each comment you wrote (to vouch for it)
    myLikes = {},     -- post id -> your like's time (minus: taken back), to vouch for it
}

local function ApplyDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if db[k] == nil then
            if type(v) == "table" then
                db[k] = {}
                ApplyDefaults(db[k], v)
            else
                db[k] = v
            end
        elseif type(v) == "table" and type(db[k]) == "table" then
            ApplyDefaults(db[k], v)
        end
    end
end

function ns.LoadCharacter()
    local db = ns.db
    db.chars = db.chars or {}
    local id = ns.Me()
    db.chars[id] = db.chars[id] or {}
    local c = db.chars[id]
    ApplyDefaults(c, CHAR_DEFAULTS)
    -- When this character started keeping a record of its things (to vouch for them).
    c.since = c.since or ns.Now()
    ns.my = c
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    HearthPhoneDB = HearthPhoneDB or {}
    HearthPhoneDB.socialNet = HearthPhoneDB.socialNet or {}
    ns.db = HearthPhoneDB.socialNet
    ApplyDefaults(ns.db, DEFAULTS)
    ns.LoadCharacter()
    ns.Net:Init()
    ns.Social:Init()
end)
