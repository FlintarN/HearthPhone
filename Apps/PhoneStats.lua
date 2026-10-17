-- PhoneStats - a live character stat sheet, the SinStats way.
-- Rating and % side by side, grouped, with a green/red arrow for a few
-- seconds when a value moves (procs, buffs, gear). Pick the lines you want
-- (Edit), and Pin a small panel next to the phone to keep them on screen.
-- Retail gets the modern sheet (crit, haste, mastery, versatility...);
-- WoW Forever plays by Classic rules, so it gets the Classic sheet (attack
-- and spell power, hit, defence, resistances). A line whose API the client
-- doesn't have simply isn't there.
local _, ns = ...

PhoneStatsApp = {}
local App = PhoneStatsApp

local C = {
    bg = { 0.07, 0.07, 0.09 },
    row = { 0.12, 0.12, 0.15 },
    text = { 0.88, 0.88, 0.92 },
    dim = { 0.55, 0.56, 0.62 },
    gold = { 1, 0.82, 0.2 },
    green = { 0.35, 0.9, 0.4 },
    red = { 1, 0.35, 0.3 },
    blue = { 0.45, 0.7, 1 },
}

---------------------------------------------------------------------------
-- Reading stats
---------------------------------------------------------------------------
-- A missing API gives nil (the line is left out); one that errors passes the
-- error on, so the line keeps its last value (see Read).
local function Call(fn, ...)
    if not fn then return nil end
    return fn(...)
end

-- Midnight can hand back "secret" numbers in combat: shown, never compared.
local function Secret(v) return issecretvalue and issecretvalue(v) end

local function Pct(v) return v and string.format("%.2f%%", v) end
local function Num(v)
    if not v then return nil end
    v = math.floor(v + 0.5)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v)
end

local function Rating(id)
    return id and Call(GetCombatRating, id)
end

local function RatingBonus(id)
    return id and Call(GetCombatRatingBonus, id)
end

local function Stat(i)
    local _, v = Call(UnitStat, "player", i)
    return v
end

local function Best(fn, from, to)
    if not fn then return nil end
    local best
    for i = from, to do
        local v = Call(fn, i)
        if v and (not best or v > best) then best = v end
    end
    return best
end

local function Role()
    if GetSpecialization and GetSpecializationRole then
        local spec = Call(GetSpecialization)
        return spec and Call(GetSpecializationRole, spec)
    end
end

local function Class() return select(2, UnitClass("player")) end

local CR = function(name, fallback) return _G[name] or fallback end

