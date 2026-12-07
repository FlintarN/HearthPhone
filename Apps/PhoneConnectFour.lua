-- PhoneConnectFour: drop discs into a 7-wide, 6-high frame; four in a row
-- (across, down or diagonally) wins. Play the computer (Easy or Hard) or a
-- friend (challenge them from the app, like Chess).
--
-- The rules and the computer come from Fun 'n' Games' Connect Four.
-- Vs a friend: "M:<game>:<n>:<col>" is move n, answered with "A:<game>:<n>";
-- a move is resent until it's answered. "RESIGN:<game>", "NEW:<game>".
-- Whoever starts plays Red; a rematch swaps who starts.
local _, ns = ...

PhoneConnectFourGame = {}

-- ============================================================
-- The rules (from Fun 'n' Games)
-- ============================================================
local R = {}
local COLS, ROWS = 7, 6
R.COLS, R.ROWS = COLS, ROWS

local function At(row, col) return (row - 1) * COLS + col end
R.At = At

function R.NewBoard()
    local b = {}
    for i = 1, COLS * ROWS do b[i] = "" end
    return b
end

-- The row a disc dropped in `col` lands on (nil: full).
function R.Landing(board, col)
    for row = ROWS, 1, -1 do
        if board[At(row, col)] == "" then return row end
    end
end

-- Four in a row through (row, col)? Returns the indexes in the line.
function R.FourAt(board, row, col)
    local c = board[At(row, col)]
    if c == "" then return nil end
    for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 1, 1 }, { 1, -1 } }) do
        local line = { At(row, col) }
        for _, sign in ipairs({ 1, -1 }) do
            local r, k = row + d[1] * sign, col + d[2] * sign
            while r >= 1 and r <= ROWS and k >= 1 and k <= COLS and board[At(r, k)] == c do
                table.insert(line, At(r, k))
                r, k = r + d[1] * sign, k + d[2] * sign
            end
        end
        if #line >= 4 then return line end
    end
end

function R.Full(board)
    for col = 1, COLS do if board[At(1, col)] == "" then return false end end
    return true
end

-- The computer: looks a few moves ahead (negamax), scores rows of four.
local function Score(board, me)
    local them = me == "R" and "Y" or "R"
    local total = 0
    local function Window(cells)
        local m, t = 0, 0
        for _, i in ipairs(cells) do
            if board[i] == me then m = m + 1 elseif board[i] == them then t = t + 1 end
        end
        if t == 0 then total = total + ({ 0, 1, 4, 30, 1000 })[m + 1] end
        if m == 0 then total = total - ({ 0, 1, 5, 40, 1000 })[t + 1] end
    end
    for row = 1, ROWS do
        for col = 1, COLS do
            for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 1, 1 }, { 1, -1 } }) do
                local er, ec = row + 3 * d[1], col + 3 * d[2]
                if er >= 1 and er <= ROWS and ec >= 1 and ec <= COLS then
                    Window({ At(row, col), At(row + d[1], col + d[2]), At(row + 2 * d[1], col + 2 * d[2]), At(er, ec) })
                end
            end
        end
    end
    -- The middle column is worth having.
    for row = 1, ROWS do if board[At(row, 4)] == me then total = total + 3 end end
    return total
end

local ORDER = { 4, 3, 5, 2, 6, 1, 7 }

local function Negamax(board, me, depth, alpha, beta)
    local them = me == "R" and "Y" or "R"
    if depth == 0 then return Score(board, me) end
    local best, any = -math.huge, false
    for _, col in ipairs(ORDER) do
        local row = R.Landing(board, col)
        if row then
            any = true
            local i = At(row, col)
            board[i] = me
            local v
            if R.FourAt(board, row, col) then v = 100000 + depth else v = -Negamax(board, them, depth - 1, -beta, -alpha) end
            board[i] = ""
            if v > best then best = v end
            if best > alpha then alpha = best end
            if alpha >= beta then break end
        end
    end
    if not any then return 0 end
    return best
end

