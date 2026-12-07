-- PhoneBomberman: you against one to three computer bombers in an arena of
-- walls and bricks. Drop bombs, blow up bricks (some hide power-ups: more
-- bombs, bigger blasts, faster feet) and the others; last one standing wins.
--
-- The engine (rules and computer players) is Fun 'n' Games' Bomberman,
-- unchanged: plain data, whole numbers, its own seeded random numbers.
--   local st = BM.New({ seed = 42, seats = 4, cpus = { [2] = true, ... } })
--   BM.Command(st, seat, { type = "dir", d = "U" })   -- "U" "D" "L" "R" or "" (stand)
--   BM.Command(st, seat, { type = "bomb" })
--   BM.Step(st)                                        -- one step of STEP seconds
local _, ns = ...

local BM = {}

BM.W, BM.H = 15, 13
BM.STEP = 0.05     -- seconds per step
BM.SUB = 16        -- position units per tile
BM.FUSE = 50       -- steps until a bomb goes off (2.5 s)
BM.FLAME = 10      -- steps a blast burns
BM.LIMIT = 20 * 180 -- steps in a round (3 minutes), then the arena closes in
BM.MAX_BOMBS, BM.MAX_RANGE, BM.MAX_SPEED = 6, 7, 4

local DIRS = { U = { 0, -1 }, D = { 0, 1 }, L = { -1, 0 }, R = { 1, 0 } }
local OPP = { U = "D", D = "U", L = "R", R = "L" }
local STARTS = { { 2, 2 }, { 14, 12 }, { 14, 2 }, { 2, 12 } }
BM.STARTS = STARTS

-- Its own random numbers (the same on every client).
local function Rand(st, n)
    st.rand = (st.rand * 16807) % 2147483647
    return st.rand % n + 1
end

local function Key(x, y) return y * 32 + x end
BM.Key = Key

