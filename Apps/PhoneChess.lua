-- PhoneChess - Chess for HearthPhone: against the computer or a friend
-- (whispers through PhoneGameChallenge, like Tic-Tac-Toe).
--
-- The rules and the computer come from Flintar's Fun 'n' Games' chess: every
-- rule (castling, en passant, promotion, check, mate, stalemate, the 50-move
-- rule, threefold repetition, too little material).
--
-- The board: 64 squares, index = (rank - 1) * 8 + file (a1 = 1, h1 = 8,
-- a8 = 57, h8 = 64). Pieces "PNBRQK" for White, "pnbrqk" for Black, "" empty.
-- A move: "e2e4", with the promotion piece added: "e7e8q".
--
-- Friend messages: "M:<game>:<ply>:<move>" (answered "A:<game>:<ply>"; resent
-- until answered, as a whisper can be lost), "RESIGN:<game>", "NEW:<game>".

local _, ns = ...

PhoneChessGame = {}

local R = {}

local FILES = "abcdefgh"

function R.Sq(name)
    local f = FILES:find(name:sub(1, 1), 1, true)
    local r = tonumber(name:sub(2, 2))
    if f and r and r >= 1 and r <= 8 then return (r - 1) * 8 + f end
end

function R.SqName(i)
    local f, r = (i - 1) % 8 + 1, math.floor((i - 1) / 8) + 1
    return FILES:sub(f, f) .. r
end

local function FileOf(i) return (i - 1) % 8 + 1 end
local function RankOf(i) return math.floor((i - 1) / 8) + 1 end
local function At(f, r) if f >= 1 and f <= 8 and r >= 1 and r <= 8 then return (r - 1) * 8 + f end end

local function White(p) return p ~= "" and p == p:upper() end
local function SideOf(p) if p == "" then return nil end return White(p) and "w" or "b" end
R.SideOf = SideOf

function R.NewPosition()
    local b = {}
    for i = 1, 64 do b[i] = "" end
    local back = { "R", "N", "B", "Q", "K", "B", "N", "R" }
    for f = 1, 8 do
        b[At(f, 1)] = back[f]
        b[At(f, 2)] = "P"
        b[At(f, 7)] = "p"
        b[At(f, 8)] = back[f]:lower()
    end
    return { board = b, side = "w", castle = "KQkq", ep = nil, half = 0, full = 1 }
end

---------------------------------------------------------------------------
-- Moves
---------------------------------------------------------------------------
local KNIGHT = { { 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 } }
local KING = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
local ROOK = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local BISHOP = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- Is square i attacked by `by` ("w" or "b")?
function R.Attacked(b, i, by)
    local f, r = FileOf(i), RankOf(i)
    local up = by == "w" and -1 or 1 -- (pawns of `by` attack from below for White)
    for _, df in ipairs({ -1, 1 }) do
        local j = At(f + df, r + up)
        if j and b[j] == (by == "w" and "P" or "p") then return true end
    end
    for _, d in ipairs(KNIGHT) do
        local j = At(f + d[1], r + d[2])
        if j and b[j] == (by == "w" and "N" or "n") then return true end
    end
    for _, d in ipairs(KING) do
        local j = At(f + d[1], r + d[2])
        if j and b[j] == (by == "w" and "K" or "k") then return true end
    end
    local function Ray(dirs, a, c)
        for _, d in ipairs(dirs) do
            local x, y = f + d[1], r + d[2]
            while true do
                local j = At(x, y)
                if not j then break end
                local p = b[j]
                if p ~= "" then
                    if SideOf(p) == by and (p:lower() == a or p:lower() == c) then return true end
                    break
                end
                x, y = x + d[1], y + d[2]
            end
        end
    end
    return Ray(ROOK, "r", "q") or Ray(BISHOP, "b", "q") or false
end

local function KingSq(b, side)
    local k = side == "w" and "K" or "k"
    for i = 1, 64 do if b[i] == k then return i end end
