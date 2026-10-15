-- PhoneTetris - Tetris game for HearthPhone
-- The rules follow the Tetris Guideline (ported from Flintar's Fun 'n' Games):
--   7-bag randomizer, hold, ghost piece, next piece
--   SRS rotation both ways with the official wall-kick tables
--   Guideline gravity: (0.8 - (level - 1) * 0.007) ^ (level - 1) seconds per row
--   Lock delay 0.5 s with move reset (15 resets), soft drop 20x gravity
--   DAS 167 ms / ARR 33 ms
--   Scoring: singles to Tetrises, T-spins (3-corner rule), back-to-back x1.5,
--   combos; level up every 10 lines
--   Pieces spawn in two hidden rows above the field; block out / lock out end it
local _, ns = ...

local COLS, ROWS, HIDDEN = 10, 20, 2
local TOP = -HIDDEN            -- board rows run TOP .. ROWS-1; below 0 is hidden
local DAS, ARR = 0.167, 0.033
local LOCK_DELAY, MAX_RESETS = 0.5, 15
local SOFT_FACTOR = 20
local ANIM_DURATION = 0.35     -- line clear flash
local ANIM_FLASHES = 3

-- Global table so HearthPhone can detect us
PhoneTetrisGame = {}

local gameFrame, scoreText, levelText, msgText
local nextPreviewCells, holdPreviewCells = {}, {}
local cells = {}

local COLOR_BG   = { 0.10, 0.10, 0.14, 1 }
local COLOR_GRID  = { 0.16, 0.16, 0.20, 1 }

-- Spawn orientation (state 0); the other states come from turning the n x n box.
local PIECES = {
    I = { n = 4, cells = { { 0, 1 }, { 1, 1 }, { 2, 1 }, { 3, 1 } }, color = { 0.3, 0.9, 0.9, 1 } },
    O = { n = 2, cells = { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }, color = { 0.9, 0.9, 0.3, 1 } },
    T = { n = 3, cells = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, color = { 0.7, 0.3, 0.9, 1 } },
    S = { n = 3, cells = { { 1, 0 }, { 2, 0 }, { 0, 1 }, { 1, 1 } }, color = { 0.3, 0.9, 0.3, 1 } },
    Z = { n = 3, cells = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 2, 1 } }, color = { 0.9, 0.3, 0.3, 1 } },
    J = { n = 3, cells = { { 0, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, color = { 0.3, 0.4, 0.9, 1 } },
    L = { n = 3, cells = { { 2, 0 }, { 0, 1 }, { 1, 1 }, { 2, 1 } }, color = { 0.9, 0.6, 0.2, 1 } },
}
local ORDER = { "I", "O", "T", "S", "Z", "J", "L" }

-- SRS kicks (x right, y UP as in the Guideline; flipped when used).
-- States: 0 spawn, 1 R, 2 two turns, 3 L.
local KICKS = {
    ["0>1"] = { { 0, 0 }, { -1, 0 }, { -1, 1 }, { 0, -2 }, { -1, -2 } },
    ["1>0"] = { { 0, 0 }, { 1, 0 }, { 1, -1 }, { 0, 2 }, { 1, 2 } },
    ["1>2"] = { { 0, 0 }, { 1, 0 }, { 1, -1 }, { 0, 2 }, { 1, 2 } },
    ["2>1"] = { { 0, 0 }, { -1, 0 }, { -1, 1 }, { 0, -2 }, { -1, -2 } },
    ["2>3"] = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, -2 }, { 1, -2 } },
    ["3>2"] = { { 0, 0 }, { -1, 0 }, { -1, -1 }, { 0, 2 }, { -1, 2 } },
    ["3>0"] = { { 0, 0 }, { -1, 0 }, { -1, -1 }, { 0, 2 }, { -1, 2 } },
    ["0>3"] = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, -2 }, { 1, -2 } },
}
local KICKS_I = {
    ["0>1"] = { { 0, 0 }, { -2, 0 }, { 1, 0 }, { -2, -1 }, { 1, 2 } },
    ["1>0"] = { { 0, 0 }, { 2, 0 }, { -1, 0 }, { 2, 1 }, { -1, -2 } },
    ["1>2"] = { { 0, 0 }, { -1, 0 }, { 2, 0 }, { -1, 2 }, { 2, -1 } },
    ["2>1"] = { { 0, 0 }, { 1, 0 }, { -2, 0 }, { 1, -2 }, { -2, 1 } },
    ["2>3"] = { { 0, 0 }, { 2, 0 }, { -1, 0 }, { 2, 1 }, { -1, -2 } },
    ["3>2"] = { { 0, 0 }, { -2, 0 }, { 1, 0 }, { -2, -1 }, { 1, 2 } },
    ["3>0"] = { { 0, 0 }, { 1, 0 }, { -2, 0 }, { 1, -2 }, { -2, 1 } },
    ["0>3"] = { { 0, 0 }, { -1, 0 }, { 2, 0 }, { -1, 2 }, { 2, -1 } },
}

