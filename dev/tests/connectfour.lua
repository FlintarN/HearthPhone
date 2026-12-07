-- Connect Four: the rules, a friend, the computer (run on Flint by dev/run.mjs)
local T = PhoneConnectFourGame._test
local R = T.R
local page = CreateFrame("Frame", nil, UIParent)
page:SetSize(189, 274)
PhoneConnectFourGame:Init(page)

-- The rules
local b = R.NewBoard()
check(R.Landing(b, 4) == 6, "a disc falls to the bottom row")
for row = 6, 3, -1 do b[R.At(row, 1)] = "R" end
check(R.FourAt(b, 3, 1) and #R.FourAt(b, 3, 1) == 4, "four down wins")
b = R.NewBoard()
for k = 0, 3 do b[R.At(6 - k, 1 + k)] = "Y" end
check(R.FourAt(b, 6, 1) ~= nil, "four on a diagonal wins")
b = R.NewBoard()
for k = 1, 3 do b[R.At(6, k)] = "R" end
check(R.FourAt(b, 6, 1) == nil, "three is not four")
for row = 1, 6 do b[R.At(row, 7)] = "Y" end
check(R.Landing(b, 7) == nil, "a full column takes no more")
-- The computer takes a win and blocks one
b = R.NewBoard()
for k = 1, 3 do b[R.At(6, k)] = "Y" end
check(R.BestMove(b, "Y", 2) == 4, "the computer takes four in a row")
check(R.BestMove(b, "R", 2) == 4, "the computer blocks four in a row")

-- A friend: I start (Red), they answer
T.Friend("Bram-Silvermoon", true)
check(T.state().mySide == "R" and T.state().gameNo == 1, "the challenger starts as Red")
T.Data("Bram-Silvermoon", "M:1:1:4")
check(T.state().ply == 0, "a move from them on my turn is ignored")
T.Drop(4)
check(T.state().ply == 1 and T.state().pending and T.state().pending.col == 4, "my move waits for their answer")
T.Drop(3)
check(T.state().ply == 1, "no second move on their turn")
T.Data("Bram-Silvermoon", "M:1:2:9")
check(T.state().ply == 1, "a column off the board is ignored")
T.Data("Bram-Silvermoon", "M:1:3:4")
check(T.state().ply == 1, "a move with the wrong number is ignored")
T.Data("Bram-Silvermoon", "A:1:1")
check(T.state().pending == nil, "their answer clears my waiting move")
T.Data("Bram-Silvermoon", "M:1:2:4")
check(T.state().ply == 2 and T.state().board[R.At(5, 4)] == "Y", "their disc lands on mine")
T.Data("Bram-Silvermoon", "M:1:2:4")
check(T.state().ply == 2, "a resent move is played once")
-- Red along the bottom: 1, 2, 3 (+4 already); they play on top
T.Drop(1) T.Data("Bram-Silvermoon", "M:1:4:1")
T.Drop(2) T.Data("Bram-Silvermoon", "M:1:6:2")
T.Drop(3)
local st = T.state()
check(st.over and st.tally.me == 1 and st.line and #st.line == 4, "four along the bottom: I win, the four are marked")
T.Data("Bram-Silvermoon", "M:1:8:5")
check(T.state().ply == 7, "no moves after the end")
-- Rematch: they start
T.New()
check(T.state().gameNo == 2 and T.state().mySide == "Y" and not T.state().over, "rematch: they start")
T.Data("Bram-Silvermoon", "NEW:3")
check(T.state().gameNo == 2, "no rematch while a game runs")
T.Data("Bram-Silvermoon", "M:1:1:4")
check(T.state().ply == 0, "a move from the old game is ignored")
T.Data("Bram-Silvermoon", "M:2:1:4")
check(T.state().ply == 1 and T.state().toMove == "Y", "their first move, then mine")
T.Data("Bram-Silvermoon", "RESIGN:2")
check(T.state().over and T.state().tally.me == 2, "they resign: I win")

-- The computer
T.SetLevel("hard")
T.Computer()
check(not T.state().pvp and T.state().mySide == "R", "vs the computer, I start")
T.Drop(4)
Advance(1)
check(T.state().ply == 2 and T.state().toMove == "R", "the computer answers")
local before = T.state().tally.them
T.Resign()
check(T.state().over and T.state().tally.them == before + 1, "resigning to the computer counts")
T.New()
check(T.state().mySide == "Y", "the starter swaps against the computer too")
Advance(1)
check(T.state().ply == 1, "the computer opens")
-- The falling disc lands
T.Animate(1)
check(true, "the fall animation runs")