function BM.New(o)
    local st = { w = BM.W, h = BM.H, rand = (o.seed or 1) % 2147483646 + 1, time = 0, grid = {}, players = {},
        bombs = {}, flames = {}, power = {}, events = {}, cpus = o.cpus or {} }
    for y = 1, BM.H do
        st.grid[y] = {}
        for x = 1, BM.W do
            local wall = x == 1 or y == 1 or x == BM.W or y == BM.H or (x % 2 == 1 and y % 2 == 1)
            st.grid[y][x] = wall and "#" or ""
        end
    end
    -- Bricks everywhere but the corners where players start.
    local clear = {}
    for _, s in ipairs(STARTS) do
        for _, d in ipairs({ { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do clear[Key(s[1] + d[1], s[2] + d[2])] = true end
    end
    for y = 2, BM.H - 1 do
        for x = 2, BM.W - 1 do
            if st.grid[y][x] == "" and not clear[Key(x, y)] and Rand(st, 100) <= 70 then st.grid[y][x] = "b" end
        end
    end
    for seat = 1, o.seats or 2 do
        local s = STARTS[seat]
        st.players[seat] = { seat = seat, tx = s[1], ty = s[2], nx = s[1], ny = s[2], p = 0, want = "", alive = true,
            bombs = 1, range = 2, speed = 2 }
    end
    return st
end

local function BombAt(st, x, y)
    for _, b in ipairs(st.bombs) do if b.x == x and b.y == y then return b end end
end
BM.BombAt = BombAt

-- Can a player step onto (x, y)?
local function Free(st, x, y)
    local row = st.grid[y]
    return row and row[x] == "" and not BombAt(st, x, y)
end
BM.Free = Free

-- The tile a player mostly stands on.
function BM.Tile(pl)
    if pl.p * 2 < BM.SUB then return pl.tx, pl.ty end
    return pl.nx, pl.ny
end

function BM.Command(st, seat, cmd)
    local pl = st.players[seat]
    if not pl or not pl.alive or type(cmd) ~= "table" then return end
    if cmd.type == "dir" then
        if cmd.d == "" or DIRS[cmd.d] then pl.want = cmd.d end
    elseif cmd.type == "bomb" then
        pl.wantBomb = true
    end
end

local function Explode(st, b)
    for i, o in ipairs(st.bombs) do if o == b then table.remove(st.bombs, i) break end end
    local owner = st.players[b.owner]
    if owner then owner.out = math.max(0, (owner.out or 1) - 1) end
    local function Burn(x, y)
        st.flames[Key(x, y)] = BM.FLAME
    end
    Burn(b.x, b.y)
    table.insert(st.events, { kind = "boom", x = b.x, y = b.y })
    for _, name in ipairs({ "U", "R", "D", "L" }) do
        local d = DIRS[name]
        for k = 1, b.range do
            local x, y = b.x + d[1] * k, b.y + d[2] * k
            local cell = st.grid[y] and st.grid[y][x]
            if cell == nil or cell == "#" then break end
            if cell == "b" then
                -- A brick burns and stops the blast; maybe a power-up inside.
                st.grid[y][x] = ""
                Burn(x, y)
                local roll = Rand(st, 100)
                if roll <= 12 then st.power[Key(x, y)] = "bomb"
                elseif roll <= 24 then st.power[Key(x, y)] = "fire"
                elseif roll <= 32 then st.power[Key(x, y)] = "speed" end
                st.freshPower = st.freshPower or {}
                st.freshPower[Key(x, y)] = true
                break
            end
            Burn(x, y)
            -- A power-up in the open burns away.
            if st.power[Key(x, y)] and not (st.freshPower and st.freshPower[Key(x, y)]) then st.power[Key(x, y)] = nil end
            local other = BombAt(st, x, y)
            if other then other.t = 0 end -- (goes off this step too: a chain)
        end
    end
end

local function Move(st, pl)
    local S = BM.SUB
    -- Turn round at once.
    local dir = pl.dir
    if pl.want ~= "" and dir and pl.want == OPP[dir] and pl.p > 0 then
        pl.tx, pl.nx = pl.nx, pl.tx
        pl.ty, pl.ny = pl.ny, pl.ty
        pl.p = S - pl.p
        pl.dir = pl.want
        dir = pl.want
    end
    if pl.p == 0 then
        -- At a tile: start towards the wanted neighbour if it's free; a turn
        -- asked for too early (into a wall) keeps you going the way you were.
        local was = pl.dir or pl.lastDir
        pl.dir = nil
        if pl.want ~= "" then
            local d = DIRS[pl.want]
            if Free(st, pl.tx + d[1], pl.ty + d[2]) then
                pl.nx, pl.ny, pl.dir = pl.tx + d[1], pl.ty + d[2], pl.want
            elseif was and was ~= pl.want and was ~= OPP[pl.want] then
                local k = DIRS[was]
                if Free(st, pl.tx + k[1], pl.ty + k[2]) then pl.nx, pl.ny, pl.dir = pl.tx + k[1], pl.ty + k[2], was end
            end
        end
        if not pl.dir then pl.lastDir = nil return end
        pl.lastDir = pl.dir
    end
    pl.p = pl.p + pl.speed
    if pl.p >= S then
        pl.tx, pl.ty = pl.nx, pl.ny
        local over = pl.p - S
        pl.p = 0
        if st.cpus[pl.seat] then BM.Think(st, pl.seat) end -- (a new tile: look again)
        -- Keep going without a stop if the way on is free.
        if pl.want ~= "" and over > 0 then
            local d = DIRS[pl.want]
            if Free(st, pl.tx + d[1], pl.ty + d[2]) then
                pl.nx, pl.ny, pl.dir, pl.p = pl.tx + d[1], pl.ty + d[2], pl.want, over
            end
        end
    end
end

-- One step of the game.
function BM.Step(st)
    if st.over then return st.events end
    st.time = st.time + 1
    st.freshPower = nil
    for seat, pl in ipairs(st.players) do
        if pl.alive then
            if st.cpus[seat] and st.time % 5 == seat % 5 then BM.Think(st, seat) end
            if pl.wantBomb then
                pl.wantBomb = nil
                local x, y = BM.Tile(pl)
                if (pl.out or 0) < pl.bombs and not BombAt(st, x, y) then
                    table.insert(st.bombs, { x = x, y = y, t = BM.FUSE, owner = seat, range = pl.range })
                    pl.out = (pl.out or 0) + 1
                    table.insert(st.events, { kind = "bomb", x = x, y = y, seat = seat })
                end
            end
            Move(st, pl)
            -- Power-ups.
            local x, y = BM.Tile(pl)
            local pw = st.power[Key(x, y)]
            if pw then
                st.power[Key(x, y)] = nil
                if pw == "bomb" then pl.bombs = math.min(BM.MAX_BOMBS, pl.bombs + 1)
                elseif pw == "fire" then pl.range = math.min(BM.MAX_RANGE, pl.range + 1)
                elseif pw == "speed" then pl.speed = math.min(BM.MAX_SPEED, pl.speed + 1) end
                table.insert(st.events, { kind = "power", seat = seat, what = pw })
            end
        end
    end
    -- Bombs: the fuses burn down, blasts set off others (chains).
    for _, b in ipairs(st.bombs) do b.t = b.t - 1 end
    local again = true
    while again do
        again = false
        for _, b in ipairs(st.bombs) do
            if b.t <= 0 then
                Explode(st, b)
                again = true
                break
            end
        end
    end
    -- The arena closes in after the time limit: walls fall from the edge.
    if st.time > BM.LIMIT and st.time % 10 == 0 then
        local n = (st.time - BM.LIMIT) / 10
        local ring, k = 1, n
        local per = function(r) return 2 * ((BM.W - 2 * r) + (BM.H - 2 * r)) - 4 end
        while ring < 6 and k > per(ring) do k = k - per(ring) ring = ring + 1 end
        -- (the k-th tile of ring `ring`, clockwise from its top-left)
        local x0, y0, x1, y1 = 1 + ring, 1 + ring, BM.W - ring, BM.H - ring
        local x, y = x0, y0
        local w, h = x1 - x0, y1 - y0
        local i = k - 1
        if i < w then x = x0 + i
        elseif i < w + h then x, y = x1, y0 + (i - w)
        elseif i < 2 * w + h then x, y = x1 - (i - w - h), y1
        else y = y1 - (i - 2 * w - h) end
        if st.grid[y] and st.grid[y][x] then
            st.grid[y][x] = "#"
            st.power[Key(x, y)] = nil
            local b = BombAt(st, x, y)
            if b then
                for i2, o in ipairs(st.bombs) do if o == b then table.remove(st.bombs, i2) break end end
                local owner = st.players[b.owner]
                if owner then owner.out = math.max(0, (owner.out or 1) - 1) end
            end
            for _, pl in ipairs(st.players) do
                local px, py = BM.Tile(pl)
                local into = pl.p > 0 and pl.nx == x and pl.ny == y
                if pl.alive and ((px == x and py == y) or into) then pl.alive = false table.insert(st.events, { kind = "dead", seat = pl.seat }) end
            end
        end
    end
    -- Flames burn out; anyone standing in one is out.
    for k, t in pairs(st.flames) do
        if t <= 1 then st.flames[k] = nil else st.flames[k] = t - 1 end
    end
    for seat, pl in ipairs(st.players) do
        if pl.alive then
            local x, y = BM.Tile(pl)
            if st.flames[Key(x, y)] then
                pl.alive = false
                table.insert(st.events, { kind = "dead", seat = seat })
            end
        end
    end
    local alive, last, humans, people = 0, nil, 0, 0
    for seat, pl in ipairs(st.players) do
        if pl.alive then alive, last = alive + 1, seat end
        if not st.cpus[seat] then
            people = people + 1
            if pl.alive then humans = humans + 1 end
        end
    end
    if alive <= 1 or (people > 0 and humans == 0) then
        st.over = true
        st.winner = alive <= 1 and (last or 0) or -1 -- (-1: the computers are left)
        table.insert(st.events, { kind = "over", winner = st.winner })
    end
    local ev = st.events
    st.events = {}
    return ev
end

-- A fingerprint of the game (lockstep checks the clients agree).
function BM.Hash(st)
    local a, b = st.time, 0
    for seat, pl in ipairs(st.players) do
        a = (a * 31 + pl.tx * 7 + pl.ty * 13 + pl.p + (pl.alive and 1 or 0) + seat) % 1000000007
    end
    for _, bomb in ipairs(st.bombs) do b = (b * 17 + bomb.x * 3 + bomb.y * 5 + bomb.t) % 1000000007 end
    for y = 1, BM.H do
        for x = 1, BM.W do
            local c = st.grid[y][x]
            b = (b * 3 + (c == "b" and 1 or (c == "#" and 2 or 0))) % 1000000007
        end
    end
    return a .. ":" .. b .. ":" .. st.rand
end

---------------------------------------------------------------------------
-- The computer: get out of blasts, bomb bricks and players when there's a
-- way out, pick up power-ups, wander.
---------------------------------------------------------------------------
-- Tiles that a blast will reach (from every bomb on the board), plus flames.
local function Danger(st, extra)
    local d = {}
    for k in pairs(st.flames) do d[k] = 0 end
    local list = {}
    for _, b in ipairs(st.bombs) do table.insert(list, b) end
    if extra then table.insert(list, extra) end
    for _, b in ipairs(list) do
        local function Mark(x, y)
            local k = Key(x, y)
            if not d[k] or d[k] > b.t then d[k] = b.t end
        end
        Mark(b.x, b.y)
        for _, dir in pairs(DIRS) do
            for k = 1, b.range do
                local x, y = b.x + dir[1] * k, b.y + dir[2] * k
                local c = st.grid[y] and st.grid[y][x]
                if c == nil or c == "#" then break end
                Mark(x, y)
                if c == "b" then break end
            end
        end
    end
    return d
end
BM.Danger = Danger

local ORDER = { "U", "R", "D", "L" }

-- Breadth-first from (x, y) over free tiles: the first tile where goal(x, y)
-- is true, and the first step towards it. avoid: tiles not to walk through.
local function Search(st, x, y, goal, avoid, limit)
    local seen = { [Key(x, y)] = true }
    local queue = { { x, y, nil, 0 } }
    local head = 1
    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        if goal(cur[1], cur[2]) and cur[4] > 0 then return cur[1], cur[2], cur[3], cur[4] end
        if cur[4] < (limit or 30) then
            for _, name in ipairs(ORDER) do
                local d = DIRS[name]
                local nx, ny = cur[1] + d[1], cur[2] + d[2]
                local k = Key(nx, ny)
                if not seen[k] and Free(st, nx, ny) and not (avoid and avoid[k]) then
                    seen[k] = true
                    table.insert(queue, { nx, ny, cur[3] or name, cur[4] + 1 })
                end
            end
        end
    end
end

function BM.Think(st, seat)
    local pl = st.players[seat]
    local x, y = BM.Tile(pl)
    if pl.p ~= 0 then return end -- (decide at tile centres)
    local danger = Danger(st)
    -- In a blast's way: run to the nearest safe tile.
    if danger[Key(x, y)] then
        local burning = {}
        for k in pairs(st.flames) do burning[k] = true end
        for k, t in pairs(danger) do if t <= 8 then burning[k] = true end end
        burning[Key(x, y)] = nil
        local _, _, step = Search(st, x, y, function(a, b) return not danger[Key(a, b)] end, burning, 12)
        if not step then _, _, step = Search(st, x, y, function(a, b) return not danger[Key(a, b)] end, nil, 12) end
        pl.want = step or ""
        return
    end
    local safe = {}
    for k, t in pairs(danger) do if t <= 12 then safe[k] = true end end
    -- Something worth a bomb next to me (a brick, or a player in reach)?
    local worth = false
    for _, d in pairs(DIRS) do
        for k = 1, pl.range do
            local nx, ny = x + d[1] * k, y + d[2] * k
            local c = st.grid[ny] and st.grid[ny][nx]
            if c == nil or c == "#" then break end
            if c == "b" then
                if k == 1 then worth = true end
                break
            end
            for s2, o in ipairs(st.players) do
                local ox, oy = BM.Tile(o)
                if s2 ~= seat and o.alive and ox == nx and oy == ny then worth = true end
            end
        end
    end
    if worth and (pl.out or 0) < pl.bombs and not BombAt(st, x, y) then
        local mine = { x = x, y = y, t = BM.FUSE, range = pl.range }
        local d2 = Danger(st, mine)
        local ex = Search(st, x, y, function(a, b) return not d2[Key(a, b)] end, nil, 8)
        if ex then
            pl.wantBomb = true
            pl.want = ""
            return
        end
    end
    -- Go for a power-up, a brick or a player.
    local function Goal(a, b)
        if st.power[Key(a, b)] then return true end
        for _, d in pairs(DIRS) do
            local c = st.grid[b + d[2]] and st.grid[b + d[2]][a + d[1]]
            if c == "b" then return true end
        end
        for s2, o in ipairs(st.players) do
            local ox, oy = BM.Tile(o)
            if s2 ~= seat and o.alive and math.abs(ox - a) + math.abs(oy - b) <= 1 then return true end
        end
        return false
    end
    local _, _, step = Search(st, x, y, Goal, safe, 30)
    if step then
        pl.want = step
    else
        -- Nothing to do: stand still or a random safe step.
        local options = {}
        for _, name in ipairs(ORDER) do
            local d = DIRS[name]
            if Free(st, x + d[1], y + d[2]) and not safe[Key(x + d[1], y + d[2])] then table.insert(options, name) end
        end
        pl.want = #options > 0 and options[Rand(st, #options)] or ""
    end
end

---------------------------------------------------------------------------
-- The phone app
---------------------------------------------------------------------------
PhoneBombermanGame = {}

local ART = "Interface\\AddOns\\HearthPhone\\Textures\\"
local GAME_ID = "bomberman"
local T = 12 -- pixels per tile
local RESTART_WAIT = 0.6
local COLORS = { { 1, 1, 1 }, { 0.35, 0.55, 1 }, { 1, 0.35, 0.35 }, { 0.35, 1, 0.4 } }
local COLOR_NAMES = { "white", "blue", "red", "green" }
local POWER_ICON = { bomb = "Interface\\Icons\\INV_Misc_Bomb_05", fire = "Interface\\Icons\\Spell_Fire_Fireball02",
    speed = "Interface\\Icons\\Ability_Rogue_Sprint" }
local KEY_DIR = { W = "U", UP = "U", S = "D", DOWN = "D", A = "L", LEFT = "L", D = "R", RIGHT = "R" }

---------------------------------------------------------------------------
-- Friend play: both phones run the same game in lockstep. Only key commands
-- travel: what I press during turn k is played at turn k + DELAY on both
-- phones, and a turn runs only when both players' commands for it are in.
-- A turn is 0.25 s (5 steps), so one message a turn = 4 a second, dealt over
-- six whisper prefixes (WoW allows each about one a second after a burst of
-- ten). Every message repeats all my turns the friend hasn't confirmed, so a
-- lost one is covered by the next; when nothing moves, it's resent each second.
-- A fingerprint of the game travels along: a mismatch ends the round.
--
-- Message: "<round>:<from>:<ack>:<hashTurn>:<hash>:<cmd>,<cmd>,..."
--   cmd per turn: "" (no change), a direction U D L R or S (stand), then B (bomb)
---------------------------------------------------------------------------
local NET = {
    TURN = 0.25, DELAY = 2, WINDOW = 24, QUIET = 15, RESEND = 1, WAIT_TEXT = 1.5,
    PREFIXES = { "HPBomb1", "HPBomb2", "HPBomb3", "HPBomb4", "HPBomb5", "HPBomb6" },
}
NET.PER = math.floor(NET.TURN / BM.STEP + 0.5)
NET.IS_PREFIX = {}
for _, p in ipairs(NET.PREFIXES) do NET.IS_PREFIX[p] = true end

local st                     -- the game (nil before the first round)
local mySeat = 1
local running, paused, over = false, false, false
local overAt = 0
local acc, frac = 0, 0
local dir, lastKey = "", nil
local held = {}
local arena, tiles, fire, powers, bombTex, bombers = nil, {}, {}, {}, {}, {}
local msgText, topText, cpuBtn, cpuTxt, hintText
local pvp                    -- { opponent, host, g, tally, wantNew } while playing a friend
local net                    -- this friend round's lockstep state
local tallies = {}           -- per opponent: { me, them }
local view = {}              -- mode, select, waiting, incoming, game, list...

local function Cpus() return HearthPhoneDB and HearthPhoneDB.bmCpus or 3 end
local function PvpCpus() return HearthPhoneDB and HearthPhoneDB.bmPvpCpus or 0 end
local function Wins() return HearthPhoneDB and HearthPhoneDB.bmWins or 0 end

local function ShortName(name)
    local id = name and ns.SenderId(name)
    return id and ns.Display(id) or tostring(name or "?")
end

local function TheirSeat() return mySeat == 1 and 2 or 1 end

local function CpuLabel()
    if not cpuTxt then return end
    if pvp then
        local n = PvpCpus()
        cpuTxt:SetText(n == 0 and "No computers" or ("+" .. n .. " computer" .. (n == 1 and "" or "s")))
    else
        cpuTxt:SetText(Cpus() == 1 and "1 computer" or (Cpus() .. " computers"))
    end
    -- (a friend's round: only the challenger picks, between rounds)
    cpuBtn:SetShown(not pvp or (pvp.host and not running))
    if hintText then
        hintText:SetText(pvp and "Arrows or WASD walk, Space drops a bomb. Last one standing wins."
            or "Arrows or WASD walk, Space drops a bomb, P pauses. Last one standing wins.")
    end
end

local function Draw()
    if not arena then return end
    local alive = 0
    if st then
        for y = 1, BM.H do
            for x = 1, BM.W do
                local k = Key(x, y)
                local c = st.grid[y][x]
                local t = tiles[k]
                if c == "#" then
                    t:SetTexture(ART .. "BmStone")
                    t:SetVertexColor(0.8, 0.8, 0.85)
                    t:Show()
                elseif c == "b" then
                    t:SetTexture(ART .. "BmBrick")
                    t:SetVertexColor(0.72, 0.45, 0.25)
                    t:Show()
                else
                    t:Hide()
                end
                fire[k]:SetShown(st.flames[k] ~= nil)
                local pw = st.power[k]
                powers[k]:SetShown(pw ~= nil and c == "")
                if pw then powers[k]:SetTexture(POWER_ICON[pw]) end
            end
        end
        for i, tex in ipairs(bombTex) do
            local b = st.bombs[i]
            tex:SetShown(b ~= nil)
            if b then
                local pulse = 1 + 0.12 * math.sin(b.t * 0.6)
                tex:SetSize(T * pulse, T * pulse)
                tex:ClearAllPoints()
                tex:SetPoint("CENTER", arena, "TOPLEFT", (b.x - 0.5) * T, -(b.y - 0.5) * T)
            end
        end
        for seat, tex in ipairs(bombers) do
            local pl = st.players[seat]
            tex:SetShown(pl ~= nil and pl.alive)
            if pl and pl.alive then
                alive = alive + 1
                -- (blended towards the next step, so it glides)
                local f = pl.dir and math.min(1, (pl.p + pl.speed * frac) / BM.SUB) or pl.p / BM.SUB
                local x = pl.tx + (pl.nx - pl.tx) * f
                local y = pl.ty + (pl.ny - pl.ty) * f
                tex:ClearAllPoints()
                tex:SetPoint("CENTER", arena, "TOPLEFT", (x - 0.5) * T, -(y - 0.5) * T)
            end
        end
    end
    local left = (st and running) and ("   Left: " .. alive) or ""
    if pvp then
        local t = tallies[pvp.opponent] or { me = 0, them = 0 }
        topText:SetText(format("|cff88ccffYou %d|r - |cffff6644%d %s|r", t.me, t.them, ShortName(pvp.opponent)) .. left)
    else
        topText:SetText(format("Wins: |cffffd700%d|r", Wins()) .. left)
    end
end

---------------------------------------------------------------------------
-- Friend rounds: sending
---------------------------------------------------------------------------
local buckets, nextPrefix = {}, 0

-- One small whisper on the next prefix with room (our own count, and WoW's
-- answer when it refuses). False: every prefix is full right now.
local function RawSend(msg)
    if not (pvp and pvp.opponent and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local now = GetTime()
    for _ = 1, #NET.PREFIXES do
        nextPrefix = nextPrefix % #NET.PREFIXES + 1
        local p = NET.PREFIXES[nextPrefix]
        local b = buckets[p]
        if not b then
            b = { tokens = 8, t = now }
            buckets[p] = b
        end
        b.tokens = math.min(8, b.tokens + (now - b.t))
        b.t = now
        if b.tokens >= 1 then
            b.tokens = b.tokens - 1
            local r = C_ChatInfo.SendAddonMessage(p, msg, "WHISPER", pvp.opponent)
            if r ~= 3 then return true end
            b.tokens = 0
        end
    end
    return false
end

local function ShortHash(s)
    local h = 0
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 16777216 end
    return format("%x", h)
end

-- My commands the friend hasn't confirmed (a window of them), plus where I am.
local function SendPacket()
    if not net then return end
    local from = net.theirAck + 1
    local to = math.min(net.closed, from + NET.WINDOW - 1)
    if from > net.closed then from, to = net.closed, net.closed end
    local list = {}
    for k = from, to do list[#list + 1] = net.mine[k] or "" end
    local ht = net.hashTurn
    local msg = net.g .. ":" .. from .. ":" .. net.have .. ":" .. ht .. ":" .. (net.hashes[ht] or "") .. ":" .. table.concat(list, ",")
    if RawSend(msg) then net.lastSend = GetTime() end
end

local function Game(data)
    if PhoneGameChallenge and PhoneGameChallenge.SendGameData then PhoneGameChallenge:SendGameData(data) end
end

---------------------------------------------------------------------------
-- Rounds
---------------------------------------------------------------------------
local function KeyDir()
    if lastKey and held[lastKey] then return KEY_DIR[lastKey] or "" end
    return ""
end

-- A computer round.
local function NewRound()
    pvp, net = nil, nil
    mySeat = 1
    local cpus = {}
    for seat = 2, Cpus() + 1 do cpus[seat] = true end
    st = BM.New({ seed = math.random(1, 2000000000), seats = Cpus() + 1, cpus = cpus })
    running, paused, over = true, false, false
    acc, frac = 0, 0
    -- Keys still held carry on into the new round.
    dir = KeyDir()
    if dir ~= "" then BM.Command(st, mySeat, { type = "dir", d = dir }) end
    msgText:SetText("")
    CpuLabel()
    Draw()
end

-- A friend round: the same seed and seats on both phones.
local function StartNetRound(g, seed, cpus)
    local seats = 2 + cpus
    local c = {}
    for s = 3, seats do c[s] = true end
    st = BM.New({ seed = seed, seats = seats, cpus = c })
    mySeat = pvp.host and 1 or 2
    pvp.g, pvp.wantNew = g, nil
    net = { g = g, ran = 0, pending = 0, mine = {}, theirs = {}, closed = NET.DELAY, have = NET.DELAY,
        theirAck = NET.DELAY, hashes = {}, theirHashes = {}, hashTurn = 0, lastHeard = GetTime(), lastSend = 0,
        dir = nil, bomb = false, heard = false, startSent = 0, seed = seed, cpus = cpus, intro = true }
    for k = 1, NET.DELAY do net.mine[k], net.theirs[k] = "", "" end
    running, paused, over = true, false, false
    acc, frac = 0, 0
    dir = KeyDir()
    if dir ~= "" then net.dir = dir end
    msgText:SetText("|cffaaaaaaYou're " .. COLOR_NAMES[mySeat] .. "|r")
    CpuLabel()
    Draw()
end

-- The challenger starts each round (and sends it until the friend answers).
local function HostNewRound()
    if not (pvp and pvp.host) then return end
    local g = (pvp.g or 0) + 1
    local seed, cpus = math.random(1, 2000000000), PvpCpus()
    StartNetRound(g, seed, cpus)
    net.startSent = GetTime()
    Game("START:" .. g .. ":" .. seed .. ":" .. cpus)
end

local function Finish()
    running, over = false, true
    overAt = GetTime()
    local text
    if pvp then
        local t = tallies[pvp.opponent]
        if st.winner == mySeat then
            t.me = t.me + 1
            text = "|cff40ff40You win!|r"
        elseif st.winner == TheirSeat() then
            t.them = t.them + 1
            text = "|cffff5050" .. ShortName(pvp.opponent) .. " wins|r"
        elseif st.winner == 0 then
            text = "|cffffd700Nobody survived!|r"
        else
            text = "|cffffd700The computers win|r"
        end
        text = text .. (pvp.wantNew and ("\n|cff88ff88" .. ShortName(pvp.opponent) .. " wants a rematch|r") or "")
            .. "\n|cffaaaaaaSpace for a rematch|r"
    else
        if st.winner == mySeat then
            HearthPhoneDB.bmWins = Wins() + 1
            text = "|cff40ff40You win!|r"
        elseif st.winner == 0 then
            text = "|cffffd700Nobody survived!|r"
        else
            text = "|cffff5050Game over|r"
        end
        text = text .. "\n|cffaaaaaaSpace for a new round|r"
    end
    msgText:SetText(text)
    CpuLabel()
    Draw()
end

-- A friend round that can't go on (no winner).
local function Abort(text)
    running, over = false, true
    overAt = GetTime()
    net = nil
    msgText:SetText(text .. "\n|cffaaaaaaSpace for a rematch|r")
    CpuLabel()
    Draw()
end

---------------------------------------------------------------------------
-- Friend rounds: receiving
---------------------------------------------------------------------------
local function CheckHash(turn)
    local mine, theirs = net.hashes[turn], net.theirHashes[turn]
    if mine and theirs then
        net.theirHashes[turn] = nil
        if mine ~= theirs then
            Abort("|cffff5050Out of sync: no winner|r")
            return false
        end
    end
    return true
end

local function OnPacket(msg)
    if not (net and running) or type(msg) ~= "string" or #msg > 200 then return end
    local g, from, ack, ht, hash, cmds = msg:match("^(%d+):(%d+):(%d+):(%d+):(%x*):([UDLRSB,]*)$")
    g, from, ack, ht = tonumber(g), tonumber(from), tonumber(ack), tonumber(ht)
    if not (g and from and ack and ht) or g ~= net.g then return end
    -- (they can't confirm what I haven't sent, nor be further on than my turns allow)
    if from < 1 or ack > net.closed or ht > net.closed then return end
    local list = {}
    for entry in (cmds .. ","):gmatch("([^,]*),") do
        if not entry:match("^[UDLRS]?B?$") then return end
        list[#list + 1] = entry
    end
    if #list == 0 or #list > NET.WINDOW or from + #list - 1 > net.ran + 2 * NET.DELAY + 1 then return end
    net.lastHeard, net.heard = GetTime(), true
    if ack > net.theirAck then net.theirAck = ack end
    for i, entry in ipairs(list) do
        local k = from + i - 1
        if k == net.have + 1 then
            net.theirs[k] = entry
            net.have = k
        end
    end
    if ht > 0 and hash ~= "" then
        net.theirHashes[ht] = hash
        CheckHash(ht)
    end
end

-- Messages through the game session (rounds, rematches).
local function OnData(sender, data)
    if not pvp or type(data) ~= "string" then return end
    local cmd, g, rest = data:match("^(%u+):(%d+):?(.*)$")
    g = tonumber(g)
    if not (cmd and g) then return end
    if cmd == "START" and not pvp.host then
        local seed, cpus = rest:match("^(%d+):(%d)$")
        seed, cpus = tonumber(seed), tonumber(cpus)
        if not (seed and cpus) or seed < 1 or seed > 2000000000 or cpus > 2 then return end
        if g <= (pvp.g or 0) then return end -- (a resend of a round we have)
        StartNetRound(g, seed, cpus)
    elseif cmd == "NEW" and pvp.host then
        if g ~= (pvp.g or 0) + 1 then return end
        if running then
            pvp.wantNew = true
        else
            HostNewRound()
        end
    end
end

---------------------------------------------------------------------------
-- Friend rounds: the turns
---------------------------------------------------------------------------
local function ApplyCmd(seat, entry)
    if not entry or entry == "" then return end
    local d = entry:match("^[UDLRS]")
    if d then BM.Command(st, seat, { type = "dir", d = d == "S" and "" or d }) end
    if entry:find("B", 1, true) then BM.Command(st, seat, { type = "bomb" }) end
end

local function NetLoop(dt)
    local now = GetTime()
    acc = math.min(acc + dt, NET.TURN * 3)
    while running and not st.over do
        if net.pending > 0 then
            if acc < BM.STEP then break end
            acc = acc - BM.STEP
            net.pending = net.pending - 1
            BM.Step(st)
            if net.pending == 0 then
                -- A turn done: its fingerprint, to compare with the friend's.
                net.hashes[net.ran] = ShortHash(BM.Hash(st))
                net.hashes[net.ran - 200] = nil
                net.hashTurn = net.ran
                if not CheckHash(net.ran) then return end
            end
        elseif net.have > net.ran then
            net.ran = net.ran + 1
            ApplyCmd(1, mySeat == 1 and net.mine[net.ran] or net.theirs[net.ran])
            ApplyCmd(2, mySeat == 2 and net.mine[net.ran] or net.theirs[net.ran])
            net.mine[net.ran - 100], net.theirs[net.ran - 100] = nil, nil
            net.pending = NET.PER
            -- What I pressed since the last turn plays DELAY turns from now.
            net.closed = net.ran + NET.DELAY
            net.mine[net.closed] = (net.dir or "") .. (net.bomb and "B" or "")
            net.dir, net.bomb = nil, false
            SendPacket()
        else
            break
        end
    end
    if not running then return end
    if st.over then return Finish() end
    -- Nothing confirmed lately: send again (the friend may have missed it).
    if net.theirAck < net.closed and now - net.lastSend >= NET.RESEND then SendPacket() end
    if pvp.host and not net.heard and now - net.startSent >= 2 then
        net.startSent = now
        Game("START:" .. net.g .. ":" .. net.seed .. ":" .. net.cpus)
    end
    if now - net.lastHeard > NET.QUIET then
        return Abort("|cffff5050" .. ShortName(pvp.opponent) .. " went quiet: no winner|r")
    end
    local waiting = net.pending == 0 and net.have <= net.ran and now - net.lastHeard > NET.WAIT_TEXT
    if waiting then
        msgText:SetText("|cffaaaaaaWaiting for " .. ShortName(pvp.opponent) .. "...|r")
        net.waitShown = true
    elseif net.waitShown or (net.intro and net.ran >= 8) then
        net.waitShown, net.intro = nil, nil
        msgText:SetText("")
    end
    frac = math.min(1, acc / BM.STEP)
    Draw()
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------
local ShowModeView -- (below)

local function Send(cmd)
    if not (st and running and not paused and not st.over) then return end
    if net then
        if cmd.type == "dir" then net.dir = cmd.d == "" and "S" or cmd.d
        elseif cmd.type == "bomb" then net.bomb = true end
    else
        BM.Command(st, mySeat, cmd)
    end
end

local function SetPaused(on)
    paused = on
    msgText:SetText(on and "|cff88ff88Paused|r\n|cffaaaaaaP to go on|r" or "")
end

local function Again()
    if pvp and pvp.left then return ShowModeView() end
    if pvp then
        if pvp.host then
            HostNewRound()
        else
            Game("NEW:" .. ((pvp.g or 0) + 1))
            msgText:SetText("|cffaaaaaaAsked " .. ShortName(pvp.opponent) .. " for a rematch...|r")
        end
    else
        NewRound()
    end
end

local function KeyDown(key)
    held[key] = true
    if not running then
        if KEY_DIR[key] then lastKey = key end
        -- (a key still held from the last round doesn't start one at once)
        if key == "SPACE" and GetTime() - overAt >= RESTART_WAIT and (over or not pvp) then Again() end
        return
    end
    if key == "P" then
        if not pvp then SetPaused(not paused) end -- (a friend's round can't wait)
        return
    end
    if paused then return end
    if key == "SPACE" then return Send({ type = "bomb" }) end
    local d = KEY_DIR[key]
    if d then
        lastKey = key
        if d ~= dir then
            dir = d
            Send({ type = "dir", d = d })
        end
    end
end

-- The direction from the keys still held (the last one pressed wins).
local function KeyUp(key)
    held[key] = nil
    if not KEY_DIR[key] then return end
    local d = ""
    if lastKey ~= key and held[lastKey or ""] then d = KEY_DIR[lastKey] end
    if d == "" then
        for k in pairs(held) do if KEY_DIR[k] then d = KEY_DIR[k] lastKey = k end end
    end
    if d ~= dir then
        dir = d
        Send({ type = "dir", d = d })
    end
end

-- Keys let go while the page was away: stand still.
local function KeysLost()
    wipe(held)
    if dir ~= "" then
        dir = ""
        Send({ type = "dir", d = "" })
    end
end

local function Loop(dt)
    dt = math.min(dt or 0, 0.1)
    if not (st and running) or paused then return end
    if net then return NetLoop(dt) end
    acc = math.min(acc + dt, 0.5)
    while acc >= BM.STEP and not st.over do
        acc = acc - BM.STEP
        BM.Step(st)
    end
    frac = math.min(1, acc / BM.STEP)
    if st.over then Finish() else Draw() end
end

---------------------------------------------------------------------------
-- Screens: the computer or a friend
---------------------------------------------------------------------------
local function ShowSelect()
    view.select:Show() view.waiting:Hide() view.incoming:Hide()
    view.state = "idle"
end

local function ShowGame()
    view.mode:Hide()
    view.game:Show()
end

local function StartComputer()
    pvp, net, st = nil, nil, nil
    running, over = false, false
    ShowGame()
    CpuLabel()
    msgText:SetText("|cff88ff88Space to start|r\n|cffaaaaaaYou're white|r")
    Draw()
end

local function StartFriend(op, iGoFirst)
    tallies[op] = tallies[op] or { me = 0, them = 0 }
    pvp = { opponent = op, host = iGoFirst and true or false, g = 0, tally = tallies[op] }
    net, st = nil, nil
    running, over = false, false
    ShowGame()
    CpuLabel()
    if pvp.host then
        HostNewRound()
    else
        msgText:SetText("|cffaaaaaaWaiting for " .. ShortName(op) .. " to start...|r")
    end
    Draw()
end

ShowModeView = function()
    if pvp and PhoneGameChallenge:GetState() == "active" then PhoneGameChallenge:Forfeit() end
    pvp, net = nil, nil
    running, paused = false, false
    view.game:Hide()
    view.mode:Show()
    ShowSelect()
end

local function RefreshList()
    if not view.content then return end
    local rows = PhoneFriends:RenderList({
        pool = view.rows, contentFrame = view.content, scrollFrame = view.scroll,
        searchText = view.search or "", onlineOnly = true, rowOpts = { actionLabel = "Play" },
        onClick = function(_, target)
            if PhoneGameChallenge:GetState() ~= "idle" then return end
            if PhoneGameChallenge:Challenge(target, GAME_ID) then
                view.select:Hide() view.waiting:Show() view.incoming:Hide()
                view.state = "waiting"
                view.waiting.name:SetText("|cffffffff" .. ShortName(target) .. "|r")
                view.waiting.sub:SetText("|cffaaaaaaChallenging...|r")
            end
        end,
    })
    if rows == 0 then
        view.status:SetText("|cff666666No online friends found.\nBoth players need HearthPhone.|r")
    elseif view.state == "idle" then
        view.status:SetText("")
    end
end

local function BackToSelectSoon(text)
    view.waiting.sub:SetText(text)
    C_Timer.After(1.5, function() if view.state == "waiting" then ShowSelect() end end)
end

local function Register()
    PhoneGameChallenge:RegisterGame({
        id = GAME_ID,
        name = "Bomberman",
        onStart = StartFriend,
        onData = OnData,
        onEnd = function(reason)
            if reason == "forfeit" then
                if pvp then
                    if running then
                        local t = tallies[pvp.opponent]
                        t.me = t.me + 1
                    end
                    running, over = false, true
                    overAt = GetTime()
                    net = nil
                    msgText:SetText("|cff40ff40" .. ShortName(pvp.opponent) .. " left. You win!|r")
                    pvp.left = true
                    Draw()
                end
            elseif reason == "decline" then BackToSelectSoon("|cffff4444Declined|r")
            elseif reason == "busy" then BackToSelectSoon("|cffff8800Busy|r")
            elseif reason == "timeout" then BackToSelectSoon("|cffff4444No response|r")
            end
        end,
        onIncoming = function(from, gameName)
            view.select:Hide() view.waiting:Hide() view.incoming:Show()
            view.state = "incoming"
            view.incoming.name:SetText("|cffffffff" .. from .. "|r")
            view.incoming.sub:SetText("|cff44ff44wants to play " .. gameName .. "|r")
            if PhoneBombermanGame.ForceShow then PhoneBombermanGame.ForceShow(from, gameName) end
        end,
        onResponse = function() end,
        onSessionEnd = function() ShowSelect() end,
    })
end

-- Whispers on the lockstep prefixes.
do
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        for _, p in ipairs(NET.PREFIXES) do C_ChatInfo.RegisterAddonMessagePrefix(p) end
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, prefix, msg, _, sender)
        if NET.IS_PREFIX[prefix] and pvp and net and PhonePresence.NamesMatch(sender, pvp.opponent) then
            OnPacket(msg)
        end
    end)
end

---------------------------------------------------------------------------
-- Building the page
---------------------------------------------------------------------------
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
    icon:SetTexture(ART .. "IconBomberman")
    v.name = Text(v, 12, "OUTLINE")
    v.name:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    v.sub = Text(v, 9)
    v.sub:SetPoint("TOP", v.name, "BOTTOM", 0, -4)
    return v
end

local function BuildModeView(parent)
    view.mode = CreateFrame("Frame", nil, parent)
    view.mode:SetAllPoints()
    view.rows = {}
    local sel = CreateFrame("Frame", nil, view.mode)
    sel:SetAllPoints()
    view.select = sel
    local title = Text(sel, 10, "OUTLINE")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cff40c0ffBomberman|r")
    local ai = Button(sel, 120, 28, 0.15, 0.25, 0.45, "Play vs Computer", 10)
    ai:SetPoint("TOP", 0, -24)
    ai:SetScript("OnClick", StartComputer)
    view.computerBtn = ai
    local header = Text(sel, 9, "OUTLINE")
    header:SetPoint("TOP", ai, "BOTTOM", 0, -12)
    header:SetText("|cff44cc44Play vs Friend|r")
    local search = PhoneFriends:CreateSearchBar(sel, nil, nil, 0, 0, function(text)
        view.search = text or ""
        RefreshList()
    end)
    search:ClearAllPoints()
    search:SetPoint("LEFT", sel, "LEFT", 4, 0)
    search:SetPoint("RIGHT", sel, "RIGHT", -4, 0)
    search:SetPoint("TOP", header, "BOTTOM", 0, -4)
    local scroll = CreateFrame("ScrollFrame", nil, sel)
    scroll:SetPoint("TOP", search, "BOTTOM", 0, -2)
    scroll:SetPoint("LEFT", 2, 0)
    scroll:SetPoint("RIGHT", -2, 0)
    scroll:SetPoint("BOTTOM", 0, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxS = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 25)))
    end)
    view.scroll, view.content = scroll, content
    view.status = Text(sel, 8)
    view.status:SetPoint("TOP", search, "BOTTOM", 0, -20)

    view.waiting = CallScreen(view.mode, "Bomberman")
    local cancel = Button(view.waiting, 60, 24, 0.55, 0.10, 0.10, "Cancel", 10)
    cancel:SetPoint("BOTTOM", 0, 30)
    cancel:SetScript("OnClick", function()
        PhoneGameChallenge:CancelChallenge()
        ShowSelect()
    end)

    view.incoming = CallScreen(view.mode, "Game Challenge!")
    local accept = Button(view.incoming, 55, 24, 0.10, 0.50, 0.10, "Accept", 10)
    accept:SetPoint("BOTTOMRIGHT", view.incoming, "BOTTOM", -4, 30)
    accept:SetScript("OnClick", function() PhoneGameChallenge:AcceptChallenge() end)
    local decline = Button(view.incoming, 55, 24, 0.55, 0.10, 0.10, "Decline", 10)
    decline:SetPoint("BOTTOMLEFT", view.incoming, "BOTTOM", 4, 30)
    decline:SetScript("OnClick", function()
        PhoneGameChallenge:DeclineChallenge()
        ShowSelect()
    end)
end

function PhoneBombermanGame:Init(parent)
    if arena then return end
    local W = parent:GetWidth() > 0 and parent:GetWidth() or 189
    Register()
    BuildModeView(parent)

    local game = CreateFrame("Frame", nil, parent)
    game:SetAllPoints()
    game:Hide()
    view.game = game

    topText = game:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    topText:SetPoint("TOPLEFT", 6, -4)
    topText:SetTextColor(0.9, 0.9, 0.9)

    -- How many computers for the next round (1-3 alone, 0-2 with a friend).
    cpuBtn = CreateFrame("Button", nil, game)
    cpuBtn:SetSize(78, 16)
    cpuBtn:SetPoint("TOPRIGHT", -4, -2)
    local cbg = cpuBtn:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints()
    cbg:SetColorTexture(0.18, 0.2, 0.26, 1)
    local chl = cpuBtn:CreateTexture(nil, "HIGHLIGHT")
    chl:SetAllPoints()
    chl:SetColorTexture(1, 1, 1, 0.1)
    cpuTxt = cpuBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    cpuTxt:SetPoint("CENTER")
    cpuBtn:SetScript("OnClick", function()
        if pvp then
            HearthPhoneDB.bmPvpCpus = (PvpCpus() + 1) % 3
        else
            HearthPhoneDB.bmCpus = Cpus() % 3 + 1
        end
        CpuLabel()
        if not running and not pvp then msgText:SetText("|cff88ff88Space to start|r\n|cffaaaaaa" .. cpuTxt:GetText() .. "|r") end
    end)

    arena = CreateFrame("Frame", nil, game)
    arena:SetSize(BM.W * T, BM.H * T)
    arena:SetPoint("TOP", 0, -22)
    local floor = arena:CreateTexture(nil, "BACKGROUND")
    floor:SetAllPoints()
    floor:SetTexture(ART .. "BmGrass")
    floor:SetVertexColor(0.7, 0.8, 0.7)
    for y = 1, BM.H do
        for x = 1, BM.W do
            local k = Key(x, y)
            local t = arena:CreateTexture(nil, "BORDER")
            t:SetSize(T, T)
            t:SetPoint("TOPLEFT", (x - 1) * T, -(y - 1) * T)
            t:Hide()
            tiles[k] = t
            local pw = arena:CreateTexture(nil, "ARTWORK")
            pw:SetSize(T - 2, T - 2)
            pw:SetPoint("CENTER", t, "CENTER")
            pw:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            pw:Hide()
            powers[k] = pw
            local f = arena:CreateTexture(nil, "OVERLAY", nil, 2)
            f:SetSize(T + 2, T + 2)
            f:SetPoint("CENTER", t, "CENTER")
            f:SetTexture(ART .. "BmBlob")
            f:SetVertexColor(1, 0.55, 0.1)
            f:SetBlendMode("ADD")
            f:Hide()
            fire[k] = f
        end
    end
    for i = 1, 30 do
        local b = arena:CreateTexture(nil, "ARTWORK", nil, 2)
        b:SetSize(T, T)
        b:SetTexture(ART .. "BmBomb")
        b:Hide()
        bombTex[i] = b
    end
    for seat = 1, 4 do
        local b = arena:CreateTexture(nil, "OVERLAY", nil, 1)
        b:SetSize(T - 2, T - 2)
        b:SetTexture(ART .. "BmBlob")
        local c = COLORS[seat]
        b:SetVertexColor(c[1], c[2], c[3])
        b:Hide()
        bombers[seat] = b
    end

    -- The message, on a dark band so it reads over the bricks.
    local msgBox = CreateFrame("Frame", nil, arena)
    msgBox:SetPoint("LEFT", 0, 0)
    msgBox:SetPoint("RIGHT", 0, 0)
    msgBox:SetHeight(46)
    msgBox:SetFrameLevel(arena:GetFrameLevel() + 5)
    local mbg = msgBox:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0, 0, 0, 0.75)
    msgText = msgBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    msgText:SetPoint("CENTER")
    msgText:SetWidth(BM.W * T - 8)
    local mf = msgText:GetFont()
    if mf then msgText:SetFont(mf, 12, "OUTLINE") end
    local setText = msgText.SetText
    msgText.SetText = function(fs, s)
        setText(fs, s)
        msgBox:SetShown(s ~= nil and s ~= "")
    end
    msgText:SetText("|cff88ff88Space to start|r\n|cffaaaaaaYou're white|r")

    hintText = game:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hintText:SetPoint("TOP", arena, "BOTTOM", 0, -6)
    hintText:SetWidth(W - 12)
    hintText:SetTextColor(0.6, 0.62, 0.7)
    hintText:SetText("Arrows or WASD walk, Space drops a bomb, P pauses. Last one standing wins.")

    local back = Button(game, 50, 18, 0.4, 0.2, 0.2, "Back", 8)
    local help = ns.HelpButton(game, "How to play Bomberman", {
        { "Walk", "Arrows or WASD" },
        { "Drop a bomb", "Space" },
        { "Pause", "P (not against a friend)" },
    }, "A bomb goes off after a moment in a cross of flames that breaks bricks and catches bombers, you too. Bricks can hide power-ups: more bombs, a bigger blast, faster feet. The last one standing wins; after three minutes the arena closes in.")
    help:SetPoint("BOTTOMLEFT", game, "BOTTOMLEFT", 6, 8)
    help.card:HookScript("OnShow", function()
        if running and not paused and not pvp then SetPaused(true) end
    end)
    back:SetPoint("BOTTOM", game, "BOTTOM", 0, 6)
    back:SetScript("OnClick", ShowModeView)
    view.back = back

    -- Keys only while the page is up; only the game's own keys.
    local keyFrame = CreateFrame("Frame", nil, parent)
    keyFrame:SetAllPoints(parent)
    ns.KeyEnable(keyFrame, false)
    ns.KeyProp(keyFrame, true)
    ns.OwnKeys(keyFrame, ns.Set({ "A", "D", "DOWN", "LEFT", "RIGHT", "S", "SPACE", "UP", "W", "P" }), KeyDown, KeyUp)
    PhoneBombermanGame.keyFrame = keyFrame

    -- The loop runs off the page too: a friend's round goes on while you look away.
    local driver = CreateFrame("Frame", nil, UIParent)
    driver:SetScript("OnUpdate", function(_, dt) Loop(dt) end)
    CpuLabel()
    Draw()
end

function PhoneBombermanGame:OnShow()
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, true)
        ns.KeyProp(self.keyFrame, true)
    end
    if view.mode and view.mode:IsShown() then
        if PhonePresence then PhonePresence:PingFriends() end
        RefreshList()
        C_Timer.After(1.5, function()
            if view.mode:IsShown() then RefreshList() end
        end)
    end
    Draw()
end

function PhoneBombermanGame:OnHide()
    if self.keyFrame then
        ns.KeyEnable(self.keyFrame, false)
        ns.KeyProp(self.keyFrame, true)
    end
    KeysLost()
    -- Leaving the app pauses a computer round (a friend's goes on).
    if running and not paused and not pvp then SetPaused(true) end
end

-- (for the tests)
PhoneBombermanGame._test = {
    BM = BM, NET = NET, Key = KeyDown, KeyUp = KeyUp, Loop = Loop, New = NewRound,
    Computer = StartComputer, Friend = StartFriend, Data = OnData, Packet = OnPacket, Hash = ShortHash,
    Mode = ShowModeView, End = function(reason)
        local g = PhoneGameChallenge._games[GAME_ID]
        if g then g.onEnd(reason) end
    end,
    state = function()
        return { st = st, running = running, paused = paused, over = over, dir = dir, wins = Wins(), net = net,
            pvp = pvp, mySeat = mySeat, msg = msgText and msgText:GetText(), tally = pvp and tallies[pvp.opponent] }
    end,
    set = function(s) st = s running = true paused = false end,
}
