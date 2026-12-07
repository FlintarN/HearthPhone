-- Pinball: the physics and the game (run on Flint by dev/run.mjs).
local T = PhonePinballGame._test
local page = CreateFrame("Frame", nil, UIParent)
page:SetSize(189, 273)
PhonePinballGame:Init(page)
local S, P = T.S, T.P

-- Opening the app: a ready screen (not "Paused"); any game key starts
check(S.waiting and not S.paused, "the app opens on the ready screen, not paused")
PhonePinballGame:OnShow()
PhonePinballGame:OnHide()
check(S.waiting and not S.paused, "leaving and coming back to the ready screen doesn't pause it")
local y0 = S.ball.y
T.Loop(0.5)
check(S.ball.y == y0, "nothing moves on the ready screen")
T.Key("LEFT")
check(not S.waiting and not S.paused, "a flipper key starts")
T.KeyUp("LEFT")
-- A paused game goes on with a game key, not only P
PhonePinballGame:OnHide()
check(S.paused, "leaving a game under way pauses it")
T.Key("SPACE")
check(not S.paused and not S.pulling, "Space goes on (and doesn't pull the plunger at the same time)")
T.Key("P")
check(S.paused, "P pauses")
T.Key("RIGHT")
check(not S.paused, "a flipper key goes on")
T.KeyUp("RIGHT")

-- A ball trapped between two bumpers (one above the other) gets out
T.New()
local saved = P.bumpers
P.bumpers = { { x = 83, y = 100, r = 10, flash = 0 }, { x = 83, y = 135, r = 10, flash = 0 } }
T.Place(83, 117.5, 0, 0)
local escaped, t = false, 0
for i = 1, 240 * 6 do
    T.Step()
    if math.abs(S.ball.x - 83) > 25 or S.ball.y < 70 then escaped, t = true, i / 240 break end
end
P.bumpers = saved
check(escaped, "a ball trapped between two bumpers gets out (" .. string.format("%.1f", t) .. " s)")
check(S.dampUntil > 0, "the loop was noticed and the kicks damped")
-- Kicks in a row lose strength
T.New()
S.kicks = {}
local f = {}
local saved2 = P.bumpers
P.bumpers = { { x = 83, y = 100, r = 10, flash = 0 } }
for i = 1, 8 do
    T.Place(83, 100 + 13.5, 0, -50)
    S.time = S.time + 0.1
    T.Step()
    f[i] = S.ball.vy
end
P.bumpers = saved2
check(f[1] > 300 and f[8] < f[1] * 0.6, "repeated kicks get weaker (" .. math.floor(f[1]) .. " -> " .. math.floor(f[8]) .. ")")

-- A ball dropped on a flipper, flipped: it goes up fast
T.New()
T.Place(58, 45, 0, 0)
T.Run(40) -- (lands on the resting left flipper)
check(S.ball.y > 20 and S.ball.y < 45, "a dropped ball lands on the flipper (y " .. string.format("%.1f", S.ball.y) .. ")")
P.flippers[1].held = true
local top = S.ball.vy
for _ = 1, 30 do T.Step() if S.ball.vy > top then top = S.ball.vy end end
P.flippers[1].held = false
check(top > 300, "the flipper sends it up (vy " .. math.floor(top) .. ")")

-- A very fast ball never goes through a wall
T.New()
T.Place(30, 150, -2000, 0)
local minX = 99
for _ = 1, 60 do T.Step() if S.ball.x < minX then minX = S.ball.x end end
check(minX >= 0, "a fast ball stays inside the left wall (min x " .. string.format("%.1f", minX) .. ")")
T.Place(83, 200, 0, 2000)
local maxY = 0
for _ = 1, 60 do T.Step() if S.ball.y > maxY then maxY = S.ball.y end end
check(maxY <= 252, "and under the top (max y " .. string.format("%.1f", maxY) .. ")")

-- A bumper kicks and scores
T.New()
local bm = P.bumpers[3]
T.Place(bm.x, bm.y + 30, 0, -60)
local score = S.score
local best = 0
for _ = 1, 120 do
    T.Step()
    local sp = math.sqrt(S.ball.vx ^ 2 + S.ball.vy ^ 2)
    if S.score > score and sp > best then best = sp end
end
check(S.score >= score + 100 and best >= 300, "a bumper kicks the ball away and scores (speed " .. math.floor(best) .. ")")

