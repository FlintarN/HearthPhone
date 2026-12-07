-- Bomberman with a friend: lockstep over whispers (run on Flint by dev/run.mjs).
local G = PhoneBombermanGame._test
local BM, NET = G.BM, G.NET
if not PhoneBombermanGame.keyFrame then
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneBombermanGame:Init(page)
end
local FRIEND = "Bram-Silvermoon"
local sentGame = {}
local origSend = PhoneGameChallenge.SendGameData
PhoneGameChallenge.SendGameData = function(_, d) table.insert(sentGame, d) end
for i = #OUTBOX, 1, -1 do OUTBOX[i] = nil end
local function Packets()
  local out = {}
  for _, m in ipairs(OUTBOX) do if m[1] == "addon" and NET.IS_PREFIX[m[2]] then out[#out + 1] = m end end
  return out
end
local function Run(sec)
  for _ = 1, math.floor(sec / 0.05 + 0.5) do Advance(0.05) G.Loop(0.05) end
end
local function N() return G.state().net end
local function Feed(from, cmds, ack, ht, hash)
  local n = N()
  G.Packet(table.concat({ n.g, from, ack or n.closed, ht or 0, hash or "", cmds }, ":"))
end
local function Apply(st, seat, e)
  if not e or e == "" then return end
  local d = e:match("^[UDLRS]")
  if d then BM.Command(st, seat, { type = "dir", d = d == "S" and "" or d }) end
  if e:find("B", 1, true) then BM.Command(st, seat, { type = "bomb" }) end
end

-- The challenger starts the round
HearthPhoneDB.bmPvpCpus = 1
G.Friend(FRIEND, true)
local s = G.state()
check(s.pvp and s.pvp.host and s.mySeat == 1 and s.net and s.net.g == 1, "the challenger starts round 1 in the top-left seat")
local g, seed, cpus = (sentGame[#sentGame] or ""):match("^START:(%d+):(%d+):(%d)$")
check(g == "1" and seed and cpus == "1", "START carries the round, the seed and the computers")
check(#s.st.players == 3 and s.st.cpus[3] and not s.st.cpus[2], "two players and one computer")

-- Alone, only the first DELAY turns can run; my commands go out by whisper
G.Key("DOWN")
Run(2)
check(N().ran == NET.DELAY, "without the friend's commands only the first turns run (" .. N().ran .. ")")
local p = Packets()
check(#p >= 1 and p[1][4] == "WHISPER" and p[1][5] == FRIEND, "commands go by whisper to the friend")
check(N().mine[NET.DELAY + 1] == "D", "a key pressed now plays DELAY turns later")
check(G.state().msg and G.state().msg:find("Waiting for Bram"), "waiting for the friend shows")
local before = #Packets()
Run(1.2)
check(#Packets() > before, "unconfirmed commands are sent again")
local _, from1 = (p[#p][3]):match("^(%d+):(%d+):")
check(tonumber(from1) == NET.DELAY + 1, "a packet starts at the first turn they haven't confirmed")

-- Their commands arrive: the game runs, the same as a second copy of it
local plan = { "L", "", "", "B", "", "", "", "", "", "" }
for i = 1, #plan, 2 do
  Feed(NET.DELAY + i, plan[i] .. "," .. plan[i + 1])
  Run(0.5)
end
local n = N()
check(n.ran == NET.DELAY + 10, "their turns let the game run on (" .. n.ran .. ")")
check(n.theirAck == n.closed or n.theirAck <= n.closed, "acks are kept")
local ref = BM.New({ seed = tonumber(seed), seats = 3, cpus = { [3] = true } })
local same = true
for k = 1, n.ran do
  Apply(ref, 1, n.mine[k])
  Apply(ref, 2, n.theirs[k])
  for _ = 1, NET.PER do BM.Step(ref) end
  if G.Hash(BM.Hash(ref)) ~= n.hashes[k] then same = false end
end
check(same, "both phones' games are the same, turn by turn")

-- Bad packets change nothing
local have = n.have
G.Packet((n.g + 1) .. ":" .. (have + 1) .. ":0:0::R")
check(N().have == have, "another round's packet is ignored")
G.Packet(n.g .. ":" .. (have + 1) .. ":0:0::X")
check(N().have == have, "an unknown command is ignored")
G.Packet(n.g .. ":" .. (n.ran + 30) .. ":0:0::R")
check(N().have == have, "turns too far ahead are ignored")
G.Packet(n.g .. ":" .. (have + 1) .. ":" .. (n.closed + 5) .. ":0::R")
check(N().have == have, "an ack for turns I never sent is ignored")
G.Packet(n.g .. ":" .. (have + 3) .. ":0:0::R")
check(N().have == have, "a gap waits for the missing turns")
Feed(have + 1, "R,R")
check(N().have == have + 2, "in order, they count")

-- The send limit: a long round stays within WoW's limit on every prefix
SENDS_REFUSED = 0
for _ = 1, 40 do
  n = N()
  if not n then break end
  Feed(n.have + 1, ",,,,")
  Run(1)
end
check((SENDS_REFUSED or 0) == 0 and G.state().running, "40 s of play: no whisper refused by the send limit")

-- A wrong fingerprint ends the round
n = N()
Feed(n.have + 1, "", n.closed, n.hashTurn, "abc")
check(not G.state().running and G.state().msg:find("Out of sync"), "a different game on their phone: out of sync, no winner")

-- Rematch: the friend asks, the challenger starts round 2
G.Data(FRIEND, "NEW:2")
check(G.state().net and G.state().net.g == 2 and G.state().running, "the friend's rematch starts round 2")
check((sentGame[#sentGame] or ""):match("^START:2:"), "and tells the friend")

-- A friend gone quiet ends it
Run(NET.QUIET + 1)
check(not G.state().running and G.state().msg:find("went quiet"), "a friend quiet for 15 s ends the round")

-- A last bomber standing: the tally
G.Data(FRIEND, "NEW:3")
n = N()
G.state().st.players[2].alive = false
G.state().st.players[3].alive = false
Feed(n.have + 1, ",,,,")
Run(1)
check(G.state().over and G.state().tally.me == 1, "winning a round counts for me against this friend")

-- The friend leaves mid-round: a win
G.Data(FRIEND, "NEW:4")
G.End("forfeit")
check(not G.state().running and G.state().tally.me == 2 and G.state().msg:find("left"), "a friend leaving mid-round is a win")

-- The friend's side: rounds come from the challenger
G.Friend(FRIEND, false)
check(not G.state().running and G.state().msg:find("Waiting for Bram"), "the friend waits for the first round")
G.Data(FRIEND, "START:1:99999:5")
check(not G.state().running, "a START with too many computers is ignored")
G.Data(FRIEND, "START:1:12345:0")
s = G.state()
check(s.running and s.mySeat == 2 and #s.st.players == 2, "START: playing in the second seat, no computers")
local st1 = s.st
G.Data(FRIEND, "START:1:12345:0")
check(G.state().st == st1, "a resent START doesn't restart the round")
G.Key("RIGHT")
Run(0.3)
local found = false
for k, e in pairs(N().mine) do if e == "R" then found = true end end
check(found, "my keys become commands on the friend's side too")
G.Key("P")
check(not G.state().paused, "a friend's round can't be paused")

-- Back to the menu ends the friend game
G.Mode()
check(G.state().pvp == nil and not G.state().running, "Back leaves the friend game")
PhoneGameChallenge.SendGameData = origSend
