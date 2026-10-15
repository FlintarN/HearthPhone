-- PhoneWowstagram - Wowstagram as a phone app.
-- Only there when the Wowstagram addon is installed: it uses WowstagramAPI
-- (Wowstagram's Core\API.lua) for everything (posts, likes, comments, the
-- network, the 3D pictures and the scrolling list) and only draws the pages
-- here, at phone size. Nothing is stored by HearthPhone.
--
-- Pages: feed (Home / Guild / Following), post (one picture), comments,
-- person (a profile with a picture grid), create.
local _, ns = ...

PhoneWowstagramApp = {}
local App = PhoneWowstagramApp

local API          -- WowstagramAPI, once we know it's there
local API_VERSION = 1
local parent, built, visible

-- Sizes (the app page is about 189 x 274)
local W = 181                -- content width
local BAR_H = 18             -- title bar
local TABS_H = 16            -- feed tabs
local PIC_W, PIC_H = 176, 220 -- a picture in the feed (4:5, like Wowstagram)
local CARD_H = 16 + PIC_H + 4 + 14 + 24 + 10
local GRID_COLS, GRID_GAP = 3, 3
local GRID_W = math.floor((W - (GRID_COLS - 1) * GRID_GAP) / GRID_COLS)
local GRID_H = math.floor(GRID_W * 5 / 4)
local MAKE_W, MAKE_H = 112, 140

-- Is Wowstagram there, with the API version we speak?
function App.Available()
    local api = WowstagramAPI
    return type(api) == "table" and api.VERSION == API_VERSION
end

---------------------------------------------------------------------------
-- Small widgets in HearthPhone's style
---------------------------------------------------------------------------
local function Font(fs, size, flags)
    local f = fs:GetFont()
    if f then fs:SetFont(f, size, flags or "") end
    return fs
end

