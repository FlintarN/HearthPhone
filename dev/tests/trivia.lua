-- Trivia: the bank, the seeded questions, solo rounds, a friend round.
local G = PhoneTriviaGame._test
local page = CreateFrame("Frame", nil, UIParent)
page:SetSize(189, 273)
PhoneTriviaGame:Init(page)

-- The bank: four different answers each
local bad = 0
for _, q in ipairs(G.QUESTIONS) do
    if #q ~= 5 then bad = bad + 1 end
    for i = 2, 5 do for j = i + 1, 5 do if q[i] == q[j] then bad = bad + 1 end end end
end
check(#G.QUESTIONS >= 100 and bad == 0, "the question bank: " .. #G.QUESTIONS .. " questions, all well formed")

-- The same seed: the same questions in the same order on both phones
local a, b, c = G.Pick(G.SeededIds(12345), 12345), G.Pick(G.SeededIds(12345), 12345), G.Pick(G.SeededIds(999), 999)
local same, differ = true, false
for i = 1, G.COUNT do
    if a[i].id ~= b[i].id or a[i].right ~= b[i].right or a[i].answers[1] ~= b[i].answers[1] then same = false end
    if a[i].id ~= c[i].id then differ = true end
end
check(same and differ, "a seed picks the same questions and answer order; another seed others")
local ids, dup = G.SeededIds(5), {}
local unique = true
for _, id in ipairs(ids) do if dup[id] then unique = false end dup[id] = true end
check(#ids == G.COUNT and unique, "ten different questions a round")
local right = true
for _, q in ipairs(a) do if q.answers[q.right] ~= G.QUESTIONS[q.id][2] then right = false end end
check(right, "the right answer is where the round says")

-- Points: 1000 at once, 500 at the bell
check(G.Points(0) == 1000 and G.Points(G.TIME) == 500 and G.Points(G.TIME / 2) == 750, "500 to 1000 points, quicker is more")

-- A solo round
HearthPhoneDB.triviaBag, HearthPhoneDB.triviaBest = nil, nil
G.Solo()
local st = G.state()
check(st.round and st.round.qn == 1 and not st.pvp, "solo: the first question")
check(G.question() == st.round.qs[1].text and G.answerLabel(1) == st.round.qs[1].answers[1], "the question and its answers show")
G.Answer(st.round.qs[1].right)
check(st.round.score == 1000 and st.round.stage == "reveal", "a right answer at once: 1000")
G.Answer(1)
check(st.round.score == 1000, "one answer per question")
Advance(G.REVEAL + 0.01) G.Tick()
check(st.round.qn == 2 and st.round.stage == "ask", "the next question comes by itself")
local wrong = st.round.qs[2].right % 4 + 1
G.Answer(wrong)
check(st.round.score == 1000 and st.round.gained == 0, "a wrong answer scores nothing")
Advance(G.REVEAL + 0.01) G.Tick()
Advance(G.TIME + 0.01) G.Tick()
check(st.round.stage == "reveal" and st.round.gained == 0 and st.round.picked == nil, "time's up: nothing, and on")
for _ = st.round.qn, G.COUNT do
    Advance(G.REVEAL + 0.01) G.Tick()
    if st.round.stage == "ask" then G.Answer(st.round.qs[st.round.qn].right) end
end
Advance(G.REVEAL + 0.01) G.Tick()
check(st.round.stage == "done", "ten questions, then the end")
check(HearthPhoneDB.triviaBest == st.round.score and st.round.newBest, "the best score is kept: " .. tostring(HearthPhoneDB.triviaBest))
-- No repeats until the bank is used up
local first = {}
for _, q in ipairs(st.round.qs) do first[q.id] = true end
G.New()
local again = false
for _, q in ipairs(G.state().round.qs) do if first[q.id] then again = true end end
check(not again, "the next solo round asks other questions")
check(#HearthPhoneDB.triviaBag == #G.QUESTIONS - 2 * G.COUNT, "the bag remembers what was asked")

-- A friend round: I'm the host
local sent = {}
local origSend = PhoneGameChallenge.SendGameData
PhoneGameChallenge.SendGameData = function(_, d) table.insert(sent, d) end
G.Friend("Bram-Silvermoon", true)
st = G.state()
check(st.pvp and st.host and st.seed and sent[1] == "S:1:" .. st.seed, "the host sends the seed: " .. tostring(sent[1]))
local hostIds = {}
for i, q in ipairs(st.round.qs) do hostIds[i] = q.id end
Advance(3.1)
check(sent[#sent] == "S:1:" .. st.seed, "the seed is resent until confirmed")
G.Data("Bram", "A:1:S")
local n = #sent
Advance(3.1)
check(#sent == n, "confirmed: no more resends")
G.Answer(st.round.qs[1].right)
check(sent[#sent] == "P:1:1:" .. st.round.score and st.round.score > 500, "each answer sends my progress: " .. tostring(sent[#sent]))
-- Their progress, checked
G.Data("Bram", "P:1:1:5000")
check(G.state().theirs.score == 0, "more points than possible: ignored")
G.Data("Bram", "P:1:1:800")
check(G.state().theirs.qn == 1 and G.state().theirs.score == 800 and sent[#sent] == "A:1:1", "their progress counts and is confirmed")
G.Data("Bram", "P:2:3:2000")
check(G.state().theirs.qn == 1, "another round's message: ignored")
G.Data("Bram", "P:1:1:800")
check(sent[#sent] == "A:1:1" and G.state().theirs.score == 800, "a resend is confirmed again, not counted twice")
-- I finish; they finish lower: I win
G.Data("Bram", "A:1:1")
for _ = 1, 40 do
    Advance(G.REVEAL + 0.01) G.Tick()
    if st.round.stage == "ask" then G.Answer(st.round.qs[st.round.qn].right) end
    if st.round.stage == "done" then break end
end
check(st.round.stage == "done" and sent[#sent]:match("^P:1:10:"), "my last answer is sent")
check(G.state().tally.me == 0, "no result until they're done")
G.Data("Bram", "P:1:10:3000")
check(G.state().tally.me == 1 and G.state().tally.them == 0, "both done, the higher score wins")
G.Data("Bram", "P:1:10:3000")
check(G.state().tally.me == 1, "the result counts once")
-- The guest asks for a rematch; the host deals a new seed
sent = {}
G.Data("Bram", "NEW:2")
st = G.state()
check(st.gameNo == 2 and sent[1] == "S:2:" .. st.seed and st.round.qn == 1, "a rematch: the host deals round two")

-- As the guest: wait for the seed, then the same questions as the host
G.Back()
sent = {}
G.Friend("Bram-Silvermoon", false)
check(G.state().round == nil and G.question():find("Waiting"), "the guest waits for the host's seed")
G.Data("Bram", "P:1:1:abc")
G.Data("Bram", "S:1:x")
check(G.state().round == nil, "broken messages are ignored")
G.Data("Bram", "S:1:12345")
st = G.state()
local match = true
for i, q in ipairs(st.round.qs) do if q.id ~= a[i].id or q.right ~= a[i].right then match = false end end
check(match and sent[#sent] == "A:1:S", "the guest plays the host's questions and confirms the seed")
G.Data("Bram", "S:1:12345")
check(sent[#sent] == "A:1:S" and G.state().round == st.round, "a resent seed is confirmed, the round goes on")
G.Data("Bram", "S:1:777")
check(G.state().seed == 12345, "a different seed mid-round is ignored")
G.Back()

PhoneGameChallenge.SendGameData = origSend
