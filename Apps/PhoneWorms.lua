-- PhoneWorms: two worms a side on a hilly island take turns to shoot each
-- other with a Bazooka (blown about by the wind) or a Grenade (bounces, goes
-- off after three seconds). Blasts dig craters and throw worms about; into
-- the sea and they drown. The last team with worms wins. Against the computer
-- (Easy/Hard) or a friend (PhoneGameChallenge, like Chess).
--
-- The engine (WM) is Fun 'n' Games' Worms with a wider island (it scrolls
-- sideways), smaller blasts and the teams on their own halves: the island and the
-- wind come from its own seeded random numbers, so a friend's phone gets the
-- island's seed once and then only each shot (walk to, angle, power, weapon)
-- with a fingerprint of the game before it; both phones work the shot out
-- the same way. Each message is resent until the other phone confirms it.
local _, ns = ...

local WM = {}

WM.W, WM.H = 560, 200     -- the world (FnG: 340 wide; about two screens here, the camera pans)
WM.COL = 2                -- terrain column width
WM.COLS = WM.W / WM.COL
WM.DT = 0.02
WM.GRAVITY = 300
WM.SPEED = 520            -- launch speed at full power
WM.WIND = 70              -- sideways pull at full wind (Bazooka only)
WM.RADIUS = 18            -- blast radius (FnG: 24)
WM.DAMAGE = 40            -- at the centre of a blast (FnG: 50)
WM.PUSH = 0.8             -- how far a blast throws a worm (FnG: 1.2)
WM.FUSE = 3               -- Grenade, seconds
WM.WALK = 40              -- pixels a worm may walk in a turn
WM.CLIMB = 4              -- the steepest step a worm can walk up
WM.WORMS = 2              -- per team
WM.HP = 100

local function Rand(st, n)
    st.rand = (st.rand * 1103515245 + 12345) % 2147483648
    return math.floor(st.rand / 65536) % n + 1
end

function WM.Ground(st, x)
    local c = math.floor(x / WM.COL) + 1
    if c < 1 or c > WM.COLS then return 0 end
    return st.heights[c]
end

-- A new island: rolling hills from a few waves, lower at the edges.
function WM.New(o)
    local st = { rand = (o.seed or 1) % 2147483648, heights = {}, worms = {}, teams = o.teams or 2 }
    local waves = {}
    for i = 1, 3 do
        waves[i] = { amp = 10 + Rand(st, 25), freq = (Rand(st, 30) + 10) / 1000, phase = Rand(st, 628) / 100 }
    end
    for c = 1, WM.COLS do
        local x = (c - 0.5) * WM.COL
        local h = 90
        for _, w in ipairs(waves) do h = h + w.amp * math.sin(x * w.freq + w.phase) end
        local edge = math.min(x, WM.W - x)
        if edge < 40 then h = h * (0.3 + 0.7 * edge / 40) end
        st.heights[c] = math.floor(math.max(8, math.min(170, h)))
    end
    -- Each team on its own stretch of the island (which end: random),
    -- its worms spread over it.
    local flip = Rand(st, 2) == 2
    local part = (WM.W - 90) / st.teams
    for team = 1, st.teams do
        local p = flip and (st.teams - team) or (team - 1)
        for w = 1, WM.WORMS do
            local x = 45 + p * part + (w - 0.5) * part / WM.WORMS + Rand(st, 31) - 16
            table.insert(st.worms, { team = team, n = w, x = x, y = WM.Ground(st, x), hp = WM.HP, alive = true })
        end
    end
    st.wind = (Rand(st, 21) - 11) / 10
    return st
end

function WM.Alive(st, team)
    local n = 0
    for _, w in ipairs(st.worms) do if w.alive and w.team == team then n = n + 1 end end
    return n
end

-- Walk a worm towards x (as far as the slopes and the step limit let it).
function WM.Walk(st, worm, toX)
    local from = worm.x
    toX = math.max(from - WM.WALK, math.min(from + WM.WALK, toX))
    local dir = toX > from and 1 or -1
    local x = from
    while (toX - x) * dir > 0.5 do
        local nx = x + dir
        if nx < 4 or nx > WM.W - 4 then break end
        if WM.Ground(st, nx) - WM.Ground(st, x) > WM.CLIMB then break end
        x = nx
    end
    worm.x = x
    worm.y = WM.Ground(st, x)
end

