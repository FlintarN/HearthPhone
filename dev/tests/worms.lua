-- Worms: the engine, a game against the computer, a friend game (messages,
-- checks, both phones agreeing).
local G = PhoneWormsGame._test
local WM = G.WM
local page = CreateFrame("Frame", nil, UIParent)
page:SetSize(189, 273)
PhoneWormsGame:Init(page)
PhoneWormsGame:OnShow()
local sent = {}
local origSend = PhoneGameChallenge.SendGameData
PhoneGameChallenge.SendGameData = function(_, d) table.insert(sent, d) end

-- The engine: the same seed makes the same island.
local a, b = WM.New({ seed = 4242, teams = 2 }), WM.New({ seed = 4242, teams = 2 })
local same = #a.heights == #b.heights and #a.worms == 4
for c = 1, #a.heights do if a.heights[c] ~= b.heights[c] then same = false end end
for i = 1, 4 do if a.worms[i].x ~= b.worms[i].x then same = false end end
check(same, "the same seed makes the same island and worms")
local dig = a.heights[50]
WM.Explode(a, 99, dig)
check(a.heights[50] < dig, "a blast digs a crater")

-- A wide island (it scrolls); each team on its own half; worms on land.
check(WM.W >= 500 and WM.W * 0.72 > 2 * 180, "the island is over two screens wide")
local halves, onLand = true, true
for seed = 1, 30 do
    local s = WM.New({ seed = seed * 7919, teams = 2 })
    local side = {}
    for _, w in ipairs(s.worms) do
        local h = w.x < WM.W / 2 and "L" or "R"
        if side[w.team] and side[w.team] ~= h then halves = false end
        side[w.team] = h
        if w.y <= 2 or w.x < 20 or w.x > WM.W - 20 then onLand = false end
    end
    if side[1] == side[2] then halves = false end
end
check(halves, "each team starts on its own half of the island")
check(onLand, "every worm starts on land, away from the ends")

-- A smaller blast for the bigger island: a direct hit takes 40, a worm
-- three blasts away is untouched, and nobody is thrown far.
local b2 = WM.New({ seed = 77, teams = 2 })
local t1, far = b2.worms[1], b2.worms[2]
local farX = far.x
WM.Explode(b2, t1.x, t1.y + 5)
check(t1.hp == 60, "a direct hit takes 40 (" .. t1.hp .. ")")
check(math.abs(far.x - t1.x) < WM.RADIUS * 3 or (far.hp == 100 and far.x == farX), "a blast leaves far worms alone")

-- The computer still finds its targets across the wider island.
local close, tries = 0, 0
for seed = 1, 8 do
    local s = WM.New({ seed = seed * 104729, teams = 2 })
    local me = s.worms[1]
    local angle, power, weapon = WM.Aim(s, me, s.wind)
    local f = WM.Fly(s, me, angle, power, weapon, s.wind, me)
    local d = math.huge
    for _, e in ipairs(s.worms) do
        if e.team ~= me.team then d = math.min(d, math.sqrt((e.x - f.x) ^ 2 + (e.y + 5 - f.y) ^ 2)) end
    end
    tries = tries + 1
    if not f.water and d < WM.RADIUS then close = close + 1 end
end
check(close >= 6, "the computer's best shot lands on an enemy across the island (" .. close .. "/" .. tries .. ")")

-- Against the computer: I start the first game.
G.SetLevel("hard")
G.Computer()
check(G.MyTurn() and G.state().turnTeam == 1, "against the computer, I start the first game")
-- The camera: on my worm at the start, Q/E look around, a shot follows the flight.
G.Loop(0.05)
local function CamOn(x) -- (the worm in the middle of the screen, or the camera at an end)
    local cam, want = G.state().cam, math.max(0, math.min(WM.W * 0.72 - 180, x * 0.72 - 90))
    return cam and math.abs(cam - want) < 2