end

function R.InCheck(pos, side)
    side = side or pos.side
    local k = KingSq(pos.board, side)
    return k ~= nil and R.Attacked(pos.board, k, side == "w" and "b" or "w")
end

-- Moves that follow the pieces' rules (the king may still be left in check).
local function Pseudo(pos, out)
    local b, side = pos.board, pos.side
    local them = side == "w" and "b" or "w"
    local function Add(from, to, promo)
        if promo then
            for _, q in ipairs({ "q", "r", "b", "n" }) do table.insert(out, { from, to, q }) end
        else
            table.insert(out, { from, to })
        end
    end
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" and SideOf(p) == side then
            local f, r = FileOf(i), RankOf(i)
            local kind = p:lower()
            if kind == "p" then
                local dir = side == "w" and 1 or -1
                local last = side == "w" and 8 or 1
                local j = At(f, r + dir)
                if j and b[j] == "" then
                    Add(i, j, RankOf(j) == last)
                    local start = side == "w" and 2 or 7
                    local j2 = At(f, r + 2 * dir)
                    if r == start and b[j2] == "" then Add(i, j2) end
                end
                for _, df in ipairs({ -1, 1 }) do
                    local c = At(f + df, r + dir)
                    if c and ((b[c] ~= "" and SideOf(b[c]) == them) or c == pos.ep) then Add(i, c, RankOf(c) == last) end
                end
            elseif kind == "n" or kind == "k" then
                for _, d in ipairs(kind == "n" and KNIGHT or KING) do
                    local j = At(f + d[1], r + d[2])
                    if j and SideOf(b[j]) ~= side then Add(i, j) end
                end
                if kind == "k" then
                    -- Castling: the rights, empty squares, and never out of, through or into check.
                    local home = side == "w" and 1 or 8
                    local K, Q = side == "w" and "K" or "k", side == "w" and "Q" or "q"
                    if i == At(5, home) and not R.Attacked(b, i, them) then
                        if pos.castle:find(K, 1, true) and b[At(6, home)] == "" and b[At(7, home)] == ""
                            and not R.Attacked(b, At(6, home), them) and not R.Attacked(b, At(7, home), them) then
                            Add(i, At(7, home))
                        end
                        if pos.castle:find(Q, 1, true) and b[At(4, home)] == "" and b[At(3, home)] == "" and b[At(2, home)] == ""
                            and not R.Attacked(b, At(4, home), them) and not R.Attacked(b, At(3, home), them) then
                            Add(i, At(3, home))
                        end
                    end
                end
            else
                local dirs = kind == "r" and ROOK or (kind == "b" and BISHOP or KING)
                for _, d in ipairs(dirs) do
                    local x, y = f + d[1], r + d[2]
                    while true do
                        local j = At(x, y)
                        if not j then break end
                        if b[j] == "" then
                            Add(i, j)
                        else
                            if SideOf(b[j]) == them then Add(i, j) end
                            break
                        end
                        x, y = x + d[1], y + d[2]
                    end
                end
            end
        end
    end
    return out
end

