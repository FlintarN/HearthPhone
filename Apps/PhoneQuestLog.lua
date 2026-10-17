-- PhoneQuestLog - your quest log on the phone.
-- A scrolling list by zone (headers fold on the phone only, Blizzard's log is
-- left alone), a page per quest with objectives, text and rewards, and the
-- usual actions: Track, Focus, Map, Share, Abandon.
-- Both clients have C_QuestLog (Retail and WoW Forever); every call is
-- guarded and falls back to the old GetQuestLogTitle-style API where a
-- client lacks the new one.
local _, ns = ...

PhoneQuestLogApp = {}
local App = PhoneQuestLogApp

local C = {
    bg = { 0.07, 0.07, 0.09 },
    row = { 0.12, 0.12, 0.15 },
    header = { 0.16, 0.16, 0.20 },
    text = { 0.88, 0.88, 0.92 },
    dim = { 0.55, 0.56, 0.62 },
    gold = { 1, 0.82, 0.2 },
    green = { 0.35, 0.85, 0.4 },
    red = { 1, 0.35, 0.3 },
    blue = { 0.45, 0.7, 1 },
}

---------------------------------------------------------------------------
-- The quest log (data only; no frames)
---------------------------------------------------------------------------
local Q = {}
App.Q = Q

-- (C_QuestLog looked up at each use)
local QL = setmetatable({}, { __index = function(_, k) return C_QuestLog and C_QuestLog[k] end })
local function Modern() return QL and QL.GetInfo and QL.GetNumQuestLogEntries end