end
local myW = G.state().st.worms[G.state().turnWorm]
check(CamOn(myW.x), "the camera starts on my worm")
local before = G.state().cam
G.Key(before < 100 and "E" or "Q")
for _ = 1, 10 do G.Loop(0.05) end
G.KeyUp(before < 100 and "E" or "Q")
check(math.abs(G.state().cam - before) > 30 and G.state().free, "Q/E look around")
G.Key("RIGHT")
for _ = 1, 4 do G.Loop(0.05) end
G.KeyUp("RIGHT")
for _ = 1, 30 do G.Loop(0.05) end
check(not G.state().free and CamOn(G.state().aim.x), "walking brings the camera back to my worm")
G.SetAim(60, 0.5, "bazooka")
G.Fire()
check(G.state().shotNo == 1 and G.state().busy and G.state().turnTeam == 2, "firing: the shot flies, then it's the computer's turn")
check(not G.MyTurn(), "no aiming while a shot flies")
G.Fire()
check(G.state().shotNo == 1, "only one shot a turn")
-- It lands first, then the blast: the island shown changes only at the blast.
local phases, guard2 = {}, 0
local camLo, camHi = math.huge, -math.huge
while G.state().phase ~= "blast" and guard2 < 400 do
    guard2 = guard2 + 1
    G.Loop(0.05)
    local ph = G.state().phase
    if ph and phases[#phases] ~= ph then table.insert(phases, ph) end
    if ph == "impact" then
        check(G.state().shown ~= nil and G.state().busy and not G.MyTurn(), "at the impact: the old island still shows, nothing else starts")
    end
    camLo, camHi = math.min(camLo, G.state().cam), math.max(camHi, G.state().cam)
end
check(table.concat(phases, ",") == "flight,impact,blast", "a rocket flies, lands, then blows up (" .. table.concat(phases, ",") .. ")")
check(G.state().shown == nil, "the blast shows the new island")
check(camHi - camLo > 20, "the camera follows the shot (" .. math.floor(camLo) .. " to " .. math.floor(camHi) .. ")")
G.Skip()
Advance(1)
G.Skip()
check(G.state().shotNo == 2 and G.state().turnTeam == 1, "the computer fires back")
-- A grenade has its fuse for a delay: no landing beat, it blows up at once.
if G.MyTurn() then
    G.SetAim(60, 0.5, "grenade")
    G.Fire()
    phases, guard2 = {}, 0
    while G.state().phase ~= "blast" and guard2 < 400 do
        guard2 = guard2 + 1
        G.Loop(0.05)
        local ph = G.state().phase
        if ph and phases[#phases] ~= ph then table.insert(phases, ph) end
    end
    check(table.concat(phases, ",") == "flight,blast", "a grenade flies, then blows up (" .. table.concat(phases, ",") .. ")")
    G.Skip()
end
-- Play it out: my worms aim like the computer's.
local guard = 0
while not G.state().over and guard < 80 do
    guard = guard + 1
    if G.MyTurn() then
        local st = G.state().st
        local angle, power, weapon = WM.Aim(st, st.worms[G.state().turnWorm], st.wind)
        G.SetAim(angle, power, weapon)
        G.Fire()
    end
    G.Skip()
    Advance(1)
    G.Skip()
end
local t = G.state().tally
check(G.state().over and t.me + t.them + t.draw == 1, "a game against the computer ends with a result (" .. tostring(G.state().result) .. ", " .. G.state().shotNo .. " shots)")
local themBefore = t.them
G.New()
check(G.state().turnTeam == 2 and not G.state().over, "the next game: the computer starts")
G.Resign()
check(G.state().over and G.state().tally.them == themBefore + 1, "resigning counts for the computer")

-- A friend game: I challenged, so I'm the leader (team 1, my island).
wipe(sent)
G.Friend("Bram-Silvermoon", true)
local seed = tonumber((sent[1] or ""):match("^SEED:1:(%d+)$") or "")
check(seed ~= nil and G.state().lead and G.state().myTeam == 1, "the leader sends the island's seed")
check(G.MyTurn(), "the leader starts the first game")
local log = {}
local h0 = G.Hash()
G.SetAim(50, 0.55, "bazooka")
G.Fire()
local mine = sent[#sent]
local n, hash, text = mine:match("^S:1:(%d+):(%d+):(.+)$")
check(n == "1" and tonumber(hash) == h0 and text ~= nil, "my shot goes out with a fingerprint of the game before it")
table.insert(log, { team = 1, text = text, hash = h0 })
check(G.state().pending.s1 ~= nil, "my shot waits for their answer")
G.Data("Bram-Silvermoon", "A:1:s1")
check(G.state().pending.s1 == nil, "their answer clears it")
G.Skip()
-- Their shots: checked before they count.
local st = G.state().st
local w = st.worms[G.state().turnWorm]
local theirs = G.Format(w.x, 130, 0.5, "grenade")
G.Data("Bram-Silvermoon", "S:1:3:" .. G.Hash() .. ":" .. theirs)
check(G.state().shotNo == 1, "a shot out of order is ignored")
G.Data("Bram-Silvermoon", "S:1:2:" .. G.Hash() .. ":" .. G.Format(w.x, 130, 5, "grenade"))
check(G.state().shotNo == 1, "a shot with an impossible power is ignored")
wipe(sent)
local h1 = G.Hash()
G.Data("Bram-Silvermoon", "S:1:2:" .. h1 .. ":" .. theirs)
check(G.state().shotNo == 2 and sent[1] == "A:1:s2", "their shot counts and is confirmed")
table.insert(log, { team = 2, text = theirs, hash = h1 })
wipe(sent)
G.Data("Bram-Silvermoon", "S:1:2:" .. h1 .. ":" .. theirs)
check(G.state().shotNo == 2 and sent[1] == "A:1:s2", "a resent shot is confirmed again, not played twice")
G.Skip()
-- A few more shots each way.
for _ = 1, 3 do
    if G.state().over then break end
    st = G.state().st
    local hb = G.Hash()
    G.SetAim(40, 0.6, "bazooka")
    G.Fire()
    local _, _, tx = sent[#sent]:match("^S:1:(%d+):(%d+):(.+)$")
    table.insert(log, { team = 1, text = tx, hash = hb })
    G.Skip()
    if G.state().over then break end
    st = G.state().st
    w = st.worms[G.state().turnWorm]
    local tt = G.Format(w.x, 140, 0.7, "bazooka")
    local hh = G.Hash()
    G.Data("Bram-Silvermoon", "S:1:" .. (G.state().shotNo + 1) .. ":" .. hh .. ":" .. tt)
    table.insert(log, { team = 2, text = tt, hash = hh })
    G.Skip()
end
local leadHash = G.Hash()
-- A wrong fingerprint: the phones don't agree.
if not G.state().over then
    st = G.state().st
    w = st.worms[G.state().turnWorm]
    if G.state().turnTeam == 2 then
        G.Data("Bram-Silvermoon", "S:1:" .. (G.state().shotNo + 1) .. ":1:" .. G.Format(w.x, 120, 0.5, "bazooka"))
        check(G.state().over and G.state().result:find("sync"), "a wrong fingerprint ends the game with no winner")
    end
end

-- The other phone: the same seed and the same shots give the same game.
G.Friend("Flint-ArgentDawn", false)
check(G.state().waitingSeed and not G.MyTurn(), "the other phone waits for the island")
wipe(sent)
G.Data("Flint-ArgentDawn", "SEED:1:" .. seed)
check(not G.state().waitingSeed and sent[1] == "A:1:seed1" and G.state().myTeam == 2, "the island arrives and is confirmed")
local agree = true
for i, e in ipairs(log) do
    if G.Hash() ~= e.hash then agree = false end
    if e.team == 1 then
        G.Data("Flint-ArgentDawn", "S:1:" .. i .. ":" .. e.hash .. ":" .. e.text)
    else
        G.Apply(e.text) -- (my own shot, as I'd fire it)
    end
    G.Skip()
end
check(agree and G.Hash() == leadHash and not (G.state().result or ""):find("sync"), "both phones agree shot after shot")
-- Rematch: the leader makes the next island too.
G.Resign()
wipe(sent)
G.Data("Flint-ArgentDawn", "SEED:2:777")
check(G.state().gameNo == 2 and not G.state().waitingSeed and G.state().turnTeam == 2, "the rematch island arrives; the other team starts game 2")
G.Data("Flint-ArgentDawn", "RESIGN:2")
check(G.state().over and G.state().result:find("resigned"), "they resign: I win")

PhoneGameChallenge.SendGameData = origSend
PhoneWormsGame:OnHide()