-- Play a move on a copy of the position; returns the new position.
function R.Apply(pos, m)
    local b = {}
    for i = 1, 64 do b[i] = pos.board[i] end
    local from, to, promo = m[1], m[2], m[3]
    local p = b[from]
    local kind = p:lower()
    local capture = b[to] ~= ""
    b[to], b[from] = p, ""
    local np = { board = b, side = pos.side == "w" and "b" or "w", castle = pos.castle, ep = nil,
        half = pos.half + 1, full = pos.full + (pos.side == "b" and 1 or 0) }
    if kind == "p" then
        np.half = 0
        if to == pos.ep then b[to + (pos.side == "w" and -8 or 8)] = "" end -- en passant
        if math.abs(to - from) == 16 then
            local f = FileOf(to)
            local them = pos.side == "w" and "p" or "P"
            if (f > 1 and b[to - 1] == them) or (f < 8 and b[to + 1] == them) then np.ep = (to + from) / 2 end
        end
        if promo then b[to] = pos.side == "w" and promo:upper() or promo end
    end
    if capture then np.half = 0 end
    if kind == "k" and math.abs(to - from) == 2 then
        -- Castling: the rook jumps over.
        if to > from then b[to - 1], b[to + 1] = b[to + 1], "" else b[to + 1], b[to - 2] = b[to - 2], "" end
    end
    -- Castling rights go when the king or a rook moves (or a rook is taken).
    local c = np.castle
    local function Drop(ch) c = c:gsub(ch, "") end
    if p == "K" then Drop("K") Drop("Q") elseif p == "k" then Drop("k") Drop("q") end
    for _, sq in ipairs({ from, to }) do
        if sq == 1 then Drop("Q") elseif sq == 8 then Drop("K") elseif sq == 57 then Drop("q") elseif sq == 64 then Drop("k") end
    end
    np.castle = c
    return np
end

-- Every legal move in the position.
function R.Moves(pos)
    local out = {}
    for _, m in ipairs(Pseudo(pos, {})) do
        local np = R.Apply(pos, m)
        if not R.InCheck(np, pos.side) then table.insert(out, m) end
    end
    return out
end

function R.MoveText(m)
    return R.SqName(m[1]) .. R.SqName(m[2]) .. (m[3] or "")
end

function R.ParseMove(text)
    local a, b, q = (text or ""):match("^(%l%d)(%l%d)([qrbn]?)$")
    local from, to = a and R.Sq(a), b and R.Sq(b)
    if from and to then return { from, to, q ~= "" and q or nil } end
end

-- The position as a key, for threefold repetition.
local function Key(pos)
    return table.concat(pos.board, ",") .. pos.side .. pos.castle .. tostring(pos.ep)
end

-- Only kings, or a king with one bishop or knight: nobody can mate.
local function TooLittle(b)
    local minor = 0
    for i = 1, 64 do
        local k = b[i]:lower()
        if k == "p" or k == "r" or k == "q" then return false end
        if k == "b" or k == "n" then minor = minor + 1 end
    end
    return minor <= 1
end

-- How it ends: "mate", "stalemate", "fifty", "repetition", "material" or nil.
function R.Ending(pos, seen)
    local moves = R.Moves(pos)
    if #moves == 0 then return R.InCheck(pos) and "mate" or "stalemate" end
    if pos.half >= 100 then return "fifty" end
    if seen and (seen[Key(pos)] or 0) >= 3 then return "repetition" end
    if TooLittle(pos.board) then return "material" end
end

-- The bot: material and a little piece placement, two moves ahead plus
-- captures until it's quiet.
---------------------------------------------------------------------------
local VALUE = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }
-- Centre bonus for knights and pawns pushing forward.
local CENTRE = {}
for i = 1, 64 do
    local f, r = FileOf(i), RankOf(i)
    CENTRE[i] = 14 - (math.abs(4.5 - f) + math.abs(4.5 - r)) * 3
end

local function Eval(pos)
    local score = 0
    for i = 1, 64 do
        local p = pos.board[i]
        if p ~= "" then
            local k = p:lower()
            local v = VALUE[k]
            if k == "n" or k == "b" then v = v + CENTRE[i] end
            if k == "p" then v = v + (White(p) and (RankOf(i) - 2) or (7 - RankOf(i))) * 6 + CENTRE[i] * 0.5 end
            score = score + (White(p) and v or -v)
        end
    end
    return pos.side == "w" and score or -score
end

local function Quiet(pos, alpha, beta, depth)
    local stand = Eval(pos)
    if depth == 0 or stand >= beta then return stand end
    if stand > alpha then alpha = stand end
    -- Only captures (checked for legality one by one: cheaper than every move).
    for _, m in ipairs(Pseudo(pos, {})) do
        if pos.board[m[2]] ~= "" then
            local np = R.Apply(pos, m)
            if not R.InCheck(np, pos.side) then
                local v = -Quiet(np, -beta, -alpha, depth - 1)
                if v >= beta then return v end
                if v > alpha then alpha = v end
            end
        end
    end
    return alpha