local function Text(parentFrame, size, flags)
    return Font(parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall"), size, flags)
end

-- A flat button. color: { r, g, b } of its background.
local function Button(parentFrame, label, w, h, color, onClick)
    local b = CreateFrame("Button", nil, parentFrame)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.fs = Text(b, 8, "OUTLINE")
    b.fs:SetPoint("CENTER")
    b.color = color or { 0.25, 0.27, 0.33 }
    function b:SetLabel(t) self.fs:SetText(t) end
    -- Greyed out when it can't be used (never hidden).
    function b:SetUsable(on)
        self:SetEnabled(on)
        local c = self.color
        self.bg:SetColorTexture(c[1], c[2], c[3], on and 0.85 or 0.3)
        self.fs:SetAlpha(on and 1 or 0.4)
    end
    b:SetUsable(true)
    b:SetLabel(label or "")
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- A switch like the Settings app's: track, knob, label.
local function Switch(parentFrame, label, onClick)
    local sw = CreateFrame("Button", nil, parentFrame)
    sw:SetSize(80, 14)
    sw.track = sw:CreateTexture(nil, "BACKGROUND")
    sw.track:SetSize(22, 12)
    sw.track:SetPoint("LEFT")
    sw.knob = sw:CreateTexture(nil, "ARTWORK")
    sw.knob:SetSize(10, 10)
    sw.fs = Text(sw, 8, "OUTLINE")
    sw.fs:SetPoint("LEFT", sw.track, "RIGHT", 4, 0)
    sw.fs:SetText(label)
    function sw:Set(on, usable)
        self:SetEnabled(usable)
        local a = usable and 1 or 0.4
        self.knob:ClearAllPoints()
        if on then
            self.track:SetColorTexture(0.2, 0.5, 0.3, a)
            self.knob:SetColorTexture(0.3, 0.8, 0.4, a)
            self.knob:SetPoint("RIGHT", self.track, "RIGHT", -1, 0)
        else
            self.track:SetColorTexture(0.25, 0.28, 0.35, a)
            self.knob:SetColorTexture(0.5, 0.52, 0.58, a)
            self.knob:SetPoint("LEFT", self.track, "LEFT", 1, 0)
        end
        if usable then self.fs:SetTextColor(0.8, 0.83, 0.9) else self.fs:SetTextColor(0.4, 0.4, 0.42) end
    end
    sw:SetScript("OnClick", onClick)
    return sw
end

local function Name(id, class)
    return API.ColorName(id, class)
end

local function Plain(text)
    return (tostring(text or ""):gsub("|", "||"))
end

local function LikesLine(post)
    local n = API.Likes(post)
    return n == 1 and "1 like" or (n .. " likes")
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
local pages = {}        -- name -> frame
local current = "feed"
local stack = {}
local titleFs, backBtn, createBtn, meBtn
local Refresh           -- forward: redraw the page that's showing

local function Show(name, push)
    if push and current ~= name then table.insert(stack, current) end
    current = name
    for key, frame in pairs(pages) do frame:SetShown(key == name) end
    backBtn:SetShown(#stack > 0)
    Refresh(true)
end

local function Back()
    local prev = table.remove(stack)
    Show(prev or "feed", false)
end

---------------------------------------------------------------------------
-- A post card (feed and the single-post page): name, picture, likes,
-- caption. The picture sits 16 below the card's top (pic.rowY, for the
-- scroller's cropping).
---------------------------------------------------------------------------
local OpenComments, OpenPerson -- forward

local function Card(row)
    local card = CreateFrame("Frame", nil, row)
    card:SetPoint("TOPLEFT", 2, 0)
    card:SetSize(PIC_W, CARD_H)

    card.name = CreateFrame("Button", nil, card)
    card.name:SetPoint("TOPLEFT", 0, -1)
    card.name:SetSize(PIC_W, 14)
    card.name.fs = Text(card.name, 9, "OUTLINE")
    card.name.fs:SetPoint("LEFT")
    card.name.fs:SetWordWrap(false)
    card.name:SetScript("OnClick", function() if card.post then OpenPerson(card.post.author) end end)

    -- Click: comments (after a moment); double-click: like (as in Wowstagram).
    local lastClick = 0
    card.pic = API.NewPicture(card, PIC_W, PIC_H, {
        onClick = function()
            local post = card.post
            if not post then return end
            local now = GetTime()
            if now - lastClick < 0.35 then
                lastClick = 0
                card.opening = nil
                API.Like(post.id, true)
                card:ShowLikes()
                return
            end
            lastClick = now
            local token = {}
            card.opening = token
            C_Timer.After(0.36, function()
                if card.opening == token and card.post == post then OpenComments(post.id) end
            end)
        end,
    })
    card.pic:SetPoint("TOPLEFT", 0, -16)
    card.pic.rowY = 16

    card.like = Button(card, "Like", 50, 14, { 0.25, 0.27, 0.33 }, function()
        local post = card.post
        if post then
            API.Like(post.id, not API.Liked(post))
            card:ShowLikes()
        end
    end)
    card.like:SetPoint("TOPLEFT", card.pic, "BOTTOMLEFT", 0, -4)
    card.comments = Button(card, "", 70, 14, { 0.22, 0.3, 0.45 }, function()
        if card.post then OpenComments(card.post.id) end
    end)
    card.comments:SetPoint("LEFT", card.like, "RIGHT", 4, 0)

    card.caption = Text(card, 9)
    card.caption:SetPoint("TOPLEFT", card.like, "BOTTOMLEFT", 0, -3)
    card.caption:SetWidth(PIC_W)
    card.caption:SetHeight(24)
    card.caption:SetJustifyH("LEFT")
    card.caption:SetJustifyV("TOP")
    card.caption:SetWordWrap(true)
    card.caption:SetTextColor(0.85, 0.85, 0.88)

    function card:ShowLikes()
        local post = self.post
        if not post then return end
        local liked = API.Liked(post)
        self.like:SetLabel((liked and "|cffffffffLiked|r " or "|cffbbbbbbLike|r ") .. API.Likes(post))
        self.like.color = liked and { 0.65, 0.2, 0.3 } or { 0.25, 0.27, 0.33 }
        self.like:SetUsable(true)
    end

    function card:SetPost(post)
        local changed = self.post ~= post or self.lookString ~= post.look
        self.post, self.lookString = post, post.look
        self.name.fs:SetText(Name(post.author, post.class) .. "|cff888888  " .. ns.Ago(post.t)
            .. (post.share == "guild" and "  guild only" or "") .. "|r")
        self:ShowLikes()
        local n = #API.Comments(post)
        self.comments:SetLabel(n == 0 and "Comment" or n == 1 and "1 comment" or (n .. " comments"))
        local cap = post.caption or ""
        self.caption:SetText(cap ~= "" and (Name(post.author, post.class) .. " " .. Plain(cap)) or "")
        if changed then self.pic:SetLook(post.look, post.author) end
        self:Show()
    end

    row.card = card
    row.pics = { card.pic }
    return card
end

---------------------------------------------------------------------------
-- Feed
---------------------------------------------------------------------------
local feed = { filter = "all", list = {} }

local function FeedList()
    if feed.filter == "guild" then return API.List("guild") end
    if feed.filter == "following" then return API.List("following") end
    return API.Feed()
end

local function BuildFeed(f)
    feed.tabs = {}
    local x = 2
    for _, t in ipairs({ { "all", "Home", 40 }, { "guild", "Guild", 40 }, { "following", "Following", 56 } }) do
        local key = t[1]
        local b = Button(f, t[2], t[3], TABS_H - 2, { 0.2, 0.35, 0.6 }, function()
            feed.filter = key
            feed.scroll:Top()
            Refresh(true)
        end)
        b:SetPoint("TOPLEFT", x, -1)
        x = x + t[3] + 3
        feed.tabs[key] = b
    end

    local wall = CreateFrame("Frame", nil, f)
    wall:SetPoint("TOPLEFT", 0, -TABS_H)
    wall:SetPoint("BOTTOMRIGHT")
    feed.scroll = API.NewScroller(wall, {
        rowH = CARD_H, bottom = 10,
        count = function() return #feed.list end,
        build = function(row) Card(row) end,
        fill = function(row, index)
            local post = feed.list[index]
            if post then row.card:SetPost(post) end
        end,
    })

    feed.empty = Text(f, 9)
    feed.empty:SetPoint("TOP", 0, -70)
    feed.empty:SetWidth(W - 20)
    feed.empty:SetJustifyH("CENTER")
    feed.empty:SetTextColor(0.55, 0.57, 0.63)
end

local function RefreshFeed(fresh)
    feed.list = FeedList()
    local hasGuild = API.HasGuild()
    if feed.filter == "guild" and not hasGuild then feed.filter = "all"; feed.list = FeedList() end
    for key, b in pairs(feed.tabs) do
        b.color = key == feed.filter and { 0.2, 0.35, 0.6 } or { 0.2, 0.22, 0.28 }
        b:SetUsable(key ~= "guild" or hasGuild)
    end
    if #feed.list == 0 then
        local what = feed.filter == "guild" and "No pictures from your guild yet."
            or feed.filter == "following" and "Nobody you follow has posted yet.\nTap a name to see their profile and follow them."
            or "No pictures yet.\nTap + to take your first one."
        if not API.NetworkOn() then what = what .. "\n\nSharing is off in Wowstagram's settings." end
        feed.empty:SetText(what)
        feed.empty:Show()
    else
        feed.empty:Hide()
    end
    feed.scroll:Refresh()
end

---------------------------------------------------------------------------
-- One post (from a profile grid): the same card, scrolling
---------------------------------------------------------------------------
local single = { id = nil, list = {} }

local function BuildPost(f)
    single.scroll = API.NewScroller(f, {
        rowH = CARD_H, bottom = 10,
        count = function() return #single.list end,
        build = function(row) Card(row) end,
        fill = function(row, index)
            local post = single.list[index]
            if post then row.card:SetPost(post) end
        end,
    })
end

local function RefreshPost(fresh)
    local post = single.id and API.Find(single.id)
    if not post then
        if current == "post" then Back() end
        return
    end
    single.list = { post }
    single.scroll:Refresh()
    if fresh then single.scroll:Top() end
end

local function OpenPost(id)
    single.id = id
    Show("post", true)
end

---------------------------------------------------------------------------
-- Comments (text only: a normal scroll frame clips it)
---------------------------------------------------------------------------
local comments = { id = nil, rows = {} }

local function BuildComments(f)
    local head = Text(f, 9)
    head:SetPoint("TOPLEFT", 4, -4)
    head:SetWidth(W - 4)
    head:SetJustifyH("LEFT")
    head:SetWordWrap(true)
    comments.head = head

    comments.del = Button(f, "Delete post", 62, 14, { 0.55, 0.2, 0.2 }, function()
        if comments.id then
            API.Delete(comments.id)
            Back()
        end
    end)
    comments.edit = Button(f, "Edit in Wowstagram", 100, 14, { 0.25, 0.32, 0.45 }, function()
        if comments.id then API.Open("post", comments.id) end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("BOTTOMRIGHT", 0, 24)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 24)))
    end)
    comments.scroll, comments.content = scroll, content

    local input = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    input:SetHeight(18)
    input:SetPoint("BOTTOMLEFT", 6, 3)
    input:SetPoint("BOTTOMRIGHT", -36, 3)
    input:SetAutoFocus(false)
    Font(input, 8)
    input:SetMaxLetters(200)
    local function Send()
        local text = input:GetText() or ""
        if comments.id and strtrim(text) ~= "" then
            API.Comment(comments.id, text)
            input:SetText("")
            input:ClearFocus()
            Refresh(false)
        end
    end
    input:SetScript("OnEnterPressed", Send)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local send = Button(f, "Send", 30, 18, { 0.2, 0.4, 0.7 }, Send)
    send:SetPoint("BOTTOMRIGHT", -3, 3)
    comments.input = input