function R.BestMove(board, me, depth)
    local them = me == "R" and "Y" or "R"
    local best, bestV = nil, -math.huge
    local copy = { unpack(board) }
    for _, col in ipairs(ORDER) do
        local row = R.Landing(copy, col)
        if row then
            local i = At(row, col)
            copy[i] = me
            local v
            if R.FourAt(copy, row, col) then v = 1000000 else v = -Negamax(copy, them, depth - 1, -math.huge, math.huge) end
            copy[i] = ""
            v = v + math.random() * 2 -- (a little variety between equal moves)
            if v > bestV then best, bestV = col, v end
        end
    end
    return best
end

-- ============================================================
-- State
-- ============================================================
local GAME_ID = "connectfour"
local TEX = "Interface\\AddOns\\HearthPhone\\Textures\\"
local COLOR = { R = { 0.85, 0.12, 0.15 }, Y = { 0.98, 0.8, 0.1 } }
local FALL_TIME = 0.35

local ui = {}              -- frames and textures
local visible = false
local board                -- 42 cells: "", "R" or "Y"
local toMove, mySide = "R", "R"
local over, result, line = false, nil, nil
local lastCell, ply = nil, 0
local pvp, opponent = false, nil
local gameNo = 0
local level = "easy"
local tally = { me = 0, them = 0, draw = 0 }
local thinking = 0         -- generation counter for the computer's delayed move
local pending              -- vs a friend: my last move until they confirm it
local fall                 -- the disc falling into place: { cell, t }

local Render, ComputerTurn, ShowSelectView -- (forward)

local function ShortName(name)
    local id = ns.SenderId(name)
    return id and ns.Display(id) or tostring(name)
end

local function TheirName()
    return pvp and ShortName(opponent or "?") or "Computer"
end

local function Other(side) return side == "R" and "Y" or "R" end

-- ============================================================
-- Playing a move
-- ============================================================
local function Finish(winner, text)
    over, result = true, text
    pending = nil
    if not winner then tally.draw = tally.draw + 1
    elseif winner == mySide then tally.me = tally.me + 1
    else tally.them = tally.them + 1 end
end

-- Drop a disc for the side to move (col already checked).
local function Play(col)
    local row = R.Landing(board, col)
    if not row then return false end
    local mover = toMove
    board[At(row, col)] = mover
    lastCell = At(row, col)
    ply = ply + 1
    fall = { cell = lastCell, t = 0 }
    local four = R.FourAt(board, row, col)
    if four then
        line = four
        Finish(mover, mover == mySide and "Four in a row! You win." or (TheirName() .. " connects four!"))
    elseif R.Full(board) then
        Finish(nil, "The frame is full: a draw!")
    else
        toMove = Other(mover)
    end
    return true
end

local function SendMove()
    if not pending then return end
    PhoneGameChallenge:SendGameData("M:" .. pending.game .. ":" .. pending.ply .. ":" .. pending.col)
end

local function PlayMine(col)
    if over or not board or toMove ~= mySide or not R.Landing(board, col) then return end
    Play(col)
    if pvp then
        pending = { game = gameNo, ply = ply, col = col, tries = 0 }
        SendMove()
    elseif not over then
        ComputerTurn()
    end
    Render()
end

-- A friend's message can be lost: resend my last move until they confirm it.
C_Timer.NewTicker(4, function()
    if not (pending and pvp) then return end
    pending.tries = pending.tries + 1
    if pending.tries > 30 then pending = nil return end
    SendMove()
end)

