-- PhoneSnake - Snake game for HearthPhone
local _, ns = ...

local CELL = 10
local GRID_W = 16
local GRID_H = 20
-- Faster as the snake grows (as in Fun 'n' Games): 0.14 s a step down to 0.06.
local function StepTime(len) return math.max(0.06, 0.14 - len * 0.002) end
local RESTART_WAIT = 0.6 -- after a crash, a held key doesn't start a new game at once

-- Global table so HearthPhone can detect us
PhoneSnakeGame = {}

local gameFrame, scoreText, msgText
local cells = {}
local snake = {}
local food = nil
local dir = { x = 1, y = 0 }
local turns = {}       -- queued turns (two at most), so quick double-taps work
local gameRunning = false
local gameover = false
local paused = false
local overAt = 0
local score = 0
local tickTimer = 0

local COLOR_BG    = { 0.08, 0.08, 0.1, 1 }
local COLOR_SNAKE  = { 0.3, 0.9, 0.3, 1 }
local COLOR_HEAD   = { 0.5, 1, 0.5, 1 }
local COLOR_FOOD   = { 1, 0.3, 0.3, 1 }
local COLOR_GRID   = { 0.12, 0.12, 0.15, 1 }

local function GetCell(x, y)
    local key = x .. "," .. y
    return cells[key]
end

local function SetCellColor(x, y, r, g, b, a)
    local tex = GetCell(x, y)
    if tex then tex:SetVertexColor(r, g, b, a or 1) end
end

local function ClearGrid()
    for _, tex in pairs(cells) do
        tex:SetVertexColor(unpack(COLOR_GRID))
    end
end

