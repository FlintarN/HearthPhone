-- PhoneAngryBirds - Angry Birds style game for HearthPhone

PhoneAngryBirdsGame = {}

local parent
local gameFrame, scoreFs, msgFs, levelFs
local blocks, blockFrames = {}, {}
local pigs, pigFrames = {}, {}
local projTex, slingshotTex
local dotFrames = {}

local SPRITE_PATH = "Interface\\AddOns\\HearthPhone\\Textures\\"
local BIRD_SIZE = 14
local PIG_SIZE = 16
local BLOCK_W = 16
local BLOCK_H = 10
local GROUND_Y = 16
local GRAVITY = 200
local SLING_X = 45
local SLING_Y = 40
local MAX_PULL = 40
local LAUNCH_MULT = 4.0
local NUM_DOTS = 8

local frameW, frameH
local score, bestScore
local gameOver, launched, aiming
local birdsLeft
local dragBirdX, dragBirdY
local projX, projY, projVelX, projVelY
local lastTime = 0
local level = 1
local gen = 0            -- a new game/level makes old timers do nothing
local cleared = false    -- this level is done (its timer is running)
local birdDots = {}
local MAX_BIRDS = 5
local SMASH_SPEED = 110  -- slower than this, a bird bounces off a block
local PIG_SPEED = 50     -- slower than this, it bounces off a pig
local BONUS_BIRD = 100   -- points per bird left when a level is cleared

-- ============================================================
-- Levels
-- ============================================================
local function Block(x, y, w, h, hp) table.insert(blocks, { x = x, y = y, w = w, h = h, hp = hp }) end
local function Pig(x, y, hp) table.insert(pigs, { x = x, y = y + PIG_SIZE / 2, hp = hp }) end

local LAYOUTS = {
    -- 1: a hut with a pig on the roof
    function(bx, g, hp)
        Block(bx, g, BLOCK_W * 3, BLOCK_H, 2 + hp)
        Block(bx - BLOCK_W, g + BLOCK_H, BLOCK_W, BLOCK_H * 3, 2 + hp)
        Block(bx + BLOCK_W, g + BLOCK_H, BLOCK_W, BLOCK_H * 3, 2 + hp)
        Block(bx, g + BLOCK_H * 4, BLOCK_W * 3, BLOCK_H, 2 + hp)
        Pig(bx, g + BLOCK_H * 5 + 1, 1)
    end,
    -- 2: one pig inside, one on top
    function(bx, g, hp)
        Block(bx, g, BLOCK_W * 4, BLOCK_H, 2 + hp)
        Block(bx - BLOCK_W * 1.2, g + BLOCK_H, BLOCK_W, BLOCK_H * 4, 3 + hp)
        Block(bx + BLOCK_W * 1.2, g + BLOCK_H, BLOCK_W, BLOCK_H * 4, 3 + hp)
        Block(bx, g + BLOCK_H * 5, BLOCK_W * 4, BLOCK_H, 2 + hp)
        Pig(bx, g + BLOCK_H, 1)
        Pig(bx + 6, g + BLOCK_H * 6 + 1, 1)
    end,
    -- 3: three pillars, a pig on each
    function(bx, g, hp)
        for i = -1, 1 do
            local x = bx + i * (BLOCK_W * 2)
            Block(x, g, BLOCK_W, BLOCK_H * 3, 2 + hp)
            Block(x, g + BLOCK_H * 3, BLOCK_W * 1.5, BLOCK_H, 1 + hp)
            Pig(x, g + BLOCK_H * 4 + 1, 1 + hp)
        end
    end,
    -- 4: a tall tower, pigs on two floors
    function(bx, g, hp)
        for f = 0, 2 do
            local y = g + f * BLOCK_H * 4
            Block(bx - BLOCK_W, y, BLOCK_W * 0.8, BLOCK_H * 3, 2 + hp)
            Block(bx + BLOCK_W, y, BLOCK_W * 0.8, BLOCK_H * 3, 2 + hp)
            Block(bx, y + BLOCK_H * 3, BLOCK_W * 3, BLOCK_H, 1 + hp)
        end
        Pig(bx, g + BLOCK_H * 4, 1)
        Pig(bx, g + BLOCK_H * 12 + 1, 1)
    end,
    -- 5: a stone wall in front, pigs behind on a step
    function(bx, g, hp)
        Block(bx - BLOCK_W * 1.6, g, BLOCK_W * 0.8, BLOCK_H * 5, 4 + hp)
        Block(bx + BLOCK_W * 0.6, g, BLOCK_W * 2, BLOCK_H * 2, 2 + hp)
        Pig(bx - BLOCK_W * 0.4, g, 1)
        Pig(bx + BLOCK_W * 0.6, g + BLOCK_H * 2 + 1, 1)
        Pig(bx + BLOCK_W * 1.6, g, 1)
    end,
}