end

local function Search(pos, depth, alpha, beta)
    if depth == 0 then return Quiet(pos, alpha, beta, 2) end
    local moves = R.Moves(pos)
    if #moves == 0 then return R.InCheck(pos) and (-100000 - depth) or 0 end
    -- Captures first (they cut the search the most).
    table.sort(moves, function(a, b)
        return (pos.board[a[2]] ~= "" and VALUE[pos.board[a[2]]:lower()] or 0) > (pos.board[b[2]] ~= "" and VALUE[pos.board[b[2]]:lower()] or 0)
    end)
    for _, m in ipairs(moves) do
        local v = -Search(R.Apply(pos, m), depth - 1, -beta, -alpha)
        if v >= beta then return v end
        if v > alpha then alpha = v end
    end
    return alpha
end

function R.BestMove(pos, depth)
    local moves = R.Moves(pos)
    -- Captures first, and a little shuffle so equal moves vary.
    for i = #moves, 2, -1 do
        local j = math.random(i)
        moves[i], moves[j] = moves[j], moves[i]
    end
    table.sort(moves, function(a, b)
        return (pos.board[a[2]] ~= "" and VALUE[pos.board[a[2]]:lower()] or 0) > (pos.board[b[2]] ~= "" and VALUE[pos.board[b[2]]:lower()] or 0)
    end)
    local best, alpha = nil, -math.huge
    for _, m in ipairs(moves) do
        local v = -Search(R.Apply(pos, m), (depth or 2) - 1, -math.huge, -alpha)
        if not best or v > alpha then best, alpha = m, v end
    end
    return best
end

-- ============================================================
-- State
-- ============================================================
local GAME_ID = "chess"
local TEX = "Interface\\AddOns\\HearthPhone\\Textures\\"
local LIGHT, DARK = { 0.93, 0.85, 0.68 }, { 0.55, 0.37, 0.24 }
local PIECE = { k = "King", q = "Queen", r = "Rook", b = "Bishop", n = "Knight", p = "Pawn" }

local function PieceTex(p)
    return TEX .. "Chess" .. PIECE[p:lower()] .. (p == p:upper() and "W" or "B")
end

local function ShortName(name)
    local id = ns.SenderId(name)
    return id and ns.Display(id) or tostring(name)
end

local gameFrame, modeView, gameView, boardFrame, statusFs, tallyFs, levelBtn, newBtn, resignBtn, promoFrame
local squares = {}
local visible = false

local pos, seen           -- the position, and how often each one was seen (repetition)
local mySide = "w"        -- the colour I play
local over, result = false, nil
local sel, targets         -- the selected square, and where it may go (square -> moves)
local lastMove, ply = nil, 0
local pvp, opponent = false, nil
local gameNo = 0          -- vs a friend: which game of the match (old moves are ignored)
local level = "easy"
local tally = { me = 0, them = 0, draw = 0 }
local thinking = 0         -- generation counter for the computer's delayed move
local pending              -- vs a friend: my last move until they confirm it

local DRAWN = { stalemate = "Stalemate: a draw!", fifty = "50 moves without a capture: draw.",
    repetition = "Same position three times: draw.", material = "Nobody can mate: a draw." }

local Render, ComputerTurn, ShowSelectView -- (forward)

local function TheirName()
    return pvp and ShortName(opponent or "?") or "Computer"
end

-- ============================================================
-- Playing a move
-- ============================================================
local function Finish(winnerSide, text)
    over, result = true, text
    pending = nil
    if not winnerSide then tally.draw = tally.draw + 1
    elseif winnerSide == mySide then tally.me = tally.me + 1
    else tally.them = tally.them + 1 end
end