-- Each line: group, key, label, get() -> shown value[, rating[, number]]
-- (number: what the change arrow compares; the value when left out),
-- hide = hidden until picked in Edit.
local RETAIL = {
    { "General", "ilvl", "Item Level", function()
        local overall, equipped = Call(GetAverageItemLevel)
        if not overall then return nil end
        return string.format("%.1f", equipped or overall), nil, equipped or overall
    end },
    { "General", "speed", "Move Speed", function()
        local cur, run = Call(GetUnitSpeed, "player")
        if not cur then return nil end
        local v = math.max(cur, run or 0) / 7 * 100
        return string.format("%d%%", v + 0.5), nil, v
    end },
    { "Attributes", "primary", "Primary", function()
        local spec = GetSpecialization and Call(GetSpecialization)
        local stat = spec and GetSpecializationInfo and select(6, Call(GetSpecializationInfo, spec))
        local names = { [1] = "Strength", [2] = "Agility", [4] = "Intellect" }
        local i = stat or 1
        local v = Stat(i)
        if not v then return nil end
        return Num(v), nil, v, names[i]
    end },
    { "Attributes", "sta", "Stamina", function() local v = Stat(3) return Num(v), nil, v end },
    { "Enhancements", "crit", "Crit", function()
        local v = Best(GetSpellCritChance, 2, 7)
        local melee, ranged = Call(GetCritChance), Call(GetRangedCritChance)
        for _, x in ipairs({ melee or 0, ranged or 0 }) do if not v or x > v then v = x end end
        if not v then return nil end
        return Pct(v), Num(Rating(CR("CR_CRIT_MELEE", 9))), v
    end },
    { "Enhancements", "haste", "Haste", function()
        local v = Call(GetHaste)
        return Pct(v), Num(Rating(CR("CR_HASTE_MELEE", 18))), v
    end },
    { "Enhancements", "mastery", "Mastery", function()
        local v = Call(GetMasteryEffect)
        return Pct(v), Num(Rating(CR("CR_MASTERY", 26))), v
    end },
    { "Enhancements", "vers", "Versatility", function()
        local id = CR("CR_VERSATILITY_DAMAGE_DONE", 29)
        local v = RatingBonus(id)
        if not v then return nil end
        v = v + (Call(GetVersatilityBonus, id) or 0)
        local taken = (RatingBonus(CR("CR_VERSATILITY_DAMAGE_TAKEN", 31)) or 0) + (Call(GetVersatilityBonus, CR("CR_VERSATILITY_DAMAGE_TAKEN", 31)) or 0)
        return string.format("%.2f%% / %.2f%%", v, taken), Num(Rating(id)), v
    end },
    { "Enhancements", "leech", "Leech", function()
        local v = Call(GetLifesteal)
        return Pct(v), Num(Rating(CR("CR_LIFESTEAL", 17))), v
    end, hide = true },
    { "Enhancements", "avoid", "Avoidance", function()
        local v = Call(GetAvoidance)
        return Pct(v), Num(Rating(CR("CR_AVOIDANCE", 21))), v
    end, hide = true },
    { "Enhancements", "speedr", "Speed", function()
        local v = Call(GetSpeed)
        return Pct(v), Num(Rating(CR("CR_SPEED", 14))), v
    end, hide = true },
    { "Defense", "armor", "Armor", function()
        local _, v = Call(UnitArmor, "player")
        return Num(v), nil, v
    end },
    { "Defense", "dodge", "Dodge", function() local v = Call(GetDodgeChance) return Pct(v), nil, v end, tank = true },
    { "Defense", "parry", "Parry", function() local v = Call(GetParryChance) return Pct(v), nil, v end, tank = true },
    { "Defense", "block", "Block", function() local v = Call(GetBlockChance) return Pct(v), nil, v end, tank = true },
}

local function AttackPower(fn)
    local base, pos, neg = Call(fn, "player")
    if not base then return nil end
    return base + (pos or 0) + (neg or 0)
end

local RESIST = { { 2, "Fire" }, { 3, "Nature" }, { 4, "Frost" }, { 5, "Shadow" }, { 6, "Arcane" } }

local CLASSIC = {
    { "General", "ilvl", "Item Level", function()
        local overall, equipped = Call(GetAverageItemLevel)
        if not overall or overall == 0 then return nil end
        return string.format("%.1f", equipped or overall), nil, equipped or overall
    end },
    { "General", "speed", "Move Speed", function()
        local cur, run = Call(GetUnitSpeed, "player")
        if not cur then return nil end
        local v = math.max(cur, run or 0) / 7 * 100
        return string.format("%d%%", v + 0.5), nil, v
    end },
    { "Attributes", "str", "Strength", function() local v = Stat(1) return Num(v), nil, v end },
    { "Attributes", "agi", "Agility", function() local v = Stat(2) return Num(v), nil, v end },
    { "Attributes", "sta", "Stamina", function() local v = Stat(3) return Num(v), nil, v end },
    { "Attributes", "int", "Intellect", function() local v = Stat(4) return Num(v), nil, v end },
    { "Attributes", "spi", "Spirit", function() local v = Stat(5) return Num(v), nil, v end },
    { "Melee", "ap", "Attack Power", function() local v = AttackPower(UnitAttackPower) return Num(v), nil, v end, melee = true },
    { "Melee", "mcrit", "Crit", function() local v = Call(GetCritChance) return Pct(v), nil, v end, melee = true },
    { "Melee", "mhit", "Hit", function() local v = Call(GetHitModifier) return Pct(v), nil, v end, melee = true },
    { "Melee", "exp", "Expertise", function() local v = Call(GetExpertise) return v and tostring(v), nil, v end, melee = true },
    { "Melee", "mhaste", "Haste", function()
        local v = Call(GetMeleeHaste) or Call(GetHaste)
        return Pct(v), nil, v
    end, melee = true },
    { "Ranged", "rap", "Ranged AP", function() local v = AttackPower(UnitRangedAttackPower) return Num(v), nil, v end, ranged = true },
    { "Ranged", "rcrit", "Crit", function() local v = Call(GetRangedCritChance) return Pct(v), nil, v end, ranged = true },
    { "Spell", "sp", "Spell Power", function() local v = Best(GetSpellBonusDamage, 2, 7) return Num(v), nil, v end, caster = true },
    { "Spell", "heal", "Healing", function() local v = Call(GetSpellBonusHealing) return Num(v), nil, v end, caster = true },
    { "Spell", "scrit", "Crit", function() local v = Best(GetSpellCritChance, 2, 7) return Pct(v), nil, v end, caster = true },
    { "Spell", "shit", "Hit", function() local v = Call(GetSpellHitModifier) return Pct(v), nil, v end, caster = true },
    { "Spell", "mp5", "Mana Regen", function()
        local base, casting = Call(GetManaRegen)
        if not base then return nil end
        return string.format("%d / %d", base * 5 + 0.5, (casting or 0) * 5 + 0.5), nil, base,
            "Mana per 5 s: out of casting / while casting"
    end, caster = true },
    { "Defense", "armor", "Armor", function()
        local _, v = Call(UnitArmor, "player")
        return Num(v), nil, v
    end },
    { "Defense", "def", "Defense", function()
        local base, mod = Call(UnitDefense, "player")
        if not base then return nil end
        return Num(base + (mod or 0)), nil, base + (mod or 0)
    end, tank = true },
    { "Defense", "dodge", "Dodge", function() local v = Call(GetDodgeChance) return Pct(v), nil, v end },
    { "Defense", "parry", "Parry", function() local v = Call(GetParryChance) return Pct(v), nil, v end, tank = true },
    { "Defense", "block", "Block", function() local v = Call(GetBlockChance) return Pct(v), nil, v end, tank = true },
}
for _, r in ipairs(RESIST) do
    CLASSIC[#CLASSIC + 1] = { "Resistances", "res" .. r[1], r[2], function()
        local _, v = Call(UnitResistance, "player", r[1])
        return Num(v), nil, v
    end, hide = true }