local LINE_POINTS = { [0] = 0, 100, 300, 500, 800 }
local TSPIN_POINTS = { [0] = 400, 800, 1200, 1600 }
local MINI_POINTS = { [0] = 100, 200, 400 }
local NAMES = { "Single", "Double", "Triple", "Tetris" }

local MOVE = { LEFT = -1, A = -1, RIGHT = 1, D = 1 }
local TURN = { UP = 1, W = 1, X = 1, E = 1, Z = -1, Q = -1 }
local HOLD = { C = true, LSHIFT = true, RSHIFT = true }
local KEYS = ns.Set({ "LEFT", "RIGHT", "UP", "DOWN", "W", "A", "S", "D", "X", "E", "Z", "Q", "C", "LSHIFT", "RSHIFT",
    "SPACE", "P" })

-- Game state
local g = {}

-- Seconds per row at a level (Guideline formula).
local function Gravity(level)
    return (0.8 - (level - 1) * 0.007) ^ (level - 1)
end

local function Cells(kind, rot)
    local p = PIECES[kind]
    local out = {}
    for i, c in ipairs(p.cells) do
        local x, y = c[1], c[2]
        for _ = 1, rot % 4 do x, y = p.n - 1 - y, x end -- clockwise (screen y points down)
        out[i] = { x, y }
    end
    return out
end

local function Filled(x, y)
    if x < 0 or x >= COLS or y >= ROWS or y < TOP then return true end
    return g.board[y][x] ~= nil
end

local function Fits(kind, rot, px, py)
    for _, c in ipairs(Cells(kind, rot)) do
        if Filled(c[1] + px, c[2] + py) then return false end
    end
    return true
end