local function Play(m)
    local mover = pos.side
    pos = R.Apply(pos, m)
    ply = ply + 1
    lastMove = { m[1], m[2] }
    sel, targets = nil, nil
    local k = Key(pos)
    seen[k] = (seen[k] or 0) + 1
    local ending = R.Ending(pos, seen)
    if ending == "mate" then
        Finish(mover, mover == mySide and "Checkmate! You win." or ("Checkmate! " .. TheirName() .. " wins."))
    elseif ending then
        Finish(nil, DRAWN[ending])
    end
end

local function Legal(m)
    for _, l in ipairs(R.Moves(pos)) do
        if l[1] == m[1] and l[2] == m[2] and l[3] == m[3] then return l end
    end
end

local function SendMove()
    if not pending then return end
    PhoneGameChallenge:SendGameData("M:" .. pending.game .. ":" .. pending.ply .. ":" .. pending.text)
end

-- My move: play it, then hand over to the friend or the computer.
local function PlayMine(m)
    Play(m)
    if pvp then
        pending = { game = gameNo, ply = ply, text = R.MoveText(m), tries = 0 }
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
    C_Timer.After(0.35, function()
        if gen ~= thinking or over or pvp or pos.side == mySide then return end
        local m
        if level == "easy" and math.random() < 0.3 then
            local all = R.Moves(pos)
            m = all[math.random(#all)]
        else
            m = R.BestMove(pos, level == "hard" and 2 or 1)
        end
        if m then Play(m) end
        Render()
    end)
end

-- ============================================================
-- Games
-- ============================================================
local function NewGame(side)
    pos = R.NewPosition()
    seen = { [Key(pos)] = 1 }
    mySide = side
    over, result = false, nil
    sel, targets, lastMove, ply, pending = nil, nil, nil, 0, nil
    thinking = thinking + 1
    if promoFrame then promoFrame:Hide() end
    if not pvp and side == "b" then ComputerTurn() end
    Render()
end

local function StartComputer()
    if pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent = false, nil
    modeView:Hide()
    gameView:Show()
    NewGame("w")
end

local function StartFriend(op, iGoFirst)
    if opponent ~= op or not pvp then tally = { me = 0, them = 0, draw = 0 } end
    pvp, opponent, gameNo = true, op, 1
    modeView:Hide()
    gameView:Show()
    NewGame(iGoFirst and "w" or "b")
end

-- Rematch vs a friend: colours swap.
local function Rematch()
    gameNo = gameNo + 1
    NewGame(mySide == "w" and "b" or "w")
end

local function Resign()
    if over then return end
    Finish(mySide == "w" and "b" or "w", "You resigned.")
    if pvp then PhoneGameChallenge:SendGameData("RESIGN:" .. gameNo) end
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
        local n, text = rest:match("^(%d+):(%w+)$")
        n = tonumber(n)
        if not n then return end
        if n <= ply then
            -- (a resend of a move we have: they missed our answer)
            PhoneGameChallenge:SendGameData("A:" .. gameNo .. ":" .. n)
            return
        end
        if n ~= ply + 1 or over or pos.side == mySide then return end
        local m = R.ParseMove(text)
        local legal = m and Legal(m)
        if not legal then return end
        Play(legal)
        PhoneGameChallenge:SendGameData("A:" .. gameNo .. ":" .. n)
        -- (their move answers mine, too)
        pending = nil
        Render()
    end
end

-- ============================================================
-- Drawing
-- ============================================================
Render = function()
    if not boardFrame or not pos then return end
    local flip = mySide == "b"
    local SQ = boardFrame.sq
    local checkSq
    if R.InCheck(pos) then
        local k = pos.side == "w" and "K" or "k"
        for i = 1, 64 do if pos.board[i] == k then checkSq = i end end
    end
    for i = 1, 64 do
        local b = squares[i]
        local f, r = FileOf(i), RankOf(i)
        local x = flip and (8 - f) or (f - 1)
        local y = flip and (r - 1) or (8 - r)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x * SQ, -y * SQ)
        local c = ((f + r) % 2 == 0) and DARK or LIGHT
        b.bg:SetColorTexture(c[1], c[2], c[3], 1)
        local p = pos.board[i]
        if p ~= "" then b.piece:SetTexture(PieceTex(p)) b.piece:Show() else b.piece:Hide() end
        local tint
        if i == checkSq then tint = { 0.9, 0.1, 0.1, 0.55 }
        elseif i == sel then tint = { 0.2, 0.7, 0.2, 0.5 }
        elseif lastMove and (i == lastMove[1] or i == lastMove[2]) then tint = { 0.95, 0.85, 0.2, 0.4 } end
        if tint then b.tint:SetColorTexture(tint[1], tint[2], tint[3], tint[4]) b.tint:Show() else b.tint:Hide() end
        local t = targets and targets[i]
        b.dot:SetShown(t ~= nil and p == "")
        b.ring:SetShown(t ~= nil and p ~= "")
    end

    local mine = pos.side == mySide
    local colour = mySide == "w" and "White" or "Black"
    if over then
        statusFs:SetText("|cffffff00" .. (result or "Game over") .. "|r")
    elseif mine then
        statusFs:SetText("|cff88ccffYour move (" .. colour .. ")|r" .. (R.InCheck(pos) and " |cffff4444Check!|r" or ""))
    else
        statusFs:SetText("|cffff6644" .. TheirName() .. (pvp and "'s move" or " thinking...") .. "|r"
            .. (R.InCheck(pos) and " |cffff4444Check!|r" or ""))
    end
    tallyFs:SetText(format("|cff88ccffYou %d|r - |cffff6644%d %s|r%s", tally.me, tally.them, TheirName(),
        tally.draw > 0 and format("  |cff888888%d draw%s|r", tally.draw, tally.draw == 1 and "" or "s") or ""))
    levelBtn:SetShown(not pvp)
    resignBtn:SetShown(not over)
    newBtn:SetShown(over or not pvp)
end

-- ============================================================
-- Clicks
-- ============================================================
local function ShowPromo(moves)
    for i, q in ipairs({ "q", "r", "b", "n" }) do
        local b = promoFrame.buttons[i]
        b.tex:SetTexture(PieceTex(mySide == "w" and q:upper() or q))
        for _, m in ipairs(moves) do
            if m[3] == q then b.move = m end
        end
    end
    promoFrame:Show()
end

local function OnSquare(i)
    if over or not pos or pos.side ~= mySide or promoFrame:IsShown() then return end
    local t = targets and targets[i]
    if t then
        if #t > 1 then return ShowPromo(t) end
        return PlayMine(t[1])
    end
    local p = pos.board[i]
    if p ~= "" and SideOf(p) == mySide and sel ~= i then
        sel, targets = i, {}
        for _, m in ipairs(R.Moves(pos)) do
            if m[1] == i then
                targets[m[2]] = targets[m[2]] or {}
                table.insert(targets[m[2]], m)
            end
        end
    else
        sel, targets = nil, nil
    end
    Render()
end

-- ============================================================
-- Friends list (challenge a friend), like Tic-Tac-Toe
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
    pvp, opponent, pending = false, nil, nil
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
        name = "Chess",
        onStart = StartFriend,
        onData = OnData,
        onEnd = function(reason)
            if reason == "forfeit" then
                if pvp and not over then Finish(mySide, ShortName(opponent or "?") .. " left. You win!") end
                pending = nil
                Render()
            elseif reason == "decline" then BackToSelectSoon("|cffff4444Declined|r")
            elseif reason == "busy" then BackToSelectSoon("|cffff8800Busy|r")
            elseif reason == "timeout" then BackToSelectSoon("|cffff4444No response|r")
            end
        end,
        onIncoming = function(from, gameName)
            ShowIncomingView(from, gameName)
            if PhoneChessGame.ForceShow then PhoneChessGame.ForceShow(from, gameName) end
        end,
        onResponse = function() end,
        onSessionEnd = function() ShowSelectView() end,
    })