end

local function Lines() return ns.FOREVER and CLASSIC or RETAIL end

-- Hidden until picked: lines marked hide, defence for non-tanks, and on the
-- Classic sheet the groups your class doesn't use.
local CASTERS = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true }
local MELEE = { WARRIOR = true, ROGUE = true, PALADIN = true, SHAMAN = true, DRUID = true, HUNTER = true, DEATHKNIGHT = true }
local TANKS = { WARRIOR = true, PALADIN = true, DRUID = true, DEATHKNIGHT = true }

local function DefaultHidden(line)
    if line.hide then return true end
    local class = Class()
    if line.tank then
        local role = Role()
        if role then return role ~= "TANK" end
        return not TANKS[class]
    end
    if line.caster and not CASTERS[class] then return true end
    if line.melee and not MELEE[class] then return true end
    if line.ranged and class ~= "HUNTER" then return true end
    return false
end

local function Saved()
    HearthPhoneDB = HearthPhoneDB or {}
    HearthPhoneDB.stats = HearthPhoneDB.stats or { picked = {} }
    HearthPhoneDB.stats.picked = HearthPhoneDB.stats.picked or {}
    return HearthPhoneDB.stats
end

local function Shown(line)
    local p = Saved().picked[line[2]]
    if p ~= nil then return p end
    return not DefaultHidden(line)
end