local function Refill()
    while #g.queue < 7 do
        local bag = {}
        for i, k in ipairs(ORDER) do bag[i] = k end
        for i = #bag, 2, -1 do
            local j = math.random(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        for _, k in ipairs(bag) do table.insert(g.queue, k) end
    end
end

local function Callout(text)
    if msgText then msgText:SetText(text) end
    g.calloutTime = 1.2
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function SetCellColor(x, y, r, gg, b, a)
    local tex = cells[x .. "," .. y]
    if tex then tex:SetVertexColor(r, gg, b, a or 1) end
end

local function DrawPreview(previewCells, kind, dim)
    for _, tex in pairs(previewCells) do tex:SetVertexColor(unpack(COLOR_BG)) end
    if not kind then return end
    local p = PIECES[kind]
    local c = p.color
    local k = dim and 0.4 or 1
    for _, off in ipairs(p.cells) do
        local tex = previewCells[(off[1] + 1) .. "," .. (off[2] + 1)]
        if tex then tex:SetVertexColor(c[1] * k, c[2] * k, c[3] * k, 1) end
    end
end

local function DrawGame()
    if not g.board or not cells["1,1"] then return end
    for x = 0, COLS - 1 do
        for y = 0, ROWS - 1 do
            local kind = g.board[y][x]
            if kind then
                SetCellColor(x + 1, y + 1, unpack(PIECES[kind].color))
            else
                SetCellColor(x + 1, y + 1, unpack(COLOR_GRID))
            end
        end
    end
    -- Flash animation on cleared lines
    if g.flashRows then
        local phase = math.floor(g.flashT / (ANIM_DURATION / (ANIM_FLASHES * 2)))
        local bright = (phase % 2 == 0)
        for _, row in ipairs(g.flashRows) do
            if row >= 0 then
                for x = 1, COLS do
                    if bright then SetCellColor(x, row + 1, 1, 1, 1, 1) else SetCellColor(x, row + 1, 0.3, 0.3, 0.1, 1) end
                end
            end
        end
    end
    local p = g.piece
    if p then
        local color = PIECES[p.kind].color
        -- Ghost piece
        local gy = p.y
        while Fits(p.kind, p.rot, p.x, gy + 1) do gy = gy + 1 end
        if gy > p.y then
            for _, c in ipairs(Cells(p.kind, p.rot)) do
                local x, y = c[1] + p.x, c[2] + gy
                if y >= 0 and not g.board[y][x] then
                    SetCellColor(x + 1, y + 1, color[1] * 0.45, color[2] * 0.45, color[3] * 0.45, 0.7)
                end
            end
        end
        -- Current piece
        for _, c in ipairs(Cells(p.kind, p.rot)) do
            local x, y = c[1] + p.x, c[2] + p.y
            if y >= 0 then SetCellColor(x + 1, y + 1, unpack(color)) end
        end
    end
    Refill()
    DrawPreview(nextPreviewCells, g.queue[1])
    DrawPreview(holdPreviewCells, g.hold, g.holdUsed)
    scoreText:SetText(format("Score: |cffffd700%d|r", g.score))
    levelText:SetText(format("Lv |cff88ccff%d|r  Lines |cff88ccff%d|r", g.level, g.lines))
end

---------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------
local function GameOver(why)
    g.running, g.over, g.piece = false, true, nil
    g.das = nil
    local best = HearthPhoneDB and HearthPhoneDB.tetrisBest or 0
    if g.score > best and HearthPhoneDB then HearthPhoneDB.tetrisBest = g.score end
    msgText:SetText("|cffff4444GAME OVER|r\n|cff888888" .. why .. "|r\n\nBest: " .. math.max(best, g.score)
        .. "\n|cff888888Space to play again|r")
    DrawGame()
end

-- A new piece in the hidden rows above the field, dropped one row if it can.
local function Spawn(kind)
    if not kind then
        Refill()
        kind = table.remove(g.queue, 1)
        Refill()
    end
    local p = { kind = kind, rot = 0, x = kind == "O" and 4 or 3, y = -2, resets = 0, lockT = 0 }
    if not Fits(kind, 0, p.x, p.y) then return GameOver("Block out") end
    if Fits(kind, 0, p.x, p.y + 1) then p.y = p.y + 1 end
    p.lowest = p.y
    g.piece = p
    g.fall = 0
end

local function Grounded()
    local p = g.piece
    return not Fits(p.kind, p.rot, p.x, p.y + 1)
end

-- After a successful move or turn: the lock timer restarts (15 times).
local function Moved()
    local p = g.piece
    if Grounded() and p.resets < MAX_RESETS then
        p.lockT = 0
        p.resets = p.resets + 1
    end
end

local function Shift(dx)
    local p = g.piece
    if p and Fits(p.kind, p.rot, p.x + dx, p.y) then
        p.x = p.x + dx
        p.lastRot = false
        Moved()
        return true
    end
end

local function Rotate(dir)
    local p = g.piece
    if not p or p.kind == "O" then return end
    local to = (p.rot + dir) % 4
    local kicks = (p.kind == "I" and KICKS_I or KICKS)[p.rot .. ">" .. to]
    for i, k in ipairs(kicks) do
        local x, y = p.x + k[1], p.y - k[2]
        if Fits(p.kind, to, x, y) then
            p.rot, p.x, p.y = to, x, y
            p.lastRot, p.kick = true, i
            if p.y > p.lowest then p.lowest, p.resets, p.lockT = p.y, 0, 0 end
            Moved()
            return true
        end
    end
end

-- T-spin by the 3-corner rule: "full", "mini" or nil.
local function TSpin(p)
    if p.kind ~= "T" or not p.lastRot then return nil end
    local cx, cy = p.x + 1, p.y + 1
    local tl, tr = Filled(cx - 1, cy - 1), Filled(cx + 1, cy - 1)
    local br, bl = Filled(cx + 1, cy + 1), Filled(cx - 1, cy + 1)
    local count = (tl and 1 or 0) + (tr and 1 or 0) + (br and 1 or 0) + (bl and 1 or 0)
    if count < 3 then return nil end
    local front = ({ [0] = { tl, tr }, [1] = { tr, br }, [2] = { br, bl }, [3] = { bl, tl } })[p.rot]
    if (front[1] and front[2]) or p.kick == 5 then return "full" end
    return "mini"
end

local function Lock()
    local p = g.piece
    local spin = TSpin(p)
    local above = true
    for _, c in ipairs(Cells(p.kind, p.rot)) do
        local y = c[2] + p.y
        if y >= 0 then above = false end
        g.board[y][c[1] + p.x] = p.kind
    end
    g.piece = nil
    g.holdUsed = false
    if above then return GameOver("Lock out") end

    local full = {}
    for y = TOP, ROWS - 1 do
        local n = 0
        for x = 0, COLS - 1 do if g.board[y][x] then n = n + 1 end end
        if n == COLS then table.insert(full, y) end
    end
    local n = #full
    local base, name
    if spin == "full" then
        base, name = TSPIN_POINTS[n], "T-Spin" .. (n > 0 and (" " .. NAMES[n]) or "")
    elseif spin == "mini" then
        base, name = MINI_POINTS[n] or 0, "Mini T-Spin" .. (n > 0 and (" " .. NAMES[n]) or "")
    else
        base, name = LINE_POINTS[n], n > 0 and NAMES[n] or nil
    end
    local text = {}
    if n > 0 then
        local hard = n == 4 or spin ~= nil
        if hard and g.b2b then
            base = base * 1.5
            table.insert(text, "Back-to-Back")
        end
        g.b2b = hard
        g.combo = g.combo + 1
        if g.combo > 0 then
            base = base + 50 * g.combo
            table.insert(text, "Combo " .. g.combo)
        end
    else
        g.combo = -1
    end
    if name then table.insert(text, 1, name) end
    if #text > 0 then Callout("|cffffd700" .. table.concat(text, "\n") .. "|r") end
    g.score = g.score + math.floor(base * g.level)

    if n > 0 then
        g.flashRows, g.flashT = full, 0
    else
        Spawn()
    end
end

-- Remove the flashed rows and drop everything above.
local function Clear()
    local gone = {}
    for _, y in ipairs(g.flashRows) do gone[y] = true end
    local rows, keep = {}, ROWS - 1
    for y = ROWS - 1, TOP, -1 do
        if not gone[y] then
            rows[keep] = g.board[y]
            keep = keep - 1
        end
    end
    for y = keep, TOP, -1 do rows[y] = {} end
    g.board = rows
    g.lines = g.lines + #g.flashRows
    g.level = math.floor(g.lines / 10) + 1
    g.flashRows = nil
    Spawn()
end

local function Hold()
    local p = g.piece
    if not p or g.holdUsed then return end
    local kind = g.hold
    g.hold = p.kind
    Spawn(kind)
    g.holdUsed = true
end

local function HardDrop()
    local p = g.piece
    local dropped = 0
    while Fits(p.kind, p.rot, p.x, p.y + 1) do
        p.y = p.y + 1
        dropped = dropped + 1
    end
    if dropped > 0 then p.lastRot = false end
    g.score = g.score + dropped * 2
    Lock()
end

local function StartGame()
    g.board = {}
    for y = TOP, ROWS - 1 do g.board[y] = {} end
    g.queue, g.hold, g.holdUsed = {}, nil, false
    g.score, g.lines, g.level, g.combo, g.b2b = 0, 0, 1, -1, false
    g.flashRows, g.das, g.calloutTime, g.held = nil, nil, 0, {}
    g.over, g.paused, g.running = false, false, true
    msgText:SetText("")
    Spawn()
    DrawGame()
end

---------------------------------------------------------------------------
-- Keys and the game loop
---------------------------------------------------------------------------
local function HandleKey(key)
    g.held = g.held or {}
    g.held[key] = true
    if not g.running then
        if key == "SPACE" or not g.over then StartGame() end
        return
    end
    if key == "P" then
        g.paused = not g.paused
        msgText:SetText(g.paused and "|cff88ff88Paused|r\n|cff888888P to go on|r" or "")
        return
    end
    if g.paused or not g.piece then return end
    if MOVE[key] then
        Shift(MOVE[key])
        g.das = { key = key, dx = MOVE[key], t = DAS }
    elseif TURN[key] then
        Rotate(TURN[key])
    elseif HOLD[key] then
        Hold()
    elseif key == "SPACE" then
        HardDrop()
    end
    DrawGame()
end

local function HandleKeyUp(key)
    if g.held then g.held[key] = nil end
end

local function Step(dt)
    if g.calloutTime and g.calloutTime > 0 then
        g.calloutTime = g.calloutTime - dt
        if g.calloutTime <= 0 and g.running and not g.paused then msgText:SetText("") end
    end
    if g.flashRows then
        g.flashT = g.flashT + dt
        if g.flashT >= ANIM_DURATION then Clear() end
        DrawGame()
        return
    end
    local p = g.piece
    if not p then return end
    local held = g.held or {}

    -- Auto-repeat: after DAS, one cell every ARR.
    local das = g.das
    if das then
        if not held[das.key] then
            g.das = nil
        else
            das.t = das.t - dt
            while das.t <= 0 do
                if not Shift(das.dx) then das.t = 0 break end
                das.t = das.t + ARR
            end
        end
    end

    -- Gravity (several rows a frame at high levels); soft drop is 20x.
    local soft = held.DOWN or held.S
    local grav = Gravity(g.level)
    if soft then grav = grav / SOFT_FACTOR end
    g.fall = g.fall + dt
    while g.fall >= grav do
        if Grounded() then
            g.fall = 0
            break
        end
        g.fall = g.fall - grav
        p.y = p.y + 1
        p.lastRot = false
        if soft then g.score = g.score + 1 end
        if p.y > p.lowest then p.lowest, p.resets, p.lockT = p.y, 0, 0 end
    end

    -- Lock delay while resting on something.
    if Grounded() then
        p.lockT = p.lockT + dt
        if p.lockT >= LOCK_DELAY or p.resets >= MAX_RESETS then Lock() end
    end
    DrawGame()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
local function PreviewBox(parent, anchor, label, yOff)
    local PREVIEW_CELL = 6
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(PREVIEW_CELL * 4 + 2, PREVIEW_CELL * 4 + 2)
    f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, yOff)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.06, 0.06, 0.08, 1)
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetPoint("BOTTOM", f, "TOP", 0, 1)
    local lf = l:GetFont()
    if lf then l:SetFont(lf, 7, "OUTLINE") end
    l:SetText("|cff888888" .. label .. "|r")
    local out = {}
    for px = 1, 4 do
        for py = 1, 4 do
            local tex = f:CreateTexture(nil, "ARTWORK")
            tex:SetSize(PREVIEW_CELL - 1, PREVIEW_CELL - 1)
            tex:SetPoint("TOPLEFT", 1 + (px - 1) * PREVIEW_CELL, -(1 + (py - 1) * PREVIEW_CELL))
            tex:SetTexture("Interface\\Buttons\\WHITE8x8")
            tex:SetVertexColor(unpack(COLOR_BG))
            out[px .. "," .. py] = tex
        end
    end
    return out
