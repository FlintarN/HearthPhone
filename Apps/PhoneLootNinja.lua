-- PhoneLootNinja: loot is thrown up from below (fish, herbs, gems); slice it
-- by dragging the mouse across it. Slicing a bomb ends the round; every piece
-- of loot that falls back down whole costs one of three lives. Three or more
-- in one swipe is a combo. It speeds up as you go.
local _, ns = ...

PhoneLootNinjaGame = {}

local GRAVITY = 360        -- px/s^2, downwards
local SIZE = 26            -- loot icon size
local HIT = 15             -- slicing radius around a piece's centre
local LIVES = 3
local RESTART_WAIT = 0.6
local MAX_OBJ = 16
local TRAIL = 8            -- points kept in the blade's trail
local TRAIL_LIFE = 0.18    -- seconds a trail point stays

local LOOT = {
    "Interface\\Icons\\INV_Misc_Fish_02", "Interface\\Icons\\INV_Misc_Fish_09", "Interface\\Icons\\INV_Misc_Fish_14",
    "Interface\\Icons\\INV_Misc_Herb_10", "Interface\\Icons\\INV_Misc_Herb_07", "Interface\\Icons\\INV_Misc_Herb_19",
    "Interface\\Icons\\INV_Misc_Gem_Ruby_02", "Interface\\Icons\\INV_Misc_Gem_Sapphire_02",
    "Interface\\Icons\\INV_Misc_Gem_Emerald_02", "Interface\\Icons\\INV_Misc_Gem_Topaz_02",
}
local BOMB_ICON = "Interface\\Icons\\INV_Misc_Bomb_08"

local field, layer, W, H -- (layer: a child of field, so the field clips it)
local scoreText, livesText, msgText
local pool = {}            -- object slots: { tex, half2, ... }
local objs = {}            -- live objects
local trail, lines = {}, {}
local running, paused, over = false, false, false
local overAt = 0
local score, lives, elapsed, spawnIn = 0, LIVES, 0, 0
local swiping, lastX, lastY = false, nil, nil
local swipeCuts = 0
local flash

local function Best() return HearthPhoneDB and HearthPhoneDB.ninjaBest or 0 end

local function SetMsg(s)
    msgText:SetText(s or "")
end

local function UpdateTop()
    scoreText:SetText(format("Score: |cffffd700%d|r   Best: %d", score, Best()))
    livesText:SetText(string.rep("|cffff5050X|r", LIVES - lives) .. string.rep("|cff555555X|r", lives))
end

-- A free slot (textures are made once and reused).
local function Slot()
    for _, s in ipairs(pool) do if not s.used then return s end end
    if #pool >= MAX_OBJ then return end
    local s = {}
    s.a = layer:CreateTexture(nil, "ARTWORK")
    s.a:SetSize(SIZE, SIZE)
    s.b = layer:CreateTexture(nil, "ARTWORK")
    s.b:SetSize(SIZE / 2, SIZE)
    s.b:SetTexCoord(0.5, 1, 0, 1)
    s.a:Hide()
    s.b:Hide()
    table.insert(pool, s)
    return s
end

local function Free(o)
    o.slot.used = false
    o.slot.a:Hide()
    o.slot.b:Hide()
end