-- Change arrows: the last number per line, and which way it went lately.
local last, moved = {}, {}
local ARROW_TIME = 3
-- The last good reading per line: if a read fails (say a secret number in
-- combat that can't be worked with), the line keeps its last value.
local good = {}

-- Reads every line: { group, key, label, value, rating, dir, shown, tip }
-- (lines the client can't answer are left out).
local function Read()
    local out = {}
    local now = GetTime()
    for _, line in ipairs(Lines()) do
        local ok, value, rating, number, extra = pcall(line[4])
        if not ok and good[line[2]] then
            local g = good[line[2]]
            out[#out + 1] = { group = g.group, key = g.key, label = g.label, value = g.value,
                rating = g.rating, shown = Shown(line), tip = g.tip }
        elseif ok and value ~= nil then
            local key = line[2]
            if number ~= nil and not Secret(number) then
                local before = last[key]
                if before ~= nil and math.abs(number - before) > 0.005 then
                    moved[key] = { dir = number > before and 1 or -1, at = now }
                end
                last[key] = number
            end
            local m = moved[key]
            local dir = m and now - m.at < ARROW_TIME and m.dir or nil
            -- (the primary stat names itself; other extras are tooltips)
            local label = line[3]
            local tip
            if key == "primary" and extra then label = extra else tip = extra end
            out[#out + 1] = { group = line[1], key = key, label = label, value = value,
                rating = rating, dir = dir, shown = Shown(line), tip = tip }
            good[key] = out[#out]
        end
    end
    return out
end
App.Read = Read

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

local function Fill(frame, color, alpha)
    local t = frame:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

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
    b:SetScript("OnClick", function() onClick(b) end)
    function b:SetOn(on)
        local c = on and { 0.2, 0.45, 0.3 } or { 0.2, 0.22, 0.28 }
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
    end
    return b
end

local UP, DOWN = "|cff59e566\226\150\178|r", "|cffff594d\226\150\188|r"

local function ValueText(d)
    local arrow = d.dir == 1 and (UP .. " ") or d.dir == -1 and (DOWN .. " ") or ""
    return arrow .. d.value
end

---------------------------------------------------------------------------
-- The phone page
---------------------------------------------------------------------------
local W = 189
local ROW_H, GROUP_H = 14, 15
local ui = { rows = {} }
local visible = false
local editing = false
local Redraw, DrawPin -- forward

local function Row(i)
    local r = ui.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ui.content)
    r:SetHeight(ROW_H)
    r.bg = Fill(r, C.row, 1)
    r.label = Text(r, 9, C.text)
    r.label:SetPoint("LEFT", 6, 0)
    r.rating = Text(r, 8, C.dim)
    r.rating:SetPoint("RIGHT", -62, 0)
    r.rating:SetJustifyH("RIGHT")
    r.value = Text(r, 9, C.text)
    r.value:SetPoint("RIGHT", -6, 0)
    r.value:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self)
        if not (editing and self.data and not self.data.isGroup) then return end
        local d = self.data
        Saved().picked[d.key] = not d.shown
        Redraw()
        DrawPin()
    end)
    r:SetScript("OnEnter", function(self)
        if self.data and self.data.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.data.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.rows[i] = r
    return r
end

local function DrawPage()
    local data = Read()
    local y, n, group = 0, 0, nil
    for _, d in ipairs(data) do
        if d.shown or editing then
            if d.group ~= group then
                group = d.group
                n = n + 1
                local g = Row(n)
                g.data = { isGroup = true }
                g:ClearAllPoints()
                g:SetPoint("TOPLEFT", ui.content, "TOPLEFT", 4, -y)
                g:SetPoint("RIGHT", ui.content, "RIGHT", -4, 0)
                g:SetHeight(GROUP_H)
                g.bg:SetColorTexture(0, 0, 0, 0)
                g.label:SetText(group)
                g.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
                g.rating:SetText("")
                g.value:SetText("")
                g:SetAlpha(1)
                g:Show()
                y = y + GROUP_H
            end
            n = n + 1
            local r = Row(n)
            r.data = d
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", ui.content, "TOPLEFT", 4, -y)
            r:SetPoint("RIGHT", ui.content, "RIGHT", -4, 0)
            r:SetHeight(ROW_H)
            r.bg:SetColorTexture(C.row[1], C.row[2], C.row[3], (n % 2 == 0) and 1 or 0.6)
            r.label:SetText((editing and (d.shown and "|cff59e566\226\156\147|r " or "|cff666666-|r ") or "") .. d.label)
            r.label:SetTextColor(C.text[1], C.text[2], C.text[3])
            r.rating:SetText(d.rating or "")
            r.value:SetText(ValueText(d))
            r:SetAlpha((editing and not d.shown) and 0.4 or 1)
            r:Show()
            y = y + ROW_H + 1
        end
    end
    for i = n + 1, #ui.rows do ui.rows[i]:Hide() ui.rows[i].data = nil end
    ui.content:SetHeight(math.max(1, y))
    ui.shown = n
    ui.hint:SetShown(editing)
end

-- Pinned panel: the picked lines in a small movable box next to the phone.
local pin
local function BuildPin()
    if pin then return pin end
    pin = CreateFrame("Frame", "HearthPhoneStatsPin", UIParent)
    pin:SetSize(130, 40)
    pin:SetFrameStrata("MEDIUM")
    pin:SetClampedToScreen(true)
    pin:SetMovable(true)
    pin:EnableMouse(true)
    pin:RegisterForDrag("LeftButton")
    pin:SetScript("OnDragStart", pin.StartMoving)
    pin:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        Saved().pinAt = { p, rp, x, y }
    end)
    Fill(pin, { 0, 0, 0 }, 0.6)
    pin.lines = {}
    local at = Saved().pinAt
    if at then
        pin:SetPoint(at[1], UIParent, at[2], at[3], at[4])
    elseif HearthPhoneFrame then
        pin:SetPoint("TOPLEFT", HearthPhoneFrame, "TOPRIGHT", 4, 0)
    else
        pin:SetPoint("CENTER", 300, 0)
    end
    pin:Hide()
    return pin