-- The flight of a shot (nothing changes): the path, and where it goes off.
-- Returns { points = { x1, y1, x2, y2, ... } (every few steps), x, y, hit (worm or nil), water }.
function WM.Fly(st, from, angle, power, weapon, wind, skip)
    local rad = math.rad(angle)
    local v = WM.SPEED * math.max(0.1, math.min(1, power))
    local x, y = from.x + math.cos(rad) * 8, from.y + 6 + math.sin(rad) * 8
    local vx, vy = math.cos(rad) * v, math.sin(rad) * v
    local ax = weapon == "bazooka" and (wind or 0) * WM.WIND or 0
    local points = { x, y }
    local t = 0
    local step = 0
    while true do
        step = step + 1
        t = t + WM.DT
        vx = vx + ax * WM.DT
        vy = vy - WM.GRAVITY * WM.DT
        -- (in small pieces, so a fast shot can't pass through a thin hill or a worm)
        local dist = math.sqrt(vx * vx + vy * vy) * WM.DT
        local pieces = math.max(1, math.ceil(dist / 2))
        local nx, ny = x, y
        local stop
        for _ = 1, pieces do
            nx, ny = nx + vx * WM.DT / pieces, ny + vy * WM.DT / pieces
            if weapon ~= "grenade" and nx >= 0 and nx <= WM.W and ny <= WM.Ground(st, nx) then stop = true break end
            if weapon ~= "grenade" then
                for _, w in ipairs(st.worms) do
                    if w.alive and w ~= skip and math.abs(w.x - nx) < 6 and ny >= w.y and ny < w.y + 12 then stop = true break end
                end
                if stop then break end
            end
        end
        if step % 3 == 0 then
            table.insert(points, math.floor(nx + 0.5))
            table.insert(points, math.floor(ny + 0.5))
        end
        if nx < -40 or nx > WM.W + 40 or ny < -10 then
            return { points = points, x = nx, y = ny, water = true, t = t }
        end
        local ground = WM.Ground(st, nx)
        if weapon == "grenade" then
            if ny <= ground and nx >= 0 and nx <= WM.W then
                if ground - y > 4 then
                    -- A wall: bounce back off it.
                    nx, ny = x, math.max(y, WM.Ground(st, x) + 0.5)
                    vx = -vx * 0.5
                else
                    -- Bounce: up off the ground, slower.
                    ny = ground + 0.5
                    vy = -vy * 0.4
                    vx = vx * 0.6
                    if math.abs(vy) < 20 then vy = 0 end
                end
            end
            if t >= WM.FUSE then
                table.insert(points, math.floor(nx + 0.5))
                table.insert(points, math.floor(ny + 0.5))
                return { points = points, x = nx, y = ny, t = t }
            end
        else
            if ny <= ground and nx >= 0 and nx <= WM.W then
                table.insert(points, math.floor(nx + 0.5))
                table.insert(points, math.floor(ny + 0.5))
                return { points = points, x = nx, y = ny, t = t }
            end
            for _, w in ipairs(st.worms) do
                if w.alive and w ~= skip and math.abs(w.x - nx) < 6 and ny >= w.y and ny < w.y + 12 then
                    table.insert(points, math.floor(nx + 0.5))
                    table.insert(points, math.floor(ny + 0.5))
                    return { points = points, x = nx, y = ny, hit = w, t = t }
                end
            end
        end
        x, y = nx, ny
        if t > 12 then return { points = points, x = x, y = y, water = true, t = t } end
    end
end

-- A blast at (x, y): a crater, damage, worms thrown aside and dropped.
-- Returns { [worm index] = damage }.
function WM.Explode(st, x, y)
    local R = WM.RADIUS
    for c = 1, WM.COLS do
        local cx = (c - 0.5) * WM.COL
        local dx = cx - x
        if math.abs(dx) < R then
            local depth = math.sqrt(R * R - dx * dx)
            local bottom = y - depth
            if st.heights[c] > bottom then
                st.heights[c] = math.max(0, math.floor(math.min(st.heights[c], bottom) + 0.5))
            end
        end
    end
    local hurt = {}
    for i, w in ipairs(st.worms) do
        if w.alive then
            local dx, dy = w.x - x, (w.y + 5) - y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < R + 6 then
                local dmg = math.max(5, math.floor(WM.DAMAGE * (1 - d / (R + 6)) + 0.5))
                w.hp = w.hp - dmg
                hurt[i] = dmg
                -- Thrown away from the blast.
                local push = (R + 6 - d) * WM.PUSH
                w.x = w.x + (dx >= 0 and push or -push)
            end
        end
    end
    WM.Settle(st)
    return hurt
end

-- Worms drop onto the ground; off the island or into the water: drowned.
function WM.Settle(st)
    for _, w in ipairs(st.worms) do
        if w.alive then
            if w.x < 2 or w.x > WM.W - 2 then
                w.alive, w.drowned = false, true
            else
                w.y = WM.Ground(st, w.x)
                if w.y <= 2 then w.alive, w.drowned = false, true end
            end
            if w.hp <= 0 then w.alive, w.hp = false, 0 end
        end
    end
end

-- The bot's aim: try angles and powers, keep the shot that lands nearest
-- an enemy worm (a little off now and then).
function WM.Aim(st, worm, wind)
    local best, bestD
    local enemies = {}
    for _, w in ipairs(st.worms) do if w.alive and w.team ~= worm.team then table.insert(enemies, w) end end
    if #enemies == 0 then return 60, 0.5, "bazooka" end
    for _, weapon in ipairs({ "bazooka", "grenade" }) do
        for angle = 15, 165, 6 do
            for p = 5, 20 do
                local power = p / 20
                local f = WM.Fly(st, worm, angle, power, weapon, wind, worm)
                if not f.water then
                    local d = math.huge
                    for _, e in ipairs(enemies) do
                        local dx, dy = e.x - f.x, e.y + 5 - f.y
                        d = math.min(d, math.sqrt(dx * dx + dy * dy))
                    end
                    -- Never at your own team.
                    for _, m in ipairs(st.worms) do
                        if m.alive and m.team == worm.team then
                            local dx, dy = m.x - f.x, m.y + 5 - f.y
                            if math.sqrt(dx * dx + dy * dy) < WM.RADIUS + 8 then d = d + 200 end
                        end
                    end
                    if not bestD or d < bestD then best, bestD = { angle, power, weapon }, d end
                end
            end
        end
    end
    if not best then return 60, 0.5, "bazooka" end
    return best[1], best[2], best[3]
end

-- ============================================================
-- The phone app
-- ============================================================
PhoneWormsGame = {}

local GAME_ID = "worms"
local TEX = "Interface\\AddOns\\HearthPhone\\Textures\\"
local S = 0.72                          -- world to page pixels (the island is wider than the screen)
local AW, AH = 180, 185                 -- the arena (the island slides under it)
local MW = AW - 8                       -- the minimap strip
local TEAM = { { 1, 0.4, 0.4 }, { 0.4, 0.65, 1 } }
local DOT = 0.06                        -- seconds per point of a flight path
local AFTER = 1.0                       -- the blast settles before the next turn
local IMPACT = 0.2                      -- the shell rests where it hit before the blast
local KEYS = { W = true, A = true, S = true, D = true, UP = true, DOWN = true, LEFT = true, RIGHT = true,
    SPACE = true, ["1"] = true, ["2"] = true, Q = true, E = true }
local WEAPON_NAME = { bazooka = "Bazooka", grenade = "Grenade" }

local function ShortName(name)
    local id = ns.SenderId and ns.SenderId(name)
    return id and ns.Display(id) or tostring(name)
end

-- The game
local st                    -- the island and the worms (engine state)
local turnTeam, turnWorm, nextWorm = 1, nil, {}
local shotNo = 0            -- shots fired this game (vs a friend: the message number)
local myTeam = 1
local over, result = false, nil
local games = 0             -- games played (who starts alternates)
local pvp, opponent, lead, gameNo = false, nil, false, 0
local waitingSeed = false   -- vs a friend: waiting for the leader's island
local tally = { me = 0, them = 0, draw = 0 }
local level = "easy"
local thinking = 0          -- generation counter for the computer's delayed shot
local pending = {}          -- vs a friend: messages until confirmed (key -> { text, tries })
-- Showing
local queue, anim = {}, nil -- flights still to show, the one showing
local view                  -- the island as shown while a flight plays (a copy from before it)
local aim, held, charge = nil, {}, nil
local mouseX, mouseY
local visible = false
-- Frames
local gameFrame, modeView, gameView, arena, statusFs, tallyFs, levelBtn, newBtn, resignBtn
local ui, weaponBtns, fireBtn = {}, {}, nil -- (the island's textures and labels)

local Render, ComputerTurn, ShowSelectView -- (forward)

local function TheirName()
    return pvp and ShortName(opponent or "?") or "Computer"
end

-- A fingerprint of the game: both phones must agree before a shot.
local function Hash()
    local a = st.rand % 1000000007
    for _, h in ipairs(st.heights) do a = (a * 31 + h) % 1000000007 end
    for _, w in ipairs(st.worms) do
        a = (a * 17 + math.floor(w.x * 10) + math.floor(w.y * 10) * 3 + w.hp * 7 + (w.alive and 1 or 0)) % 1000000007
    end
    return a
end

-- The next team with worms, and its next living worm; a new wind.
local function NextTurn()
    for _ = 1, st.teams do
        turnTeam = turnTeam % st.teams + 1
        if WM.Alive(st, turnTeam) > 0 then break end
    end
    local list = {}
    for i, w in ipairs(st.worms) do if w.alive and w.team == turnTeam then table.insert(list, i) end end
    local k = ((nextWorm[turnTeam] or 0) % math.max(1, #list)) + 1
    nextWorm[turnTeam] = k
    turnWorm = list[k]
    st.wind = (Rand(st, 21) - 11) / 10
    aim = nil
end

local function Snapshot()
    local heights, worms = {}, {}
    for c, h in ipairs(st.heights) do heights[c] = h end
    for i, w in ipairs(st.worms) do worms[i] = { x = w.x, y = w.y, hp = w.hp, alive = w.alive, team = w.team } end
    return { heights = heights, worms = worms }
end

local function Finish(winnerTeam, text)
    over, result = true, text
    if not winnerTeam then tally.draw = tally.draw + 1
    elseif winnerTeam == myTeam then tally.me = tally.me + 1
    else tally.them = tally.them + 1 end
end

-- Whoever has worms left after a shot.
local function CheckOver()
    local left, last = 0, nil
    for team = 1, st.teams do
        if WM.Alive(st, team) > 0 then left, last = left + 1, team end
    end
    if left > 1 then return false end
    if not last then
        Finish(nil, "Every worm is gone: a draw!")
    elseif last == myTeam then
        Finish(last, "Your worms win!")
    else
        Finish(last, TheirName() .. "'s worms win!")
    end
    return true
end

local function NewGame(seed, firstTeam)
    st = WM.New({ seed = seed, teams = 2 })
    nextWorm, shotNo = {}, 0
    over, result, waitingSeed = false, nil, false
    queue, anim, view, aim, charge = {}, nil, nil, nil, nil
    ui.snap = true -- (the camera jumps to the first worm)
    thinking = thinking + 1
    turnTeam = firstTeam == 1 and 2 or 1
    NextTurn()
    if not pvp and turnTeam ~= myTeam then ComputerTurn() end
    Render()
end

-- "x:angle:power:weapon" -> numbers (the same text on both phones, so the same shot).
local function ParseShot(text)
    local x, angle, power, weapon = text:match("^(%-?[%d%.]+):(%-?[%d%.]+):([%d%.]+):(%a+)$")
    x, angle, power = tonumber(x), tonumber(angle), tonumber(power)
    if not (x and angle and power) or not WEAPON_NAME[weapon] then return end
    if x < 0 or x > WM.W or angle < -90 or angle > 270 or power < 0.1 or power > 1 then return end
    return x, angle, power, weapon
end

-- A shot by the worm whose turn it is: walk, fly, blast, next turn. The
-- island changes at once; the flight is queued to be shown.
local function ApplyShot(text)
    local x, angle, power, weapon = ParseShot(text)
    if not x then return false end
    local before = Snapshot()
    local worm = st.worms[turnWorm]
    WM.Walk(st, worm, x)
    local f = WM.Fly(st, worm, angle, power, weapon, st.wind, worm)
    local hurt
    if not f.water then hurt = WM.Explode(st, f.x, f.y) else WM.Settle(st) end
    shotNo = shotNo + 1
    table.insert(queue, { path = f.points, x = f.x, y = f.y, water = f.water, weapon = weapon, before = before, hurt = hurt })
    if not CheckOver() then NextTurn() end
    return true
end

local function FormatShot(x, angle, power, weapon)
    return string.format("%.1f:%.1f:%.2f:%s", x, angle, power, weapon)
end

-- ============================================================
-- Messages to the friend (each resent until they confirm it)
-- ============================================================
local function Send(text) PhoneGameChallenge:SendGameData(text) end

local function SendPending(key, text)
    pending[key] = { text = text, tries = 0 }
    Send(text)
end

C_Timer.NewTicker(4, function()
    if not pvp then return end
    for key, p in pairs(pending) do
        p.tries = p.tries + 1
        if p.tries > 30 then pending[key] = nil else Send(p.text) end
    end
end)

-- ============================================================
-- Whose turn, aiming, firing
-- ============================================================
local function Busy() return anim ~= nil or #queue > 0 end

-- My worm, when it's my turn to aim.
local function MyWorm()
    if not st or over or waitingSeed or Busy() or turnTeam ~= myTeam then return nil end
    return st.worms[turnWorm]
end

local function Aim()
    local w = st.worms[turnWorm]
    if not aim then
        aim = { x = w.x, y = w.y, startX = w.x, angle = w.x < WM.W / 2 and 45 or 135, power = 0.6, walk = 0,
            weapon = PhoneWormsGame.weapon or "bazooka" }
    end
    return aim
end

local function SetWeapon(wpn)
    PhoneWormsGame.weapon = wpn
    if MyWorm() then Aim().weapon = wpn end
    Render()
end

local function Fire()
    if not MyWorm() then return end
    local a = Aim()
    local text = FormatShot(a.x, a.angle, a.power, a.weapon)
    local hash = Hash()
    charge = nil
    if not ApplyShot(text) then return end
    PhoneWormsGame.hinted = true
    if pvp then SendPending("s" .. shotNo, "S:" .. gameNo .. ":" .. shotNo .. ":" .. hash .. ":" .. text) end
    if not pvp and not over then ComputerTurn() end
    Render()
end

ComputerTurn = function()
    thinking = thinking + 1
    local gen = thinking
    local function Try()
        if gen ~= thinking or over or pvp or not st or turnTeam == myTeam then return end
        -- (after the last shot has played out)
        if Busy() then C_Timer.After(0.3, Try) return end
        local worm = st.worms[turnWorm]
        local angle, power, weapon = WM.Aim(st, worm, st.wind)
        -- Not perfect: off by a little (Hard) or more (Easy).
        local off = level == "hard" and 3 or 9
        angle = angle + math.random(-off, off)
        if level ~= "hard" then power = math.max(0.1, math.min(1, power + (math.random() - 0.5) * 0.12)) end
        ApplyShot(FormatShot(worm.x, angle, power, weapon))
        if not over then ComputerTurn() end
        Render()
    end
    C_Timer.After(0.8, Try)
end

-- ============================================================
-- Games
-- ============================================================
local function StartComputer()
    if pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, lead, pending = false, nil, false, {}
    myTeam = 1
    modeView:Hide()
    gameView:Show()
    games = games + 1
    NewGame(math.random(1, 2000000000), games % 2 == 1 and 1 or 2)
end

-- Friend games: the leader (who challenged) makes each island and sends it;
-- the leader's team starts odd games, the other team even ones.
local function LeadNewGame()
    local seed = math.random(1, 2000000000)
    SendPending("seed" .. gameNo, "SEED:" .. gameNo .. ":" .. seed)
    NewGame(seed, gameNo % 2 == 1 and 1 or 2)
end

local function WaitForIsland()
    st, over, waitingSeed = nil, false, true
    queue, anim, view, aim = {}, nil, nil, nil
    Render()
end

local function StartFriend(op, iChallenged)
    if opponent ~= op or not pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, lead, gameNo, pending = true, op, iChallenged and true or false, 1, {}
    myTeam = lead and 1 or 2
    modeView:Hide()
    gameView:Show()
    if lead then LeadNewGame() else WaitForIsland() end
end

local function Rematch()
    gameNo = gameNo + 1
    if lead then LeadNewGame() else WaitForIsland() end
end

local function Resign()
    if over or not st then return end
    Finish(myTeam == 1 and 2 or 1, "You resigned.")
    if pvp then Send("RESIGN:" .. gameNo) end
    thinking = thinking + 1
    Render()
end

-- ============================================================
-- Messages from the friend
-- ============================================================
local function OnData(sender, data)
    if not pvp then return end
    local cmd, g, rest = data:match("^(%u+):(%d+):?(.*)$")
    g = tonumber(g)
    if not cmd then return end
    if cmd == "NEW" then
        if g == gameNo + 1 and over then Rematch() end
        return
    end
    if cmd == "SEED" then
        local seed = tonumber(rest)
        if lead or not seed then return end
        Send("A:" .. g .. ":seed" .. g)
        if g == gameNo + 1 and over then gameNo = g waitingSeed = true end
        if g == gameNo and waitingSeed then NewGame(seed, gameNo % 2 == 1 and 1 or 2) end
        return
    end
    if g ~= gameNo then return end
    if cmd == "A" then
        pending[rest] = nil
    elseif cmd == "RESIGN" then
        if not over and st then Finish(myTeam, ShortName(opponent or "?") .. " resigned. You win!") end
        Render()
    elseif cmd == "S" then
        local n, hash, text = rest:match("^(%d+):(%d+):(.+)$")
        n, hash = tonumber(n), tonumber(hash)
        if not n or not st then return end
        if n <= shotNo then Send("A:" .. gameNo .. ":s" .. n) return end -- (a resend: they missed my answer)
        if n ~= shotNo + 1 or over or turnTeam == myTeam or not ParseShot(text) then return end
        if hash ~= Hash() then
            -- The phones don't agree on the island: no winner.
            over, result = true, "Out of sync: no winner."
            Render()
            return
        end
        ApplyShot(text)
        Send("A:" .. gameNo .. ":s" .. n)
        Render()
    end
end

-- ============================================================
-- The loop: walking and aiming, flights, drawing
-- ============================================================
local function MouseAim(click)
    local a = aim
    if not (a and arena:IsMouseOver()) then return end
    local mx, my = GetCursorPosition()
    if not click and mx == mouseX and my == mouseY then return end
    mouseX, mouseY = mx, my
    local left, bottom = ui.world:GetLeft(), ui.world:GetBottom()
    if not left then return end
    local scale = arena:GetEffectiveScale()
    local dx, dy = (mx / scale - left) / S - a.x, (my / scale - bottom) / S - (a.y + 6)
    if dx * dx + dy * dy < 25 then return end
    a.angle = math.deg((math.atan2 or math.atan)(dy, dx))
    if a.angle < -90 then a.angle = a.angle + 360 end
    a.power = math.max(0.15, math.min(1, math.sqrt(dx * dx + dy * dy) / 140))
end

-- A flight starts showing, lands, and the blast settles.
local function Animate(dt)
    if not anim and #queue > 0 then
        anim = table.remove(queue, 1)
        anim.t = 0
        view = anim.before
        ui.ball:SetTexture(anim.weapon == "grenade" and (TEX .. "BmBomb") or (TEX .. "WormsRocket"))
        ui.ball:SetSize(anim.weapon == "grenade" and 8 or 10, anim.weapon == "grenade" and 8 or 10)
        ui.ball:Show()
    end
    if not anim then return end
    anim.t = anim.t + dt
    local pts = anim.path
    local n = #pts / 2
    local i = math.floor(anim.t / DOT) + 1
    if anim.landed then
        local bt = anim.t - anim.landed
        if bt < 0.45 and not anim.water then
            local r = (14 + 60 * bt / 0.45) * S * 1.5 * WM.RADIUS / 24
            ui.boom:SetSize(r, r)
            ui.boom:SetAlpha(1 - bt / 0.45)
            ui.boom:Show()
        else
            ui.boom:Hide()
        end
        view = nil -- (the island as it is now)
        if bt >= AFTER then anim = nil end
    elseif i >= n and not anim.hitAt and anim.weapon ~= "grenade" then
        -- A rocket lands first: it rests where it hit, a little dust (or a
        -- splash), and only then the blast. (Showing only: the game moved on
        -- when the shot was fired, and nothing else starts while this plays.)
        -- The grenade's fuse is its own delay, so it blows up at once.
        anim.hitAt = anim.t
        anim.camX = anim.x * S
        ui.ball:ClearAllPoints()
        ui.ball:SetPoint("CENTER", ui.world, "BOTTOMLEFT", anim.x * S, anim.y * S + 2)
        ui.ball:SetAlpha(1)
        ui.ball:SetShown(anim.y * S < AH - 4)
        ui.dust:ClearAllPoints()
        ui.dust:SetPoint("CENTER", ui.world, "BOTTOMLEFT", anim.x * S, anim.y * S)
        if anim.water then ui.dust:SetVertexColor(0.8, 0.9, 1) else ui.dust:SetVertexColor(0.55, 0.42, 0.28) end
        ui.dust:Show()
    elseif anim.hitAt and anim.t - anim.hitAt < IMPACT then
        local ht = (anim.t - anim.hitAt) / IMPACT
        ui.dust:SetSize(4 + 10 * ht, 3 + 5 * ht)
        ui.dust:SetAlpha(0.9 * (1 - ht))
    elseif anim.hitAt or i >= n then
        ui.dust:Hide()
        ui.ball:Hide()
        anim.landed = anim.t
        anim.camX = anim.x * S
        view = nil -- (the blast: the crater, the worms thrown)
        ui.boom:ClearAllPoints()
        ui.boom:SetPoint("CENTER", ui.world, "BOTTOMLEFT", anim.x * S, anim.y * S)
        -- Damage floats up from each worm hit.
        local k = 0
        for idx, dmg in pairs(anim.hurt or {}) do
            k = k + 1
            local f = ui.floats[k]
            local w = st.worms[idx]
            if f and w then
                f.t, f.x, f.y = 0, w.x * S, w.y * S + 18
                f.fs:SetText("-" .. dmg)
                f.fs:Show()
            end
        end
    else
        local x, y = pts[2 * i - 1] * S, pts[2 * i] * S
        anim.camX = x
        ui.ball:ClearAllPoints()
        -- (above the sky: held at the top edge, faded, so you can follow it)
        ui.ball:SetPoint("CENTER", ui.world, "BOTTOMLEFT", x, math.min(y, AH - 5))
        ui.ball:SetAlpha(y < AH - 4 and 1 or 0.45)
        ui.ball:Show()
        if i > 1 and ui.ball.SetRotation then
            local dx, dy = pts[2 * i - 1] - pts[2 * i - 3], pts[2 * i] - pts[2 * i - 2]
            ui.ball:SetRotation(anim.weapon == "grenade" and anim.t * 8 or (math.atan2 or math.atan)(dy, dx))
        end
    end
end

-- The camera (page pixels from the island's left end): it follows the worm
-- whose turn it is, then the shot and the blast. Q/E, the mouse wheel or
-- dragging with the right button pan it freely until the next turn or shot.
local function Camera(dt)
    local cam = ui.cam or 0
    local pan = (held.E and 1 or 0) - (held.Q and 1 or 0)
    if ui.drag then
        ui.target = ui.drag.cam - (GetCursorPosition() / arena:GetEffectiveScale() - ui.drag.x)
        ui.free = true
    elseif pan ~= 0 then
        ui.target = (ui.target or cam) + pan * 170 * dt
        ui.free = true
    end
    local key = st and (shotNo .. (anim and "a" or "w")) or "-"
    if key ~= ui.turnKey then ui.turnKey, ui.free = key, false end
    if not ui.free and st then
        local w = st.worms[turnWorm]
        local fx = anim and anim.camX
        if not anim and w then fx = ((MyWorm() and aim) and aim.x or w.x) * S end
        if fx then ui.target = fx - AW / 2 end
    end
    ui.target = math.max(0, math.min(WM.W * S - AW, ui.target or cam))
    if ui.drag or ui.snap then cam = ui.target else cam = cam + (ui.target - cam) * math.min(1, dt * 7) end
    ui.snap, ui.cam = nil, cam
    ui.world:ClearAllPoints()
    ui.world:SetPoint("BOTTOMLEFT", arena, "BOTTOMLEFT", -math.floor(cam + 0.5), 0)
end

local function Loop(dt)
    dt = math.min(dt or 0, 0.1)
    -- The sea and the clouds move.
    ui.waves = (ui.waves or 0) + dt
    for k, t in ipairs(ui.sea) do t:SetHeight(12 + 1.5 * math.sin(ui.waves * 2 + k * 2)) end
    for _, c in ipairs(ui.clouds) do
        -- (they drift with the wind, and a little with the camera: far away)
        c.x = (c.x + ((st and st.wind or 0) * 10 + 2) * c.speed * dt) % (AW + 60)
        c.tex:ClearAllPoints()
        c.tex:SetPoint("CENTER", arena, "TOPLEFT", (c.x - (ui.cam or 0) * 0.25 * c.speed) % (AW + 60) - 30, -c.y)
    end
    for _, f in ipairs(ui.floats) do
        if f.t then
            f.t = f.t + dt
            f.fs:ClearAllPoints()
            f.fs:SetPoint("BOTTOM", ui.world, "BOTTOMLEFT", f.x, f.y + f.t * 14)
            f.fs:SetAlpha(math.max(0, 1 - f.t / 1.4))
            if f.t > 1.4 then f.t = nil f.fs:Hide() end
        end
    end
    if not st then return end
    if MyWorm() then
        local a = Aim()
        local dir = ((held.RIGHT or held.D) and 1 or 0) - ((held.LEFT or held.A) and 1 or 0)
        if dir ~= 0 then
            a.walk = a.walk + 40 * dt
            while a.walk >= 1 do
                a.walk = a.walk - 1
                local probe = { x = a.x, y = a.y }
                WM.Walk(st, probe, a.x + dir)
                if math.abs(probe.x - a.startX) <= WM.WALK then a.x, a.y = probe.x, probe.y end
            end
            if (dir > 0 and a.angle > 90) or (dir < 0 and a.angle < 90) then a.angle = 180 - a.angle end
            ui.free = false -- (walking: the camera follows again)
        end
        local up = ((held.UP or held.W) and 1 or 0) - ((held.DOWN or held.S) and 1 or 0)
        if up ~= 0 then
            local left = a.angle > 90 and a.angle < 270
            local elev = left and (180 - a.angle) or (a.angle > 180 and a.angle - 360 or a.angle)
            elev = math.max(-80, math.min(88, elev + up * 60 * dt))
            a.angle = left and (180 - elev) or elev
        end
        if charge then a.power = math.min(1, 0.1 + (GetTime() - charge) / 1.5) end
        if not charge and dir == 0 and up == 0 then MouseAim() end
    end
    Animate(dt)
    Camera(dt)
    Render()
end

-- Finish every flight at once (tests).
local function Skip()
    while anim or #queue > 0 do Loop(0.1) if anim then anim.t = anim.t + 100 end end
    Loop(0)
end

-- Which way a worm looks: mine along the aim, the others at the nearest enemy.
local function FacesLeft(i, w, x)
    if aim and i == turnWorm and MyWorm() then return aim.angle > 90 and aim.angle < 270 end
    local best, bd
    for _, o in ipairs((view or st).worms) do
        if o.alive and o.team ~= w.team then
            local d = math.abs(o.x - x)
            if not bd or d < bd then best, bd = o, d end
        end
    end
    return best and best.x < x or x > WM.W / 2
end

-- One column of the island (only when its height changed: there are many).
local function DrawColumn(c, t, h)
    local shown = h > 0.5
    t:SetShown(shown)
    ui.grass[c]:SetShown(shown)
    ui.edge[c]:SetShown(shown)
    if shown then
        local u = (c % 32) / 32
        t:SetHeight(h)
        t:SetTexCoord(u, u + 1 / 32, 0, math.min(1, h / 256))
        ui.grass[c]:ClearAllPoints()
        ui.grass[c]:SetPoint("BOTTOMLEFT", (c - 1) * WM.COL * S, h - 2)
        ui.edge[c]:ClearAllPoints()
        ui.edge[c]:SetPoint("TOPLEFT", ui.grass[c], "BOTTOMLEFT", 0, 0)
    end
end

local function DrawIsland(v)
    for c, t in ipairs(ui.cols) do
        local h = (v and v.heights[c] or 0) * S
        if h ~= ui.colH[c] then ui.colH[c] = h DrawColumn(c, t, h) end
    end
end

-- The whole island small along the top: worms as dots, the part on screen lit.
local function DrawMini(v)
    local m = MW / WM.W
    for k, b in ipairs(ui.miniBars) do
        local h = v and v.heights[math.floor((k - 0.5) * WM.COLS / #ui.miniBars) + 1] or 0
        b:SetHeight(math.max(0.01, h / 170 * 10))
        b:SetShown(h > 2)
    end
    for i, d in ipairs(ui.miniWorms) do
        local w = v and v.worms[i]
        d:SetShown(w ~= nil and w.alive)
        d.back:SetShown(w ~= nil and w.alive)
        if w and w.alive then
            local c = TEAM[w.team] or TEAM[1]
            d:SetColorTexture(c[1], c[2], c[3], 1)
            d:ClearAllPoints()
            d:SetPoint("CENTER", ui.miniBg, "BOTTOMLEFT", w.x * m, math.min(10.5, w.y / 170 * 10 + 2.5))
        end
    end
    ui.miniView:ClearAllPoints()
    ui.miniView:SetPoint("BOTTOMLEFT", ui.miniBg, "BOTTOMLEFT", (ui.cam or 0) / (WM.W * S) * MW, 0)
end

local function DrawWorms(v, mine)
    for i, wt in ipairs(ui.worms) do
        local w = v and v.worms[i]
        local show = w ~= nil and w.alive
        wt.body:SetShown(show)
        wt.band:SetShown(show)
        wt.hp:SetShown(show)
        wt.hpBg:SetShown(show)
        if show then
            local x, y = w.x, w.y
            if mine and i == turnWorm and aim then x, y = aim.x, aim.y end
            local c = TEAM[w.team] or TEAM[1]
            local flip = FacesLeft(i, w, x)
            wt.body:SetTexCoord(flip and 1 or 0, flip and 0 or 1, 0, 1)
            wt.band:SetTexCoord(flip and 1 or 0, flip and 0 or 1, 0, 1)
            wt.band:SetVertexColor(c[1], c[2], c[3])
            wt.body:ClearAllPoints()
            wt.body:SetPoint("BOTTOM", ui.world, "BOTTOMLEFT", x * S, y * S - 2)
            wt.hp:SetText(tostring(w.hp))
            wt.hp:SetTextColor(1, 1, 1)
            wt.hpBg:SetColorTexture(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 0.9)
            wt.hpBg:SetWidth((wt.hp:GetStringWidth() or 10) + 4)
        end
    end
end

local function DrawAim(a)
    for i, d in ipairs(ui.dots) do
        d:SetShown(a and true or false)
        if a then
            local r = 8 + i * 4
            d:ClearAllPoints()
            d:SetPoint("CENTER", ui.world, "BOTTOMLEFT", (a.x + math.cos(math.rad(a.angle)) * r) * S,
                (a.y + 6 + math.sin(math.rad(a.angle)) * r) * S)
        end
    end
    ui.cross:SetShown(a and true or false)
    ui.powerBox:SetShown(a and true or false)
    if not a then return end
    local r = 8 + (#ui.dots + 2) * 4
    ui.cross:ClearAllPoints()
    ui.cross:SetPoint("CENTER", ui.world, "BOTTOMLEFT", (a.x + math.cos(math.rad(a.angle)) * r) * S,
        (a.y + 6 + math.sin(math.rad(a.angle)) * r) * S)
    -- Power: green to red.
    local p = a.power
    ui.powerFill:SetWidth(math.max(1, (ui.powerBox:GetWidth() - 2) * p))
    ui.powerFill:SetColorTexture(math.min(1, p * 2), math.min(1, 2 - p * 2), 0.15, 1)
    ui.aimFs:SetText(string.format("%s  angle %d", WEAPON_NAME[a.weapon],
        math.floor((a.angle > 90 and a.angle < 270) and (180 - a.angle) or a.angle)))
end

-- Wind: a bar from the middle, an arrowhead at its end.
local function DrawWind()
    local wind = st and st.wind or 0
    local half = ui.windBox:GetWidth() / 2 - 1
    local len = math.abs(wind) * half
    ui.windFill:ClearAllPoints()
    ui.windFill:SetWidth(math.max(0.01, len))
    if wind < 0 then ui.windFill:SetPoint("RIGHT", ui.windBox, "CENTER", 0, 0)
    else ui.windFill:SetPoint("LEFT", ui.windBox, "CENTER", 0, 0) end
    ui.windFill:SetShown(len >= 1)
    ui.windHead:SetShown(len >= 1)
    ui.windHead:ClearAllPoints()
    ui.windHead:SetPoint("CENTER", ui.windBox, "CENTER", (wind < 0 and -1 or 1) * (len + 2), 0)
    if ui.windHead.SetRotation then ui.windHead:SetRotation(wind < 0 and -math.pi / 2 or math.pi / 2) end
end

Render = function()
    if not gameView then return end
    DrawWind()
    if not st then
        DrawIsland(nil)
        DrawMini(nil)
        DrawWorms(nil)
        DrawAim(nil)
        ui.arrow:Hide()
        statusFs:SetText(waitingSeed and ("|cffaaaaaaWaiting for " .. TheirName() .. "...|r") or "")
        ui.aimFs:SetText("")
        return
    end
    local v = view or st
    DrawIsland(v)
    DrawMini(v)
    local mine = MyWorm()
    DrawWorms(v, mine)
    local active = not over and not Busy() and st.worms[turnWorm]
    ui.arrow:SetShown(active and true or false)
    if active then
        local x, y = active.x, active.y
        if mine and aim then x, y = aim.x, aim.y end
        ui.arrow:ClearAllPoints()
        ui.arrow:SetPoint("BOTTOM", ui.world, "BOTTOMLEFT", x * S, y * S + 24 + 2 * math.sin(GetTime() * 6))
    end
    local a = mine and aim or nil
    DrawAim(a)
    local wpn = (a and a.weapon) or PhoneWormsGame.weapon or "bazooka"
    if not a then ui.aimFs:SetText("") end
    for k, b in pairs(weaponBtns) do b.sel:SetShown(k == wpn) end
    fireBtn:SetAlpha(mine and 1 or 0.4)
    ui.hint:SetShown(mine ~= nil and not PhoneWormsGame.hinted)
    if over then
        statusFs:SetText("|cffffff00" .. (result or "Game over") .. "|r")
    elseif Busy() then
        statusFs:SetText("|cffaaaaaa...|r")
    elseif turnTeam == myTeam then
        statusFs:SetText("|cff88ccffYour turn|r")
    else
        statusFs:SetText("|cffff6644" .. TheirName() .. " is aiming...|r")
    end
    local function Hex(c) return format("%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
    tallyFs:SetText(format("|cff%sYou %d|r - |cff%s%d %s|r%s", Hex(TEAM[myTeam]), tally.me,
        Hex(TEAM[myTeam == 1 and 2 or 1]), tally.them, TheirName(),
        tally.draw > 0 and format("  |cff888888%d draw%s|r", tally.draw, tally.draw == 1 and "" or "s") or ""))
    levelBtn:SetShown(not pvp)
    resignBtn:SetShown(not over and st ~= nil)
    newBtn:SetShown(over or not pvp)
end

-- ============================================================
-- Friends list (challenge a friend), like Chess
-- ============================================================
local challengeRows, challengeScroll, challengeContent, challengeStatusFs = {}, nil, nil, nil
local searchText = ""
local pvpState = "idle"
local selectView, waitingView, incomingView, waitingTargetFs, waitingStatusFs, incomingFromFs, incomingGameFs

ShowSelectView = function()
    selectView:Show() waitingView:Hide() incomingView:Hide()
    pvpState = "idle"
end

local function ShowWaitingView(target)
    selectView:Hide() waitingView:Show() incomingView:Hide()
    pvpState = "waiting"
    waitingTargetFs:SetText("|cffffffff" .. ShortName(target or "?") .. "|r")
    waitingStatusFs:SetText("|cffaaaaaaChallenging...|r")
end

local function ShowIncomingView(from, gameName)
    selectView:Hide() waitingView:Hide() incomingView:Show()
    pvpState = "incoming"
    incomingFromFs:SetText("|cffffffff" .. from .. "|r")
    incomingGameFs:SetText("|cff44ff44wants to play " .. gameName .. "|r")
end

local function ShowModeView()
    if pvp and PhoneGameChallenge:GetState() == "active" then PhoneGameChallenge:Forfeit() end
    pvp, opponent, pending = false, nil, {}
    thinking = thinking + 1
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
    if waitingStatusFs then waitingStatusFs:SetText(text) end
    C_Timer.After(1.5, function() if pvpState == "waiting" then ShowSelectView() end end)
end

local function Register()
    PhoneGameChallenge:RegisterGame({
        id = GAME_ID,
        name = "Worms",
        onStart = StartFriend,
        onData = OnData,
        onEnd = function(reason)
            if reason == "forfeit" then
                if pvp and not over and st then Finish(myTeam, ShortName(opponent or "?") .. " left. You win!") end
                pending = {}
                Render()
            elseif reason == "decline" then BackToSelectSoon("|cffff4444Declined|r")
            elseif reason == "busy" then BackToSelectSoon("|cffff8800Busy|r")
            elseif reason == "timeout" then BackToSelectSoon("|cffff4444No response|r")
            end
        end,
        onIncoming = function(from, gameName)
            ShowIncomingView(from, gameName)
            if PhoneWormsGame.ForceShow then PhoneWormsGame.ForceShow(from, gameName) end
        end,
        onResponse = function() end,
        onSessionEnd = function() ShowSelectView() end,
    })
end

-- ============================================================
-- Init
-- ============================================================
local function Text(parent, size, flags)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    local f = fs:GetFont()
    if f then fs:SetFont(f, size, flags or "") end
    return fs
end

local function Button(parent, w, h, r, g, b, label, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(r, g, b, 0.95)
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
    icon:SetTexture(TEX .. "IconWorms")
    v.name = Text(v, 12, "OUTLINE")
    v.name:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    v.sub = Text(v, 9)
    v.sub:SetPoint("TOP", v.name, "BOTTOM", 0, -4)
    return v
end

local function KeyDown(key)
    held[key] = true
    if not MyWorm() then return end
    if key == "1" then SetWeapon("bazooka")
    elseif key == "2" then SetWeapon("grenade")
    elseif key == "SPACE" then charge = GetTime() Aim().power = 0.1 end
end

local function KeyUp(key)
    held[key] = nil
    if key == "SPACE" and charge then
        charge = nil
        Fire()
    end
end

-- (Built in pieces: WoW's Lua allows a function at most 60 upvalues.)
local function BuildModeView(parent)
    modeView = CreateFrame("Frame", nil, parent)
    modeView:SetAllPoints()
    selectView = CreateFrame("Frame", nil, modeView)
    selectView:SetAllPoints()
    local title = Text(selectView, 10, "OUTLINE")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cff40c0ffWorms|r")
    local ai = Button(selectView, 120, 28, 0.15, 0.25, 0.45, "Play vs Computer", 10)
    ai:SetPoint("TOP", 0, -24)
    ai:SetScript("OnClick", StartComputer)
    local header = Text(selectView, 9, "OUTLINE")
    header:SetPoint("TOP", ai, "BOTTOM", 0, -12)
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

    waitingView = CallScreen(modeView, "Worms")
    waitingTargetFs, waitingStatusFs = waitingView.name, waitingView.sub
    local cancel = Button(waitingView, 60, 24, 0.55, 0.10, 0.10, "Cancel", 10)
    cancel:SetPoint("BOTTOM", 0, 30)
    cancel:SetScript("OnClick", function()
        PhoneGameChallenge:CancelChallenge()
        ShowSelectView()
    end)

    incomingView = CallScreen(modeView, "Game Challenge!")
    incomingFromFs, incomingGameFs = incomingView.name, incomingView.sub
    local accept = Button(incomingView, 55, 24, 0.10, 0.50, 0.10, "Accept", 10)
    accept:SetPoint("BOTTOMRIGHT", incomingView, "BOTTOM", -4, 30)
    accept:SetScript("OnClick", function() PhoneGameChallenge:AcceptChallenge() end)
    local decline = Button(incomingView, 55, 24, 0.55, 0.10, 0.10, "Decline", 10)
    decline:SetPoint("BOTTOMLEFT", incomingView, "BOTTOM", 4, 30)
    decline:SetScript("OnClick", function()
        PhoneGameChallenge:DeclineChallenge()
        ShowSelectView()
    end)
end

-- The island: a sky with clouds, speckled earth with a grass edge, the sea;
-- the worms; the aim, the power and the wind over the sky.
local function Tex(layer, sub, path, w, h)
    local t = ui.world:CreateTexture(nil, layer, nil, sub)
    if path then t:SetTexture(TEX .. path) end
    if w then t:SetSize(w, h) end
    return t
end

local function BuildSky()
    local sky = arena:CreateTexture(nil, "BACKGROUND", nil, 0)
    sky:SetTexture(TEX .. "WormsSky")
    sky:SetAllPoints()
    ui.clouds = {}
    for i, c in ipairs({ { 40, 52, 46, 0.6 }, { 125, 72, 34, 1 }, { 170, 44, 26, 0.8 } }) do
        local t = arena:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetTexture(TEX .. "WormsCloud")
        t:SetSize(c[3], c[3] / 2)
        t:SetAlpha(0.85)
        ui.clouds[i] = { tex = t, x = c[1], y = c[2], speed = c[4] }
    end
    -- The sea: tiles side by side that bob up and down.
    ui.sea = {}
    for k = 1, math.ceil(WM.W * S / 60) do
        local t = Tex("OVERLAY", 3, "WormsSea", 60.5, 12)
        t:SetPoint("BOTTOMLEFT", (k - 1) * 60, 0)
        ui.sea[k] = t
    end
    ui.cols, ui.grass, ui.edge, ui.colH = {}, {}, {}, {}
    for c = 1, WM.COLS do
        local t = Tex("BORDER", 0, "WormsSoil")
        t:SetWidth(WM.COL * S + 0.3)
        t:SetPoint("BOTTOMLEFT", (c - 1) * WM.COL * S, 0)
        ui.cols[c] = t
        local g = Tex("BORDER", 2)
        g:SetSize(WM.COL * S + 0.3, 2)
        g:SetColorTexture(0.42, 0.82, 0.22, 1)
        ui.grass[c] = g
        local e = Tex("BORDER", 1)
        e:SetSize(WM.COL * S + 0.3, 2)
        e:SetColorTexture(0.2, 0.45, 0.12, 1)
        ui.edge[c] = e
    end
end

local function BuildWorms()
    ui.worms = {}
    for i = 1, 2 * WM.WORMS do
        local body = Tex("ARTWORK", 0, "WormsWorm", 18, 18)
        local band = Tex("ARTWORK", 1, "WormsBand")
        band:SetAllPoints(body)
        local hpBg = Tex("ARTWORK", 2)
        hpBg:SetSize(14, 8)
        hpBg:SetColorTexture(0, 0, 0, 0.55)
        hpBg:SetPoint("BOTTOM", body, "TOP", 0, 0)
        local hp = Text(ui.world, 7, "OUTLINE")
        hp:SetPoint("CENTER", hpBg, "CENTER", 0, 0)
        ui.worms[i] = { body = body, band = band, hp = hp, hpBg = hpBg }
    end
    ui.arrow = Tex("OVERLAY", 1, "WormsArrow", 9, 9)
    ui.dots = {}
    for i = 1, 5 do
        local d = Tex("OVERLAY", 1)
        d:SetSize(2, 2)
        d:SetColorTexture(1, 1, 1, 0.5 + i * 0.1)
        ui.dots[i] = d
    end
    ui.cross = Tex("OVERLAY", 2, "WormsCross", 10, 10)
    ui.ball = Tex("OVERLAY", 2)
    ui.ball:Hide()
    ui.dust = Tex("OVERLAY", 3, "BmBlob", 4, 3)
    ui.dust:Hide()
    ui.boom = Tex("OVERLAY", 4, "BmBlob")
    ui.boom:SetVertexColor(1, 0.55, 0.1)
    ui.boom:SetBlendMode("ADD")
    ui.boom:Hide()
    ui.floats = {}
    for i = 1, 4 do
        local fs = Text(ui.world, 9, "OUTLINE")
        fs:SetTextColor(1, 0.3, 0.2)
        fs:Hide()
        ui.floats[i] = { fs = fs }
    end
end

-- Along the top, the whole island small (the minimap).
local function BuildMini(top)
    ui.miniBg = top:CreateTexture(nil, "ARTWORK")
    ui.miniBg:SetSize(MW, 12)
    ui.miniBg:SetPoint("TOP", 0, -3)
    ui.miniBg:SetColorTexture(0.05, 0.12, 0.25, 0.55)
    local sea = top:CreateTexture(nil, "ARTWORK", nil, 1)
    sea:SetSize(MW, 1.5)
    sea:SetPoint("BOTTOMLEFT", ui.miniBg, "BOTTOMLEFT", 0, 0)
    sea:SetColorTexture(0.3, 0.55, 0.9, 0.9)
    ui.miniBars = {}
    for k = 1, MW / 2 do
        local b = top:CreateTexture(nil, "ARTWORK", nil, 2)
        b:SetWidth(2)
        b:SetPoint("BOTTOMLEFT", ui.miniBg, "BOTTOMLEFT", (k - 1) * 2, 0)
        b:SetColorTexture(0.45, 0.75, 0.3, 0.95)
        ui.miniBars[k] = b
    end
    ui.miniView = top:CreateTexture(nil, "ARTWORK", nil, 3)
    ui.miniView:SetSize(AW / (WM.W * S) * MW, 12)
    ui.miniView:SetColorTexture(1, 1, 1, 0.22)
    ui.miniWorms = {}
    for i = 1, 2 * WM.WORMS do
        local d = top:CreateTexture(nil, "OVERLAY", nil, 1)
        d:SetSize(3, 3)
        d.back = top:CreateTexture(nil, "OVERLAY", nil, 0)
        d.back:SetSize(5, 5)
        d.back:SetPoint("CENTER", d, "CENTER")
        d.back:SetColorTexture(0, 0, 0, 0.85)
        ui.miniWorms[i] = d
    end
end

-- Over the sky: the minimap, the aim and power (left), the wind (right), a hint.
local function BuildHud()
    local top = CreateFrame("Frame", nil, arena)
    top:SetAllPoints()
    top:SetFrameLevel(arena:GetFrameLevel() + 3)
    BuildMini(top)
    ui.aimFs = Text(top, 8, "OUTLINE")
    ui.aimFs:SetPoint("TOPLEFT", 4, -18)
    ui.powerBox = top:CreateTexture(nil, "ARTWORK")
    ui.powerBox:SetSize(54, 5)
    ui.powerBox:SetPoint("TOPLEFT", 4, -29)
    ui.powerBox:SetColorTexture(0, 0, 0, 0.5)
    ui.powerFill = top:CreateTexture(nil, "OVERLAY")
    ui.powerFill:SetHeight(3)
    ui.powerFill:SetPoint("LEFT", ui.powerBox, "LEFT", 1, 0)
    local wl = Text(top, 8, "OUTLINE")
    wl:SetPoint("TOPRIGHT", -4, -18)
    wl:SetText("Wind")
    ui.windBox = top:CreateTexture(nil, "ARTWORK")
    ui.windBox:SetSize(54, 5)
    ui.windBox:SetPoint("TOPRIGHT", -4, -29)
    ui.windBox:SetColorTexture(0, 0, 0, 0.5)
    local tick = top:CreateTexture(nil, "OVERLAY", nil, 1)
    tick:SetSize(1, 7)
    tick:SetPoint("CENTER", ui.windBox, "CENTER")
    tick:SetColorTexture(1, 1, 1, 0.8)
    ui.windFill = top:CreateTexture(nil, "OVERLAY")
    ui.windFill:SetHeight(3)
    ui.windFill:SetColorTexture(0.75, 0.9, 1, 1)
    ui.windHead = top:CreateTexture(nil, "OVERLAY", nil, 2)
    ui.windHead:SetSize(7, 7)
    ui.windHead:SetTexture(TEX .. "WormsArrow")
    ui.windHead:SetVertexColor(0.75, 0.9, 1)
    ui.hint = Text(top, 8, "OUTLINE")
    ui.hint:SetPoint("TOP", 0, -40)
    ui.hint:SetWidth(AW - 20)
    ui.hint:SetText("Mouse aims, click fires\n|cffccccccor arrows + hold Space\nQ/E or right-drag: look around|r")
end

local function BuildArena()
    arena = CreateFrame("Button", nil, gameView)
    arena:SetSize(AW, AH)
    arena:SetPoint("TOP", 0, -38)
    arena:SetClipsChildren(true)
    ui.world = CreateFrame("Frame", nil, arena)
    ui.world:SetSize(WM.W * S, AH)
    ui.world:SetPoint("BOTTOMLEFT")
    ui.world:SetFrameLevel(arena:GetFrameLevel() + 1)
    local frame = gameView:CreateTexture(nil, "BACKGROUND")
    frame:SetPoint("TOPLEFT", arena, "TOPLEFT", -2, 2)
    frame:SetPoint("BOTTOMRIGHT", arena, "BOTTOMRIGHT", 2, -2)
    frame:SetColorTexture(0.05, 0.05, 0.07, 1)
    BuildSky()
    BuildWorms()
    BuildHud()
    arena:RegisterForClicks("LeftButtonUp")
    arena:SetScript("OnClick", function() if MyWorm() then MouseAim(true) Fire() end end)
    arena:SetScript("OnUpdate", function(_, elapsed) Loop(elapsed) end)
    -- Looking around: drag with the right button, or the mouse wheel.
    arena:SetScript("OnMouseDown", function(_, button)
        if button == "RightButton" then
            ui.drag = { x = GetCursorPosition() / arena:GetEffectiveScale(), cam = ui.cam or 0 }
        end
    end)
    arena:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then ui.drag = nil end end)
    arena:EnableMouseWheel(true)
    arena:SetScript("OnMouseWheel", function(_, delta)
        ui.target, ui.free = (ui.target or ui.cam or 0) - delta * 45, true
    end)
end

local function NewClicked()
    if pvp then
        if not over then return end
        Send("NEW:" .. (gameNo + 1))
        Rematch()
    else
        games = games + 1
        NewGame(math.random(1, 2000000000), games % 2 == 1 and 1 or 2)
    end
end

-- Under the island: the weapons and Fire; New, Resign, Back; Easy/Hard.
local function BuildControls()
    for i, wpn in ipairs({ "bazooka", "grenade" }) do
        local b = Button(gameView, 58, 18, 0.2, 0.22, 0.28, "", 8)
        b:SetPoint("TOPLEFT", arena, "BOTTOMLEFT", (i - 1) * 61, -4)
        b.sel = b:CreateTexture(nil, "BORDER")
        b.sel:SetAllPoints()
        b.sel:SetColorTexture(0.22, 0.45, 0.25, 1)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetSize(12, 12)
        icon:SetPoint("LEFT", 4, 0)
        icon:SetTexture(TEX .. (wpn == "bazooka" and "WormsRocket" or "BmBomb"))
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", icon, "RIGHT", 2, 0)
        b.label:SetText("|cffffffff" .. WEAPON_NAME[wpn] .. "|r")
        b:SetScript("OnClick", function() SetWeapon(wpn) end)
        weaponBtns[wpn] = b
    end
    fireBtn = Button(gameView, 54, 18, 0.7, 0.25, 0.1, "FIRE", 9)
    fireBtn:SetPoint("TOPRIGHT", arena, "BOTTOMRIGHT", 0, -4)
    fireBtn:SetScript("OnClick", Fire)

    newBtn = Button(gameView, 50, 18, 0.2, 0.35, 0.5, "New", 8)
    newBtn:SetPoint("BOTTOMRIGHT", gameView, "BOTTOM", -28, 4)
    newBtn:SetScript("OnClick", NewClicked)
    resignBtn = Button(gameView, 50, 18, 0.45, 0.3, 0.1, "Resign", 8)
    resignBtn:SetPoint("BOTTOM", gameView, "BOTTOM", 0, 4)
    resignBtn:SetScript("OnClick", Resign)
    local back = Button(gameView, 50, 18, 0.4, 0.2, 0.2, "Back", 8)
    back:SetPoint("BOTTOMLEFT", gameView, "BOTTOM", 28, 4)
    back:SetScript("OnClick", ShowModeView)

    levelBtn = Button(gameView, 40, 14, 0.25, 0.27, 0.33, "", 8)
    levelBtn:SetPoint("TOPRIGHT", -4, -2)
    local help = ns.HelpButton(gameView, "How to play Worms", {
        { "Aim", "Mouse over the island" },
        { "Fire", "Click, or the FIRE button" },
        { "Walk and aim", "Arrows or WASD" },
        { "Power", "Hold Space, let go to fire" },
        { "Weapon", "1 Bazooka, 2 Grenade" },
        { "Look around", "Q / E, mouse wheel, or drag with the right button" },
    }, "Take turns. The wind blows the Bazooka; the Grenade bounces and goes off after 3 seconds. The sea drowns. The last team with worms wins.")
    help:SetPoint("RIGHT", levelBtn, "LEFT", -4, 0)
    local function ShowLevel() levelBtn.label:SetText(level == "hard" and "|cffff6644Hard|r" or "|cff88ff88Easy|r") end
    ShowLevel()
    levelBtn:SetScript("OnClick", function()
        level = level == "hard" and "easy" or "hard"
        if HearthPhoneDB then HearthPhoneDB.wormsLevel = level end
        ShowLevel()
    end)
end

function PhoneWormsGame:Init(parent)
    if gameFrame then return end
    gameFrame = parent
    Register()
    level = HearthPhoneDB and HearthPhoneDB.wormsLevel or "easy"
    BuildModeView(parent)

    gameView = CreateFrame("Frame", nil, parent)
    gameView:SetAllPoints()
    gameView:Hide()
    local gt = Text(gameView, 10, "OUTLINE")
    gt:SetPoint("TOPLEFT", 4, -2)
    gt:SetText("|cff40c0ffWorms|r")
    statusFs = Text(gameView, 9)
    statusFs:SetPoint("TOP", 0, -15)
    tallyFs = Text(gameView, 8)
    tallyFs:SetPoint("TOP", statusFs, "BOTTOM", 0, -2)
    BuildArena()
    BuildControls()

    -- Keys only while the page is up; only the game's own keys.
    local keyFrame = CreateFrame("Frame", nil, parent)
    keyFrame:SetAllPoints(parent)
    ns.KeyEnable(keyFrame, false)
    ns.KeyProp(keyFrame, true)
    ns.OwnKeys(keyFrame, KEYS, KeyDown, KeyUp)
    PhoneWormsGame.keyFrame = keyFrame

    ShowModeView()
end

function PhoneWormsGame:OnShow()
    visible = true
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, true)
        ns.KeyProp(self.keyFrame, true)
    end
    if modeView and modeView:IsShown() then
        if PhonePresence then PhonePresence:PingFriends() end
        RefreshChallengeList()
        C_Timer.After(1.5, function()
            if visible and modeView and modeView:IsShown() then RefreshChallengeList() end
        end)
    end
end

function PhoneWormsGame:OnHide()
    visible = false
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, false)
        ns.KeyProp(self.keyFrame, true)
    end
    wipe(held)
    charge, ui.drag = nil, nil
end

-- (for the tests)
PhoneWormsGame._test = {
    WM = WM, Hash = function() return Hash() end, Loop = Loop, Skip = Skip,
    state = function() return { st = st, turnTeam = turnTeam, turnWorm = turnWorm, shotNo = shotNo, myTeam = myTeam,
        over = over, result = result, pvp = pvp, lead = lead, gameNo = gameNo, waitingSeed = waitingSeed, tally = tally,
        pending = pending, aim = aim, busy = Busy(),
        phase = anim and (anim.landed and "blast" or anim.hitAt and "impact" or "flight") or nil,
        cam = ui.cam, free = ui.free,
        shown = view } end,
    Computer = StartComputer,
    Friend = StartFriend,
    Data = OnData,
    MyTurn = function() return MyWorm() ~= nil end,
    SetAim = function(angle, power, weapon)
        local a = Aim()
        a.angle, a.power = angle, power
        if weapon then a.weapon = weapon end
    end,
    Fire = Fire,
    Key = KeyDown, KeyUp = KeyUp,
    New = function() newBtn:GetScript("OnClick")() end,
    Resign = Resign,
    SetLevel = function(l) level = l end,
    Format = FormatShot,
    Apply = ApplyShot,
}
