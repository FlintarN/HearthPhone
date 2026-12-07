-- PhonePinball: our own WoW-themed table ("Lok'tar Pinball"). Gold-coin pop
-- bumpers, two slingshots, the L-O-K rollover lanes (all three lit: the
-- multiplier goes up) and a bank of three dragon eggs (all down: a bonus).
-- Three balls; the best score is kept.
--
-- Table space: pixels, origin bottom left, y up. The ball moves in fixed small
-- steps (STEP), so a fast ball can't jump through a wall or a flipper.
local _, ns = ...

PhonePinballGame = {}

local TW, TH = 180, 252
local R = 4                 -- ball radius
local G = 420               -- gravity, px/s^2
local STEP = 1 / 240
local MAX_SPEED = 1000
local FLIP_SPEED = 20       -- rad/s
local FLIP_LEN = 27
local LANE_X = 166          -- the shooter lane is right of this
local BALLS = 3
local TEX = "Interface\\AddOns\\HearthPhone\\Textures\\"

-- The table, built once (Build).
local P = {
    walls = {},             -- { ax, ay, bx, by, e, kick, score, oneway = { nx, ny }, t }
    bumpers = {},           -- { x, y, r, flash }
    rollovers = {},         -- { x, y, label, lit }
    eggs = {},              -- drop targets: a wall entry + up
    flippers = {},          -- { px, py, rest, up, f, held, len }
}
-- The game.
local S = { ball = nil, score = 0, balls = 1, mult = 1, state = "ready", power = 0, pulling = false,
    paused = false, waiting = true, msg = "", msgT = 0, overAt = 0, time = 0, kicks = {}, dampUntil = 0 }