ComputerTurn = function()
    thinking = thinking + 1
    local gen = thinking
    C_Timer.After(0.45, function()
        if gen ~= thinking or over or pvp or not board or toMove == mySide then return end
        local col
        if level == "easy" and math.random() < 0.35 then
            local open = {}
            for c = 1, COLS do if R.Landing(board, c) then table.insert(open, c) end end
            col = open[math.random(#open)]
        else
            col = R.BestMove(board, toMove, level == "hard" and 4 or 2)
        end
        if col then Play(col) end
        Render()
    end)
end

-- ============================================================
-- Games
-- ============================================================
local function NewGame(iStart)
    board = R.NewBoard()
    toMove = "R"
    mySide = iStart and "R" or "Y"
    over, result, line = false, nil, nil
    lastCell, ply, pending, fall = nil, 0, nil, nil
    thinking = thinking + 1
    if not pvp and not iStart then ComputerTurn() end
    Render()
end

local function StartComputer()
    if pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent = false, nil
    ui.modeView:Hide()
    ui.gameView:Show()
    NewGame(true)
end

local function StartFriend(op, iGoFirst)
    if opponent ~= op or not pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, gameNo = true, op, 1
    ui.modeView:Hide()
    ui.gameView:Show()
    NewGame(iGoFirst)
end

-- Rematch: the other one starts.
local function Rematch()
    gameNo = gameNo + 1
    NewGame(mySide ~= "R")
end

local function Resign()
    if over or not board then return end
    Finish(Other(mySide), "You resigned.")
    if pvp then PhoneGameChallenge:SendGameData("RESIGN:" .. gameNo) end
    thinking = thinking + 1
    Render()
end

-- ============================================================
-- Messages from the friend
-- ============================================================
local function OnData(sender, data)
    if not pvp or type(data) ~= "string" then return end
    local cmd, g, rest = data:match("^(%u+):(%d+):?(.*)$")
    g = tonumber(g)
    if not cmd then return end
    if cmd == "NEW" then
        -- (only after this game is over: both pressing at once swaps once)
        if g == gameNo + 1 and over then Rematch() end
        return
    end
    if g ~= gameNo then return end
    if cmd == "RESIGN" then
        if not over then Finish(mySide, ShortName(opponent or "?") .. " resigned. You win!") end
        Render()
    elseif cmd == "A" then
        if pending and tonumber(rest) == pending.ply then pending = nil end
    elseif cmd == "M" then
        local n, col = rest:match("^(%d+):(%d+)$")
        n, col = tonumber(n), tonumber(col)
        if not n then return end
        if n <= ply then
            -- (a resend of a move we have: they missed our answer)
            PhoneGameChallenge:SendGameData("A:" .. gameNo .. ":" .. n)
            return
        end
        if n ~= ply + 1 or over or toMove == mySide then return end
        if not col or col < 1 or col > COLS or not R.Landing(board, col) then return end
        Play(col)
        PhoneGameChallenge:SendGameData("A:" .. gameNo .. ":" .. n)
        pending = nil -- (their move answers mine, too)
        Render()
    end
end

-- ============================================================
-- Drawing
-- ============================================================
local function CellXY(i)
    local row, col = math.floor((i - 1) / COLS) + 1, (i - 1) % COLS + 1
    return (col - 0.5) * ui.cell, -(row - 0.5) * ui.cell, row
end

Render = function()
    if not ui.grid or not board then return end
    for i, d in ipairs(ui.discs) do
        local c = COLOR[board[i]]
        if c and not (fall and fall.cell == i) then
            d:SetVertexColor(c[1], c[2], c[3])
            d:Show()
        else
            d:Hide()
        end
    end
    for k, g in ipairs(ui.glows) do
        local i = line and line[k]
        g:SetShown(i ~= nil and not fall)
        if i then
            local x, y = CellXY(i)
            g:ClearAllPoints()
            g:SetPoint("CENTER", ui.grid, "TOPLEFT", x, y)
        end
    end
    -- The last move: a small dot on it.
    ui.lastDot:SetShown(lastCell ~= nil and not fall and not line)
    if lastCell then
        local x, y = CellXY(lastCell)
        ui.lastDot:ClearAllPoints()
        ui.lastDot:SetPoint("CENTER", ui.grid, "TOPLEFT", x, y)
    end
    local mine = toMove == mySide and not over
    for col, b in ipairs(ui.columns) do b:SetEnabled(mine and R.Landing(board, col) ~= nil) end
    if not mine then ui.ghost:Hide() end

    local c = mySide == "R" and "|cffff4040Red|r" or "|cffffd700Yellow|r"
    if over then
        ui.status:SetText("|cffffff00" .. (result or "Game over") .. "|r")
    elseif mine then
        ui.status:SetText("|cff88ccffYour turn|r (" .. c .. ")")
    else
        ui.status:SetText("|cffff6644" .. TheirName() .. (pvp and "'s turn" or " thinking...") .. "|r")
    end
    ui.tally:SetText(format("|cff88ccffYou %d|r - |cffff6644%d %s|r%s", tally.me, tally.them, TheirName(),
        tally.draw > 0 and format("  |cff888888%d draw%s|r", tally.draw, tally.draw == 1 and "" or "s") or ""))
    ui.levelBtn:SetShown(not pvp)
    ui.resignBtn:SetShown(not over)
    ui.newBtn:SetShown(over or not pvp)
end

-- The falling disc, from just above the frame to its row, faster and faster.
local function Animate(dt)
    if not fall then return end
    fall.t = fall.t + math.min(dt or 0, 0.1)
    local x, y, row = CellXY(fall.cell)
    local dur = FALL_TIME * (0.4 + 0.6 * row / ROWS)
    local t = math.min(1, fall.t / dur)
    local c = COLOR[board[fall.cell]] or COLOR.R
    local f = ui.falling
    f:SetVertexColor(c[1], c[2], c[3])
    f:ClearAllPoints()
    f:SetPoint("CENTER", ui.grid, "TOPLEFT", x, 0.5 * ui.cell + (y - 0.5 * ui.cell) * t * t)
    f:Show()
    if t >= 1 then
        fall = nil
        f:Hide()
        Render()
    end
end

local function Hover(col)
    if over or not board or toMove ~= mySide or not R.Landing(board, col) then return end
    local c = COLOR[mySide]
    ui.ghost:SetVertexColor(c[1], c[2], c[3])
    ui.ghost:ClearAllPoints()
    ui.ghost:SetPoint("CENTER", ui.grid, "TOPLEFT", (col - 0.5) * ui.cell, 0.5 * ui.cell + 1)
    ui.ghost:Show()
end

-- ============================================================
-- Friends list (challenge a friend), like Chess
-- ============================================================
local challengeRows = {}
local searchText = ""
local pvpState = "idle"

ShowSelectView = function()
    ui.selectView:Show() ui.waitingView:Hide() ui.incomingView:Hide()
    pvpState = "idle"
end

local function ShowWaitingView(target)
    ui.selectView:Hide() ui.waitingView:Show() ui.incomingView:Hide()
    pvpState = "waiting"
    ui.waitingView.name:SetText("|cffffffff" .. ShortName(target or "?") .. "|r")
    ui.waitingView.sub:SetText("|cffaaaaaaChallenging...|r")
end

local function ShowIncomingView(from, gameName)
    ui.selectView:Hide() ui.waitingView:Hide() ui.incomingView:Show()
    pvpState = "incoming"
    ui.incomingView.name:SetText("|cffffffff" .. from .. "|r")
    ui.incomingView.sub:SetText("|cff44ff44wants to play " .. gameName .. "|r")
end

local function ShowModeView()
    if pvp and PhoneGameChallenge:GetState() == "active" then PhoneGameChallenge:Forfeit() end
    pvp, opponent, pending = false, nil, nil
    thinking = thinking + 1
    ui.gameView:Hide()
    ui.modeView:Show()
    ShowSelectView()
end

local function RefreshChallengeList()
    if not ui.challengeContent then return end
    local rows = PhoneFriends:RenderList({
        pool = challengeRows, contentFrame = ui.challengeContent, scrollFrame = ui.challengeScroll,
        searchText = searchText, onlineOnly = true, rowOpts = { actionLabel = "Play" },
        onClick = function(_, target)
            if PhoneGameChallenge:GetState() ~= "idle" then return end
            if PhoneGameChallenge:Challenge(target, GAME_ID) then ShowWaitingView(target) end
        end,
    })
    if rows == 0 then
        ui.challengeStatus:SetText("|cff666666No online friends found.\nBoth players need HearthPhone.|r")
    elseif pvpState == "idle" then
        ui.challengeStatus:SetText("")
    end
end

local function BackToSelectSoon(text)
    ui.waitingView.sub:SetText(text)
    C_Timer.After(1.5, function() if pvpState == "waiting" then ShowSelectView() end end)
end

local function Register()
    PhoneGameChallenge:RegisterGame({
        id = GAME_ID,
        name = "Connect Four",
        onStart = StartFriend,
        onData = OnData,
        onEnd = function(reason)
            if reason == "forfeit" then
                if pvp and not over and board then Finish(mySide, ShortName(opponent or "?") .. " left. You win!") end
                pending = nil
                Render()
            elseif reason == "decline" then BackToSelectSoon("|cffff4444Declined|r")
            elseif reason == "busy" then BackToSelectSoon("|cffff8800Busy|r")
            elseif reason == "timeout" then BackToSelectSoon("|cffff4444No response|r")
            end
        end,
        onIncoming = function(from, gameName)
            ShowIncomingView(from, gameName)
            if PhoneConnectFourGame.ForceShow then PhoneConnectFourGame.ForceShow(from, gameName) end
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
    icon:SetTexture(TEX .. "IconConnectFour")
    v.name = Text(v, 12, "OUTLINE")
    v.name:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    v.sub = Text(v, 9)
    v.sub:SetPoint("TOP", v.name, "BOTTOM", 0, -4)
    return v
end

local function BuildMode(parent)
    ui.modeView = CreateFrame("Frame", nil, parent)
    ui.modeView:SetAllPoints()
    local sv = CreateFrame("Frame", nil, ui.modeView)
    sv:SetAllPoints()
    ui.selectView = sv
    local title = Text(sv, 10, "OUTLINE")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cff40c0ffConnect Four|r")
    local ai = Button(sv, 120, 28, 0.15, 0.25, 0.45, "Play vs Computer", 10)
    ai:SetPoint("TOP", 0, -24)
    ai:SetScript("OnClick", StartComputer)
    local header = Text(sv, 9, "OUTLINE")
    header:SetPoint("TOP", ai, "BOTTOM", 0, -12)
    header:SetText("|cff44cc44Play vs Friend|r")
    local search = PhoneFriends:CreateSearchBar(sv, nil, nil, 0, 0, function(text)
        searchText = text or ""
        RefreshChallengeList()
    end)
    search:ClearAllPoints()
    search:SetPoint("LEFT", sv, "LEFT", 4, 0)
    search:SetPoint("RIGHT", sv, "RIGHT", -4, 0)
    search:SetPoint("TOP", header, "BOTTOM", 0, -4)
    local scroll = CreateFrame("ScrollFrame", nil, sv)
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
    ui.challengeScroll, ui.challengeContent = scroll, content
    ui.challengeStatus = Text(sv, 8)
    ui.challengeStatus:SetPoint("TOP", search, "BOTTOM", 0, -20)

    ui.waitingView = CallScreen(ui.modeView, "Connect Four")
    local cancel = Button(ui.waitingView, 60, 24, 0.55, 0.10, 0.10, "Cancel", 10)
    cancel:SetPoint("BOTTOM", 0, 30)
    cancel:SetScript("OnClick", function()
        PhoneGameChallenge:CancelChallenge()
        ShowSelectView()
    end)

    ui.incomingView = CallScreen(ui.modeView, "Game Challenge!")
    local accept = Button(ui.incomingView, 55, 24, 0.10, 0.50, 0.10, "Accept", 10)
    accept:SetPoint("BOTTOMRIGHT", ui.incomingView, "BOTTOM", -4, 30)
    accept:SetScript("OnClick", function() PhoneGameChallenge:AcceptChallenge() end)
    local decline = Button(ui.incomingView, 55, 24, 0.55, 0.10, 0.10, "Decline", 10)
    decline:SetPoint("BOTTOMLEFT", ui.incomingView, "BOTTOM", 4, 30)
    decline:SetScript("OnClick", function()
        PhoneGameChallenge:DeclineChallenge()
        ShowSelectView()
    end)
end

local function BuildGame(parent, W, H)
    local gv = CreateFrame("Frame", nil, parent)
    gv:SetAllPoints()
    gv:Hide()
    ui.gameView = gv
    local gt = Text(gv, 10, "OUTLINE")
    gt:SetPoint("TOP", 0, -2)
    gt:SetText("|cff40c0ffConnect Four|r")
    ui.status = Text(gv, 9)
    ui.status:SetPoint("TOP", 0, -15)
    ui.tally = Text(gv, 8)
    ui.tally:SetPoint("TOP", ui.status, "BOTTOM", 0, -2)

    -- As big as the page allows, between the status lines and the buttons,
    -- with a row of room above for the disc you're about to drop.
    local TOP, BOTTOM = 40, 30
    local CELL = math.floor(math.min((W - 2) / COLS, (H - TOP - BOTTOM) / (ROWS + 1)))
    ui.cell = CELL
    local spare = H - TOP - BOTTOM - (ROWS + 1) * CELL
    local grid = CreateFrame("Frame", nil, gv)
    grid:SetSize(COLS * CELL, ROWS * CELL)
    grid:SetPoint("TOP", 0, -(TOP + CELL + math.floor(spare / 2)))
    ui.grid = grid
    ui.discs, ui.glows, ui.columns = {}, {}, {}
    for row = 1, ROWS do
        for col = 1, COLS do
            local i = At(row, col)
            local d = grid:CreateTexture(nil, "BORDER")
            d:SetSize(CELL - 4, CELL - 4)
            d:SetTexture(TEX .. "C4Disc")
            d:SetPoint("CENTER", grid, "TOPLEFT", (col - 0.5) * CELL, -(row - 0.5) * CELL)
            d:Hide()
            ui.discs[i] = d
            local h = grid:CreateTexture(nil, "ARTWORK")
            h:SetSize(CELL, CELL)
            h:SetTexture(TEX .. "C4Hole")
            h:SetPoint("TOPLEFT", (col - 1) * CELL, -(row - 1) * CELL)
        end
    end
    -- The falling disc goes behind the frame, like the real thing.
    ui.falling = grid:CreateTexture(nil, "BORDER", nil, 1)
    ui.falling:SetSize(CELL - 4, CELL - 4)
    ui.falling:SetTexture(TEX .. "C4Disc")
    ui.falling:Hide()
    -- The winning four: a pulsing gold ring round each disc (the disc keeps its colour).
    for k = 1, 7 do
        local g = grid:CreateTexture(nil, "OVERLAY", nil, 2)
        g:SetSize(CELL + 2, CELL + 2)
        g:SetTexture(TEX .. "C4Ring")
        g:SetVertexColor(1, 0.9, 0.35, 1)
        g:Hide()
        ui.glows[k] = g
    end
    ui.lastDot = grid:CreateTexture(nil, "OVERLAY", nil, 1)
    ui.lastDot:SetSize(5, 5)
    ui.lastDot:SetColorTexture(1, 1, 1, 0.85)
    ui.lastDot:Hide()
    ui.ghost = grid:CreateTexture(nil, "OVERLAY")
    ui.ghost:SetSize(CELL - 4, CELL - 4)
    ui.ghost:SetTexture(TEX .. "C4Disc")
    ui.ghost:SetAlpha(0.6)
    ui.ghost:Hide()
    for col = 1, COLS do
        local b = CreateFrame("Button", nil, grid)
        b:SetSize(CELL, ROWS * CELL)
        b:SetPoint("TOPLEFT", (col - 1) * CELL, 0)
        b:SetFrameLevel(grid:GetFrameLevel() + 2)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        b:SetScript("OnClick", function() PlayMine(col) end)
        b:SetScript("OnEnter", function() Hover(col) end)
        b:SetScript("OnLeave", function() ui.ghost:Hide() end)
        ui.columns[col] = b
    end
    local pulse = 0
    grid:SetScript("OnUpdate", function(_, dt)
        Animate(dt)
        if line and not fall then
            pulse = pulse + (dt or 0)
            local a = 0.65 + 0.35 * math.sin(pulse * 5)
            for _, g in ipairs(ui.glows) do g:SetAlpha(a) end
        end
    end)

    ui.newBtn = Button(gv, 50, 18, 0.2, 0.35, 0.5, "New", 8)
    ui.newBtn:SetPoint("BOTTOMRIGHT", gv, "BOTTOM", -28, 6)
    ui.newBtn:SetScript("OnClick", function()
        if pvp then
            if not over then return end
            PhoneGameChallenge:SendGameData("NEW:" .. (gameNo + 1))
            Rematch()
        else
            -- (vs the computer the starter swaps each game, too)
            NewGame(mySide ~= "R")
        end
    end)
    ui.resignBtn = Button(gv, 50, 18, 0.45, 0.3, 0.1, "Resign", 8)
    ui.resignBtn:SetPoint("BOTTOM", gv, "BOTTOM", 0, 6)
    ui.resignBtn:SetScript("OnClick", Resign)
    local back = Button(gv, 50, 18, 0.4, 0.2, 0.2, "Back", 8)
    back:SetPoint("BOTTOMLEFT", gv, "BOTTOM", 28, 6)
    back:SetScript("OnClick", ShowModeView)

    ui.levelBtn = Button(gv, 40, 14, 0.25, 0.27, 0.33, "", 8)
    ui.levelBtn:SetPoint("TOPRIGHT", -4, -2)
    local help = ns.HelpButton(gv, "How to play Connect Four", {
        { "Drop a disc", "Click a column" },
        { "Computer", "Easy / Hard (top right)" },
    }, "Take turns dropping discs. Four of your colour in a row, across, down or diagonally, wins. Who starts swaps each game.")
    help:SetPoint("RIGHT", ui.levelBtn, "LEFT", -4, 0)
    local function ShowLevel() ui.levelBtn.label:SetText(level == "hard" and "|cffff6644Hard|r" or "|cff88ff88Easy|r") end
    ShowLevel()
    ui.levelBtn:SetScript("OnClick", function()
        level = level == "hard" and "easy" or "hard"
        if HearthPhoneDB then HearthPhoneDB.c4Level = level end
        ShowLevel()
    end)
end

function PhoneConnectFourGame:Init(parent)
    if ui.gameView then return end
    Register()
    level = HearthPhoneDB and HearthPhoneDB.c4Level or "easy"
    local W = parent:GetWidth() > 0 and parent:GetWidth() or 189
    local H = parent:GetHeight() > 0 and parent:GetHeight() or 273
    BuildMode(parent)
    BuildGame(parent, W, H)
    ShowModeView()
end

function PhoneConnectFourGame:OnShow()
    visible = true
    if ui.modeView and ui.modeView:IsShown() then
        if PhonePresence then PhonePresence:PingFriends() end
        RefreshChallengeList()
        C_Timer.After(1.5, function()
            if visible and ui.modeView and ui.modeView:IsShown() then RefreshChallengeList() end
        end)
    end
end

function PhoneConnectFourGame:OnHide()
    visible = false
end

-- (for the tests)
PhoneConnectFourGame._test = {
    R = R,
    state = function() return { board = board, toMove = toMove, mySide = mySide, over = over, result = result,
        line = line, ply = ply, tally = tally, pending = pending, gameNo = gameNo, pvp = pvp, last = lastCell } end,
    Computer = StartComputer,
    Friend = StartFriend,
    Drop = function(col) PlayMine(col) end,
    Data = OnData,
    New = function() ui.newBtn:GetScript("OnClick")() end,
    Resign = Resign,
    SetLevel = function(l) level = l end,
    Animate = Animate,
    Hover = Hover,
}