-- Every row of the log in order: { header = true, title } or a quest:
-- { id, index, title, level, freq } (freq: 1 daily, 2 weekly).
function Q.Entries()
    local out = {}
    if Modern() then
        local n = QL.GetNumQuestLogEntries() or 0
        for i = 1, n do
            local info = QL.GetInfo(i)
            if info and not info.isHidden then
                if info.isHeader then
                    out[#out + 1] = { header = true, title = info.title or "" }
                elseif not info.isTask and not info.isBounty and info.questID then
                    out[#out + 1] = { id = info.questID, index = i, title = info.title or "?",
                        level = info.level, freq = info.frequency }
                end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local n = GetNumQuestLogEntries() or 0
        for i = 1, n do
            local title, level, _, isHeader, _, isComplete, freq, id = GetQuestLogTitle(i)
            if title then
                if isHeader then
                    out[#out + 1] = { header = true, title = title }
                else
                    out[#out + 1] = { id = id, index = i, title = title, level = level, freq = freq, legacyDone = isComplete }
                end
            end
        end
    end
    return out
end

local function Try(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok then return a, b, c, d, e, f end
end

-- "complete", "failed" or nil
function Q.State(e)
    if Modern() then
        if Try(QL.IsFailed, e.id) then return "failed" end
        if Try(QL.IsComplete, e.id) then return "complete" end
        return nil
    end
    if e.legacyDone == 1 then return "complete" end
    if e.legacyDone == -1 then return "failed" end
end

-- { { text, finished }, ... }
function Q.Objectives(e)
    local out = {}
    if QL and QL.GetQuestObjectives and e.id then
        for _, o in ipairs(Try(QL.GetQuestObjectives, e.id) or {}) do
            if o.text and o.text ~= "" then out[#out + 1] = { text = o.text, finished = o.finished } end
        end
        return out
    end
    if GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for j = 1, Try(GetNumQuestLeaderBoards, e.index) or 0 do
            local text, _, finished = Try(GetQuestLogLeaderBoard, j, e.index)
            if text and text ~= "" then out[#out + 1] = { text = text, finished = finished } end
        end
    end
    return out
end

-- The line under a quest in the list.
function Q.Progress(e)
    local state = Q.State(e)
    if state == "complete" then return "Ready to turn in", C.green end
    if state == "failed" then return "Failed", C.red end
    for _, o in ipairs(Q.Objectives(e)) do
        if not o.finished then return o.text, C.dim end
    end
    return "", C.dim
end

function Q.Watched(e)
    if QL and QL.GetQuestWatchType then return Try(QL.GetQuestWatchType, e.id) ~= nil end
    if IsQuestWatched then return Try(IsQuestWatched, e.index) and true or false end
    return false
end

function Q.SetWatched(e, on)
    if QL and QL.AddQuestWatch and QL.RemoveQuestWatch then
        Try(on and QL.AddQuestWatch or QL.RemoveQuestWatch, e.id)
    elseif AddQuestWatch and RemoveQuestWatch then
        Try(on and AddQuestWatch or RemoveQuestWatch, e.index)
    end
end

function Q.CanFocus() return C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID ~= nil end
function Q.Focused(e)
    return C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and Try(C_SuperTrack.GetSuperTrackedQuestID) == e.id
end
function Q.Focus(e)
    if not Q.CanFocus() then return end
    Try(C_SuperTrack.SetSuperTrackedQuestID, Q.Focused(e) and 0 or e.id)
end

-- Runs fn with the quest selected in Blizzard's log, then puts the old
-- selection back (the old API reads text, rewards and sharing that way).
local function WithSelected(e, fn)
    local old
    if QL and QL.GetSelectedQuest and QL.SetSelectedQuest then
        old = Try(QL.GetSelectedQuest)
        Try(QL.SetSelectedQuest, e.id)
    elseif GetQuestLogSelection and SelectQuestLogEntry then
        old = Try(GetQuestLogSelection)
        Try(SelectQuestLogEntry, e.index)
    end
    local ok, a, b = pcall(fn)
    if QL and QL.SetSelectedQuest then
        if old then Try(QL.SetSelectedQuest, old) end
    elseif SelectQuestLogEntry and old then
        Try(SelectQuestLogEntry, old)
    end
    if ok then return a, b end
end

-- description, objectives text
function Q.Text(e)
    return WithSelected(e, function()
        if not GetQuestLogQuestText then return "", "" end
        local desc, objText = GetQuestLogQuestText(e.index)
        return desc or "", objText or ""
    end)
end

-- { money, xp, items = { { name, texture, count, kind, n } }, choice = bool }
function Q.Rewards(e)
    return WithSelected(e, function()
        local r = { items = {} }
        r.money = Try(GetQuestLogRewardMoney, e.id) or 0
        r.xp = Try(GetQuestLogRewardXP, e.id) or 0
        for i = 1, Try(GetNumQuestLogRewards, e.id) or 0 do
            local name, tex, count = Try(GetQuestLogRewardInfo, i, e.id)
            if name or tex then r.items[#r.items + 1] = { name = name, texture = tex, count = count, kind = "reward", n = i } end
        end
        for i = 1, Try(GetNumQuestLogChoices, e.id) or 0 do
            local name, tex, count = Try(GetQuestLogChoiceInfo, i, e.id)
            if name or tex then
                r.items[#r.items + 1] = { name = name, texture = tex, count = count, kind = "choice", n = i }
                r.choice = true
            end
        end
        return r
    end) or { items = {}, money = 0, xp = 0 }
end

function Q.CanShare(e)
    if not (IsInGroup and IsInGroup()) then return false end
    if QL and QL.IsPushableQuest then return Try(QL.IsPushableQuest, e.id) and true or false end
    if GetQuestLogPushable then return WithSelected(e, function() return GetQuestLogPushable() and true or false end) end
    return false
end

function Q.Share(e)
    if not Q.CanShare(e) then return end
    WithSelected(e, function() if QuestLogPushQuest then QuestLogPushQuest() end end)
end

function Q.Abandon(e)
    -- (the selection stays on it: abandoning reads it)
    if QL and QL.SetSelectedQuest and QL.SetAbandonQuest and QL.AbandonQuest then
        Try(QL.SetSelectedQuest, e.id)
        Try(QL.SetAbandonQuest)
        Try(QL.AbandonQuest)
    elseif SelectQuestLogEntry and SetAbandonQuest and AbandonQuest then
        Try(SelectQuestLogEntry, e.index)
        Try(SetAbandonQuest)
        Try(AbandonQuest)
    end
end

function Q.CanMap()
    return (QuestMapFrame_OpenToQuestDetails or ToggleQuestLog or QuestLogFrame or ToggleWorldMap) ~= nil
end

function Q.ShowOnMap(e)
    if QuestMapFrame_OpenToQuestDetails then
        Try(QuestMapFrame_OpenToQuestDetails, e.id)
    elseif QuestLogFrame and ShowUIPanel then
        Try(SelectQuestLogEntry, e.index)
        Try(ShowUIPanel, QuestLogFrame)
    elseif ToggleQuestLog then
        Try(ToggleQuestLog)
    elseif ToggleWorldMap then
        Try(ToggleWorldMap)
    end
end

function Q.Max()
    return (QL and QL.GetMaxNumQuestsCanAccept and Try(QL.GetMaxNumQuestsCanAccept))
        or MAX_QUESTLOG_QUESTS or (ns.FOREVER and 20 or 35)
end

-- Quests ready to hand in (the home icon's badge).
function Q.ReadyCount()
    local n = 0
    for _, e in ipairs(Q.Entries()) do
        if not e.header and Q.State(e) == "complete" then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- What the list shows: headers that fold, and the filter
---------------------------------------------------------------------------
local filter = "all" -- "all", "tracked", "done"

local function Folded()
    HearthPhoneDB = HearthPhoneDB or {}
    HearthPhoneDB.questFolded = HearthPhoneDB.questFolded or {}
    return HearthPhoneDB.questFolded
end

local function Passes(e)
    if filter == "tracked" then return Q.Watched(e) end
    if filter == "done" then return Q.State(e) == "complete" end
    return true
end

-- The rows to draw: headers with at least one quest that passes the filter;
-- a folded header hides its quests. Also returns the number of quests.
function Q.Rows()
    local rows, quests = {}, 0
    local header, items = nil, {}
    local folded = Folded()
    local function Flush()
        if #items == 0 then return end
        if header then
            rows[#rows + 1] = { header = true, title = header.title, count = #items, folded = folded[header.title] }
        end
        if not (header and folded[header.title]) then
            for _, e in ipairs(items) do rows[#rows + 1] = e end
        end
    end
    for _, e in ipairs(Q.Entries()) do
        if e.header then
            Flush()
            header, items = e, {}
        else
            quests = quests + 1
            if Passes(e) then items[#items + 1] = e end
        end
    end
    Flush()
    return rows, quests
end

---------------------------------------------------------------------------
-- UI helpers
---------------------------------------------------------------------------
local function Text(parentFrame, size, color, flags)
    local fs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    local font = fs:GetFont()
    if font then fs:SetFont(font, size, flags or "") end
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    return fs
end

local function Fill(frame, color, alpha, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

-- A flat button; greys out when disabled.
local function Btn(parentFrame, label, w, h, onClick)
    local b = CreateFrame("Button", nil, parentFrame)
    b:SetSize(w, h)
    b.bg = Fill(b, { 0.2, 0.22, 0.28 }, 1)
    b.fs = Text(b, 8, C.text)
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(label)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    b:SetScript("OnClick", function() if onClick then onClick(b) end end)
    function b:SetOn(on)
        local c = on and { 0.2, 0.45, 0.3 } or { 0.2, 0.22, 0.28 }
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
    end
    function b:SetUsable(ok)
        self:SetEnabled(ok)
        self:SetAlpha(ok and 1 or 0.35)
    end
    return b
end

local function MakeScroll(parentFrame)
    local scroll = CreateFrame("ScrollFrame", nil, parentFrame)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxS = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 30)))
    end)
    return scroll, content
end

local function LevelColor(level)
    if level and GetQuestDifficultyColor then
        local c = Try(GetQuestDifficultyColor, level)
        if c and c.r then return { c.r, c.g, c.b } end
    end
    return C.gold
end

local function Hex(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

---------------------------------------------------------------------------
-- Screens
---------------------------------------------------------------------------
local W = 189
local HEADER_H, QUEST_H = 16, 28
local ui = { rows = {} }
local visible = false
local current -- the quest open on the detail page ({ id, index, ... })
local Redraw  -- forward

local function FindQuest(id)
    for _, e in ipairs(Q.Entries()) do
        if not e.header and e.id == id then return e end
    end
end

local function OpenQuest(e)
    current = e
    ui.list:Hide()
    ui.detail:Show()
    ui.detailScroll:SetVerticalScroll(0)
    ui.abandonArmed = false
    Redraw()
end

local function CloseQuest()
    current = nil
    ui.detail:Hide()
    ui.list:Show()
    Redraw()
end

local function BuildList(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetAllPoints()
    ui.list = f

    local title = Text(f, 11, C.gold)
    title:SetPoint("TOPLEFT", 6, -3)
    title:SetText("Quests")
    ui.count = Text(f, 8, C.dim)
    ui.count:SetPoint("TOPRIGHT", -6, -5)
    ui.count:SetJustifyH("RIGHT")

    -- Filter: All / Tracked / Done
    ui.tabs = {}
    local tabW = (W - 12 - 4) / 3
    for i, t in ipairs({ { "all", "All" }, { "tracked", "Tracked" }, { "done", "Done" } }) do
        local b = Btn(f, t[2], tabW, 15, function()
            filter = t[1]
            ui.listScroll:SetVerticalScroll(0)
            Redraw()
        end)
        b:SetPoint("TOPLEFT", 6 + (i - 1) * (tabW + 2), -20)
        b.key = t[1]
        ui.tabs[#ui.tabs + 1] = b
    end

    local scroll, content = MakeScroll(f)
    scroll:SetPoint("TOPLEFT", 0, -38)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    content:SetWidth(W)
    ui.listScroll, ui.listContent = scroll, content

    ui.empty = Text(f, 9, C.dim)
    ui.empty:SetPoint("TOP", 0, -70)
    ui.empty:SetWidth(W - 30)
    ui.empty:SetJustifyH("CENTER")
end

-- A list row (reused): a header or a quest.
local function Row(i)
    local r = ui.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ui.listContent)
    r:SetPoint("LEFT", 4, 0)
    r:SetPoint("RIGHT", -4, 0)
    r.bg = Fill(r, C.row, 1)
    r.title = Text(r, 9, C.text)
    r.title:SetPoint("TOPLEFT", 5, -3)
    r.title:SetPoint("RIGHT", -22, 0)
    r.title:SetWordWrap(false)
    r.sub = Text(r, 8, C.dim)
    r.sub:SetPoint("TOPLEFT", 5, -15)
    r.sub:SetPoint("RIGHT", -5, 0)
    r.sub:SetWordWrap(false)
    r.tag = Text(r, 8, C.blue)
    r.tag:SetPoint("TOPRIGHT", -5, -4)
    r.tag:SetJustifyH("RIGHT")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnClick", function(self)
        local d = self.data
        if not d then return end
        if d.header then
            Folded()[d.title] = not Folded()[d.title] or nil
            Redraw()
        else
            OpenQuest(d)
        end
    end)
    ui.rows[i] = r
    return r
end

local function DrawList()
    local rows, quests = Q.Rows()
    ui.count:SetText(quests .. "/" .. Q.Max())
    for _, b in ipairs(ui.tabs) do b:SetOn(b.key == filter) end
    local y = 0
    for i, d in ipairs(rows) do
        local r = Row(i)
        r.data = d
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", ui.listContent, "TOPLEFT", 4, -y)
        r:SetPoint("RIGHT", ui.listContent, "RIGHT", -4, 0)
        if d.header then
            r:SetHeight(HEADER_H)
            r.bg:SetColorTexture(C.header[1], C.header[2], C.header[3], 1)
            r.title:SetText((d.folded and "+ " or "- ") .. d.title)
            r.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            r.sub:SetText("")
            r.tag:SetText(d.count)
            r.tag:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
            y = y + HEADER_H + 1
        else
            r:SetHeight(QUEST_H)
            r.bg:SetColorTexture(C.row[1], C.row[2], C.row[3], 1)
            local lc = LevelColor(d.level)
            r.title:SetText(Hex(lc) .. "[" .. (d.level or "?") .. "]|r " .. d.title)
            r.title:SetTextColor(C.text[1], C.text[2], C.text[3])
            local line, color = Q.Progress(d)
            r.sub:SetText(line)
            r.sub:SetTextColor(color[1], color[2], color[3])
            local tag = (d.freq == 1 and "Daily") or (d.freq == 2 and "Weekly") or ""
            if Q.Focused(d) then tag = "|cffffd100Focus|r" elseif Q.Watched(d) and filter ~= "tracked" then tag = "|cff8899aaTracked|r" end
            r.tag:SetText(tag)
            r.tag:SetTextColor(C.blue[1], C.blue[2], C.blue[3])
            y = y + QUEST_H + 2
        end
        r:Show()
    end
    for i = #rows + 1, #ui.rows do ui.rows[i]:Hide(); ui.rows[i].data = nil end
    ui.listContent:SetHeight(math.max(1, y))
    ui.shown = #rows
    local say = ""
    if quests == 0 then say = "Your quest log is empty."
    elseif #rows == 0 then say = filter == "tracked" and "No tracked quests." or "Nothing ready to turn in yet." end
    ui.empty:SetText(say)
    ui.empty:SetShown(say ~= "")
end

local function BuildDetail(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetAllPoints()
    f:Hide()
    ui.detail = f

    local back = Btn(f, "< Quests", 46, 15, CloseQuest)
    back:SetPoint("TOPLEFT", 4, -2)
    back.bg:SetColorTexture(0, 0, 0, 0)
    back.fs:SetTextColor(C.blue[1], C.blue[2], C.blue[3])

    local scroll, content = MakeScroll(f)
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", 0, 42)
    content:SetWidth(W)
    ui.detailScroll, ui.detailContent = scroll, content

    local x, width = 6, W - 12
    ui.dTitle = Text(content, 11, C.gold)
    ui.dTitle:SetWidth(width)
    ui.dState = Text(content, 8, C.green)
    ui.dObj = Text(content, 9, C.text)
    ui.dObj:SetWidth(width)
    ui.dDescHead = Text(content, 9, C.gold)
    ui.dDescHead:SetText("Description")
    ui.dDesc = Text(content, 8, C.text)
    ui.dDesc:SetWidth(width)
    ui.dRewardHead = Text(content, 9, C.gold)
    ui.dRewardHead:SetText("Rewards")
    ui.dRewardLine = Text(content, 8, C.text)
    ui.dRewardLine:SetWidth(width)
    ui.dChoice = Text(content, 8, C.dim)
    ui.dChoice:SetText("You choose one:")
    ui.icons = {}
    ui.x = x

    -- Actions: two rows along the bottom
    local bw3 = (W - 12 - 4) / 3
    local bw2 = (W - 12 - 2) / 2
    ui.track = Btn(f, "Track", bw3, 18, function()
        if current then Q.SetWatched(current, not Q.Watched(current)) Redraw() end
    end)
    ui.track:SetPoint("BOTTOMLEFT", 6, 22)
    ui.focus = Btn(f, "Focus", bw3, 18, function()
        if current then Q.Focus(current) Redraw() end
    end)
    ui.focus:SetPoint("LEFT", ui.track, "RIGHT", 2, 0)
    ui.map = Btn(f, "Map", bw3, 18, function()
        if current then Q.ShowOnMap(current) end
    end)
    ui.map:SetPoint("LEFT", ui.focus, "RIGHT", 2, 0)
    ui.share = Btn(f, "Share", bw2, 18, function()
        if current then Q.Share(current) end
    end)
    ui.share:SetPoint("BOTTOMLEFT", 6, 2)
    -- Abandon: tap twice (the first tap asks, for 4 seconds)
    ui.abandon = Btn(f, "Abandon", bw2, 18, function()
        if not current then return end
        if ui.abandonArmed then
            ui.abandonArmed = false
            Q.Abandon(current)
            CloseQuest()
        else
            ui.abandonArmed = true
            ui.armGen = (ui.armGen or 0) + 1
            local which, gen = current.id, ui.armGen
            ns.After(4, function()
                if gen == ui.armGen and current and current.id == which and ui.abandonArmed then ui.abandonArmed = false Redraw() end
            end)
            Redraw()
        end
    end)
    ui.abandon:SetPoint("LEFT", ui.share, "RIGHT", 2, 0)
end

local function Icon(i)
    local b = ui.icons[i]
    if b then return b end
    b = CreateFrame("Button", nil, ui.detailContent)
    b:SetSize(20, 20)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.count = Text(b, 7, C.text, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", 1, 0)
    b:SetScript("OnEnter", function(self)
        if not (current and self.item) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local ok = pcall(GameTooltip.SetQuestLogItem, GameTooltip, self.item.kind, self.item.n, current.id)
        if not ok then GameTooltip:SetText(self.item.name or "") end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.icons[i] = b
    return b
end

local function DrawDetail()
    local e = current and FindQuest(current.id)
    if not e then CloseQuest() return end
    current = e
    local content, x = ui.detailContent, ui.x
    local y = 4
    local function Put(fs, gap)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        fs:Show()
        y = y + (fs:GetStringHeight() or 10) + (gap or 4)
    end

    ui.dTitle:SetText(Hex(LevelColor(e.level)) .. "[" .. (e.level or "?") .. "]|r " .. e.title)
    Put(ui.dTitle, 2)
    local state = Q.State(e)
    local tags = {}
    if state == "complete" then tags[#tags + 1] = Hex(C.green) .. "Ready to turn in|r" end
    if state == "failed" then tags[#tags + 1] = Hex(C.red) .. "Failed|r" end
    if e.freq == 1 then tags[#tags + 1] = Hex(C.blue) .. "Daily|r" end
    if e.freq == 2 then tags[#tags + 1] = Hex(C.blue) .. "Weekly|r" end
    ui.dState:SetText(table.concat(tags, "  "))
    if #tags > 0 then Put(ui.dState, 4) else ui.dState:Hide() end

    local lines = {}
    for _, o in ipairs(Q.Objectives(e)) do
        lines[#lines + 1] = (o.finished and (Hex(C.green) .. "\226\156\147 ") or (Hex(C.dim) .. "- |r")) .. o.text .. (o.finished and "|r" or "")
    end
    local desc, objText = Q.Text(e)
    if #lines == 0 and objText and objText ~= "" then lines[1] = objText end
    ui.dObj:SetText(table.concat(lines, "\n"))
    if #lines > 0 then Put(ui.dObj, 8) else ui.dObj:Hide() end

    if desc and desc ~= "" then
        Put(ui.dDescHead, 2)
        ui.dDesc:SetText(desc)
        Put(ui.dDesc, 8)
    else
        ui.dDescHead:Hide()
        ui.dDesc:Hide()
    end

    local r = Q.Rewards(e)
    local parts = {}
    if r.money and r.money > 0 and GetCoinTextureString then parts[#parts + 1] = GetCoinTextureString(r.money) end
    if r.xp and r.xp > 0 then parts[#parts + 1] = r.xp .. " XP" end
    local any = #parts > 0 or #r.items > 0
    if any then Put(ui.dRewardHead, 2) else ui.dRewardHead:Hide() end
    ui.dRewardLine:SetText(table.concat(parts, "   "))
    if #parts > 0 then Put(ui.dRewardLine, 4) else ui.dRewardLine:Hide() end
    -- Items: the fixed rewards first, then the ones you pick from
    local n, col = 0, 0
    local lastKind
    for _, it in ipairs(r.items) do
        if it.kind ~= lastKind then
            if col > 0 then y = y + 22 col = 0 end
            if it.kind == "choice" and r.choice then Put(ui.dChoice, 2) end
            lastKind = it.kind
        end
        n = n + 1
        local b = Icon(n)
        b.item = it
        b.tex:SetTexture(it.texture)
        b.count:SetText((it.count or 1) > 1 and it.count or "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", content, "TOPLEFT", x + col * 22, -y)
        b:Show()
        col = col + 1
        if col == 8 then col = 0 y = y + 22 end
    end
    if col > 0 then y = y + 22 end
    if not r.choice then ui.dChoice:Hide() end
    for i = n + 1, #ui.icons do ui.icons[i]:Hide() end
    content:SetHeight(y + 4)

    -- Buttons
    local watched = Q.Watched(e)
    ui.track.fs:SetText(watched and "Tracked" or "Track")
    ui.track:SetOn(watched)
    local focused = Q.Focused(e)
    ui.focus.fs:SetText(focused and "Focused" or "Focus")
    ui.focus:SetOn(focused)
    ui.focus:SetUsable(Q.CanFocus())
    ui.map:SetUsable(Q.CanMap())
    ui.share:SetUsable(Q.CanShare(e))
    ui.abandon.fs:SetText(ui.abandonArmed and "Tap again to abandon" or "Abandon")
    ui.abandon.fs:SetTextColor(ui.abandonArmed and 1 or C.text[1], ui.abandonArmed and 0.4 or C.text[2], ui.abandonArmed and 0.35 or C.text[3])
end

Redraw = function()
    if not (ui.list and visible) then return end
    if current then DrawDetail() else DrawList() end
end

---------------------------------------------------------------------------
-- Live updates (only while open), and the home badge
---------------------------------------------------------------------------
local pending = false
local function Soon()
    if pending or not visible then return end
    pending = true
    ns.After(0.2, function() pending = false Redraw() end)
end

local events = CreateFrame("Frame")
for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED",
    "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "GROUP_ROSTER_UPDATE" }) do
    ns.TryRegister(events, ev)
end
events:SetScript("OnEvent", Soon)

function App.Badge()
    local ok, n = pcall(Q.ReadyCount)
    return ok and n > 0 and n or nil
end

---------------------------------------------------------------------------
-- App interface
---------------------------------------------------------------------------
function App:Init(page)
    Fill(page, C.bg, 1)
    BuildList(page)
    BuildDetail(page)
end

function App:OnShow()
    visible = true
    Redraw()
end

function App:OnHide()
    visible = false
    ui.abandonArmed = false
end

App._test = {
    Rows = function() return Q.Rows() end,
    shown = function() return ui.shown end,
    row = function(i) return ui.rows[i] end,
    Click = function(i) ui.rows[i]:GetScript("OnClick")(ui.rows[i]) end,
    SetFilter = function(f) filter = f Redraw() end,
    current = function() return current end,
    Close = CloseQuest,
    ui = ui,
}