end

function PhoneTetrisGame:Init(parent)
    if gameFrame then return end

    local HEADER = 14  -- space for score/level text
    gameFrame = CreateFrame("Frame", nil, parent)
    gameFrame:SetPoint("TOP", 0, -HEADER)

    local cellSized = false
    local function BuildGrid()
        if cellSized then return end
        local availW = parent:GetWidth()
        local availH = parent:GetHeight() - HEADER
        if availW < 10 or availH < 10 then return end
        -- Square cells: the largest that fits both ways (room for Next/Hold on the right)
        local CELL = math.max(4, math.min(math.floor((availW - 64) / COLS), math.floor(availH / ROWS)))
        gameFrame:SetSize(COLS * CELL, ROWS * CELL)

        local bg = gameFrame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(unpack(COLOR_BG))
        for gx = 1, COLS do
            for gy = 1, ROWS do
                local tex = gameFrame:CreateTexture(nil, "ARTWORK")
                tex:SetSize(CELL - 1, CELL - 1)
                tex:SetPoint("TOPLEFT", (gx - 1) * CELL, -((gy - 1) * CELL))
                tex:SetTexture("Interface\\Buttons\\WHITE8x8")
                tex:SetVertexColor(unpack(COLOR_GRID))
                cells[gx .. "," .. gy] = tex
            end
        end

        msgText = gameFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        msgText:SetPoint("CENTER")
        msgText:SetWidth(COLS * CELL)
        local mf = msgText:GetFont()
        if mf then msgText:SetFont(mf, 10, "OUTLINE") end
        msgText:SetText("|cff88ff88Press any key|r\n|cff888888to start|r")

        nextPreviewCells = PreviewBox(parent, gameFrame, "Next", -12)
        holdPreviewCells = PreviewBox(parent, gameFrame, "Hold", -58)
        local help = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        help:SetPoint("TOPLEFT", gameFrame, "TOPRIGHT", 3, -92)
        help:SetWidth(32)
        help:SetJustifyH("LEFT")
        local hf = help:GetFont()
        if hf then help:SetFont(hf, 6, "") end
        help:SetText("|cff777777Up/X turn\nZ turn back\nC hold\nSpace drop\nP pause|r")
        cellSized = true
    end

    scoreText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    scoreText:SetPoint("TOPLEFT", 4, -2)
    scoreText:SetTextColor(0.9, 0.9, 0.9, 1)
    local sf = scoreText:GetFont()
    if sf then scoreText:SetFont(sf, 8, "OUTLINE") end
    scoreText:SetText("Score: |cffffd7000|r")

    levelText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    levelText:SetPoint("TOPRIGHT", -4, -2)
    levelText:SetTextColor(0.9, 0.9, 0.9, 1)
    local lf = levelText:GetFont()
    if lf then levelText:SetFont(lf, 8, "OUTLINE") end
    levelText:SetText("Lv |cff88ccff1|r  Lines |cff88ccff0|r")

    -- Keyboard: only the game's own keys, only while held (chat and
    -- movement keep working; nothing changes in combat).
    local keyFrame = CreateFrame("Frame", "PhoneTetrisKeyFrame", parent)
    keyFrame:SetAllPoints(parent)
    ns.KeyEnable(keyFrame, false)
    ns.KeyProp(keyFrame, true)
    ns.OwnKeys(keyFrame, KEYS, HandleKey, HandleKeyUp)
    PhoneTetrisGame.keyFrame = keyFrame

    parent:SetScript("OnUpdate", function(self, dt)
        if not cellSized then BuildGrid() end
        if g.running and not g.paused then Step(math.min(dt or 0, 0.1)) end
    end)