local field, ui = nil, {}
local Unstick -- (below Step's helpers)

local function Best() return HearthPhoneDB and HearthPhoneDB.pinballBest or 0 end

local function Wall(ax, ay, bx, by, o)
    local w = { ax = ax, ay = ay, bx = bx, by = by, e = 0.5 }
    for k, v in pairs(o or {}) do w[k] = v end
    table.insert(P.walls, w)
    return w
end

local function Chain(pts, o)
    for i = 1, #pts - 1 do Wall(pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2], o) end
end

local function Build()
    wipe(P.walls) wipe(P.bumpers) wipe(P.rollovers) wipe(P.eggs) wipe(P.flippers)
    -- Outer walls: left, the rounded top, right; the shooter lane.
    Chain({ { 0, 0 }, { 0, 205 }, { 8, 226 }, { 26, 242 }, { 55, 251 }, { 115, 251 }, { 148, 243 }, { 168, 229 }, { 180, 206 }, { 180, 0 } })
    Wall(LANE_X, 0, LANE_X, 196)
    Wall(LANE_X, 4, 180, 4, { e = 0.1 })                            -- the plunger's floor
    -- One-way gate at the lane's top: up and out, never back down into it.
    Wall(LANE_X, 196, 180, 206, { oneway = { -0.58, 0.81 } })
    -- Inlane guides down to the flippers (outlanes outside them drain).
    Wall(12, 80, 43, 36)
    Wall(154, 80, 123, 36)
    -- Slingshots (a triangle on each guide; the inner face kicks).
    Wall(22.9, 64.6, 22.9, 90)
    Wall(22.9, 90, 36.8, 44.8, { kick = 260, score = 10, sling = 1 })
    Wall(143.1, 64.6, 143.1, 90)
    Wall(143.1, 90, 129.2, 44.8, { kick = 260, score = 10, sling = 2 })
    -- Outlane posts, joined to the slingshot tops by a slant: no pocket
    -- between post and slingshot where a ball could come to rest.
    Wall(12, 80, 12, 100)
    Wall(12, 100, 22.9, 90)
    Wall(154, 80, 154, 100)
    Wall(154, 100, 143.1, 90)
    -- Gold-coin pop bumpers.
    for _, b in ipairs({ { 55, 168 }, { 108, 176 }, { 82, 140 } }) do
        table.insert(P.bumpers, { x = b[1], y = b[2], r = 10, flash = 0 })
    end
    -- L-O-K rollovers at the top.
    for i, r in ipairs({ { 50, 224, "L" }, { 83, 230, "O" }, { 116, 224, "K" } }) do
        table.insert(P.rollovers, { x = r[1], y = r[2], label = r[3], lit = false, i = i })
    end
    -- Three dragon eggs (drop targets) on the right, facing the middle.
    for i, y in ipairs({ 112, 128, 144 }) do
        local w = Wall(150, y, 150, y + 11, { e = 0.4, egg = i })
        table.insert(P.eggs, { wall = w, up = true })
    end
    -- Flippers: angle from rest to up (the right one mirrored).
    table.insert(P.flippers, { px = 45, py = 34, rest = -0.5, up = 0.45, f = 0, held = false })
    table.insert(P.flippers, { px = 121, py = 34, rest = math.pi + 0.5, up = math.pi - 0.45, f = 0, held = false })
end

local function Flash(text, t)
    S.msg, S.msgT = text, t or 1.5
end

local function Add(points)
    S.score = S.score + points * S.mult
end

local function NewBall()
    S.ball = { x = 173, y = 4 + R + 0.5, vx = 0, vy = 0 }
    S.state, S.power, S.pulling = "ready", 0, false
    S.still, S.tries, S.ax, S.ay = 0, 0, nil, nil
end

local function NewGame()
    Build()
    S.score, S.balls, S.mult, S.paused = 0, 1, 1, false
    S.time, S.dampUntil = 0, 0
    wipe(S.kicks)
    NewBall()
    Flash("", 0)
end

local function EndGame()
    S.state = "over"
    S.overAt = GetTime()
    if S.score > Best() then
        HearthPhoneDB.pinballBest = S.score
        Flash("|cffffd700New best!|r\nSpace for a new game", 999)
    else
        Flash("|cffff5050Game over|r\nSpace for a new game", 999)
    end
end

local function Drain()
    S.balls = S.balls + 1
    if S.balls > BALLS then return EndGame() end
    NewBall()
    Flash("Ball " .. S.balls .. " of " .. BALLS, 2)
end

-- Flipper geometry: angle, tip, angular speed (rad/s, + is counter-clockwise).
local function FlipAngle(fl) return fl.rest + fl.f * (fl.up - fl.rest) end
local function FlipTip(fl)
    local a = FlipAngle(fl)
    return fl.px + math.cos(a) * FLIP_LEN, fl.py + math.sin(a) * FLIP_LEN
end

-- Push the ball out of a segment (thickness t) and bounce it. sx, sy: the
-- surface's own speed at the contact (flippers). Returns the impact speed.
local function HitSegment(b, ax, ay, bx, by, t, e, sx, sy, oneway)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local k = len2 > 0 and math.max(0, math.min(1, ((b.x - ax) * dx + (b.y - ay) * dy) / len2)) or 0
    local cx, cy = ax + dx * k, ay + dy * k
    local nx, ny = b.x - cx, b.y - cy
    local d = math.sqrt(nx * nx + ny * ny)
    local rad = R + (t or 0)
    if d >= rad or d == 0 then return nil end
    nx, ny = nx / d, ny / d
    if oneway and nx * oneway[1] + ny * oneway[2] < 0 then return nil end
    b.x, b.y = cx + nx * rad, cy + ny * rad
    sx, sy = sx or 0, sy or 0
    local vn = (b.vx - sx) * nx + (b.vy - sy) * ny
    if vn >= 0 then return 0, nx, ny end
    b.vx = b.vx - (1 + e) * vn * nx
    b.vy = b.vy - (1 + e) * vn * ny
    return -vn, nx, ny, cx, cy
end

local function Kick(b, nx, ny, speed)
    local out = b.vx * nx + b.vy * ny
    if out < speed then
        b.vx = b.vx + (speed - out) * nx
        b.vy = b.vy + (speed - out) * ny
    end
end

-- Kickers (bumpers, slingshots) lose strength when they fire again and again
-- in a short time, and a ball caught in a loop (10 kicks within 2 s) gets
-- no kicks for 1.5 s: it bounces softly, gets nudged sideways, gravity wins.
-- Returns the kick's strength: 1 full, 0 none.
local function KickFactor()
    local k = S.kicks
    while k[1] and S.time - k[1] > 2 do table.remove(k, 1) end
    if #k >= 10 then
        S.dampUntil = S.time + 1.5
        wipe(k)
    end
    if S.time < (S.dampUntil or 0) then return 0 end
    table.insert(k, S.time)
    local n = #k
    return n <= 4 and 1 or math.max(0.2, 1 - (n - 4) * 0.15)
end

-- Held on a raised flipper (cradled): resting there is on purpose.
local function Cradled(b)
    for _, fl in ipairs(P.flippers) do
        if fl.held then
            local tx, ty = FlipTip(fl)
            local dx, dy = tx - fl.px, ty - fl.py
            local t = math.max(0, math.min(1, ((b.x - fl.px) * dx + (b.y - fl.py) * dy) / (dx * dx + dy * dy)))
            if (b.x - fl.px - dx * t) ^ 2 + (b.y - fl.py - dy * t) ^ 2 < (R + 6) ^ 2 then return true end
        end
    end
    return false
end

-- The safety net: a ball on the table that hasn't moved 3 px in 1.5 s gets a
-- small kick towards the middle; after two kicks it goes back to the plunger
-- lane (the same ball, not lost).
Unstick = function(b)
    if b.x > LANE_X or Cradled(b) then
        S.still, S.ax = 0, nil
        return
    end
    if not S.ax or (b.x - S.ax) ^ 2 + (b.y - S.ay) ^ 2 > 9 then
        if S.ax and (b.x - S.ax) ^ 2 + (b.y - S.ay) ^ 2 > 400 then S.tries = 0 end
        S.ax, S.ay, S.still = b.x, b.y, 0
        return
    end
    S.still = S.still + STEP
    if S.still < 1.5 then return end
    S.still, S.ax = 0, nil
    S.tries = (S.tries or 0) + 1
    if S.tries <= 2 then
        b.vx = (b.x < TW / 2 - 7) and 110 or -110
        b.vy = 140
    else
        S.ball = { x = 173, y = 4 + R + 0.5, vx = 0, vy = 0 }
        S.state, S.power, S.pulling, S.tries = "ready", 0, false, 0
        Flash("Ball freed", 1.5)
    end
end

local function Step()
    S.time = S.time + STEP
    -- Flippers move whether or not there's a ball.
    for _, fl in ipairs(P.flippers) do
        local want = fl.held and 1 or 0
        local rate = FLIP_SPEED / math.abs(fl.up - fl.rest) * STEP
        local was = fl.f
        if fl.f < want then fl.f = math.min(want, fl.f + rate) elseif fl.f > want then fl.f = math.max(want, fl.f - rate) end
        fl.w = (fl.f - was) / STEP * (fl.up - fl.rest)
    end
    for _, bm in ipairs(P.bumpers) do if bm.flash > 0 then bm.flash = bm.flash - STEP end end
    local b = S.ball
    if not b or S.state == "over" then return end
    -- The plunger holds a ball in the lane while pulled.
    if S.pulling and b.x > LANE_X and b.y < 20 then
        S.power = math.min(1, S.power + STEP)
        b.vx, b.vy = 0, 0
        return
    end
    b.vy = b.vy - G * STEP
    local sp = math.sqrt(b.vx * b.vx + b.vy * b.vy)
    if sp > MAX_SPEED then b.vx, b.vy = b.vx / sp * MAX_SPEED, b.vy / sp * MAX_SPEED end
    b.x = b.x + b.vx * STEP
    b.y = b.y + b.vy * STEP
    if S.state == "ready" and (b.x < LANE_X or b.y > 200) then S.state = "play" end

    for _, w in ipairs(P.walls) do
        if not w.down then
            local hit, nx, ny = HitSegment(b, w.ax, w.ay, w.bx, w.by, w.t, w.e, 0, 0, w.oneway)
            if hit and hit > 30 then
                if w.kick then
                    local f = KickFactor()
                    if f > 0 then Kick(b, nx, ny, w.kick * f) end
                    if f >= 0.5 then Add(w.score or 0) end
                end
                if w.egg then
                    w.down = true
                    Add(250)
                    local all = true
                    for _, egg in ipairs(P.eggs) do if not egg.wall.down then all = false end end
                    if all then
                        Add(2000)
                        Flash("Brood cleared! +2000")
                        for _, egg in ipairs(P.eggs) do egg.wall.down = false end
                    end
                end
            end
        end
    end
    for _, bm in ipairs(P.bumpers) do
        local dx, dy = b.x - bm.x, b.y - bm.y
        local d = math.sqrt(dx * dx + dy * dy)
        local rad = bm.r + R
        if d < rad and d > 0 then
            local nx, ny = dx / d, dy / d
            b.x, b.y = bm.x + nx * rad, bm.y + ny * rad
            local vn = b.vx * nx + b.vy * ny
            local f = KickFactor()
            if f > 0 then
                if vn < 0 then b.vx, b.vy = b.vx - 2 * vn * nx, b.vy - 2 * vn * ny end
                Kick(b, nx, ny, 320 * f)
                bm.flash = 0.15
                if f >= 0.5 then Add(100) end
            else
                -- (damped: a soft bounce and a push sideways, so it rolls off)
                if vn < 0 then b.vx, b.vy = b.vx - 1.4 * vn * nx, b.vy - 1.4 * vn * ny end
                b.vx = b.vx + (b.x >= bm.x and 40 or -40)
            end
        end
    end
    for _, fl in ipairs(P.flippers) do
        local tx, ty = FlipTip(fl)
        -- (the contact point's speed: w x r)
        local k = fl.w or 0
        local dx, dy = tx - fl.px, ty - fl.py
        local len2 = dx * dx + dy * dy
        local t = math.max(0, math.min(1, ((b.x - fl.px) * dx + (b.y - fl.py) * dy) / len2))
        local cx, cy = fl.px + dx * t, fl.py + dy * t
        HitSegment(b, fl.px, fl.py, tx, ty, 3, 0.3, -k * (cy - fl.py), k * (cx - fl.px))
    end
    for _, ro in ipairs(P.rollovers) do
        if not ro.lit and (b.x - ro.x) ^ 2 + (b.y - ro.y) ^ 2 < 49 then
            ro.lit = true
            Add(50)
            local all = true
            for _, o in ipairs(P.rollovers) do if not o.lit then all = false end end
            if all then
                S.mult = math.min(5, S.mult + 1)
                Flash("Lok'tar! x" .. S.mult)
                for _, o in ipairs(P.rollovers) do o.lit = false end
            end
        end
    end
    -- Out at the bottom (or knocked off the table).
    if b.y < -R * 2 or b.x < -20 or b.x > TW + 20 or b.y > TH + 40 then return Drain() end
    Unstick(b)
end

local function Launch()
    local b = S.ball
    if S.state ~= "ready" or not b or b.x < LANE_X or b.y > 20 then S.pulling = false return end
    b.vy = 420 + 480 * S.power
    S.pulling, S.power = false, 0
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function At(tex, x, y)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", field, "BOTTOMLEFT", x, y)
end

local function Tex(parent, name, size, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetSize(size, size)
    t:SetTexture(TEX .. name)
    return t
end

-- 12345 -> "12,345"
local function Comma(n)
    local s = tostring(math.floor(n))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end

local FLIP_TEX = FLIP_LEN * 2 / 0.85 -- (the flipper art: pivot at the centre, 85% of the half-width long)

local function Draw()
    if not field then return end
    local b = S.ball
    ui.ball:SetShown(b ~= nil and S.state ~= "over")
    -- (while pulling, the ball and plunger sink a little)
    local sink = S.pulling and 5 * S.power or 0
    if b then At(ui.ball, b.x, b.y - sink) end
    ui.plunger:ClearAllPoints()
    ui.plunger:SetPoint("TOP", field, "BOTTOMLEFT", 173, 4 - sink)
    for i, fl in ipairs(P.flippers) do
        At(ui.flips[i], fl.px, fl.py)
        ui.flips[i]:SetRotation(FlipAngle(fl))
    end
    for i, bm in ipairs(P.bumpers) do
        local a = math.max(0, bm.flash / 0.15)
        ui.glows[i]:SetAlpha(a)
        ui.glows[i]:SetShown(a > 0)
        ui.bumpers[i]:SetVertexColor(1, 1, 1 - 0.3 * a)
    end
    for i, ro in ipairs(P.rollovers) do
        if ro.lit then ui.rolls[i]:SetVertexColor(1, 0.75, 0.25) else ui.rolls[i]:SetVertexColor(0.45, 0.22, 0.12) end
        ui.rollGlow[i]:SetShown(ro.lit)
    end
    for i, egg in ipairs(P.eggs) do ui.eggs[i]:SetShown(not egg.wall.down) end
    ui.score:SetText(Comma(S.score))
    ui.mult:SetText("x" .. S.mult)
    ui.multBox:SetVertexColor(S.mult > 1 and 1 or 0.5, S.mult > 1 and 0.7 or 0.35, S.mult > 1 and 0.2 or 0.25)
    ui.best:SetText("BEST " .. Comma(Best()))
    for i = 1, BALLS do
        -- (balls still to play, the one in play included)
        ui.left[i]:SetAlpha((S.state ~= "over" and i > S.balls - 1) and 1 or 0.2)
    end
    -- The ready / pause screen with the controls, else the message band.
    local help = S.waiting or S.paused
    ui.help:SetShown(help)
    if help then
        ui.helpTitle:SetText(S.paused and "Paused" or "Lok'tar Pinball")
        ui.helpFoot:SetText(S.paused and "Press a game key to go on" or "Press a game key to start")
    end
    local msg = S.msg or ""
    if msg == "" and S.state == "ready" and not S.pulling then msg = "Hold Space, let go to launch" end
    ui.msg:SetText(msg)
    ui.band:SetShown(not help and msg ~= "")
end

local acc = 0
local function Loop(dt)
    if S.paused or S.waiting then return Draw() end
    dt = math.min(dt or 0, 0.1)
    acc = math.min(acc + dt, 0.25)
    while acc >= STEP do
        acc = acc - STEP
        Step()
    end
    if S.msgT < 900 then
        S.msgT = S.msgT - dt
        if S.msgT <= 0 then S.msg = "" end
    end
    Draw()
end

---------------------------------------------------------------------------
-- Keys: Left/A/Z left flipper, Right/D/M right flipper, Space/Down plunger, P pause
---------------------------------------------------------------------------
local LEFT = { LEFT = true, A = true, Z = true }
local RIGHT = { RIGHT = true, D = true, M = true }
local PLUNGE = { SPACE = true, DOWN = true }

local function KeyDown(key)
    if S.state == "over" then
        if GetTime() - S.overAt >= 0.6 then NewGame() S.waiting = false end
        return
    end
    -- The ready screen and the pause screen: any game key starts / goes on.
    if S.waiting or S.paused then
        S.waiting, S.paused = false, false
        Flash("", 0)
        return
    end
    if key == "P" then
        S.paused = true
        return
    end
    if LEFT[key] then P.flippers[1].held = true end
    if RIGHT[key] then P.flippers[2].held = true end
    if PLUNGE[key] and S.state == "ready" then S.pulling = true end
end

local function KeyUp(key)
    if LEFT[key] then P.flippers[1].held = false end
    if RIGHT[key] then P.flippers[2].held = false end
    if PLUNGE[key] and S.pulling then Launch() end
end

function PhonePinballGame:Init(parent)
    if field then return end
    Build()
    -- The cabinet behind the table.
    local cab = parent:CreateTexture(nil, "BACKGROUND")
    cab:SetAllPoints()
    cab:SetColorTexture(0.09, 0.04, 0.03, 1)

    -- The score strip at the top.
    local hud = CreateFrame("Frame", nil, parent)
    hud:SetPoint("TOPLEFT")
    hud:SetPoint("TOPRIGHT")
    hud:SetHeight(20)
    local hbg = hud:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0.05, 0.02, 0.02, 1)
    local hline = hud:CreateTexture(nil, "BORDER")
    hline:SetPoint("BOTTOMLEFT")
    hline:SetPoint("BOTTOMRIGHT")
    hline:SetHeight(1)
    hline:SetColorTexture(0.75, 0.55, 0.25, 1)
    ui.score = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ui.score:SetPoint("LEFT", 6, 0)
    local sf = ui.score:GetFont()
    if sf then ui.score:SetFont(sf, 15, "OUTLINE") end
    ui.score:SetTextColor(1, 0.82, 0.3)
    ui.multBox = Tex(hud, "PinballInsert", 18, "ARTWORK")
    ui.multBox:SetPoint("LEFT", ui.score, "RIGHT", 5, 0)
    ui.mult = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.mult:SetPoint("CENTER", ui.multBox, "CENTER", 0, 0)
    local mf2 = ui.mult:GetFont()
    if mf2 then ui.mult:SetFont(mf2, 8, "OUTLINE") end
    ui.mult:SetTextColor(1, 1, 1)
    ui.left = {}
    for i = BALLS, 1, -1 do
        local t = Tex(hud, "PinballBall", 8, "ARTWORK")
        t:SetPoint("RIGHT", -5 - (BALLS - i) * 9, 0)
        ui.left[i] = t
    end
    ui.best = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.best:SetPoint("RIGHT", ui.left[1], "LEFT", -5, 0)
    local bf = ui.best:GetFont()
    if bf then ui.best:SetFont(bf, 8, "") end
    ui.best:SetTextColor(0.75, 0.62, 0.45)

    -- The table: the painted field (walls, slingshots, inserts are in the art).
    field = CreateFrame("Frame", nil, parent)
    field:SetSize(TW, TH)
    field:SetPoint("TOP", 0, -20)
    field:SetClipsChildren(true)
    local art = field:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(TEX .. "PinballField")
    art:SetTexCoord(0, 504 / 512, 0, 706 / 1024)

    -- The moving parts, on a child frame (clipped to the table).
    local layer = CreateFrame("Frame", nil, field)
    layer:SetAllPoints()
    ui.glows, ui.bumpers = {}, {}
    for i, bm in ipairs(P.bumpers) do
        local g = Tex(layer, "PinballGlow", bm.r * 2 + 22, "ARTWORK", 1)
        g:SetBlendMode("ADD")
        At(g, bm.x, bm.y)
        g:Hide()
        local cap = Tex(layer, "PinballBumper", bm.r * 2 + 3, "ARTWORK", 2)
        At(cap, bm.x, bm.y)
        ui.glows[i], ui.bumpers[i] = g, cap
    end
    ui.rolls, ui.rollGlow = {}, {}
    for i, ro in ipairs(P.rollovers) do
        local g = Tex(layer, "PinballGlow", 26, "ARTWORK", 1)
        g:SetBlendMode("ADD")
        g:SetVertexColor(1, 0.7, 0.2)
        At(g, ro.x, ro.y)
        local t = Tex(layer, "PinballInsert", 13, "ARTWORK", 2)
        At(t, ro.x, ro.y)
        local s = layer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s:SetPoint("CENTER", t, "CENTER", 0, 0)
        local lf = s:GetFont()
        if lf then s:SetFont(lf, 8, "OUTLINE") end
        s:SetText(ro.label)
        s:SetTextColor(1, 0.95, 0.8)
        ui.rolls[i], ui.rollGlow[i] = t, g
    end
    ui.eggs = {}
    for i, egg in ipairs(P.eggs) do
        local w = egg.wall
        local t = Tex(layer, "PinballEgg", 16, "ARTWORK", 2)
        At(t, w.ax, (w.ay + w.by) / 2)
        ui.eggs[i] = t
    end
    ui.flips = {}
    for i = 1, 2 do ui.flips[i] = Tex(layer, "PinballFlipper", FLIP_TEX, "ARTWORK", 3) end
    ui.plunger = layer:CreateTexture(nil, "ARTWORK", nil, 1)
    ui.plunger:SetSize(7, 28)
    ui.plunger:SetTexture(TEX .. "PinballPlunger")
    ui.ball = Tex(layer, "PinballBall", R * 2 + 2, "OVERLAY", 2)

    -- Messages on a dark band across the table.
    local top = CreateFrame("Frame", nil, field)
    top:SetAllPoints()
    top:SetFrameLevel(layer:GetFrameLevel() + 5)
    ui.band = CreateFrame("Frame", nil, top)
    ui.band:SetSize(TW, 34)
    ui.band:SetPoint("CENTER", field, "BOTTOMLEFT", TW / 2, 196)
    local bbg = ui.band:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints()
    bbg:SetColorTexture(0, 0, 0, 0.7)
    local edge1 = ui.band:CreateTexture(nil, "BORDER")
    edge1:SetPoint("TOPLEFT") edge1:SetPoint("TOPRIGHT") edge1:SetHeight(1)
    edge1:SetColorTexture(0.85, 0.6, 0.25, 0.8)
    local edge2 = ui.band:CreateTexture(nil, "BORDER")
    edge2:SetPoint("BOTTOMLEFT") edge2:SetPoint("BOTTOMRIGHT") edge2:SetHeight(1)
    edge2:SetColorTexture(0.85, 0.6, 0.25, 0.8)
    ui.msg = ui.band:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.msg:SetPoint("CENTER")
    ui.msg:SetWidth(TW - 10)
    local mf = ui.msg:GetFont()
    if mf then ui.msg:SetFont(mf, 11, "OUTLINE") end
    ui.msg:SetTextColor(1, 0.85, 0.45)

    -- The ready / pause screen: the controls, readable at phone size.
    ui.help = CreateFrame("Frame", nil, top)
    ui.help:SetSize(TW - 12, 118)
    ui.help:SetPoint("CENTER", field, "BOTTOMLEFT", TW / 2, 150)
    local hbg2 = ui.help:CreateTexture(nil, "BACKGROUND")
    hbg2:SetAllPoints()
    hbg2:SetColorTexture(0, 0, 0, 0.85)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local e = ui.help:CreateTexture(nil, "BORDER")
        e:SetPoint(side .. "LEFT") e:SetPoint(side .. "RIGHT") e:SetHeight(1)
        e:SetColorTexture(0.85, 0.6, 0.25, 0.9)
    end
    ui.helpTitle = ui.help:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ui.helpTitle:SetPoint("TOP", 0, -8)
    local tf = ui.helpTitle:GetFont()
    if tf then ui.helpTitle:SetFont(tf, 13, "OUTLINE") end
    ui.helpTitle:SetTextColor(1, 0.82, 0.3)
    local rows = {
        { "Left flipper", "Left / A / Z" },
        { "Right flipper", "Right / D / M" },
        { "Launch", "hold Space, let go" },
        { "Pause", "P" },
    }
    for i, r in ipairs(rows) do
        local l = ui.help:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        l:SetPoint("TOPLEFT", 10, -16 - i * 15)
        l:SetText(r[1])
        l:SetTextColor(1, 0.75, 0.35)
        local v = ui.help:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        v:SetPoint("TOPRIGHT", -10, -16 - i * 15)
        v:SetText(r[2])
        v:SetTextColor(1, 1, 1)
    end
    ui.helpFoot = ui.help:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ui.helpFoot:SetPoint("BOTTOM", 0, 8)
    ui.helpFoot:SetTextColor(0.6, 1, 0.6)

    local keyFrame = CreateFrame("Frame", nil, parent)
    keyFrame:SetAllPoints(parent)
    ns.KeyEnable(keyFrame, false)
    ns.KeyProp(keyFrame, true)
    ns.OwnKeys(keyFrame, ns.Set({ "LEFT", "RIGHT", "A", "D", "Z", "M", "SPACE", "DOWN", "P" }), KeyDown, KeyUp)
    self.keyFrame = keyFrame

    NewGame()
    field:SetScript("OnUpdate", function(_, dt) Loop(dt) end)
    Draw()
end

function PhonePinballGame:OnShow()
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, true)
        ns.KeyProp(self.keyFrame, true)
    end
    Draw()
end

function PhonePinballGame:OnHide()
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, false)
        ns.KeyProp(self.keyFrame, true)
    end
    -- Keys let go while away; a game in play pauses.
    for _, fl in ipairs(P.flippers) do fl.held = false end
    S.pulling = false
    -- (the ready screen stays as it is; a game under way pauses)
    if S.state ~= "over" and not S.waiting then S.paused = true end
end

-- (for the tests)
PhonePinballGame._test = {
    P = P, S = S, Step = Step, Loop = Loop, Key = KeyDown, KeyUp = KeyUp, Launch = Launch, Draw = Draw,
    New = function() NewGame() S.waiting = false end,
    FlipTip = FlipTip, LANE_X = LANE_X, R = R,
    Place = function(x, y, vx, vy) S.ball = { x = x, y = y, vx = vx or 0, vy = vy or 0 } S.state = "play" end,
    Run = function(n) for _ = 1, n do Step() end end,
}