-- The plunger: hold, let go, the ball goes up the lane and into the table
T.New()
check(S.state == "ready" and S.ball.x > T.LANE_X, "a new ball waits in the lane")
T.Key("SPACE")
for _ = 1, 240 do T.Step() end
check(S.power > 0.9 and S.ball.vy == 0, "holding Space pulls the plunger")
T.KeyUp("SPACE")
local out = false
for _ = 1, 600 do T.Step() if S.ball.x < T.LANE_X - 10 and S.ball.y > 150 then out = true break end end
check(out and S.state == "play", "let go: the ball shoots out into the table")
-- It can't fall back into the lane through the gate
T.Place(172, 215, 0, -100)
for _ = 1, 120 do T.Step() end
check(not (S.ball.x > T.LANE_X and S.ball.y < 190), "the gate keeps a ball out of the lane")

-- Draining: a ball lost, then the game ends after three
T.New()
T.Place(83, 10, 0, -200)
T.Run(30)
check(S.balls == 2 and S.state == "ready", "a drained ball: the next ball waits")
T.Place(83, 10, 0, -200) T.Run(30)
S.score = 123456
T.Place(83, 10, 0, -200) T.Run(30)
check(S.state == "over", "three balls drained: game over")
check(HearthPhoneDB.pinballBest == 123456, "the best score is kept")

-- L-O-K rollovers raise the multiplier; three eggs down give a bonus
T.New()
for _, ro in ipairs(P.rollovers) do T.Place(ro.x, ro.y, 0, 0) T.Step() end
check(S.mult == 2, "all three rollovers: x2")
local before = S.score
for _, egg in ipairs(P.eggs) do
    local w = egg.wall
    T.Place(w.ax - 10, (w.ay + w.by) / 2, 400, 0)
    T.Run(20)
end
check(S.score - before >= (750 + 2000) * 2 and not P.eggs[1].wall.down, "three eggs down: the bonus, and they're back up")

-- Leaving the app pauses
T.New()
PhonePinballGame:OnHide()
check(S.paused, "leaving the app pauses")
local y = S.ball.y
T.Loop(0.5)
check(S.ball.y == y, "paused: nothing moves")
T.Key("P")
check(not S.paused, "P goes on")

-- The spot from the screenshot: between a guide post and its slingshot. A ball
-- dropped there rolls off by itself (no pocket left), both sides.
for _, spot in ipairs({ { 148.5, 112, "right" }, { 17.5, 112, "left" } }) do
    T.New()
    T.Place(spot[1], spot[2], 0, 0)
    local gone = false
    for _ = 1, 240 * 2 do
        T.Step()
        if S.ball.y < 60 or math.abs(S.ball.x - spot[1]) > 20 then gone = true break end
    end
    check(gone and (S.tries or 0) == 0, "a ball dropped between the " .. spot[3] .. " post and slingshot rolls off by itself")
end

-- The safety net: a ball parked in a deep cup is kicked, then sent back to the lane
T.New()
local n = #P.walls
table.insert(P.walls, { ax = 66, ay = 160, bx = 80, by = 110, e = 0.3 })
table.insert(P.walls, { ax = 80, ay = 110, bx = 94, by = 160, e = 0.3 })
T.Place(80, 118, 0, 0)
local balls = S.balls
local kicked = false
for _ = 1, 240 * 7 do
    T.Step()
    if (S.tries or 0) >= 1 then kicked = true end
    if S.state == "ready" then break end
end
P.walls[n + 2], P.walls[n + 1] = nil, nil
check(kicked, "a ball that doesn't move gets a nudge")
check(S.state == "ready" and S.ball.x > T.LANE_X and S.balls == balls, "still stuck: back to the plunger lane, the ball not lost")
check(S.msg == "Ball freed", "with a message")

-- A ball cradled on a raised flipper is left alone
T.New()
P.flippers[1].held = true
T.Run(30)
T.Place(55, 60, 0, 0)
T.Run(240 * 4)
local cradled = S.ball.y > 20 and S.ball.x < 70 and S.state == "play"
P.flippers[1].held = false
check(cradled and (S.tries or 0) == 0, "a ball held on a raised flipper isn't nudged (x " .. math.floor(S.ball.x) .. ", y " .. math.floor(S.ball.y) .. ")")