end

local function CommentRow(i)
    local row = comments.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, comments.content)
    row.fs = Text(row, 8)
    row.fs:SetPoint("TOPLEFT", 4, -2)
    row.fs:SetWidth(W - 26)
    row.fs:SetJustifyH("LEFT")
    row.fs:SetWordWrap(true)
    row.fs:SetTextColor(0.85, 0.85, 0.88)
    row.del = Button(row, "x", 14, 12, { 0.55, 0.2, 0.2 })
    row.del:SetPoint("TOPRIGHT", -2, -2)
    comments.rows[i] = row
    return row
end

local function RefreshComments(fresh)
    local post = comments.id and API.Find(comments.id)
    if not post then
        if current == "comments" then Back() end
        return
    end
    local cap = post.caption or ""
    comments.head:SetText(Name(post.author, post.class) .. (cap ~= "" and (" " .. Plain(cap)) or "")
        .. "\n|cff888888" .. ns.Ago(post.t) .. "  " .. LikesLine(post) .. "|r")
    local y = (comments.head:GetStringHeight() or 24) + 8
    local mine = API.IsMine(post)
    comments.del:SetShown(mine)
    comments.edit:SetShown(mine)
    if mine then
        comments.del:ClearAllPoints()
        comments.del:SetPoint("TOPLEFT", 4, -y)
        comments.edit:ClearAllPoints()
        comments.edit:SetPoint("LEFT", comments.del, "RIGHT", 4, 0)
        y = y + 18
    end
    comments.scroll:ClearAllPoints()
    comments.scroll:SetPoint("TOPLEFT", 0, -y)
    comments.scroll:SetPoint("BOTTOMRIGHT", 0, 24)

    local list = API.Comments(post)
    local me = API.Me()
    local cy = 0
    for i, c in ipairs(list) do
        local row = CommentRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -cy)
        row:SetWidth(W)
        row.fs:SetText(Name(c.author, c.class) .. " " .. Plain(c.text) .. "  |cff777777" .. ns.Ago(c.t) .. "|r")
        local h = (row.fs:GetStringHeight() or 12) + 6
        row:SetHeight(h)
        cy = cy + h
        row.del:SetShown(c.author == me)
        local id, author, t = post.id, c.author, c.t
        row.del:SetScript("OnClick", function()
            API.DeleteComment(id, author, t)
            Refresh(false)
        end)
        row:Show()
    end
    for i = #list + 1, #comments.rows do comments.rows[i]:Hide() end
    if #list == 0 then
        local row = CommentRow(1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, 0)
        row:SetSize(W, 16)
        row.fs:SetText("|cff777777No comments yet.|r")
        row.del:Hide()
        row:Show()
        cy = 16
    end
    comments.content:SetHeight(math.max(1, cy))
    if fresh then comments.scroll:SetVerticalScroll(0) end