end

DrawPin = function()
    if not (pin and pin:IsShown()) then return end
    local y, n = 4, 0
    for _, d in ipairs(Read()) do
        if d.shown then
            n = n + 1
            local l = pin.lines[n]
            if not l then
                l = { label = Text(pin, 9, C.dim, "OUTLINE"), value = Text(pin, 9, C.text, "OUTLINE") }
                l.value:SetJustifyH("RIGHT")
                pin.lines[n] = l
            end
            l.label:ClearAllPoints()
            l.label:SetPoint("TOPLEFT", 6, -y)
            l.label:SetText(d.label)
            l.value:ClearAllPoints()
            l.value:SetPoint("TOPRIGHT", -6, -y)
            l.value:SetText(ValueText(d))
            l.label:Show()
            l.value:Show()
            y = y + 12
        end
    end
    for i = n + 1, #pin.lines do pin.lines[i].label:Hide() pin.lines[i].value:Hide() end
    pin:SetHeight(y + 3)
end

local function SetPinned(on)
    Saved().pinned = on and true or nil
    BuildPin():SetShown(on and true or false)
    DrawPin()
    if ui.pinBtn then
        ui.pinBtn.fs:SetText(on and "Unpin" or "Pin")
        ui.pinBtn:SetOn(on)
    end
end

Redraw = function()
    if visible and ui.content then DrawPage() end
end

-- 4 times a second while the page or the pin is on screen (speed, procs,
-- mounting: not everything that moves a stat has an event).
local ticker = CreateFrame("Frame")
local wait = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = 0.25
    if visible then Redraw() end
    if pin and pin:IsShown() then DrawPin() end
end)

ns.On("PLAYER_LOGIN", function()
    if Saved().pinned then SetPinned(true) end
end)

---------------------------------------------------------------------------
-- App interface
---------------------------------------------------------------------------
function App:Init(page)
    Fill(page, C.bg, 1)
    local title = Text(page, 11, C.gold)
    title:SetPoint("TOPLEFT", 6, -3)
    title:SetText("Stats")

    ui.pinBtn = Btn(page, "Pin", 34, 15, function() SetPinned(not Saved().pinned) end)
    ui.pinBtn:SetPoint("TOPRIGHT", -6, -2)
    ui.editBtn = Btn(page, "Edit", 34, 15, function(b)
        editing = not editing
        b.fs:SetText(editing and "Done" or "Edit")
        b:SetOn(editing)
        Redraw()
    end)
    ui.editBtn:SetPoint("RIGHT", ui.pinBtn, "LEFT", -3, 0)

    ui.hint = Text(page, 8, C.dim)
    ui.hint:SetPoint("TOPLEFT", 6, -19)
    ui.hint:SetText("Tap a line to show or hide it")
    ui.hint:Hide()

    local scroll = CreateFrame("ScrollFrame", nil, page)
    scroll:SetPoint("TOPLEFT", 0, -30)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxS = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxS, math.max(0, self:GetVerticalScroll() - delta * 30)))
    end)
    ui.content = content
    SetPinned(Saved().pinned)
end

function App:OnShow()
    visible = true
    Redraw()
end

function App:OnHide()
    visible = false
    if editing then
        editing = false
        ui.editBtn.fs:SetText("Edit")
        ui.editBtn:SetOn(false)
    end
end

App._test = {
    Read = Read,
    shown = function() return ui.shown end,
    row = function(i) return ui.rows[i] end,
    Edit = function() ui.editBtn:GetScript("OnClick")(ui.editBtn) end,
    Pin = function() ui.pinBtn:GetScript("OnClick")(ui.pinBtn) end,
    pin = function() return pin end,
}