local function SpawnFood()
    local open = {}
    local occupied = {}
    for _, s in ipairs(snake) do
        occupied[s.x .. "," .. s.y] = true
    end
    for gx = 1, GRID_W do
        for gy = 1, GRID_H do
            if not occupied[gx .. "," .. gy] then
                table.insert(open, { x = gx, y = gy })
            end
        end
    end
    if #open > 0 then
        food = open[math.random(#open)]
    end
end

local function DrawGame()
    ClearGrid()
    -- Draw food
    if food then
        SetCellColor(food.x, food.y, unpack(COLOR_FOOD))
    end
    -- Draw snake
    for i, s in ipairs(snake) do
        if i == 1 then
            SetCellColor(s.x, s.y, unpack(COLOR_HEAD))
        else
            SetCellColor(s.x, s.y, unpack(COLOR_SNAKE))
        end
    end
    scoreText:SetText(format("Score: |cffffd700%d|r", score))
end

local function StartGame()
    snake = {}
    local startX = math.floor(GRID_W / 2)
    local startY = math.floor(GRID_H / 2)
    for i = 0, 3 do
        table.insert(snake, { x = startX - i, y = startY })
    end
    dir = { x = 1, y = 0 }
    turns = {}
    score = 0
    gameover = false
    paused = false
    gameRunning = true
    tickTimer = 0
    SpawnFood()
    DrawGame()
    msgText:SetText("")
end

local function GameOver()
    gameRunning = false
    gameover = true
    overAt = GetTime()
    local best = HearthPhoneDB and HearthPhoneDB.snakeBest or 0
    if HearthPhoneDB and score > best then HearthPhoneDB.snakeBest = score end
    msgText:SetText("|cffff4444GAME OVER|r\n" .. (score > best and "|cffffd700New best!|r" or ("Best: " .. best))
        .. "\n|cff888888Space to play again|r")
end

local function Tick()
    if not gameRunning then return end

    if #turns > 0 then dir = table.remove(turns, 1) end

    local head = snake[1]
    local nx = head.x + dir.x
    local ny = head.y + dir.y

    -- Wall collision
    if nx < 1 or nx > GRID_W or ny < 1 or ny > GRID_H then
        GameOver()
        return
    end

    -- Self collision (the tail moves away this step, unless the snake grows)
    local eating = food and nx == food.x and ny == food.y
    for i, s in ipairs(snake) do
        if s.x == nx and s.y == ny and (i < #snake or eating) then
            GameOver()
            return
        end
    end

    -- Move
    table.insert(snake, 1, { x = nx, y = ny })

    -- Eat food?
    if food and nx == food.x and ny == food.y then
        score = score + 10
        SpawnFood()
    else
        table.remove(snake)
    end

    DrawGame()
end

local DIRS = { W = { 0, -1 }, UP = { 0, -1 }, S = { 0, 1 }, DOWN = { 0, 1 }, A = { -1, 0 }, LEFT = { -1, 0 },
    D = { 1, 0 }, RIGHT = { 1, 0 } }

local function HandleKey(key)
    if gameover then
        -- (a key still held from the crash doesn't count)
        if key == "SPACE" and GetTime() - overAt >= RESTART_WAIT then StartGame() end
        return
    end
    if not gameRunning then
        StartGame()
        return
    end
    if key == "P" then
        paused = not paused
        msgText:SetText(paused and "|cff88ff88Paused|r\n|cff888888P to go on|r" or "")
        return
    end
    local d = DIRS[key]
    if not d or paused or #turns >= 2 then return end
    -- Against the last queued direction: no reversing into yourself, no repeats.
    local last = turns[#turns] or dir
    if (d[1] ~= 0 and last.x == 0) or (d[2] ~= 0 and last.y == 0) then
        table.insert(turns, { x = d[1], y = d[2] })
    end
end

function PhoneSnakeGame:Init(parent)
    if gameFrame then return end

    local gridPxW = GRID_W * CELL
    local gridPxH = GRID_H * CELL

    -- Score text above grid
    scoreText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    scoreText:SetPoint("TOP", 0, -2)
    scoreText:SetTextColor(0.9, 0.9, 0.9, 1)
    local sf = scoreText:GetFont()
    if sf then scoreText:SetFont(sf, 9, "OUTLINE") end
    scoreText:SetText("Score: |cffffd7000|r")

    -- Game area frame
    gameFrame = CreateFrame("Frame", nil, parent)
    gameFrame:SetSize(gridPxW + 2, gridPxH + 2)
    gameFrame:SetPoint("TOP", 0, -16)

    -- Border
    local border = gameFrame:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetTexture("Interface\\Buttons\\WHITE8x8")
    border:SetVertexColor(0.3, 0.3, 0.4, 0.5)

    -- Background
    local bg = gameFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(unpack(COLOR_BG))

    -- Create grid cells
    for gx = 1, GRID_W do
        for gy = 1, GRID_H do
            local tex = gameFrame:CreateTexture(nil, "ARTWORK")
            tex:SetSize(CELL - 1, CELL - 1)
            tex:SetPoint("TOPLEFT", (gx - 1) * CELL + 1, -((gy - 1) * CELL + 1))
            tex:SetTexture("Interface\\Buttons\\WHITE8x8")
            tex:SetVertexColor(unpack(COLOR_GRID))
            cells[gx .. "," .. gy] = tex
        end
    end

    -- Message text (game over / start)
    msgText = gameFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    msgText:SetPoint("CENTER")
    local mf = msgText:GetFont()
    if mf then msgText:SetFont(mf, 11, "OUTLINE") end
    msgText:SetText("|cff88ff88Press any key|r\n|cff888888to start|r")

    -- Keyboard input frame (only active when snake page is shown)
    local keyFrame = CreateFrame("Frame", "PhoneSnakeKeyFrame", parent)
    keyFrame:SetAllPoints(parent)
    ns.KeyEnable(keyFrame, false)
    ns.KeyProp(keyFrame, true)

    -- Only the game's own keys, only while held: chat, movement and
    -- action bars keep working (and nothing changes in combat).
    ns.OwnKeys(keyFrame, ns.Set({ "A", "D", "DOWN", "LEFT", "RIGHT", "S", "SPACE", "UP", "W", "P" }), HandleKey)

    PhoneSnakeGame.keyFrame = keyFrame

    -- Game tick
    gameFrame:SetScript("OnUpdate", function(self, dt)
        if not gameRunning or paused then return end
        tickTimer = tickTimer + math.min(dt or 0, 0.1)
        local step = StepTime(#snake)
        while gameRunning and tickTimer >= step do
            tickTimer = tickTimer - step
            Tick()
        end
    end)
end

function PhoneSnakeGame:OnShow()
    if PhoneSnakeGame.keyFrame then
        ns.KeyEnable(PhoneSnakeGame.keyFrame, true)
        ns.KeyProp(PhoneSnakeGame.keyFrame, true)
    end
    if not gameRunning and not gameover then
        ClearGrid()
        if msgText then
            msgText:SetText("|cff88ff88Press any key|r\n|cff888888to start|r")
        end
    end
end

function PhoneSnakeGame:OnHide()
    if PhoneSnakeGame.keyFrame then
        ns.KeyEnable(PhoneSnakeGame.keyFrame, false)
        ns.KeyProp(PhoneSnakeGame.keyFrame, true)
    end
    -- Leaving the app pauses a running game.
    if gameRunning and not paused then
        paused = true
        if msgText then msgText:SetText("|cff88ff88Paused|r\n|cff888888P to go on|r") end
    end
end

-- (for the tests)
PhoneSnakeGame._test = { Key = function(k) HandleKey(k) end, Tick = function() Tick() end,
    state = function() return { snake = snake, dir = dir, turns = turns, over = gameover, running = gameRunning } end,
    setFood = function(x, y) food = { x = x, y = y } end, setSnake = function(t) snake = t end }