end

function PhoneTetrisGame:OnShow()
    if PhoneTetrisGame.keyFrame then
        ns.KeyEnable(PhoneTetrisGame.keyFrame, true)
        ns.KeyProp(PhoneTetrisGame.keyFrame, true)
    end
    if not g.running and not g.over and msgText then
        for x = 1, COLS do
            for y = 1, ROWS do SetCellColor(x, y, unpack(COLOR_GRID)) end
        end
        msgText:SetText("|cff88ff88Press any key|r\n|cff888888to start|r")
    end
end

function PhoneTetrisGame:OnHide()
    if PhoneTetrisGame.keyFrame then
        ns.KeyEnable(PhoneTetrisGame.keyFrame, false)
        ns.KeyProp(PhoneTetrisGame.keyFrame, true)
    end
    -- Leaving the app pauses a running game.
    if g.running and not g.paused then
        g.paused = true
        if msgText then msgText:SetText("|cff88ff88Paused|r\n|cff888888P to go on|r") end
    end
    g.das = nil
    if g.held then wipe(g.held) end
end

-- (for the tests)
PhoneTetrisGame._test = { g = g, Start = StartGame, Key = HandleKey, KeyUp = HandleKeyUp, Step = Step, Cells = Cells,
    Fits = Fits, Gravity = Gravity }