local function BuildLevel(lvl)
    wipe(blocks)
    wipe(pigs)
    local fw = frameW or 160
    local hp = math.floor((lvl - 1) / #LAYOUTS) -- (tougher each time round)
    LAYOUTS[(lvl - 1) % #LAYOUTS + 1](fw * 0.72, GROUND_Y, hp)
    birdsLeft = math.min(MAX_BIRDS, #pigs + 1)
end

-- ============================================================
-- Rendering
-- ============================================================
local function EnsureFrames(list, count, layer)
    while #list < count do
        local tex = gameFrame:CreateTexture(nil, layer or "ARTWORK")
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:Hide()
        list[#list + 1] = tex
    end
end

local function UpdateBirdDots()
    for i, d in ipairs(birdDots) do
        -- (the bird on the sling isn't counted)
        d:SetShown(i <= (birdsLeft or 0) - 1)
    end
end

local function DrawScene()
    UpdateBirdDots()
    -- Blocks
    EnsureFrames(blockFrames, #blocks)
    for i, b in ipairs(blocks) do
        local tex = blockFrames[i]
        if b.hp > 0 then
            tex:ClearAllPoints()
            tex:SetSize(b.w, b.h)
            tex:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", b.x, b.y + b.h / 2)
            if b.hp >= 3 then
                tex:SetVertexColor(0.45, 0.30, 0.15, 1)
            elseif b.hp == 2 then
                tex:SetVertexColor(0.60, 0.45, 0.20, 1)
            else
                tex:SetVertexColor(0.75, 0.60, 0.30, 1)
            end
            tex:Show()
        else
            tex:Hide()
        end
    end
    for i = #blocks + 1, #blockFrames do blockFrames[i]:Hide() end

    -- Pigs
    EnsureFrames(pigFrames, #pigs)
    for i, p in ipairs(pigs) do
        local tex = pigFrames[i]
        if p.hp > 0 then
            tex:ClearAllPoints()
            tex:SetSize(PIG_SIZE, PIG_SIZE)
            tex:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", p.x, p.y)
            tex:SetTexture(SPRITE_PATH .. "SpritePig")
            tex:SetVertexColor(1, 1, 1, 1)
            tex:Show()
        else
            tex:Hide()
        end
    end
    for i = #pigs + 1, #pigFrames do pigFrames[i]:Hide() end

    -- Bird position
    if projTex then
        if launched and projX then
            projTex:ClearAllPoints()
            projTex:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", projX, projY)
            projTex:Show()
        elseif aiming and dragBirdX then
            projTex:ClearAllPoints()
            projTex:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", dragBirdX, dragBirdY)
            projTex:Show()
        elseif not launched and birdsLeft and birdsLeft > 0 then
            projTex:ClearAllPoints()
            projTex:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", SLING_X, SLING_Y)
            projTex:Show()
        else
            projTex:Hide()
        end
    end
end

local function HideDots()
    for _, d in ipairs(dotFrames) do d:Hide() end
end

local function ShowTrajectory(velX, velY)
    EnsureFrames(dotFrames, NUM_DOTS, "ARTWORK")
    local px, py = SLING_X, SLING_Y
    local vx, vy = velX, velY
    local step = 0.06
    for i = 1, NUM_DOTS do
        px = px + vx * step
        vy = vy - GRAVITY * step
        py = py + vy * step
        local dot = dotFrames[i]
        dot:ClearAllPoints()
        dot:SetSize(4, 4)
        dot:SetPoint("CENTER", gameFrame, "BOTTOMLEFT", px, py)
        dot:SetVertexColor(1, 1, 1, 0.4 - i * 0.03)
        dot:Show()
    end
end


-- ============================================================
-- Game logic
-- ============================================================
local function AllPigsDead()
    for _, p in ipairs(pigs) do
        if p.hp > 0 then return false end
    end
    return true
end

local function SaveBest()
    if score > bestScore then
        bestScore = score
        HearthPhoneDB = HearthPhoneDB or {}
        HearthPhoneDB.bestAngryBirds = bestScore
    end
end

-- The highest top of a block (or the ground) under x-range [left, right]
-- that is at or below `y` (ignoring block `skip`).
local function SupportUnder(left, right, y, skip)
    local best = GROUND_Y
    for _, b in ipairs(blocks) do
        if b ~= skip and b.hp > 0 then
            local top = b.y + b.h
            if right > b.x - b.w / 2 and left < b.x + b.w / 2 and top <= y + 1 and top > best then best = top end
        end
    end
    return best
end

local function PigHit(pg, pts)
    if pg.hp <= 0 then return end
    pg.hp = pg.hp - 1
    score = score + (pts or 50)
end

-- Everything without support falls (lowest first, again until nothing
-- moves). A long fall breaks a block; a pig dies from a fall of two blocks
-- or when a block lands on it.
local function SettlePhysics()
    local moved, any = true, false
    local guard = 0
    while moved and guard < 30 do
        moved = false
        guard = guard + 1
        table.sort(blocks, function(a, b) return a.y < b.y end)
        for _, b in ipairs(blocks) do
            if b.hp > 0 then
                local support = SupportUnder(b.x - b.w / 2, b.x + b.w / 2, b.y, b)
                local fall = b.y - support
                if fall > 1 then
                    -- Pigs in the way are crushed.
                    for _, pg in ipairs(pigs) do
                        if pg.hp > 0 and math.abs(pg.x - b.x) < (b.w + PIG_SIZE) / 2 - 2
                            and pg.y < b.y and pg.y > support then
                            PigHit(pg, 50)
                        end
                    end
                    b.y = support
                    if fall > BLOCK_H * 2 then b.hp = b.hp - 1; score = score + 10 end
                    moved, any = true, true
                end
            end
        end
        for _, pg in ipairs(pigs) do
            if pg.hp > 0 then
                local half = PIG_SIZE / 2
                local supportY = SupportUnder(pg.x - half, pg.x + half, pg.y - half) + half
                local fall = pg.y - supportY
                if fall > 1 then
                    pg.y = supportY
                    if fall > BLOCK_H * 2 then PigHit(pg, 50) end
                    moved, any = true, true
                end
            end
        end
    end
    if any then scoreFs:SetText("|cffffffff" .. score .. "|r") end
    return any
end

-- One step of the bird against the scene. Each block or pig is hit once per
-- touch, and only hard enough: slower, the bird bounces off.
local function CheckCollisions()
    if not projX or not projY then return false end
    local hit = false
    local speed = math.sqrt(projVelX * projVelX + projVelY * projVelY)
    local half = BIRD_SIZE / 2 - 1

    for _, b in ipairs(blocks) do
        if b.hp > 0 then
            local left, right = b.x - b.w / 2, b.x + b.w / 2
            local bot, top = b.y, b.y + b.h
            local over = projX + half > left and projX - half < right and projY + half > bot and projY - half < top
            if over and not b.touching then
                b.touching = true
                if speed >= SMASH_SPEED then
                    b.hp = b.hp - 1
                    score = score + 10
                    projVelX, projVelY = projVelX * 0.6, projVelY * 0.6
                    hit = true
                else
                    -- Bounce: off the side it came in through.
                    local dxIn = math.min(projX + half - left, right - (projX - half))
                    local dyIn = math.min(projY + half - bot, top - (projY - half))
                    if dxIn < dyIn then projVelX = -projVelX * 0.35 else projVelY = -projVelY * 0.35 end
                    projVelX = projVelX * 0.8
                end
            elseif not over then
                b.touching = nil
            end
        end
    end

    for _, pg in ipairs(pigs) do
        if pg.hp > 0 then
            local dx, dy = projX - pg.x, projY - pg.y
            local over = math.sqrt(dx * dx + dy * dy) < (BIRD_SIZE + PIG_SIZE) / 2 - 1
            if over and not pg.touching then
                pg.touching = true
                if speed >= PIG_SPEED then
                    PigHit(pg, 50)
                    hit = true
                else
                    projVelX, projVelY = -projVelX * 0.3, projVelY * 0.3
                end
            elseif not over then
                pg.touching = nil
            end
        end
    end

    if hit then
        scoreFs:SetText("|cffffffff" .. score .. "|r")
        SettlePhysics()
    end
    return hit
end

-- All pigs gone: a bonus for the birds left, then the next level (once).
local function LevelCleared()
    if cleared then return end
    cleared = true
    launched = false
    local spare = math.max(0, (birdsLeft or 1) - 1)
    score = score + spare * BONUS_BIRD
    scoreFs:SetText("|cffffffff" .. score .. "|r")
    SaveBest()
    msgFs:SetText("|cff44ff44Level cleared!|r" .. (spare > 0 and ("  |cffffd700+" .. spare * BONUS_BIRD .. "|r") or ""))
    local my = gen
    C_Timer.After(1.0, function()
        if my ~= gen or gameOver then return end
        gen = gen + 1
        cleared = false
        level = level + 1
        levelFs:SetText("|cffaaaaaaLv " .. level .. "|r")
        msgFs:SetText("")
        BuildLevel(level)
        DrawScene()
    end)
end

local function BirdLanded()
    CheckCollisions()
    SettlePhysics()
    for _, b in ipairs(blocks) do b.touching = nil end
    for _, pg in ipairs(pigs) do pg.touching = nil end
    launched = false

    if AllPigsDead() then return LevelCleared() end

    birdsLeft = birdsLeft - 1
    if birdsLeft <= 0 then
        gameOver = true
        SaveBest()
        msgFs:SetText("|cffff4444Game Over!  Score: " .. score .. "|r")
    else
        msgFs:SetText("|cff888888Pull back to launch|r")
    end
    DrawScene()
end

local SUBSTEPS = 4
local function OnUpdate(_, elapsed)
    if not launched or gameOver or not projX or cleared then return end

    local now = GetTime()
    if lastTime == 0 then lastTime = now end
    local dt = now - lastTime
    lastTime = now
    if dt > 0.05 then dt = 0.05 end
    if dt <= 0 then return end

    -- (small steps, so a fast bird can't skip through a thin plank)
    local h = dt / SUBSTEPS
    for _ = 1, SUBSTEPS do
        projVelY = projVelY - GRAVITY * h
        projX = projX + projVelX * h
        projY = projY + projVelY * h

        -- Ground: roll a little, then stop
        if projY < BIRD_SIZE / 2 then
            projY = BIRD_SIZE / 2
            if math.abs(projVelX) > 15 and projVelY < -30 then
                projVelY = -projVelY * 0.3
                projVelX = projVelX * 0.6
            else
                BirdLanded()
                return
            end
        end

        -- Off screen
        if projX > (frameW or 160) + 20 or projX < -20 or projY > (frameH or 200) + 50 then
            BirdLanded()
            return
        end

        CheckCollisions()
        if AllPigsDead() then
            LevelCleared()
            DrawScene()
            return
        end
    end

    DrawScene()
end

local function GetDragOffset(self)
    local scale = self:GetEffectiveScale()
    local cx = select(1, GetCursorPosition()) / scale
    local cy = select(2, GetCursorPosition()) / scale
    local left = gameFrame:GetLeft() or 0
    local bot = gameFrame:GetBottom() or 0
    -- Cursor in game-frame local coords
    local localX = cx - left
    local localY = cy - bot
    -- Offset from sling
    local dx = SLING_X - localX
    local dy = SLING_Y - localY
    return dx, dy
end

local function ResetGame()
    frameW = gameFrame:GetWidth() or 160
    frameH = gameFrame:GetHeight() or 200
    gen = gen + 1        -- (an old level-clear timer does nothing now)
    cleared = false
    score = 0
    level = 1
    gameOver = false
    launched = false
    aiming = false
    dragBirdX, dragBirdY = nil, nil
    projX, projY = nil, nil
    lastTime = 0
    scoreFs:SetText("|cffffffff0|r")
    levelFs:SetText("|cffaaaaaaLv 1|r")
    msgFs:SetText("|cff888888Pull back to launch|r")
    HideDots()

    BuildLevel(level)
    DrawScene()
end

-- ============================================================
-- Init
-- ============================================================
function PhoneAngryBirdsGame:Init(parentFrame)
    if parent then return end
    parent = parentFrame

    HearthPhoneDB = HearthPhoneDB or {}
    bestScore = HearthPhoneDB.bestAngryBirds or 0

    -- Title
    local title = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cffff4444Angry Birds|r")
    local tf = title:GetFont()
    if tf then title:SetFont(tf, 10, "OUTLINE") end

    -- Score (right)
    scoreFs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    scoreFs:SetPoint("TOPRIGHT", -6, -2)
    scoreFs:SetText("|cffffffff0|r")
    local scf = scoreFs:GetFont()
    if scf then scoreFs:SetFont(scf, 9, "OUTLINE") end

    -- Level (left)
    levelFs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    levelFs:SetPoint("TOPLEFT", 6, -2)
    levelFs:SetText("|cffaaaaaaLv 1|r")
    local lvf = levelFs:GetFont()
    if lvf then levelFs:SetFont(lvf, 7, "") end

    -- Message
    msgFs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    msgFs:SetPoint("TOP", 0, -14)
    local mf = msgFs:GetFont()
    if mf then msgFs:SetFont(mf, 7, "") end

    -- Game area
    gameFrame = CreateFrame("Frame", nil, parent)
    gameFrame:SetPoint("TOPLEFT", 2, -24)
    gameFrame:SetPoint("BOTTOMRIGHT", -2, 8)
    gameFrame:SetClipsChildren(true)

    local gameBg = gameFrame:CreateTexture(nil, "BACKGROUND")
    gameBg:SetAllPoints()
    gameBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    gameBg:SetVertexColor(0.35, 0.65, 0.90, 1)

    -- Ground
    local ground = gameFrame:CreateTexture(nil, "BORDER")
    ground:SetHeight(14)
    ground:SetPoint("BOTTOMLEFT")
    ground:SetPoint("BOTTOMRIGHT")
    ground:SetTexture("Interface\\Buttons\\WHITE8x8")
    ground:SetVertexColor(0.35, 0.55, 0.20, 1)

    -- Slingshot (Y-shape: base + two prongs)
    slingshotTex = gameFrame:CreateTexture(nil, "BORDER")
    slingshotTex:SetSize(5, 22)
    slingshotTex:SetPoint("BOTTOM", gameFrame, "BOTTOMLEFT", SLING_X, 14)
    slingshotTex:SetTexture("Interface\\Buttons\\WHITE8x8")
    slingshotTex:SetVertexColor(0.40, 0.25, 0.10, 1)

    local slingLeft = gameFrame:CreateTexture(nil, "BORDER")
    slingLeft:SetSize(4, 8)
    slingLeft:SetPoint("BOTTOMRIGHT", slingshotTex, "TOPLEFT", 1, -2)
    slingLeft:SetTexture("Interface\\Buttons\\WHITE8x8")
    slingLeft:SetVertexColor(0.40, 0.25, 0.10, 1)

    local slingRight = gameFrame:CreateTexture(nil, "BORDER")
    slingRight:SetSize(4, 8)
    slingRight:SetPoint("BOTTOMLEFT", slingshotTex, "TOPRIGHT", -1, -2)
    slingRight:SetTexture("Interface\\Buttons\\WHITE8x8")
    slingRight:SetVertexColor(0.40, 0.25, 0.10, 1)

    -- Bird
    projTex = gameFrame:CreateTexture(nil, "OVERLAY")
    projTex:SetSize(BIRD_SIZE, BIRD_SIZE)
    projTex:SetTexture(SPRITE_PATH .. "SpriteAngryBird")

    -- Birds remaining indicators (small sprites near sling)
    for i = 1, MAX_BIRDS - 1 do
        local d = gameFrame:CreateTexture(nil, "ARTWORK")
        d:SetSize(8, 8)
        d:SetPoint("BOTTOM", gameFrame, "BOTTOMLEFT", SLING_X - 14 - (i - 1) * 9, 15)
        d:SetTexture(SPRITE_PATH .. "SpriteAngryBird")
        d:SetAlpha(0.8)
        birdDots[i] = d
    end


    -- Mouse interaction
    local mouseFrame = CreateFrame("Frame", nil, gameFrame)
    mouseFrame:SetAllPoints()
    mouseFrame:EnableMouse(true)

    mouseFrame:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        if gameOver then
            ResetGame()
            UpdateBirdDots()
            return
        end
        if launched or cleared or (birdsLeft or 0) <= 0 then return end

        aiming = true
        dragBirdX, dragBirdY = SLING_X, SLING_Y
        msgFs:SetText("")
    end)

    mouseFrame:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not aiming then return end
        aiming = false
        HideDots()
    

        local dx, dy = GetDragOffset(self)
        local pull = math.sqrt(dx * dx + dy * dy)

        if pull < 5 then
            -- Too small, snap back
            dragBirdX, dragBirdY = nil, nil
            DrawScene()
            return
        end

        -- Clamp
        if pull > MAX_PULL then
            dx = dx * MAX_PULL / pull
            dy = dy * MAX_PULL / pull
        end

        -- Launch!
        projX, projY = SLING_X, SLING_Y
        projVelX = dx * LAUNCH_MULT
        projVelY = dy * LAUNCH_MULT
        launched = true
        lastTime = 0
        dragBirdX, dragBirdY = nil, nil
        UpdateBirdDots()
    end)

    mouseFrame:SetScript("OnUpdate", function(self, dt)
        if aiming then
            local dx, dy = GetDragOffset(self)
            local pull = math.sqrt(dx * dx + dy * dy)

            -- Clamp pull distance
            if pull > MAX_PULL then
                dx = dx * MAX_PULL / pull
                dy = dy * MAX_PULL / pull
                pull = MAX_PULL
            end

            -- Bird sits opposite the pull direction (slingshot feel)
            dragBirdX = SLING_X - dx
            dragBirdY = SLING_Y - dy

            -- Show rubber band


            -- Show trajectory preview if pulling enough
            if pull > 5 then
                ShowTrajectory(dx * LAUNCH_MULT, dy * LAUNCH_MULT)
            else
                HideDots()
            end

            DrawScene()
        end

        if launched and not gameOver then
            OnUpdate(self, dt)
        end
    end)

    -- Store updater for bird dots
    C_Timer.After(0, function()
        frameW = gameFrame:GetWidth() or 160
        frameH = gameFrame:GetHeight() or 200
        UpdateBirdDots()
    end)
end

function PhoneAngryBirdsGame:OnShow()
    HearthPhoneDB = HearthPhoneDB or {}
    bestScore = HearthPhoneDB.bestAngryBirds or 0
    lastTime = 0
    ResetGame()
end

function PhoneAngryBirdsGame:OnHide()
    launched = false
    aiming = false
    HideDots()

end

-- (for the tests)
PhoneAngryBirdsGame._test = { blocks = blocks, pigs = pigs, Build = function(l) frameW = frameW or 160 BuildLevel(l) end,
    Settle = function() return SettlePhysics() end, Collide = function() return CheckCollisions() end,
    shoot = function(x, y, vx, vy) projX, projY, projVelX, projVelY = x, y, vx, vy launched = true end,
    state = function() return { score = score, birds = birdsLeft, level = level, cleared = cleared } end,
    Reset = function() ResetGame() end, Landed = function() BirdLanded() end }