-- One piece (or a bomb) thrown up from below.
local function Spawn(kind, x, vx, vy)
    local s = Slot()
    if not s then return end
    s.used = true
    local o = { slot = s, kind = kind, x = x, y = -SIZE / 2, vx = vx, vy = vy, rot = 0,
        spin = (math.random() - 0.5) * 6, cut = false }
    s.a:SetTexture(kind == "bomb" and BOMB_ICON or LOOT[math.random(#LOOT)])
    s.b:SetTexture(s.a:GetTexture())
    s.a:SetSize(SIZE, SIZE)
    s.a:SetTexCoord(0, 1, 0, 1)
    s.a:Show()
    s.b:Hide()
    table.insert(objs, o)
    return o
end

-- A wave: harder as time goes on (more at once, more bombs, quicker waves).
local function Wave()
    local level = math.min(1, elapsed / 90)
    local n = math.random(1, 1 + math.floor(level * 3 + 0.5))
    local bombChance = 0.08 + 0.14 * level
    for _ = 1, n do
        local x = math.random(SIZE, W - SIZE)
        local vx = (W / 2 - x) * (0.3 + math.random() * 0.5)
        local vy = math.sqrt(2 * GRAVITY * H * (0.55 + math.random() * 0.33))
        Spawn(math.random() < bombChance and "bomb" or "loot", x, vx, vy)
    end
    spawnIn = 1.5 - 0.75 * level + math.random() * 0.4
end

local function EndRound()
    running, over = false, true
    overAt = GetTime()
    swiping = false
    local best = Best()
    local new = score > best
    if new then HearthPhoneDB.ninjaBest = score end
    UpdateTop()
    SetMsg("|cffff5050Game over|r\n" .. (new and "|cffffd700New best!|r" or ("Best: " .. Best()))
        .. "\n|cffaaaaaaClick to play again|r")
end

local function Start()
    for i = #objs, 1, -1 do Free(objs[i]) objs[i] = nil end
    score, lives, elapsed, spawnIn = 0, LIVES, 0, 0.4
    running, paused, over = true, false, false
    SetMsg("")
    UpdateTop()
end

local function Cut(o, dx)
    o.cut = true
    local s = o.slot
    -- Two halves fly apart along the cut.
    s.a:SetSize(SIZE / 2, SIZE)
    s.a:SetTexCoord(0, 0.5, 0, 1)
    s.b:Show()
    o.vx2 = o.vx + 60
    o.vx = o.vx - 60
    o.x2 = o.x
    if o.kind == "bomb" then
        if flash then flash:Show() flash.t = 0.35 end
        EndRound()
        return
    end
    score = score + 1
    swipeCuts = swipeCuts + 1
    if swipeCuts >= 3 then score = score + 1 end -- (a combo: every piece from the third on counts double)
    UpdateTop()
end

-- Distance from point (px, py) to the segment (ax, ay)-(bx, by).
local function SegDist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
    local cx, cy = ax + t * dx, ay + t * dy
    return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

-- The blade moved from (ax, ay) to (bx, by): cut whatever it crossed.
local function Swipe(ax, ay, bx, by)
    if not running or paused then return end
    for _, o in ipairs(objs) do
        if not o.cut and SegDist(o.x, o.y, ax, ay, bx, by) <= HIT then
            Cut(o, bx - ax)
            if not running then return end
        end
    end
end

local function Step(dt)
    elapsed = elapsed + dt
    spawnIn = spawnIn - dt
    if spawnIn <= 0 then Wave() end
    for i = #objs, 1, -1 do
        local o = objs[i]
        o.vy = o.vy - GRAVITY * dt
        o.x = o.x + o.vx * dt
        o.y = o.y + o.vy * dt
        o.rot = o.rot + o.spin * dt
        if o.cut then o.x2 = o.x2 + o.vx2 * dt end
        if o.y < -SIZE and o.vy < 0 then
            -- Fell back down: whole loot costs a life.
            if not o.cut and o.kind == "loot" then
                lives = lives - 1
                UpdateTop()
            end
            Free(o)
            table.remove(objs, i)
            if lives <= 0 then return EndRound() end
        end
    end
end

local function Draw()
    for _, o in ipairs(objs) do
        local s = o.slot
        s.a:ClearAllPoints()
        if o.cut then
            s.a:SetPoint("CENTER", field, "BOTTOMLEFT", o.x - SIZE / 4, o.y)
            s.b:ClearAllPoints()
            s.b:SetPoint("CENTER", field, "BOTTOMLEFT", o.x2 + SIZE / 4, o.y)
        else
            s.a:SetPoint("CENTER", field, "BOTTOMLEFT", o.x, o.y)
            if s.a.SetRotation then s.a:SetRotation(o.rot) end
        end
    end
    -- The blade's trail.
    local now = GetTime()
    for i, l in ipairs(lines) do
        local p, q = trail[i], trail[i + 1]
        if p and q and now - q.t < TRAIL_LIFE then
            l:SetStartPoint("BOTTOMLEFT", field, p.x, p.y)
            l:SetEndPoint("BOTTOMLEFT", field, q.x, q.y)
            l:SetAlpha(1 - (now - p.t) / TRAIL_LIFE)
            l:Show()
        else
            l:Hide()
        end
    end
end

-- The cursor in the field's own coordinates.
local function Cursor()
    local x, y = GetCursorPosition()
    local s = field:GetEffectiveScale()
    return x / s - (field:GetLeft() or 0), y / s - (field:GetBottom() or 0)
end

local function Loop(dt)
    dt = math.min(dt or 0, 0.1)
    if flash and flash:IsShown() then
        flash.t = flash.t - dt
        flash:SetAlpha(math.max(0, flash.t / 0.35))
        if flash.t <= 0 then flash:Hide() end
    end
    if swiping then
        if not IsMouseButtonDown("LeftButton") then
            swiping = false
        else
            local x, y = Cursor()
            if lastX and (x ~= lastX or y ~= lastY) then
                Swipe(lastX, lastY, x, y)
                table.insert(trail, 1, { x = x, y = y, t = GetTime() })
                if #trail > TRAIL then table.remove(trail) end
            end
            lastX, lastY = x, y
        end
    end
    if running and not paused then
        -- (in small steps, so fast pieces don't skip past the blade)
        while dt > 0 do
            local d = math.min(dt, 1 / 60)
            dt = dt - d
            Step(d)
            if not running then break end
        end
    end
    Draw()
end

local function MouseDown()
    if over then
        if GetTime() - overAt >= RESTART_WAIT then Start() end
        return
    end
    if not running then Start() end
    if paused then paused = false SetMsg("") end
    swiping = true
    swipeCuts = 0
    lastX, lastY = Cursor()
    wipe(trail)
end

function PhoneLootNinjaGame:Init(parent)
    if field then return end
    W = parent:GetWidth() > 0 and parent:GetWidth() or 189
    H = (parent:GetHeight() > 0 and parent:GetHeight() or 273) - 22

    scoreText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    scoreText:SetPoint("TOPLEFT", 6, -4)
    scoreText:SetTextColor(0.9, 0.9, 0.9)
    livesText = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    livesText:SetPoint("TOPRIGHT", -6, -4)
    local help = ns.HelpButton(parent, "How to play Loot Ninja", {
        { "Slice", "Hold the left button and drag across the loot" },
        { "Start / go on", "Click" },
    }, "Don't slice the bombs: that ends the round. Every piece that falls back down whole costs one of three lives. Three or more in one swipe is a combo (from the third on, each counts double).")
    help:SetPoint("RIGHT", livesText, "LEFT", -8, 0)
    help.card:HookScript("OnShow", function() PhoneLootNinjaGame:OnHide() end)

    field = CreateFrame("Frame", nil, parent)
    field:SetPoint("TOPLEFT", 0, -20)
    field:SetPoint("BOTTOMRIGHT")
    field:EnableMouse(true)
    field:SetClipsChildren(true)
    local bg = field:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.07, 0.05, 1)
    local wood = field:CreateTexture(nil, "BACKGROUND", nil, 1)
    wood:SetAllPoints()
    wood:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
    wood:SetVertexColor(0.45, 0.35, 0.28, 0.6)

    layer = CreateFrame("Frame", nil, field)
    layer:SetAllPoints()

    flash = field:CreateTexture(nil, "OVERLAY", nil, 7)
    flash:SetAllPoints()
    flash:SetColorTexture(1, 0.85, 0.5, 1)
    flash:Hide()

    for i = 1, TRAIL - 1 do
        local l = layer.CreateLine and layer:CreateLine(nil, "OVERLAY")
        if l then
            l:SetThickness(3)
            l:SetColorTexture(1, 1, 1, 1)
            l:Hide()
            lines[i] = l
        end
    end

    local top = CreateFrame("Frame", nil, field)
    top:SetAllPoints()
    top:SetFrameLevel(layer:GetFrameLevel() + 5)
    msgText = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    msgText:SetPoint("CENTER")
    msgText:SetWidth(W - 12)
    local mf = msgText:GetFont()
    if mf then msgText:SetFont(mf, 12, "OUTLINE") end
    SetMsg("|cff88ff88Drag the mouse to slice the loot|r\n|cffaaaaaaDon't touch the bombs!\nClick to start|r")

    field:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then MouseDown() end end)
    field:SetScript("OnMouseUp", function() swiping = false end)
    field:SetScript("OnUpdate", function(_, dt) Loop(dt) end)
    UpdateTop()
end

function PhoneLootNinjaGame:OnShow()
    if field then UpdateTop() end
end

function PhoneLootNinjaGame:OnHide()
    swiping = false
    -- Leaving the app pauses a running round; a click goes on.
    if running and not paused then
        paused = true
        SetMsg("|cff88ff88Paused|r\n|cffaaaaaaClick to go on|r")
    end
end

-- (for the tests)
PhoneLootNinjaGame._test = {
    Start = Start, Spawn = Spawn, Swipe = Swipe, Loop = Loop, MouseDown = MouseDown,
    NewSwipe = function() swipeCuts = 0 end,
    clear = function() for i = #objs, 1, -1 do Free(objs[i]) objs[i] = nil end spawnIn = 999 end,
    state = function() return { score = score, lives = lives, running = running, over = over, paused = paused, objs = objs, best = Best() } end,
}
