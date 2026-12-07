-- PhoneTrivia: a World of Warcraft quiz. Ten questions, four answers each,
-- fifteen seconds a question; a right answer scores 500 to 1000 points, more
-- the quicker you are (Fun 'n' Games' Trivia rules and questions).
-- Solo: beat your best score; the questions don't repeat until all were asked.
-- Vs a friend (whispers through PhoneGameChallenge, like Chess): the
-- challenger's seed picks the same ten questions for both, each answers on
-- their own phone, and the scores travel with an ack and a resend.
local _, ns = ...

PhoneTriviaGame = {}

-- { question, right answer, wrong, wrong, wrong } (shuffled when asked)
local QUESTIONS
QUESTIONS = {
    -- The Scourge and the Lich King
    { "Who was the first Lich King?", "Ner'zhul", "Arthas Menethil", "Kel'Thuzad", "Bolvar Fordragon" },
    { "Who took up the Helm of Domination after Arthas fell?", "Bolvar Fordragon", "Tirion Fordring", "Darion Mograine", "Kel'Thuzad" },
    { "What is the name of Arthas's runeblade?", "Frostmourne", "Ashbringer", "Shadowmourne", "Quel'Delar" },
    { "Which city did Arthas purge in Warcraft III?", "Stratholme", "Lordaeron", "Andorhal", "Hearthglen" },
    { "Who is the master of Naxxramas in Classic?", "Kel'Thuzad", "Anub'Rekhan", "Sapphiron", "Arthas" },
    { "Who is the last boss of Icecrown Citadel?", "The Lich King", "Sindragosa", "Professor Putricide", "Deathbringer Saurfang" },
    { "Which boss in Icecrown Citadel is a frost wyrm?", "Sindragosa", "Deathbringer Saurfang", "Valithria Dreamwalker", "Rotface" },
    { "Who leads the Argent Crusade in Wrath of the Lich King?", "Tirion Fordring", "Bolvar Fordragon", "Darion Mograine", "Alexandros Mograine" },
    { "Which legendary sword did Alexandros Mograine wield?", "Ashbringer", "Frostmourne", "Thunderfury", "Quel'Serrar" },
    { "Who is the Banshee Queen?", "Sylvanas Windrunner", "Lady Deathwhisper", "Calia Menethil", "Vereesa Windrunner" },
    { "What is the name of Sylvanas's elder sister?", "Alleria", "Vereesa", "Lirath", "Calia" },
    { "Which city is the capital of the Forsaken?", "Undercity", "Silvermoon City", "Thunder Bluff", "Gilneas City" },
    { "Where do new undead characters begin?", "Deathknell in Tirisfal Glades", "Brill", "Undercity", "The Sepulcher" },
    -- The Horde
    { "Who founded Orgrimmar?", "Thrall", "Garrosh Hellscream", "Vol'jin", "Grom Hellscream" },
    { "What is Thrall's orcish birth name?", "Go'el", "Durotan", "Orgrim", "Saurfang" },
    { "Who were Thrall's parents?", "Durotan and Draka", "Orgrim and Geyah", "Grom and Golka", "Saurfang and Zela" },
    { "Whose hammer does Thrall carry?", "Orgrim Doomhammer's", "Grom Hellscream's", "Blackhand's", "Ner'zhul's" },
    { "Who killed the demigod Cenarius in Warcraft III?", "Grom Hellscream", "Thrall", "Mannoroth", "Archimonde" },
    { "Which demon's blood did the orcs first drink?", "Mannoroth", "Kil'jaeden", "Archimonde", "Magtheridon" },
    { "Which axe did Grom Hellscream wield?", "Gorehowl", "Doomhammer", "Sulfuras", "Shadowmourne" },
    { "What is the name of Garrosh's father?", "Grom Hellscream", "Orgrim Doomhammer", "Kilrogg Deadeye", "Durotan" },
    { "Which race lives in Thunder Bluff?", "Tauren", "Trolls", "Orcs", "Goblins" },
    { "Who won the mak'gora in which Cairne Bloodhoof died?", "Garrosh Hellscream", "Baine Bloodhoof", "Varian Wrynn", "Thrall" },
    { "Who leads the tauren after Cairne?", "Baine Bloodhoof", "Hamuul Runetotem", "Magatha Grimtotem", "Mayla Highmountain" },
    { "Who leads the Darkspear trolls in Classic?", "Vol'jin", "Zul'jin", "Jin'do", "Rokhan" },
    { "Who became Warchief after Vol'jin?", "Sylvanas Windrunner", "Thrall", "Baine Bloodhoof", "Lor'themar Theron" },
    { "Which Amani troll lost an arm and an eye?", "Zul'jin", "Vol'jin", "Hakkar", "Jin'do" },
    { "Which Blood God is fought in Zul'Gurub?", "Hakkar", "Jin'do", "Bwonsamdi", "Rezan" },
    { "Who leads the blood elves for most of WoW?", "Lor'themar Theron", "Kael'thas Sunstrider", "Anasterian Sunstrider", "Rommath" },
    { "Which blood elf prince turned to the Burning Legion?", "Kael'thas Sunstrider", "Lor'themar Theron", "Anasterian Sunstrider", "Halduron Brightwing" },
    { "What is the capital of the blood elves?", "Silvermoon City", "Shattrath City", "Dalaran", "Suramar" },
    { "What is the Horde's battle cry?", "Lok'tar ogar!", "For the Alliance!", "Light be with you!", "Blood and thunder!" },
    { "What do orc peons often say in WoW and Warcraft?", "Zug zug", "Kek kek", "Mrglglgl", "Hrrrm" },
    { "Which Old God's heart did Garrosh use in the Siege of Orgrimmar?", "Y'Shaarj", "C'Thun", "Yogg-Saron", "N'Zoth" },
    -- The Alliance
    { "Which kingdom did Varian Wrynn rule?", "Stormwind", "Lordaeron", "Gilneas", "Kul Tiras" },
    { "Who is Varian Wrynn's son?", "Anduin", "Llane", "Arthas", "Turalyon" },
    { "Where does Jaina Proudmoore come from?", "Kul Tiras", "Stormwind", "Dalaran", "Gilneas" },
    { "Which city did Jaina found in Dustwallow Marsh?", "Theramore", "Northwatch", "Nijel's Point", "Feathermoon Stronghold" },
    { "What is the night elf capital in Classic?", "Darnassus", "Suramar", "Astranaar", "Auberdine" },
    { "Who is the high priestess of Elune?", "Tyrande Whisperwind", "Maiev Shadowsong", "Shandris Feathermoon", "Fandral Staghelm" },
    { "Which archdruid is Tyrande's beloved?", "Malfurion Stormrage", "Illidan Stormrage", "Fandral Staghelm", "Broll Bearmantle" },
    { "Which tree was burned at the start of Battle for Azeroth?", "Teldrassil", "Nordrassil", "Shaladrassil", "Vordrassil" },
    { "Which World Tree stands on Mount Hyjal?", "Nordrassil", "Teldrassil", "Shaladrassil", "Vordrassil" },
    { "What is the dwarven capital?", "Ironforge", "Blackrock Depths", "Grim Batol", "Aerie Peak" },
    { "Which Bronzebeard brother is the famous explorer?", "Brann", "Muradin", "Magni", "Falstad" },
    { "Which Bronzebeard brother was found in Northrend without his memory?", "Muradin", "Brann", "Magni", "Moira" },
    { "Who is Moira Thaurissan's father?", "Magni Bronzebeard", "Muradin Bronzebeard", "Dagran Thaurissan", "Brann Bronzebeard" },
    { "Which dwarf clan rides gryphons in the Hinterlands?", "Wildhammer", "Bronzebeard", "Dark Iron", "Frostborn" },
    { "Which dwarf clan rules Blackrock Depths?", "Dark Iron", "Wildhammer", "Bronzebeard", "Stonehammer" },
    { "Who is the Emperor in Blackrock Depths?", "Dagran Thaurissan", "Magni Bronzebeard", "Falstad Wildhammer", "Ragnaros" },
    { "Who is the High Tinker of the gnomes?", "Gelbin Mekkatorque", "Sicco Thermaplugg", "Wilfred Fizzlebang", "Gazlowe" },
    { "Which race joined the Alliance in The Burning Crusade?", "Draenei", "Worgen", "Pandaren", "Void elves" },
    { "What is the draenei city on Azuremyst Isle?", "The Exodar", "Shattrath City", "Telredor", "Karabor" },
    { "Who leads the draenei?", "Velen", "Akama", "Nobundo", "Maraad" },
    { "What is the name of the inn in Goldshire?", "The Lion's Pride Inn", "The Gilded Rose", "The Slaughtered Lamb", "The Pig and Whistle" },
    { "Which two cities does the Deeprun Tram link?", "Stormwind and Ironforge", "Darnassus and the Exodar", "Stormwind and Darnassus", "Ironforge and Gnomeregan" },
    -- Elves, demons and the Legion
    { "Who said \"You are not prepared!\"?", "Illidan Stormrage", "Kil'jaeden", "Arthas", "Gul'dan" },
    { "In which raid is Illidan fought in The Burning Crusade?", "Black Temple", "Tempest Keep", "Sunwell Plateau", "Serpentshrine Cavern" },
    { "Who was Illidan's jailer for ten thousand years?", "Maiev Shadowsong", "Tyrande Whisperwind", "Shandris Feathermoon", "Jarod Shadowsong" },
    { "Whose skull did Illidan take in Warcraft III?", "Gul'dan's", "Ner'zhul's", "Medivh's", "Sargeras's" },
    { "Who leads the Burning Legion?", "Sargeras", "Kil'jaeden", "Archimonde", "Mannoroth" },
    { "Which eredar was defeated at the World Tree in Warcraft III?", "Archimonde", "Kil'jaeden", "Velen", "Tichondrius" },
    { "Where is Kil'jaeden fought in The Burning Crusade?", "Sunwell Plateau", "Black Temple", "Magisters' Terrace", "Tempest Keep" },
    { "Which city in Outland do both factions share?", "Shattrath City", "Honor Hold", "Thrallmar", "Telaar" },
    { "Who opened the Dark Portal for the orcs?", "Medivh", "Khadgar", "Kael'thas", "Aegwynn" },
    { "Who was Medivh's apprentice?", "Khadgar", "Jaina Proudmoore", "Antonidas", "Rhonin" },
    { "Who was Medivh's mother?", "Aegwynn", "Alleria", "Tyrande", "Azshara" },
    { "Which tower in Deadwind Pass was Medivh's home?", "Karazhan", "The Violet Citadel", "Grim Batol", "Ravenholdt" },
    { "Who is the last boss of Karazhan?", "Prince Malchezaar", "Medivh", "Nightbane", "Netherspite" },
    { "Which Karazhan boss can drop the Fiery Warhorse?", "Attumen the Huntsman", "Prince Malchezaar", "Nightbane", "Moroes" },
    { "Which raid drops the phoenix mount Ashes of Al'ar?", "Tempest Keep", "Karazhan", "Sunwell Plateau", "Black Temple" },
    -- Dragons and the Old Gods
    { "Which dragon lairs in Dustwallow Marsh?", "Onyxia", "Nefarian", "Sindragosa", "Deathwing" },
    { "Who is Onyxia's brother?", "Nefarian", "Sabellian", "Kalecgos", "Malygos" },
    { "Who is the father of Onyxia and Nefarian?", "Deathwing", "Malygos", "Galakrond", "Nozdormu" },
    { "What was Deathwing's name before he was corrupted?", "Neltharion", "Nozdormu", "Malygos", "Galakrond" },
    { "Which Dragon Aspect watches over time?", "Nozdormu", "Ysera", "Malygos", "Alexstrasza" },
    { "Which Dragon Aspect is called the Life-Binder?", "Alexstrasza", "Ysera", "Nozdormu", "Kalecgos" },
    { "Which Dragon Aspect watched over the Emerald Dream?", "Ysera", "Alexstrasza", "Nozdormu", "Neltharion" },
    { "Which dragonflight did Malygos lead?", "Blue", "Red", "Bronze", "Black" },
    { "In which expansion did Deathwing break the world?", "Cataclysm", "Wrath of the Lich King", "Dragonflight", "Mists of Pandaria" },
    { "In which raid is C'Thun fought?", "Ahn'Qiraj", "Naxxramas", "Blackwing Lair", "Zul'Gurub" },
    { "Which Old God was imprisoned under Ulduar?", "Yogg-Saron", "C'Thun", "N'Zoth", "Y'Shaarj" },
    { "Who is the Jailer of the Shadowlands?", "Zovaal", "Denathrius", "Kel'Thuzad", "N'Zoth" },
    -- Raids, dungeons and places
    { "How many players filled a Classic Molten Core raid?", "40", "25", "20", "10" },
    { "Who is the final boss of Molten Core?", "Ragnaros", "Majordomo Executus", "Golemagg", "Baron Geddon" },
    { "What is the name of Ragnaros's hammer?", "Sulfuras", "Doomhammer", "Gorehowl", "Thunderfury" },
    { "Which legendary sword is the Blessed Blade of the Windseeker?", "Thunderfury", "Sulfuras", "Ashbringer", "Quel'Serrar" },
    { "Which raid floats over the Plaguelands in Classic?", "Naxxramas", "Karazhan", "Icecrown Citadel", "Tempest Keep" },
    { "Who leads the Defias Brotherhood in the Deadmines?", "Edwin VanCleef", "Mr. Smite", "Hogger", "Rhahk'Zor" },
    { "Which zone holds the Deadmines?", "Westfall", "Elwynn Forest", "Duskwood", "Redridge Mountains" },
    { "What kind of creature is Hogger?", "A gnoll", "A kobold", "A murloc", "An ogre" },
    { "In which zone does Hogger roam?", "Elwynn Forest", "Westfall", "Redridge Mountains", "Duskwood" },
    { "Who says \"You no take candle!\"?", "Kobolds", "Murlocs", "Gnolls", "Troggs" },
    { "Which city floated to Northrend in Wrath of the Lich King?", "Dalaran", "Stormwind", "Shattrath City", "Gilneas City" },
    { "Who are the Kirin Tor?", "The mages of Dalaran", "The paladins of Stormwind", "The druids of Moonglade", "The rogues of Ravenholdt" },
    { "Which zone holds the druid town of Nighthaven?", "Moonglade", "Ashenvale", "Feralas", "Mount Hyjal" },
    { "Which faction fights the Scourge in the Plaguelands in Classic?", "Argent Dawn", "Cenarion Circle", "Brood of Nozdormu", "Hydraxian Waterlords" },
    { "Which furbolg faction guards the tunnel to Winterspring?", "Timbermaw Hold", "Cenarion Circle", "Thorium Brotherhood", "Wildhammer Clan" },
    { "Which goblin cartel runs Booty Bay, Gadgetzan and Ratchet?", "Steamwheedle Cartel", "Bilgewater Cartel", "Venture Company", "Kaja'mite Cartel" },
    { "Which goblin port in the Barrens sails to Booty Bay?", "Ratchet", "Gadgetzan", "Everlook", "Steamwheedle Port" },
    { "Which goblin town lies in the desert of Tanaris?", "Gadgetzan", "Ratchet", "Everlook", "Booty Bay" },
    { "Which town hosts the Stranglethorn Fishing Extravaganza?", "Booty Bay", "Ratchet", "Gadgetzan", "Theramore" },
    { "Which battleground pits the Silverwing Sentinels against the Warsong Outriders?", "Warsong Gulch", "Arathi Basin", "Alterac Valley", "Eye of the Storm" },
    { "Which battleground pits the Stormpike Guard against the Frostwolf Clan?", "Alterac Valley", "Arathi Basin", "Warsong Gulch", "Isle of Conquest" },
    { "How many bases are there in Arathi Basin?", "5", "3", "4", "6" },
    -- Classes, items and the game
    { "Which class could only be played by the Alliance in Classic?", "Paladin", "Shaman", "Druid", "Hunter" },
    { "Which class could only be played by the Horde in Classic?", "Shaman", "Paladin", "Warlock", "Rogue" },
    { "Which was the first hero class in WoW?", "Death Knight", "Demon Hunter", "Monk", "Evoker" },
    { "Which race is the only one that can be an Evoker?", "Dracthyr", "Draenei", "Blood elves", "Vulpera" },
    { "Which expansion added the Monk class?", "Mists of Pandaria", "Cataclysm", "Warlords of Draenor", "Legion" },
    { "Which expansion added Death Knights?", "Wrath of the Lich King", "The Burning Crusade", "Cataclysm", "Legion" },
    { "Which expansion added Demon Hunters?", "Legion", "The Burning Crusade", "Warlords of Draenor", "Battle for Azeroth" },
    { "Which expansion added worgen and goblins as races?", "Cataclysm", "Wrath of the Lich King", "Mists of Pandaria", "The Burning Crusade" },
    { "Which expansion took players to Draenor's past?", "Warlords of Draenor", "The Burning Crusade", "Legion", "Shadowlands" },
    { "Which expansion takes place in the afterlife?", "Shadowlands", "Legion", "Dragonflight", "Battle for Azeroth" },
    { "Which expansion takes place on the Dragon Isles?", "Dragonflight", "Cataclysm", "Wrath of the Lich King", "The War Within" },
    { "Which class casts Polymorph?", "Mage", "Priest", "Shaman", "Druid" },
    { "Which class uses Runic Power?", "Death Knight", "Demon Hunter", "Warrior", "Paladin" },
    { "Which class has Divine Shield, the bubble?", "Paladin", "Priest", "Monk", "Warrior" },
    { "What does a Shaman put on the ground?", "Totems", "Traps", "Runes", "Wards" },
    { "Which class tames beasts as pets?", "Hunter", "Warlock", "Shaman", "Druid" },
    { "What does a Ritual of Summoning bring?", "Another player", "A Doomguard", "A Voidwalker", "A Soulstone" },
    { "What does a Hearthstone do?", "Takes you back to your inn", "Brings you back to life", "Summons a mount", "Opens a portal for your group" },
    { "What colour are epic items?", "Purple", "Blue", "Orange", "Green" },
    { "What colour are rare items?", "Blue", "Green", "Purple", "Orange" },
    { "What colour are legendary items?", "Orange", "Purple", "Red", "Gold" },
    { "What colour are uncommon items?", "Green", "Blue", "White", "Grey" },
    { "What was the level cap in Classic?", "60", "70", "50", "80" },
    { "What was the level cap in The Burning Crusade?", "70", "60", "75", "80" },
    { "What was the level cap in Wrath of the Lich King?", "80", "70", "85", "90" },
    { "At what level could you ride your first mount in Classic?", "40", "30", "20", "60" },
    { "Which profession turns ore into bars?", "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" },
    { "Which profession makes cloth armour?", "Tailoring", "Leatherworking", "Enchanting", "Inscription" },
    { "Which profession came with The Burning Crusade?", "Jewelcrafting", "Inscription", "Archaeology", "Engineering" },
    { "Which profession came with Wrath of the Lich King?", "Inscription", "Jewelcrafting", "Archaeology", "Alchemy" },
    { "Which profession came with Cataclysm?", "Archaeology", "Fishing", "Cooking", "First Aid" },
    { "Which pandaren brewmaster appears in Warcraft III?", "Chen Stormstout", "Li Li Stormstout", "Taran Zhu", "Lorewalker Cho" },
    { "What kind of creature is Gazlowe?", "A goblin", "A gnome", "A dwarf", "A troll" },
    { "What do murlocs say?", "Mrglglglgl", "Kek kek", "Zug zug", "You no take candle!" },
}

-- (Drop any question whose answers aren't four different ones.)
do
    local out = {}
    for _, q in ipairs(QUESTIONS) do
        local ok = #q == 5
        for i = 2, 5 do
            for j = i + 1, 5 do if q[i] == q[j] then ok = false end end
        end
        if ok then table.insert(out, q) end
    end
    QUESTIONS = out
end

local GAME_ID = "trivia"
local TEX = "Interface\\AddOns\\HearthPhone\\Textures\\"
local COUNT = 10        -- questions a round
local TIME = 15         -- seconds a question
local REVEAL = 1.6      -- seconds the right answer shows before the next question
local RESEND = 3        -- seconds between resends to the friend
local MAX_TRIES = 40

-- ============================================================
-- Questions: seeded (the same on both phones), and the solo bag
-- ============================================================
local function Rng(seed)
    local s = (tonumber(seed) or 1) % 2147483646 + 1
    return function(n)
        s = (s * 16807) % 2147483647
        return s % n + 1
    end
end

-- Ten questions from the bank, each with its answers in a fixed order:
-- { text, answers = { 4 }, right = k, id = bank index }
local function Pick(ids, seed)
    local rand = Rng(seed)
    local out = {}
    for n, id in ipairs(ids) do
        local q = QUESTIONS[id]
        local order = { 2, 3, 4, 5 }
        for i = 4, 2, -1 do
            local j = rand(i)
            order[i], order[j] = order[j], order[i]
        end
        local item = { text = q[1], answers = {}, id = id }
        for k, i in ipairs(order) do
            item.answers[k] = q[i]
            if i == 2 then item.right = k end
        end
        out[n] = item
    end
    return out
end

-- The friend round: the seed alone decides which questions (both phones agree).
local function SeededIds(seed)
    local rand = Rng(seed)
    local all = {}
    for i = 1, #QUESTIONS do all[i] = i end
    for i = #all, 2, -1 do
        local j = rand(i)
        all[i], all[j] = all[j], all[i]
    end
    local ids = {}
    for i = 1, COUNT do ids[i] = all[i] end
    return ids
end

-- Solo: a bag of the questions not asked yet (kept between sessions).
local function SoloIds()
    local db = HearthPhoneDB or {}
    local bag = db.triviaBag
    if type(bag) ~= "table" then bag = {} end
    -- (drop ids the bank no longer has)
    local valid = {}
    for _, id in ipairs(bag) do
        if type(id) == "number" and QUESTIONS[id] then table.insert(valid, id) end
    end
    bag = valid
    local ids = {}
    while #ids < COUNT do
        if #bag == 0 then
            for i = 1, #QUESTIONS do
                local used = false
                for _, x in ipairs(ids) do if x == i then used = true end end
                if not used then table.insert(bag, i) end
            end
        end
        table.insert(ids, table.remove(bag, math.random(#bag)))
    end
    db.triviaBag = bag
    return ids
end

local function Points(t)
    local left = math.max(0, 1 - t / TIME)
    return 500 + math.floor(500 * left + 0.5)
end

-- ============================================================
-- State
-- ============================================================
local gameFrame, modeView, gameView
local titleFs, infoFs, timerBar, timerBg, questionFs, resultFs, statusFs, tallyFs
local answerBtns = {}
local newBtn, backBtn
local visible = false

local round                 -- { qs, qn, score, stage = "ask"|"reveal"|"done", askedAt, picked, revealAt, gained }
local pvp, opponent, host = false, nil, false
local gameNo = 0
local seed                  -- this friend round's seed (nil: waiting for the host's)
local theirs = { qn = 0, score = 0 }
local tally = { me = 0, them = 0, draw = 0 }
local sendSeed, sendProg     -- pending messages (resent until acked)
local counted = false        -- this friend round's result is in the tally

local Render, ShowSelectView -- (forward)

local function ShortName(name)
    local id = ns.SenderId(name)
    return id and ns.Display(id) or tostring(name)
end

local function TheirName() return ShortName(opponent or "?") end

local function Send(text)
    PhoneGameChallenge:SendGameData(text)
end

-- ============================================================
-- A round
-- ============================================================
local function Begin(ids, s)
    round = { qs = Pick(ids, s or math.random(1, 2000000000)), qn = 1, answered = 0, score = 0, stage = "ask",
        askedAt = GetTime() }
    Render()
end

local function SendProgress()
    if not (pvp and round) then return end
    sendProg = { game = gameNo, qn = round.answered, score = round.score, tries = 0 }
    Send("P:" .. sendProg.game .. ":" .. sendProg.qn .. ":" .. sendProg.score)
end

-- Both done (vs a friend): the result, once.
local function CheckFriendEnd()
    if not (pvp and round and round.stage == "done" and theirs.qn >= COUNT) or counted then return end
    counted = true
    if round.score > theirs.score then tally.me = tally.me + 1
    elseif round.score < theirs.score then tally.them = tally.them + 1
    else tally.draw = tally.draw + 1 end
end

local function Finish()
    round.stage = "done"
    if pvp then
        CheckFriendEnd()
    else
        local db = HearthPhoneDB
        round.newBest = db and round.score > (db.triviaBest or 0)
        if round.newBest then db.triviaBest = round.score end
    end
    Render()
end

-- k = the answer clicked (nil: the time ran out).
local function Answer(k)
    if not round or round.stage ~= "ask" then return end
    local q = round.qs[round.qn]
    round.picked = k
    round.gained = (k and k == q.right) and Points(GetTime() - round.askedAt) or 0
    round.score = round.score + round.gained
    round.stage = "reveal"
    round.revealAt = GetTime()
    round.answered = round.qn
    if pvp then SendProgress() end
    Render()
end

local function Next()
    if not round or round.stage ~= "reveal" then return end
    if round.qn >= COUNT then return Finish() end
    round.qn = round.qn + 1
    round.picked, round.gained = nil, nil
    round.stage = "ask"
    round.askedAt = GetTime()
    Render()
end

local function Tick()
    if not round then return end
    if round.stage == "ask" and GetTime() - round.askedAt >= TIME then
        Answer(nil)
    elseif round.stage == "reveal" and GetTime() - round.revealAt >= REVEAL then
        Next()
    end
end

local function StartSolo()
    if pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, host, sendSeed, sendProg = false, nil, false, nil, nil
    modeView:Hide()
    gameView:Show()
    Begin(SoloIds())
end

-- A friend round: the host picks the seed and sends it; the other waits for it.
local function FriendRound(g, s)
    gameNo, seed, counted = g, s, false
    theirs = { qn = 0, score = 0 }
    sendProg = nil
    if s then
        Begin(SeededIds(s), s)
    else
        round = nil
        Render()
    end
end

local function HostRound(g)
    local s = math.random(1, 2000000000)
    sendSeed = { game = g, seed = s, tries = 0 }
    Send("S:" .. g .. ":" .. s)
    FriendRound(g, s)
end

local function StartFriend(op, iGoFirst)
    if opponent ~= op or not pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, host = true, op, iGoFirst and true or false
    sendSeed, sendProg = nil, nil
    modeView:Hide()
    gameView:Show()
    if host then HostRound(1) else FriendRound(1, nil) end
end

-- New (after a round): solo starts at once; vs a friend the host deals.
local function NewRound()
    if not pvp then return Begin(SoloIds()) end
    if not (round and round.stage == "done") then return end
    if host then HostRound(gameNo + 1) else Send("NEW:" .. (gameNo + 1)) statusFs:SetText("|cffaaaaaaAsking " .. TheirName() .. " for a rematch...|r") end
end

-- Resend what wasn't confirmed (whispers can be lost).
C_Timer.NewTicker(RESEND, function()
    if not pvp then return end
    if sendSeed then
        sendSeed.tries = sendSeed.tries + 1
        if sendSeed.tries > MAX_TRIES then sendSeed = nil else Send("S:" .. sendSeed.game .. ":" .. sendSeed.seed) end
    end
    if sendProg then
        sendProg.tries = sendProg.tries + 1
        if sendProg.tries > MAX_TRIES then sendProg = nil
        else Send("P:" .. sendProg.game .. ":" .. sendProg.qn .. ":" .. sendProg.score) end
    end
end)

-- ============================================================
-- Messages from the friend (checked against the state)
-- ============================================================
local function OnData(sender, data)
    if not pvp or type(data) ~= "string" then return end
    local cmd, g, rest = data:match("^(%u+):(%d+):?(.*)$")
    g = tonumber(g)
    if not cmd or not g then return end
    if cmd == "NEW" then
        -- (the guest asks; the host deals the next round once this one is over)
        if host and g == gameNo + 1 and round and round.stage == "done" then HostRound(g) end
        return
    end
    if cmd == "S" then
        local s = tonumber(rest)
        if host or not s or s < 1 then return end
        if g == gameNo and seed == s then Send("A:" .. g .. ":S") return end -- (a resend: answer again)
        if (g == gameNo and not seed) or (g == gameNo + 1 and (not round or round.stage == "done")) then
            FriendRound(g, s)
            Send("A:" .. g .. ":S")
        end
        return
    end
    if g ~= gameNo then return end
    if cmd == "A" then
        if rest == "S" then
            if sendSeed and sendSeed.game == g then sendSeed = nil end
        elseif sendProg and tonumber(rest) == sendProg.qn then
            sendProg = nil
        end
    elseif cmd == "P" then
        local n, score = rest:match("^(%d+):(%d+)$")
        n, score = tonumber(n), tonumber(score)
        if not n or n < 1 or n > COUNT or score > n * 1000 then return end
        if n >= theirs.qn and score >= theirs.score then
            theirs = { qn = n, score = score }
        end
        Send("A:" .. g .. ":" .. n)
        CheckFriendEnd()
        Render()
    end
end

-- ============================================================
-- Drawing
-- ============================================================
local RIGHT, WRONG, PLAIN = { 0.15, 0.55, 0.2 }, { 0.6, 0.15, 0.12 }, { 0.17, 0.22, 0.34 }

Render = function()
    if not gameView then return end
    local db = HearthPhoneDB or {}
    tallyFs:SetText(pvp and format("|cff40c0ffTrivia|r  |cff88ccffYou %d|r - |cffff6644%d %s|r%s", tally.me, tally.them,
        TheirName(), tally.draw > 0 and format(" |cff888888(%d drawn)|r", tally.draw) or "")
        or ("|cff40c0ffTrivia|r  |cff888888Best: " .. (db.triviaBest or 0) .. "|r"))
    if not round then
        -- (vs a friend, before the host's seed arrives)
        infoFs:SetText("")
        questionFs:SetText("|cffaaaaaaWaiting for " .. TheirName() .. "...|r")
        resultFs:SetText("")
        for _, b in ipairs(answerBtns) do b:Hide() end
        timerBar:Hide() timerBg:Hide()
        statusFs:SetText("")
        newBtn:Hide()
        return
    end
    local them = pvp and format("   |cffff6644%s %d|r |cff888888(%d/%d)|r", TheirName(), theirs.score, theirs.qn, COUNT) or ""
    if round.stage == "done" then
        infoFs:SetText(format("|cff88ccffYou %d|r", round.score) .. them)
        questionFs:SetText("")
        for _, b in ipairs(answerBtns) do b:Hide() end
        timerBar:Hide() timerBg:Hide()
        local text
        if not pvp then
            text = format("|cffffd700%d points|r\n\n%s", round.score,
                round.newBest and "|cff40ff40New best score!|r" or ("|cffaaaaaaBest: " .. (db.triviaBest or 0) .. "|r"))
        elseif theirs.qn < COUNT then
            text = format("|cffffd700%d points|r\n\n|cffaaaaaaWaiting for %s (%d/%d)...|r", round.score, TheirName(), theirs.qn, COUNT)
        elseif round.score > theirs.score then
            text = format("|cff40ff40You win!|r\n\n%d to %d", round.score, theirs.score)
        elseif round.score < theirs.score then
            text = format("|cffff5050%s wins|r\n\n%d to %d", TheirName(), theirs.score, round.score)
        else
            text = format("|cffffd700A tie!|r\n\n%d each", round.score)
        end
        resultFs:SetText(text)
        statusFs:SetText("")
        newBtn:SetShown(not pvp or theirs.qn >= COUNT)
        return
    end
    resultFs:SetText("")
    newBtn:Hide()
    local q = round.qs[round.qn]
    infoFs:SetText(format("|cffffd700Question %d/%d|r   |cff88ccff%d|r", round.qn, COUNT, round.score) .. them)
    questionFs:SetText(q.text)
    for k, b in ipairs(answerBtns) do
        b:Show()
        b.label:SetText(q.answers[k])
        local c = PLAIN
        if round.stage == "reveal" then
            if k == q.right then c = RIGHT elseif k == round.picked then c = WRONG end
        end
        b.bg:SetColorTexture(c[1], c[2], c[3], 0.95)
    end
    timerBar:Show() timerBg:Show()
    if round.stage == "reveal" then
        statusFs:SetText(round.gained > 0 and ("|cff40ff40Right! +" .. round.gained .. "|r")
            or (round.picked and "|cffff5050Wrong|r" or "|cffff5050Time's up|r"))
    else
        statusFs:SetText("")
    end
end

-- The timer bar shrinks every frame (cheap: one texture).
local function DrawTimer()
    if not (round and round.stage == "ask" and timerBar:IsShown()) then return end
    local left = math.max(0, 1 - (GetTime() - round.askedAt) / TIME)
    timerBar:SetWidth(math.max(1, timerBg:GetWidth() * left))
    if left < 0.3 then timerBar:SetColorTexture(0.9, 0.3, 0.2, 1) else timerBar:SetColorTexture(0.3, 0.7, 1, 1) end
end

-- ============================================================
-- Friends list (challenge a friend), like Chess
-- ============================================================
local challengeRows, challengeScroll, challengeContent, challengeStatusFs = {}, nil, nil, nil
local searchText = ""
local pvpState = "idle"
local selectView, waitingView, incomingView

ShowSelectView = function()
    selectView:Show() waitingView:Hide() incomingView:Hide()
    pvpState = "idle"
end

local function ShowWaitingView(target)
    selectView:Hide() waitingView:Show() incomingView:Hide()
    pvpState = "waiting"
    waitingView.name:SetText("|cffffffff" .. ShortName(target or "?") .. "|r")
    waitingView.sub:SetText("|cffaaaaaaChallenging...|r")
end

local function ShowIncomingView(from, gameName)
    selectView:Hide() waitingView:Hide() incomingView:Show()
    pvpState = "incoming"
    incomingView.name:SetText("|cffffffff" .. from .. "|r")
    incomingView.sub:SetText("|cff44ff44wants to play " .. gameName .. "|r")
end

local function ShowModeView()
    if pvp and PhoneGameChallenge:GetState() == "active" then PhoneGameChallenge:Forfeit() end
    pvp, opponent, sendSeed, sendProg, round = false, nil, nil, nil, nil
    gameView:Hide()
    modeView:Show()
    ShowSelectView()
end

local function RefreshChallengeList()
    if not challengeContent then return end
    local rows = PhoneFriends:RenderList({
        pool = challengeRows, contentFrame = challengeContent, scrollFrame = challengeScroll,
        searchText = searchText, onlineOnly = true, rowOpts = { actionLabel = "Play" },
        onClick = function(_, target)
            if PhoneGameChallenge:GetState() ~= "idle" then return end
            if PhoneGameChallenge:Challenge(target, GAME_ID) then ShowWaitingView(target) end
        end,
    })
    if rows == 0 then
        challengeStatusFs:SetText("|cff666666No online friends found.\nBoth players need HearthPhone.|r")
    elseif pvpState == "idle" then
        challengeStatusFs:SetText("")
    end
end

local function BackToSelectSoon(text)
    waitingView.sub:SetText(text)
    C_Timer.After(1.5, function() if pvpState == "waiting" then ShowSelectView() end end)
end

local function Register()
    PhoneGameChallenge:RegisterGame({
        id = GAME_ID,
        name = "Trivia",
        onStart = StartFriend,
        onData = OnData,
        onEnd = function(reason)
            if reason == "forfeit" then
                if pvp then
                    sendSeed, sendProg = nil, nil
                    if round and round.stage ~= "done" or theirs.qn < COUNT then
                        statusFs:SetText("|cffff8800" .. TheirName() .. " left.|r")
                    end
                end
            elseif reason == "decline" then BackToSelectSoon("|cffff4444Declined|r")
            elseif reason == "busy" then BackToSelectSoon("|cffff8800Busy|r")
            elseif reason == "timeout" then BackToSelectSoon("|cffff4444No response|r")
            end
        end,
        onIncoming = function(from, gameName)
            ShowIncomingView(from, gameName)
            if PhoneTriviaGame.ForceShow then PhoneTriviaGame.ForceShow(from, gameName) end
        end,
        onResponse = function() end,
        onSessionEnd = function() ShowSelectView() end,
    })
end

-- ============================================================
-- Init
-- ============================================================
local function Font(fs, size, flags)
    local f = fs:GetFont()
    if f then fs:SetFont(f, size, flags or "") end
end

local function Text(parent, size, flags)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    Font(fs, size, flags)
    return fs
end

local function Button(parent, w, h, r, g, b, label, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(r, g, b, 0.95)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    btn.label = Text(btn, size or 9, "OUTLINE")
    btn.label:SetPoint("CENTER")
    btn.label:SetText("|cffffffff" .. label .. "|r")
    return btn
end

local function CallScreen(parent, title)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()
    local bg = v:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    local t = Text(v, 10, "OUTLINE")
    t:SetPoint("TOP", 0, -6)
    t:SetText("|cff40c0ff" .. title .. "|r")
    local icon = v:CreateTexture(nil, "ARTWORK")
    icon:SetSize(50, 50)
    icon:SetPoint("TOP", 0, -40)
    icon:SetTexture(TEX .. "IconTrivia")
    v.name = Text(v, 12, "OUTLINE")
    v.name:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    v.sub = Text(v, 9)
    v.sub:SetPoint("TOP", v.name, "BOTTOM", 0, -4)
    return v
end

function PhoneTriviaGame:Init(parent)
    if gameFrame then return end
    gameFrame = parent
    Register()
    local W = (parent:GetWidth() or 0) > 0 and parent:GetWidth() or 189

    -- ===== Mode view: solo, or a friend =====
    modeView = CreateFrame("Frame", nil, parent)
    modeView:SetAllPoints()
    selectView = CreateFrame("Frame", nil, modeView)
    selectView:SetAllPoints()
    local title = Text(selectView, 10, "OUTLINE")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cff40c0ffTrivia|r")
    local help = ns.HelpButton(modeView, "How to play Trivia", {
        { "Answer", "Click one of the four" },
        { "Questions", "10 a round, 15 seconds each" },
        { "Points", "500 to 1000, more the quicker" },
    }, "Solo keeps your best score. Against a friend you both get the same ten questions and see each other's score as you go.")
    help:SetPoint("TOPRIGHT", selectView, "TOPRIGHT", -4, -2)
    local solo = Button(selectView, 120, 28, 0.15, 0.25, 0.45, "Play Solo", 10)
    solo:SetPoint("TOP", 0, -24)
    solo:SetScript("OnClick", StartSolo)
    local header = Text(selectView, 9, "OUTLINE")
    header:SetPoint("TOP", solo, "BOTTOM", 0, -12)
    header:SetText("|cff44cc44Play vs Friend|r")
    local search = PhoneFriends:CreateSearchBar(selectView, nil, nil, 0, 0, function(text)
        searchText = text or ""
        RefreshChallengeList()
    end)
    search:ClearAllPoints()
    search:SetPoint("LEFT", selectView, "LEFT", 4, 0)
    search:SetPoint("RIGHT", selectView, "RIGHT", -4, 0)
    search:SetPoint("TOP", header, "BOTTOM", 0, -4)
    challengeScroll = CreateFrame("ScrollFrame", nil, selectView)
    challengeScroll:SetPoint("TOP", search, "BOTTOM", 0, -2)
    challengeScroll:SetPoint("LEFT", 2, 0)
    challengeScroll:SetPoint("RIGHT", -2, 0)
    challengeScroll:SetPoint("BOTTOM", 0, 4)
    challengeContent = CreateFrame("Frame", nil, challengeScroll)
    challengeContent:SetSize(1, 1)
    challengeScroll:SetScrollChild(challengeContent)
    challengeScroll:EnableMouseWheel(true)
    challengeScroll:SetScript("OnMouseWheel", function(self, delta)
        local maxS = math.max(0, challengeContent:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 25)))
    end)
    challengeStatusFs = Text(selectView, 8)
    challengeStatusFs:SetPoint("TOP", search, "BOTTOM", 0, -20)

    waitingView = CallScreen(modeView, "Trivia")
    local cancel = Button(waitingView, 60, 24, 0.55, 0.10, 0.10, "Cancel", 10)
    cancel:SetPoint("BOTTOM", 0, 30)
    cancel:SetScript("OnClick", function()
        PhoneGameChallenge:CancelChallenge()
        ShowSelectView()
    end)

    incomingView = CallScreen(modeView, "Game Challenge!")
    local accept = Button(incomingView, 55, 24, 0.10, 0.50, 0.10, "Accept", 10)
    accept:SetPoint("BOTTOMRIGHT", incomingView, "BOTTOM", -4, 30)
    accept:SetScript("OnClick", function() PhoneGameChallenge:AcceptChallenge() end)
    local decline = Button(incomingView, 55, 24, 0.55, 0.10, 0.10, "Decline", 10)
    decline:SetPoint("BOTTOMLEFT", incomingView, "BOTTOM", 4, 30)
    decline:SetScript("OnClick", function()
        PhoneGameChallenge:DeclineChallenge()
        ShowSelectView()
    end)

    -- ===== Game view =====
    gameView = CreateFrame("Frame", nil, parent)
    gameView:SetAllPoints()
    gameView:Hide()
    titleFs = Text(gameView, 10, "OUTLINE")
    titleFs:SetPoint("TOP", 0, -2)
    titleFs:SetText("|cff40c0ffTrivia|r")
    tallyFs = titleFs -- (the title line: the score line vs a friend, the best score solo)
    infoFs = Text(gameView, 8)
    infoFs:SetPoint("TOP", 0, -15)
    infoFs:SetWidth(W - 8)

    timerBg = gameView:CreateTexture(nil, "BACKGROUND")
    timerBg:SetPoint("TOPLEFT", 6, -27)
    timerBg:SetPoint("TOPRIGHT", -6, -27)
    timerBg:SetHeight(4)
    timerBg:SetColorTexture(0.2, 0.2, 0.25, 1)
    timerBar = gameView:CreateTexture(nil, "ARTWORK")
    timerBar:SetPoint("TOPLEFT", timerBg, "TOPLEFT")
    timerBar:SetHeight(4)
    timerBar:SetWidth(W - 12)
    timerBar:SetColorTexture(0.3, 0.7, 1, 1)

    questionFs = Text(gameView, 10)
    questionFs:SetPoint("TOP", 0, -36)
    questionFs:SetWidth(W - 14)
    questionFs:SetHeight(72)
    questionFs:SetJustifyV("MIDDLE")
    questionFs:SetTextColor(1, 1, 1)
    if questionFs.SetWordWrap then questionFs:SetWordWrap(true) end

    resultFs = Text(gameView, 12, "OUTLINE")
    resultFs:SetPoint("CENTER", 0, 20)
    resultFs:SetWidth(W - 14)

    for k = 1, 4 do
        local b = Button(gameView, W - 14, 28, PLAIN[1], PLAIN[2], PLAIN[3], "", 9)
        b:SetPoint("TOP", 0, -112 - (k - 1) * 31)
        b.label:SetWidth(W - 22)
        if b.label.SetWordWrap then b.label:SetWordWrap(true) end
        b:SetScript("OnClick", function() Answer(k) end)
        b:Hide()
        answerBtns[k] = b
    end

    statusFs = Text(gameView, 9, "OUTLINE")
    statusFs:SetPoint("BOTTOM", 0, 28)

    newBtn = Button(gameView, 60, 18, 0.2, 0.35, 0.5, "New", 8)
    newBtn:SetPoint("BOTTOMRIGHT", gameView, "BOTTOM", -6, 6)
    newBtn:SetScript("OnClick", NewRound)
    backBtn = Button(gameView, 60, 18, 0.4, 0.2, 0.2, "Back", 8)
    backBtn:SetPoint("BOTTOMLEFT", gameView, "BOTTOM", 6, 6)
    backBtn:SetScript("OnClick", ShowModeView)

    gameView:SetScript("OnUpdate", function()
        Tick()
        DrawTimer()
    end)

    ShowModeView()
end

function PhoneTriviaGame:OnShow()
    visible = true
    if modeView and modeView:IsShown() then
        if PhonePresence then PhonePresence:PingFriends() end
        RefreshChallengeList()
        C_Timer.After(1.5, function()
            if visible and modeView and modeView:IsShown() then RefreshChallengeList() end
        end)
    end
end

function PhoneTriviaGame:OnHide()
    visible = false
end

-- (for the tests)
PhoneTriviaGame._test = {
    QUESTIONS = QUESTIONS, COUNT = COUNT, TIME = TIME, REVEAL = REVEAL,
    Pick = Pick, SeededIds = SeededIds, SoloIds = SoloIds, Points = Points,
    Solo = StartSolo, Friend = StartFriend, Answer = Answer, Tick = Tick, Next = Next, New = NewRound,
    Data = OnData, Back = function() ShowModeView() end,
    state = function() return { round = round, pvp = pvp, host = host, gameNo = gameNo, seed = seed, theirs = theirs,
        tally = tally, sendSeed = sendSeed, sendProg = sendProg } end,
    question = function() return questionFs:GetText() end,
    answerLabel = function(k) return answerBtns[k].label:GetText() end,
}