end

OpenComments = function(id)
    comments.id = id
    Show("comments", true)
end

---------------------------------------------------------------------------
-- A person: their profile and a grid of their pictures (scrolling)
---------------------------------------------------------------------------
local person = { id = nil, list = {} }
local HEAD_H = 86

local function BuildPerson(f)
    local head = CreateFrame("Frame", nil, f)
    head:SetSize(W, HEAD_H)
    head.name = Text(head, 11, "OUTLINE")
    head.name:SetPoint("TOPLEFT", 4, -4)
    head.info = Text(head, 8)
    head.info:SetPoint("TOPLEFT", 4, -20)
    head.info:SetTextColor(0.65, 0.67, 0.72)
    head.bio = Text(head, 8)
    head.bio:SetPoint("TOPLEFT", 4, -33)
    head.bio:SetWidth(W - 8)
    head.bio:SetHeight(24)
    head.bio:SetJustifyH("LEFT")
    head.bio:SetJustifyV("TOP")
    head.bio:SetWordWrap(true)
    head.bio:SetTextColor(0.85, 0.85, 0.88)
    head.count = Text(head, 8, "OUTLINE")
    head.count:SetPoint("TOPLEFT", 4, -64)
    head.follow = Button(head, "Follow", 60, 14, { 0.2, 0.4, 0.7 }, function()
        if person.id then
            API.Follow(person.id, not API.Following(person.id))
            Refresh(false)
        end
    end)
    head.follow:SetPoint("TOPRIGHT", -4, -62)
    head.edit = Button(head, "Edit in Wowstagram", 100, 14, { 0.25, 0.32, 0.45 }, function()
        API.Open("profile")
    end)
    head.edit:SetPoint("TOPRIGHT", -4, -62)
    person.head = head

    person.scroll = API.NewScroller(f, {
        header = head, headerH = HEAD_H, rowH = GRID_H + GRID_GAP, bottom = 10,
        count = function() return math.ceil(#person.list / GRID_COLS) end,
        build = function(row)
            row.pics, row.cells = {}, {}
            for k = 1, GRID_COLS do
                local cell = API.NewPicture(row, GRID_W, GRID_H, {
                    onClick = function() if row.cells[k].post then OpenPost(row.cells[k].post.id) end end,
                })
                cell:SetPoint("TOPLEFT", 2 + (k - 1) * (GRID_W + GRID_GAP), 0)
                cell.rowY = 0
                row.pics[k] = cell
                row.cells[k] = { pic = cell }
            end
        end,
        fill = function(row, index)
            for k = 1, GRID_COLS do
                local post = person.list[(index - 1) * GRID_COLS + k]
                local cell = row.cells[k]
                if post then
                    if cell.post ~= post or cell.look ~= post.look then cell.pic:SetLook(post.look, post.author) end
                    cell.post, cell.look = post, post.look
                    cell.pic:Show()
                else
                    cell.post, cell.look = nil, nil
                    cell.pic:Hide()
                end
            end
        end,
    })
end

local function RefreshPerson(fresh)
    local id = person.id
    if not id then return end
    local prof = API.Profile(id) or {}
    person.list = API.List(id)
    local head = person.head
    head.name:SetText(Name(id, prof.class))
    local info = {}
    if prof.level and prof.level > 0 then info[#info + 1] = "Lvl " .. prof.level end
    local race = prof.raceName
    if not race and prof.race and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
        local r = C_CreatureInfo.GetRaceInfo(prof.race)
        race = r and r.raceName
    end
    if race and race ~= "" then info[#info + 1] = race end
    if prof.guild and prof.guild ~= "" then info[#info + 1] = "<" .. Plain(prof.guild) .. ">" end
    head.info:SetText(table.concat(info, "  "))
    head.bio:SetText(prof.bio and prof.bio ~= "" and Plain(prof.bio) or "|cff666666No bio.|r")
    local n = #person.list
    head.count:SetText(n == 1 and "1 picture" or (n .. " pictures"))
    local me = id == API.Me()
    head.edit:SetShown(me)
    head.follow:SetShown(not me)
    if not me then
        local on = API.Following(id)
        head.follow:SetLabel(on and "Following" or "Follow")
        head.follow.color = on and { 0.25, 0.27, 0.33 } or { 0.2, 0.4, 0.7 }
        head.follow:SetUsable(true)
    end
    person.scroll:Refresh()
    if fresh then person.scroll:Top() end
end

OpenPerson = function(id)
    if current == "person" and person.id == id then return end
    person.id = id
    Show("person", true)
end

---------------------------------------------------------------------------
-- Create: you in your current outfit; pose, framing, background, filter,
-- a caption, guild only. The full Studio is one tap away.
---------------------------------------------------------------------------
local make = { look = nil, choice = {}, guild = false }
local CHOICES = { { "poses", "pose", "Pose" }, { "framings", "frame", "Frame" }, { "backgrounds", "bg", "Backdrop" },
    { "filters", "filter", "Filter" } }

local function MakeRedraw()
    if make.look then make.pic:SetLook(make.look, API.Me()) end
end

local function BuildCreate(f)
    make.options = API.Options()
    make.pic = API.NewPicture(f, MAKE_W, MAKE_H, {
        interactive = true,
        onChange = function(look) make.look = look end, -- (turned or zoomed by hand)
    })
    make.pic:SetPoint("TOP", 0, -2)

    make.rows = {}
    local y = -(MAKE_H + 6)
    for i, c in ipairs(CHOICES) do
        local listKey, field, label = c[1], c[2], c[3]
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(W, 14)
        row:SetPoint("TOPLEFT", 4, y)
        row.label = Text(row, 8)
        row.label:SetPoint("LEFT")
        row.label:SetText(label)
        row.label:SetTextColor(0.65, 0.67, 0.72)
        row.value = Text(row, 8, "OUTLINE")
        row.value:SetPoint("CENTER", 22, 0)
        local function Step(d)
            local list = make.options[listKey] or {}
            if #list == 0 or not make.look then return end
            make.choice[field] = ((make.choice[field] or 1) - 1 + d) % #list + 1
            make.look[field] = list[make.choice[field]].key
            row.value:SetText(list[make.choice[field]].label)
            MakeRedraw()
        end
        row.prev = Button(row, "<", 16, 12, nil, function() Step(-1) end)
        row.prev:SetPoint("LEFT", 52, 0)
        row.nextb = Button(row, ">", 16, 12, nil, function() Step(1) end)
        row.nextb:SetPoint("RIGHT", -6, 0)
        row.field, row.listKey = field, listKey
        make.rows[i] = row
        y = y - 15
    end

    local caption = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    caption:SetHeight(16)
    caption:SetPoint("TOPLEFT", 10, y - 2)
    caption:SetPoint("RIGHT", f, "RIGHT", -6, 0)
    caption:SetAutoFocus(false)
    caption:SetMaxLetters(200)
    Font(caption, 8)
    caption:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    make.caption = caption
    make.hint = Text(f, 8)
    make.hint:SetPoint("LEFT", caption, "LEFT", 2, 0)
    make.hint:SetText("|cff666666Write a caption...|r")
    caption:SetScript("OnTextChanged", function(self) make.hint:SetShown((self:GetText() or "") == "") end)
    y = y - 22

    make.guildSw = Switch(f, "Guild only", function()
        make.guild = not make.guild
        make.guildSw:Set(make.guild, API.HasGuild())
    end)
    make.guildSw:SetPoint("TOPLEFT", 4, y)

    make.post = Button(f, "Share", 44, 16, { 0.2, 0.5, 0.3 }, function()
        if not make.look then return end
        local id = API.Post(API.Encode(make.look), make.caption:GetText() or "", (make.guild and API.HasGuild()) and "guild" or nil)
        if id then
            make.caption:SetText("")
            make.caption:ClearFocus()
            stack = {}
            feed.filter = (make.guild and API.HasGuild()) and "guild" or "all"
            Show("feed", false)
            feed.scroll:Top()
        end
    end)
    make.post:SetPoint("TOPRIGHT", -4, y + 1)
    make.studio = Button(f, "Studio", 40, 16, { 0.25, 0.32, 0.45 }, function() API.Open("studio") end)
    make.studio:SetPoint("RIGHT", make.post, "LEFT", -4, 0)
end

-- Create starts fresh every time (as Wowstagram's does): you, now, as you are.
local function StartCreate()
    make.look, make.guild, make.choice = nil, false, {}
    make.caption:SetText("")
    make.post:SetUsable(false)
    for _, row in ipairs(make.rows) do row.value:SetText("...") end
    API.CurrentOutfitLook(function(lookString)
        if current ~= "create" then return end
        make.look = API.Decode(lookString)
        for _, row in ipairs(make.rows) do
            local list = make.options[row.listKey] or {}
            local at = 1
            for i, o in ipairs(list) do if o.key == make.look[row.field] then at = i end end
            make.choice[row.field] = at
            row.value:SetText(list[at] and list[at].label or "")
        end
        make.post:SetUsable(true)
        MakeRedraw()
    end)
end

local function RefreshCreate(fresh)
    if fresh then StartCreate() end
    make.guildSw:Set(make.guild and API.HasGuild(), API.HasGuild())
end

---------------------------------------------------------------------------
-- The app
---------------------------------------------------------------------------
local TITLES = { feed = "Wowstagram", post = "Post", comments = "Comments", person = nil, create = "New picture" }

Refresh = function(fresh)
    if not built or not visible then return end
    if current == "person" then
        titleFs:SetText(API.Display(person.id))
    else
        titleFs:SetText(TITLES[current] or "Wowstagram")
    end
    if current == "feed" then RefreshFeed(fresh)
    elseif current == "post" then RefreshPost(fresh)
    elseif current == "comments" then RefreshComments(fresh)
    elseif current == "person" then RefreshPerson(fresh)
    elseif current == "create" then RefreshCreate(fresh) end
end

local function Build()
    built = true
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(BAR_H)
    titleFs = Text(bar, 11)
    titleFs:SetFont("Fonts\\MORPHEUS.TTF", 12, "")
    titleFs:SetPoint("CENTER")
    titleFs:SetTextColor(0.95, 0.95, 0.97)
    backBtn = Button(bar, "<", 20, 14, nil, Back)
    backBtn:SetPoint("LEFT", 2, 0)
    backBtn:Hide()
    meBtn = Button(bar, "Me", 22, 14, { 0.2, 0.45, 0.32 }, function() OpenPerson(API.Me()) end)
    meBtn:SetPoint("RIGHT", -2, 0)
    createBtn = Button(bar, "+", 16, 14, { 0.3, 0.5, 0.8 }, function()
        if current ~= "create" then Show("create", true) end
    end)
    createBtn:SetPoint("RIGHT", meBtn, "LEFT", -3, 0)

    local function Page(key, builder)
        local f = CreateFrame("Frame", nil, parent)
        f:SetPoint("TOPLEFT", 0, -BAR_H)
        f:SetPoint("BOTTOMRIGHT")
        f:Hide()
        pages[key] = f
        builder(f)
    end
    Page("feed", BuildFeed)
    Page("post", BuildPost)
    Page("comments", BuildComments)
    Page("person", BuildPerson)
    Page("create", BuildCreate)

    -- Wowstagram's data changed (network, or its own window): redraw.
    API.OnChange(function() Refresh(false) end)
    -- The phone's scale changed: pictures are drawn again at the new size.
    if HearthPhoneFrame and hooksecurefunc then
        hooksecurefunc(HearthPhoneFrame, "SetScale", function() if visible then API.RefreshPictures() end end)
    end
end

function App:Init(parentFrame)
    parent = parentFrame
    if App.Available() then API = WowstagramAPI end
end

function App:OnShow()
    if not API then return end
    if not built then Build() end
    visible = true
    stack = {}
    current = "feed"
    for key, frame in pairs(pages) do frame:SetShown(key == "feed") end
    backBtn:Hide()
    Refresh(true)
end

function App:OnHide()
    visible = false
end
