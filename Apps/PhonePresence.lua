-- PhonePresence - Shared presence/heartbeat system for HearthPhone
-- Tracks which BNet and character friends have HearthPhone installed.
-- Uses BNSendGameData (cross-realm, cross-faction) as primary transport,
-- with addon whisper fallback for character-only friends.
-- Players are known by their id (ns.SenderId: "Name-Realm" on Retail, the
-- whole two-word name on WoW Forever).
local _, ns = ...

PhonePresence = {}

local ADDON_PREFIX = "xHP"  -- short prefix shared across all HearthPhone presence
local knownUsers = {}       -- [id] = true
local callbacks = {}        -- list of function(sender) called on new user discovery
local pingCooldown = 0
local PING_INTERVAL = 10    -- seconds between ping sweeps

-- ============================================================
-- Shared utility: do two name strings mean the same player?
-- "Bob" and "Bob-ArgentDawn" do (your own realm); "Bob-Silvermoon" doesn't.
-- ============================================================
function PhonePresence.NamesMatch(a, b)
    if not a or not b then return false end
    return a == b or ns.SameId(a, b)
end

-- ============================================================
-- Helpers
-- ============================================================
-- The player behind a Battle.net game account, as an id (only someone in
-- this same game: a friend on Retail can't hear us from WoW Forever).
local function ResolveBNetSender(gameAccountID)
    local acctInfo = C_BattleNet and C_BattleNet.GetGameAccountInfoByID(gameAccountID)
    if not ns.SameGame(acctInfo) then return nil end
    return ns.FriendId(acctInfo.characterName, acctInfo.realmName)
end
PhonePresence.ResolveBNetSender = ResolveBNetSender

local function MarkUser(sender)
    local id = ns.SenderId(sender)
    if not id then return end
    local isNew = not knownUsers[id]
    knownUsers[id] = true
    if isNew then
        for _, cb in ipairs(callbacks) do
            pcall(cb, sender)
        end
    end
end

-- ============================================================
-- Public API
-- ============================================================

--- Check if a player is known to have HearthPhone
function PhonePresence:HasAddon(name)
    local id = ns.SenderId(name)
    return id ~= nil and knownUsers[id] == true
end

--- Register a callback for when a new HearthPhone user is discovered
function PhonePresence:OnUserDiscovered(callback)
    table.insert(callbacks, callback)
end

--- Get the full table of known users (read-only use)
function PhonePresence:GetKnownUsers()
    return knownUsers
end

--- Ping all online friends to discover HearthPhone users
function PhonePresence:PingFriends()
    local now = GetTime()
    if now - pingCooldown < PING_INTERVAL then return end

    local friends = PhoneFriends and PhoneFriends:GetList() or {}
    local sent = 0
    for _, f in ipairs(friends) do
        if f.isOnline and f.charName then
            if f.gameAccountID then
                -- BNet friends: cross-realm, cross-faction safe
                pcall(function()
                    BNSendGameData(f.gameAccountID, ADDON_PREFIX, "PING")
                end)
                sent = sent + 1
            else
                -- Character friends: only whisper on your own realm (Forever has one)
                local theirRealm = (f.realmName or ""):gsub("[%s%-]", "")
                if ns.FOREVER or theirRealm == "" or theirRealm == ns.Realm() then
                    local target = PhoneFriends:WhisperTarget(f)
                    if target and target ~= "?" then
                        pcall(function()
                            C_ChatInfo.SendAddonMessage(ADDON_PREFIX, "PING", "WHISPER", target)
                        end)
                        sent = sent + 1
                    end
                end
            end
        end
    end
    -- Only set cooldown if we actually sent pings (friends list may not be loaded yet)
    if sent > 0 then
        pingCooldown = now
    end
end

--- Send a message to a friend, preferring BNet when available
function PhonePresence:SendToFriend(friend, prefix, message)
    if friend.gameAccountID then
        pcall(function()
            BNSendGameData(friend.gameAccountID, prefix, message)
        end)
        return true
    elseif friend.charName then
        local target = PhoneFriends:WhisperTarget(friend)
        if target and target ~= "?" then
            pcall(function()
                C_ChatInfo.SendAddonMessage(prefix, message, "WHISPER", target)
            end)
            return true
        end
    end
    return false
end

--- Find a friend entry by name or id (for sending responses)
function PhonePresence:FindFriend(name)
    local id = ns.SenderId(name)
    if not id then return nil end
    local friends = PhoneFriends and PhoneFriends:GetList() or {}
    for _, f in ipairs(friends) do
        if f.id == id then return f end
    end
    return nil
end

-- ============================================================
-- Message handling
-- ============================================================
local function OnPresenceMessage(prefix, message, sender)
    if prefix ~= ADDON_PREFIX then return end
    if ns.IsMe(sender) then return end

    if message == "PING" then
        -- Respond via whisper (best effort) so they know we have HearthPhone
        pcall(function()
            C_ChatInfo.SendAddonMessage(ADDON_PREFIX, "PONG", "WHISPER", sender)
        end)
        -- Also respond via BNet if we can find them
        local friend = PhonePresence:FindFriend(sender)
        if friend and friend.gameAccountID then
            pcall(function()
                BNSendGameData(friend.gameAccountID, ADDON_PREFIX, "PONG")
            end)
        end
        MarkUser(sender)
    elseif message == "PONG" then
        MarkUser(sender)
    end
end

-- ============================================================
-- Init (called once from HearthPhone.lua or first app that needs it)
-- ============================================================
local initialized = false

function PhonePresence:Init()
    if initialized then return end
    initialized = true

    C_ChatInfo.RegisterAddonMessagePrefix(ADDON_PREFIX)

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("CHAT_MSG_ADDON")
    eventFrame:RegisterEvent("BN_CHAT_MSG_ADDON")
    eventFrame:RegisterEvent("BN_FRIEND_LIST_SIZE_CHANGED")
    eventFrame:RegisterEvent("FRIENDLIST_UPDATE")
    local friendListPinged = false
    eventFrame:SetScript("OnEvent", function(_, event, ...)
        if event == "CHAT_MSG_ADDON" then
            local prefix, message, channel, sender = ...
            OnPresenceMessage(prefix, message, sender)
        elseif event == "BN_CHAT_MSG_ADDON" then
            local prefix, message, _, senderID = ...
            local sender = ResolveBNetSender(senderID)
            if sender then
                OnPresenceMessage(prefix, message, sender)
            end
        elseif (event == "BN_FRIEND_LIST_SIZE_CHANGED" or event == "FRIENDLIST_UPDATE") and not friendListPinged then
            -- Friends data just became available, do the first real ping
            local numBNet = BNGetNumFriends and BNGetNumFriends() or 0
            local numChars = C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetNumFriends() or 0
            if numBNet > 0 or numChars > 0 then
                friendListPinged = true
                PhonePresence:PingFriends()
            end
        end
    end)
end