end

-- ============================================================
-- Init
-- ============================================================
local function Font(fs, size, flags)
    local f = fs:GetFont()
    if f then fs:SetFont(f, size, flags or "") end
end

local function Text(parent, size, flags)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    Font(fs, size, flags)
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
    icon:SetTexture(TEX .. "IconChess")
    v.name = Text(v, 12, "OUTLINE")
    v.name:SetPoint("TOP", icon, "BOTTOM", 0, -8)
    v.sub = Text(v, 9)
    v.sub:SetPoint("TOP", v.name, "BOTTOM", 0, -4)
    return v
end

function PhoneChessGame:Init(parent)
    if gameFrame then return end
    gameFrame = parent
    Register()
    level = HearthPhoneDB and HearthPhoneDB.chessLevel or "easy"
    local W, H = parent:GetWidth() or 189, parent:GetHeight() or 273

    -- ===== Mode view: the computer, or a friend =====
    modeView = CreateFrame("Frame", nil, parent)
    modeView:SetAllPoints()
    selectView = CreateFrame("Frame", nil, modeView)
    selectView:SetAllPoints()
    local title = Text(selectView, 10, "OUTLINE")
    title:SetPoint("TOP", 0, -2)
    title:SetText("|cff40c0ffChess|r")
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

    waitingView = CallScreen(modeView, "Chess")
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

    -- ===== Game view =====
    gameView = CreateFrame("Frame", nil, parent)
    gameView:SetAllPoints()
    gameView:Hide()
    local gt = Text(gameView, 10, "OUTLINE")
    gt:SetPoint("TOP", 0, -2)
    gt:SetText("|cff40c0ffChess|r")
    statusFs = Text(gameView, 9)
    statusFs:SetPoint("TOP", 0, -15)
    tallyFs = Text(gameView, 8)
    tallyFs:SetPoint("TOP", statusFs, "BOTTOM", 0, -2)

    local SQ = math.floor(math.min(W - 8, H - 92) / 8)
    boardFrame = CreateFrame("Frame", nil, gameView)
    boardFrame:SetSize(8 * SQ, 8 * SQ)
    boardFrame:SetPoint("TOP", 0, -38)
    boardFrame.sq = SQ
    local edge = boardFrame:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetPoint("TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", 2, -2)
    edge:SetColorTexture(0.25, 0.16, 0.1, 1)
    for i = 1, 64 do
        local b = CreateFrame("Button", nil, boardFrame)
        b:SetSize(SQ, SQ)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.tint = b:CreateTexture(nil, "BORDER")
        b.tint:SetAllPoints()
        b.piece = b:CreateTexture(nil, "ARTWORK")
        b.piece:SetSize(SQ - 1, SQ - 1)
        b.piece:SetPoint("CENTER")
        b.dot = b:CreateTexture(nil, "OVERLAY")
        b.dot:SetSize(math.floor(SQ / 3), math.floor(SQ / 3))
        b.dot:SetPoint("CENTER")
        b.dot:SetColorTexture(0.15, 0.5, 0.15, 0.75)
        b.ring = b:CreateTexture(nil, "OVERLAY")
        b.ring:SetAllPoints()
        b.ring:SetColorTexture(0.2, 0.7, 0.2, 0.35)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.12)
        b:SetScript("OnClick", function() OnSquare(i) end)
        squares[i] = b
    end

    -- Promotion: which piece?
    promoFrame = CreateFrame("Frame", nil, boardFrame)
    promoFrame:SetSize(4 * (SQ + 8) + 8, SQ + 22)
    promoFrame:SetPoint("CENTER")
    promoFrame:SetFrameLevel(boardFrame:GetFrameLevel() + 10)
    promoFrame:EnableMouse(true)
    local pbg = promoFrame:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0, 0, 0, 0.9)
    local pt = Text(promoFrame, 8)
    pt:SetPoint("TOP", 0, -3)
    pt:SetText("|cffffffffPromote to|r")
    promoFrame.buttons = {}
    for k = 1, 4 do
        local b = CreateFrame("Button", nil, promoFrame)
        b:SetSize(SQ + 4, SQ + 4)
        b:SetPoint("BOTTOMLEFT", 6 + (k - 1) * (SQ + 8), 3)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(LIGHT[1], LIGHT[2], LIGHT[3], 1)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.2)
        b:SetScript("OnClick", function()
            promoFrame:Hide()
            if b.move then PlayMine(b.move) end
        end)
        promoFrame.buttons[k] = b
    end
    promoFrame:Hide()

    -- Bottom: New, Resign, Back
    newBtn = Button(gameView, 50, 18, 0.2, 0.35, 0.5, "New", 8)
    newBtn:SetPoint("BOTTOMRIGHT", gameView, "BOTTOM", -28, 6)
    newBtn:SetScript("OnClick", function()
        if pvp then
            if not over then return end
            PhoneGameChallenge:SendGameData("NEW:" .. (gameNo + 1))
            Rematch()
        else
            -- (vs the computer the colours swap each game, too)
            NewGame(mySide == "w" and "b" or "w")
        end
    end)
    resignBtn = Button(gameView, 50, 18, 0.45, 0.3, 0.1, "Resign", 8)
    resignBtn:SetPoint("BOTTOM", gameView, "BOTTOM", 0, 6)
    resignBtn:SetScript("OnClick", Resign)
    local back = Button(gameView, 50, 18, 0.4, 0.2, 0.2, "Back", 8)
    back:SetPoint("BOTTOMLEFT", gameView, "BOTTOM", 28, 6)
    back:SetScript("OnClick", ShowModeView)

    levelBtn = Button(gameView, 40, 14, 0.25, 0.27, 0.33, "", 8)
    levelBtn:SetPoint("TOPRIGHT", -4, -2)
    local help = ns.HelpButton(gameView, "How to play Chess", {
        { "Move", "Click a piece, then a square" },
        { "Promotion", "Pick the new piece" },
        { "Computer", "Easy / Hard (top right)" },
    }, "The dots show where the piece you picked can go. Every rule is in: castling, en passant, promotion, stalemate and the draw rules. The colours swap each game.")
    help:SetPoint("RIGHT", levelBtn, "LEFT", -4, 0)
    local function ShowLevel() levelBtn.label:SetText(level == "hard" and "|cffff6644Hard|r" or "|cff88ff88Easy|r") end
    ShowLevel()
    levelBtn:SetScript("OnClick", function()
        level = level == "hard" and "easy" or "hard"
        if HearthPhoneDB then HearthPhoneDB.chessLevel = level end
        ShowLevel()
    end)

    ShowModeView()
end

function PhoneChessGame:OnShow()
    visible = true
    if modeView and modeView:IsShown() then
        if PhonePresence then PhonePresence:PingFriends() end
        RefreshChallengeList()
        C_Timer.After(1.5, function()
            if visible and modeView and modeView:IsShown() then RefreshChallengeList() end
        end)
    end
end

function PhoneChessGame:OnHide()
    visible = false
end

-- (for the tests)
PhoneChessGame._test = {
    R = R,
    Sq = R.Sq,
    state = function() return { pos = pos, over = over, result = result, mySide = mySide, ply = ply,
        tally = tally, pending = pending, gameNo = gameNo, pvp = pvp, sel = sel, targets = targets } end,
    Computer = StartComputer,
    Friend = StartFriend,
    Click = function(i) OnSquare(i) end,
    Data = OnData,
    Promo = function(k) promoFrame.buttons[k]:GetScript("OnClick")() end,
    PromoShown = function() return promoFrame:IsShown() end,
    New = function() newBtn:GetScript("OnClick")() end,
    Resign = Resign,
    SetLevel = function(l) level = l end,
}
