-- PhoneWowstagram - Wowstagram as a phone app, in Wowstagram's own look
-- (Instagram on a phone: black, the script logo, heart / comment / bookmark
-- icons, round avatars, a bottom bar).
-- Only there when the Wowstagram addon is installed: it uses WowstagramAPI
-- (Wowstagram's Core\API.lua) for everything (posts, likes, comments, the
-- network, the 3D pictures and the scrolling list) and Wowstagram's art from
-- its folder. HearthPhone stores nothing.
--
-- Pages: feed (For you / Guild / Following), post (one picture), comments,
-- person (a profile with a picture grid), create.
local _, ns = ...

PhoneWowstagramApp = {}
local App = PhoneWowstagramApp

local API          -- WowstagramAPI, once we know it's there
local API_VERSION = 1
local parent, built, visible

-- Sizes (the app page is about 189 x 274)
local W = 181                -- content width
local TOP_H = 20             -- logo bar
local NAV_H = 22             -- bottom bar
local TABS_H = 16            -- feed tabs
local PIC_W, PIC_H = 176, 220 -- a picture in the feed (4:5, like Wowstagram)
local HEAD_ROW = 22          -- avatar + name above a picture
local CARD_H = HEAD_ROW + PIC_H + 20 + 12 + 24 + 12 + 10
local GRID_COLS, GRID_GAP = 3, 2
local GRID_W = math.floor((W - (GRID_COLS - 1) * GRID_GAP) / GRID_COLS)
local GRID_H = math.floor(GRID_W * 5 / 4)

-- Wowstagram's look (its UI\Widgets.lua palette and art)
local ART = "Interface\\AddOns\\Wowstagram\\Art\\"
local C = {
    bg = { 0, 0, 0 }, surface = { 0.07, 0.07, 0.07 }, raised = { 0.15, 0.15, 0.15 }, line = { 0.15, 0.15, 0.15 },
    text = { 0.96, 0.96, 0.96 }, dim = { 0.66, 0.66, 0.66 }, faint = { 0.45, 0.45, 0.45 },
    blue = { 0, 0.58, 0.96 }, red = { 1, 0.19, 0.25 },
}
local LOGO_FONT = "Fonts\\MORPHEUS.TTF"
local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"

-- Everything the app calls (Open, Candidates, AddPerson and RemovePerson
-- are optional: their tools are left off without them).
local REQUIRED = { "Me", "Display", "ColorName", "Feed", "List", "Find", "Comments", "Likes", "Liked", "Profile",
    "Following", "Saved", "HasGuild", "IsMine", "NetworkOn", "Post", "Delete", "Like", "Comment", "DeleteComment",
    "Follow", "Save", "OnChange", "NewPicture", "NewScroller", "RefreshPictures", "Decode", "Encode",
    "CurrentOutfitLook", "Options" }

-- Is Wowstagram there, with the API version we speak and all of it?
function App.Available()
    local api = WowstagramAPI
    if type(api) ~= "table" or api.VERSION ~= API_VERSION then return false end
    for _, name in ipairs(REQUIRED) do
        if type(api[name]) ~= "function" then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- Safety: Wowstagram is another addon. If any of its calls fails, the app
-- shows "Wowstagram isn't working right now" (and the error), the call gives
-- back something harmless, and HearthPhone carries on. Nothing from
-- Wowstagram ever reaches HearthPhone as an error.
---------------------------------------------------------------------------
local broken           -- the first error, once something failed
local ShowBroken       -- (forward: draws the error page)

local function Fail(err)
    if broken then return end
    broken = tostring(err or "?")
    if ns.Print then ns.Print("Wowstagram app stopped: " .. broken) end
    if ShowBroken then pcall(ShowBroken) end
end

local function Stub(parentFrame, w, h)
    local f = CreateFrame("Frame", nil, parentFrame)
    f:SetSize(w or 10, h or 10)
    function f:SetLook() end
    function f:Crop() end
    f.over = f
    return f
end

-- What a failed call gives back instead.
local DEFAULTS = {
    Feed = function() return {} end, List = function() return {} end, Comments = function() return {} end,
    Candidates = function() return {} end, Profile = function() return {} end,
    Options = function() return { poses = {}, framings = {}, backgrounds = {}, filters = {} } end,
    Likes = function() return 0 end, Encode = function() return "" end,
    Me = function() return ns.Me() end, Display = function(id) return ns.Display(id) end,
    ColorName = function(id) return ns.Display(id) end,
    Decode = function() return { slots = {}, stickers = {}, people = {} } end,
    NewPicture = function(parentFrame, w, h) return Stub(parentFrame, w, h) end,
    NewScroller = function(parentFrame)
        local view = CreateFrame("ScrollFrame", nil, parentFrame)
        return { view = view, rows = {}, Refresh = function() end, Top = function() end, ScrollBy = function() end }
    end,
}

-- WowstagramAPI with every function protected.
local function Guard(raw)
    return setmetatable({}, { __index = function(t, k)
        local v = raw[k]
        if type(v) ~= "function" then return v end
        local wrapped = function(...)
            if broken and k ~= "Me" and k ~= "Display" then
                local d = DEFAULTS[k]
                if d then return d(...) end
                return nil
            end
            local r = { n = 0 }
            local function Keep(...) r.n = select("#", ...) for i = 1, r.n do r[i] = (select(i, ...)) end end
            Keep(pcall(v, ...))
            if r[1] then return unpack(r, 2, r.n) end
            Fail(r[2])
            local d = DEFAULTS[k]
            if d then return d(...) end
            return nil
        end
        rawset(t, k, wrapped)
        return wrapped
    end })
end

---------------------------------------------------------------------------
-- A small kit in Wowstagram's style
---------------------------------------------------------------------------
local function Hex(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
end

local function Text(parentFrame, size, color, flags, face)
    local fs = parentFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    local f = fs:GetFont()
    fs:SetFont(face or f or "Fonts\\FRIZQT__.TTF", size, flags or "")
    color = color or C.text
    fs:SetTextColor(color[1], color[2], color[3], 1)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Fill(frame, color, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(color[1], color[2], color[3], 1)
    return t
end

local function Line(parentFrame)
    local t = parentFrame:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    t:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    return t
end

-- Nine-slice rounded box from Wowstagram's Art\Round.
local function Rounded(frame, color, r)
    r = r or 6
    local q = 0.25
    local parts = {}
    local function Part(l, rt, t, b, p1, x1, y1, p2, x2, y2, w, h)
        local x = frame:CreateTexture(nil, "BACKGROUND")
        x:SetTexture(ART .. "Round")
        x:SetTexCoord(l, rt, t, b)
        x:SetPoint(p1, frame, p1, x1, y1)
        if p2 then x:SetPoint(p2, frame, p2, x2, y2) end
        if w then x:SetWidth(w) end
        if h then x:SetHeight(h) end
        parts[#parts + 1] = x
    end
    Part(0, q, 0, q, "TOPLEFT", 0, 0, nil, 0, 0, r, r)
    Part(1 - q, 1, 0, q, "TOPRIGHT", 0, 0, nil, 0, 0, r, r)
    Part(0, q, 1 - q, 1, "BOTTOMLEFT", 0, 0, nil, 0, 0, r, r)
    Part(1 - q, 1, 1 - q, 1, "BOTTOMRIGHT", 0, 0, nil, 0, 0, r, r)
    Part(q, 1 - q, 0, q, "TOPLEFT", r, 0, "TOPRIGHT", -r, 0, nil, r)
    Part(q, 1 - q, 1 - q, 1, "BOTTOMLEFT", r, 0, "BOTTOMRIGHT", -r, 0, nil, r)
    Part(0, q, q, 1 - q, "TOPLEFT", 0, -r, "BOTTOMLEFT", 0, r, r, nil)
    Part(1 - q, 1, q, 1 - q, "TOPRIGHT", 0, -r, "BOTTOMRIGHT", 0, r, r, nil)
    Part(q, 1 - q, q, 1 - q, "TOPLEFT", r, -r, "BOTTOMRIGHT", -r, r)
    local shape = {}
    function shape:SetColor(c, a) for _, p in ipairs(parts) do p:SetVertexColor(c[1], c[2], c[3], a or 1) end end
    shape:SetColor(color)
    return shape
end

-- An icon button (Wowstagram's Art\<icon>), a little transparent on hover.
local function Glyph(parentFrame, icon, size, onClick, color)
    local b = CreateFrame("Button", nil, parentFrame)
    b:SetSize(size + 4, size + 4)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(size, size)
    b.icon:SetPoint("CENTER")
    function b:SetIcon(name, c)
        self.icon:SetTexture(ART .. name)
        c = c or C.text
        self.icon:SetVertexColor(c[1], c[2], c[3], 1)
    end
    b:SetIcon(icon, color)
    b:SetScript("OnEnter", function(self) self.icon:SetAlpha(0.65) end)
    b:SetScript("OnLeave", function(self) self.icon:SetAlpha(1) end)
    if onClick then b:SetScript("OnClick", onClick) end
    -- A quick pop (a like).
    function b:Bounce()
        local k = 0
        self:SetScript("OnUpdate", function(s, elapsed)
            k = k + elapsed / 0.3
            if k >= 1 then
                s.icon:SetSize(size, size)
                s:SetScript("OnUpdate", nil)
                return
            end
            local z = size * (1 + 0.35 * math.sin(k * math.pi))
            s.icon:SetSize(z, z)
        end)
    end
    return b
end

-- A rounded button: "primary" (blue), "secondary" (grey), "link" (blue text).
local function Flat(parentFrame, label, w, h, style, onClick)
    local b = CreateFrame("Button", nil, parentFrame)
    b:SetSize(w, h)
    b.shape = Rounded(b, C.blue, 5)
    b.fs = Text(b, 8, C.text, "")
    b.fs:SetPoint("CENTER")
    b.fs:SetJustifyH("CENTER")
    function b:SetStyle(st)
        self.style = st
        if st == "link" then
            self.shape:SetColor(C.bg, 0)
            self.fs:SetTextColor(C.blue[1], C.blue[2], C.blue[3], 1)
        else
            self.shape:SetColor(st == "primary" and C.blue or C.raised)
            self.fs:SetTextColor(1, 1, 1, 1)
        end
    end
    function b:SetLabel(t) self.fs:SetText(t) end
    -- Greyed out when it can't be used (never hidden).
    function b:SetUsable(on)
        self:SetEnabled(on)
        self:SetAlpha(on and 1 or 0.4)
    end
    b:SetStyle(style or "primary")
    b:SetLabel(label or "")
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- A round avatar: the class icon in a circle; your own portrait for you.
local function Avatar(parentFrame, size)
    local f = CreateFrame("Button", nil, parentFrame)
    f:SetSize(size, size)
    f.back = f:CreateTexture(nil, "BORDER")
    f.back:SetAllPoints()
    f.back:SetTexture(ART .. "Circle")
    f.back:SetVertexColor(C.raised[1], C.raised[2], C.raised[3], 1)
    f.class = f:CreateTexture(nil, "ARTWORK")
    f.class:SetPoint("TOPLEFT", 1, -1)
    f.class:SetPoint("BOTTOMRIGHT", -1, 1)
    f.face = f:CreateTexture(nil, "OVERLAY")
    f.face:SetPoint("TOPLEFT", 1, -1)
    f.face:SetPoint("BOTTOMRIGHT", -1, 1)
    function f:SetPlayer(id, class)
        local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if coords then
            self.class:SetTexture(CLASS_ICONS)
            self.class:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            self.class:SetTexture(ART .. "User")
            self.class:SetTexCoord(0, 1, 0, 1)
        end
        if id == API.Me() and SetPortraitTexture then
            SetPortraitTexture(self.face, "player")
            self.face:Show()
        else
            self.face:Hide()
        end
    end
    return f
end

-- A rounded text box with grey hint text while empty.
local function Input(parentFrame, w, h, hint, maxLetters, onEnter)
    local box = CreateFrame("EditBox", nil, parentFrame)
    box:SetSize(w, h)
    box:SetAutoFocus(false)
    box:SetFont("Fonts\\FRIZQT__.TTF", 8, "")
    box:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(maxLetters or 200)
    box.shape = Rounded(box, C.raised, 6)
    box.hint = Text(box, 8, C.faint)
    box.hint:SetPoint("LEFT", 6, 0)
    box.hint:SetText(hint or "")
    local function Hint() box.hint:SetShown((box:GetText() or "") == "" and not box:HasFocus()) end
    box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(s) if onEnter then onEnter(s:GetText() or "") end end)
    box:SetScript("OnEditFocusGained", function() box.hint:Hide() end)
    box:SetScript("OnEditFocusLost", Hint)
    box:SetScript("OnTextChanged", Hint)
    return box
end

local function Name(id, class)
    return API.ColorName(id, class)
end

local function Plain(text)
    return (tostring(text or ""):gsub("|", "||"))
end

-- "Name" in white bold, as Instagram writes the author before a caption.
local function Bold(id)
    return "|cffffffff" .. API.Display(id) .. "|r"
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
local pages = {}        -- name -> frame
local current = "feed"
local stack = {}
local logoFs, titleFs, backBtn, navBtns, nextBtn
local Refresh           -- forward: redraw the page that's showing

local function Show(name, push)
    if push and current ~= name then table.insert(stack, current) end
    current = name
    for key, frame in pairs(pages) do frame:SetShown(key == name) end
    Refresh(true)
end

local function Back()
    local prev = table.remove(stack)
    Show(prev or "feed", false)
end

-- The top bar: the logo on the feed, a back chevron and a title inside.
local function TopBar(title)
    local inner = current ~= "feed"
    logoFs:SetShown(not inner)
    titleFs:SetShown(inner)
    backBtn:SetShown(inner and #stack > 0)
    titleFs:SetText(title or "")
end

---------------------------------------------------------------------------
-- A post card (feed and the single-post page), as Wowstagram's Home:
-- avatar + name · time, the picture, heart / comment / bookmark, likes,
-- "name caption", "View all n comments".
---------------------------------------------------------------------------
local OpenComments, OpenPerson -- forward

local function Card(row)
    local card = CreateFrame("Frame", nil, row)
    card:SetPoint("TOPLEFT", 2, 0)
    card:SetSize(PIC_W, CARD_H)

    card.face = Avatar(card, 16)
    card.face:SetPoint("TOPLEFT", 0, -3)
    card.face:SetScript("OnClick", function() if card.post then OpenPerson(card.post.author) end end)
    card.name = CreateFrame("Button", nil, card)
    card.name:SetPoint("LEFT", card.face, "RIGHT", 5, 0)
    card.name:SetSize(PIC_W - 26, 14)
    card.name.fs = Text(card.name, 9, C.text, "")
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
                if not API.Liked(post) then API.Like(post.id, true) end
                card:ShowLikes(true)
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
    card.pic:SetPoint("TOPLEFT", 0, -HEAD_ROW)
    card.pic.rowY = HEAD_ROW

    card.heart = Glyph(card, "HeartOutline", 14, function()
        local post = card.post
        if post then
            local on = not API.Liked(post)
            API.Like(post.id, on)
            card:ShowLikes(on)
        end
    end)
    card.heart:SetPoint("TOPLEFT", card.pic, "BOTTOMLEFT", -2, -2)
    card.bubble = Glyph(card, "Bubble", 13, function() if card.post then OpenComments(card.post.id) end end)
    card.bubble:SetPoint("LEFT", card.heart, "RIGHT", 4, 0)
    card.save = Glyph(card, "Bookmark", 13, function()
        if card.post then
            API.Save(card.post.id, not API.Saved(card.post.id))
            card:ShowSaved()
        end
    end)
    card.save:SetPoint("TOPRIGHT", card.pic, "BOTTOMRIGHT", 2, -2)

    card.likes = Text(card, 8, C.text, "")
    card.likes:SetPoint("TOPLEFT", card.pic, "BOTTOMLEFT", 0, -21)

    card.caption = Text(card, 8, C.text)
    card.caption:SetPoint("TOPLEFT", card.likes, "BOTTOMLEFT", 0, -2)
    card.caption:SetWidth(PIC_W)
    card.caption:SetHeight(22)
    card.caption:SetJustifyV("TOP")
    card.caption:SetWordWrap(true)

    card.more = CreateFrame("Button", nil, card)
    card.more:SetSize(PIC_W, 11)
    card.more:SetPoint("TOPLEFT", card.caption, "BOTTOMLEFT", 0, -1)
    card.more.fs = Text(card.more, 8, C.dim)
    card.more.fs:SetPoint("LEFT")
    card.more:SetScript("OnClick", function() if card.post then OpenComments(card.post.id) end end)

    function card:ShowLikes(bounce)
        local post = self.post
        if not post then return end
        local liked = API.Liked(post)
        self.heart:SetIcon(liked and "Heart" or "HeartOutline", liked and C.red or C.text)
        if bounce and liked then self.heart:Bounce() end
        local n = API.Likes(post)
        self.likes:SetText(n == 0 and "" or n == 1 and "1 like" or (n .. " likes"))
    end

    function card:ShowSaved()
        local saved = self.post and API.Saved(self.post.id)
        self.save:SetIcon(saved and "BookmarkFill" or "Bookmark")
    end

    function card:SetPost(post)
        local changed = self.post ~= post or self.lookString ~= post.look
        self.post, self.lookString = post, post.look
        self.face:SetPlayer(post.author, post.class)
        self.name.fs:SetText(Bold(post.author) .. Hex(C.dim) .. "  \194\183  " .. ns.Ago(post.t)
            .. (post.share == "guild" and "  \194\183  guild" or "") .. "|r")
        self:ShowLikes()
        self:ShowSaved()
        local cap = post.caption or ""
        self.caption:SetText(cap ~= "" and (Bold(post.author) .. " " .. Plain(cap)) or "")
        local n = #API.Comments(post)
        self.more.fs:SetText(n == 0 and "Add a comment..." or n == 1 and "View 1 comment" or ("View all " .. n .. " comments"))
        if changed then self.pic:SetLook(post.look, post.author) end
        self:Show()
    end

    row.card = card
    row.pics = { card.pic }
    return card
end

---------------------------------------------------------------------------
-- Feed: For you / Guild / Following, a scrolling column of posts
---------------------------------------------------------------------------
local feed = { filter = "all", list = {} }

local function FeedList()
    if feed.filter == "guild" then return API.List("guild") end
    if feed.filter == "following" then return API.List("following") end
    return API.Feed()
end

local function BuildFeed(f)
    -- Tabs: text, the chosen one white and underlined (as Wowstagram's).
    feed.tabs = {}
    local tabW = W / 3
    for i, t in ipairs({ { "all", "For you" }, { "guild", "Guild" }, { "following", "Following" } }) do
        local key = t[1]
        local b = CreateFrame("Button", nil, f)
        b:SetSize(tabW, TABS_H)
        b:SetPoint("TOPLEFT", (i - 1) * tabW, 0)
        b.fs = Text(b, 8, C.dim, "")
        b.fs:SetPoint("CENTER")
        b.fs:SetText(t[2])
        b.under = b:CreateTexture(nil, "ARTWORK")
        b.under:SetHeight(1)
        b.under:SetPoint("BOTTOMLEFT", 8, 0)
        b.under:SetPoint("BOTTOMRIGHT", -8, 0)
        b.under:SetColorTexture(C.text[1], C.text[2], C.text[3], 1)
        b:SetScript("OnClick", function()
            feed.filter = key
            feed.scroll:Top()
            Refresh(true)
        end)
        feed.tabs[key] = b
    end
    local line = Line(f)
    line:SetPoint("TOPLEFT", 0, -TABS_H)
    line:SetPoint("TOPRIGHT", 0, -TABS_H)

    local wall = CreateFrame("Frame", nil, f)
    wall:SetPoint("TOPLEFT", 0, -(TABS_H + 2))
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

    feed.empty = Text(f, 9, C.dim)
    feed.empty:SetPoint("TOP", 0, -70)
    feed.empty:SetWidth(W - 20)
    feed.empty:SetJustifyH("CENTER")
end

local function RefreshFeed(fresh)
    local hasGuild = API.HasGuild()
    if feed.filter == "guild" and not hasGuild then feed.filter = "all" end
    feed.list = FeedList()
    for key, b in pairs(feed.tabs) do
        local on = key == feed.filter
        local usable = key ~= "guild" or hasGuild
        b:SetEnabled(usable)
        local c = on and C.text or (usable and C.dim or C.faint)
        b.fs:SetTextColor(c[1], c[2], c[3], usable and 1 or 0.5)
        b.under:SetShown(on)
    end
    if #feed.list == 0 then
        local what = feed.filter == "guild" and "No pictures from your guild yet."
            or feed.filter == "following" and "Nobody you follow has posted yet.\nTap a name to follow them."
            or "No pictures yet.\nTap + below to take your first one."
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
    comments.face = Avatar(f, 16)
    comments.face:SetPoint("TOPLEFT", 4, -4)
    local head = Text(f, 8, C.text)
    head:SetPoint("TOPLEFT", 24, -4)
    head:SetWidth(W - 24)
    head:SetWordWrap(true)
    comments.head = head

    comments.del = Flat(f, "Delete", 46, 14, "secondary", function()
        if comments.id then
            API.Delete(comments.id)
            Back()
        end
    end)
    comments.del.fs:SetTextColor(C.red[1], C.red[2], C.red[3], 1)
    comments.edit = Flat(f, "Edit in Wowstagram", 92, 14, "secondary", function()
        if comments.id then API.Open("post", comments.id) end
    end)
    comments.line = Line(f)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 24)))
    end)
    comments.scroll, comments.content = scroll, content

    local function Send(text)
        if comments.id and strtrim(text or "") ~= "" then
            API.Comment(comments.id, text)
            comments.input:SetText("")
            comments.input:ClearFocus()
            Refresh(false)
        end
    end
    comments.me = Avatar(f, 16)
    comments.me:SetPoint("BOTTOMLEFT", 4, 4)
    local input = Input(f, W - 54, 18, "Add a comment...", 200, Send)
    input:SetPoint("LEFT", comments.me, "RIGHT", 4, 0)
    comments.input = input
    local post = Flat(f, "Post", 26, 18, "link", function() Send(input:GetText()) end)
    post:SetPoint("LEFT", input, "RIGHT", 2, 0)
end

local function CommentRow(i)
    local row = comments.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, comments.content)
    row.face = Avatar(row, 14)
    row.face:SetPoint("TOPLEFT", 4, -2)
    row.fs = Text(row, 8, C.text)
    row.fs:SetPoint("TOPLEFT", 22, -2)
    row.fs:SetWidth(W - 40)
    row.fs:SetWordWrap(true)
    row.del = Glyph(row, "Close", 8, nil, C.faint)
    row.del:SetPoint("TOPRIGHT", -2, 0)
    comments.rows[i] = row
    return row
end

local function RefreshComments(fresh)
    local post = comments.id and API.Find(comments.id)
    if not post then
        if current == "comments" then Back() end
        return
    end
    comments.face:SetPlayer(post.author, post.class)
    comments.me:SetPlayer(API.Me(), select(2, UnitClass("player")))
    local cap = post.caption or ""
    local likes = API.Likes(post)
    comments.head:SetText(Bold(post.author) .. (cap ~= "" and (" " .. Plain(cap)) or "")
        .. "\n" .. Hex(C.dim) .. ns.Ago(post.t) .. (likes > 0 and ("  \194\183  " .. likes .. (likes == 1 and " like" or " likes")) or "") .. "|r")
    local y = math.max(20, (comments.head:GetStringHeight() or 20) + 6)
    local mine = API.IsMine(post)
    comments.del:SetShown(mine)
    comments.edit:SetShown(mine)
    if mine then
        comments.del:ClearAllPoints()
        comments.del:SetPoint("TOPLEFT", 24, -y)
        comments.edit:ClearAllPoints()
        comments.edit:SetPoint("LEFT", comments.del, "RIGHT", 4, 0)
        y = y + 18
    end
    comments.line:ClearAllPoints()
    comments.line:SetPoint("TOPLEFT", 0, -y)
    comments.line:SetPoint("TOPRIGHT", 0, -y)
    comments.scroll:ClearAllPoints()
    comments.scroll:SetPoint("TOPLEFT", 0, -(y + 3))
    comments.scroll:SetPoint("BOTTOMRIGHT", 0, 26)

    local list = API.Comments(post)
    local me = API.Me()
    local cy = 0
    for i, c in ipairs(list) do
        local row = CommentRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -cy)
        row:SetWidth(W)
        row.face:SetPlayer(c.author, c.class)
        row.fs:SetText(Bold(c.author) .. " " .. Plain(c.text) .. "\n" .. Hex(C.faint) .. ns.Ago(c.t) .. "|r")
        local h = math.max(18, (row.fs:GetStringHeight() or 12) + 6)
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
        row:SetPoint("TOPLEFT", 0, -4)
        row:SetSize(W, 30)
        row.face:Hide()
        row.fs:SetText(Hex(C.dim) .. "No comments yet.|r\n" .. Hex(C.faint) .. "Start the conversation.|r")
        row.del:Hide()
        row:Show()
        cy = 34
    elseif comments.rows[1] then
        comments.rows[1].face:Show()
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
local HEAD_H = 96

local function BuildPerson(f)
    local head = CreateFrame("Frame", nil, f)
    head:SetSize(W, HEAD_H)
    head.face = Avatar(head, 40)
    head.face:SetPoint("TOPLEFT", 6, -6)
    head.count = Text(head, 10, C.text, "")
    head.count:SetPoint("TOPLEFT", head.face, "TOPRIGHT", 12, -6)
    head.countLabel = Text(head, 7, C.dim)
    head.countLabel:SetPoint("TOPLEFT", head.count, "BOTTOMLEFT", 0, -1)
    head.info = Text(head, 7, C.dim)
    head.info:SetPoint("TOPLEFT", head.countLabel, "BOTTOMLEFT", 0, -3)
    head.info:SetWidth(W - 64)
    head.info:SetWordWrap(false)
    head.name = Text(head, 9, C.text, "")
    head.name:SetPoint("TOPLEFT", 6, -50)
    head.bio = Text(head, 8, C.text)
    head.bio:SetPoint("TOPLEFT", 6, -61)
    head.bio:SetWidth(W - 12)
    head.bio:SetHeight(12)
    head.bio:SetWordWrap(false)
    head.follow = Flat(head, "Follow", W - 12, 14, "primary", function()
        if person.id then
            API.Follow(person.id, not API.Following(person.id))
            Refresh(false)
        end
    end)
    head.follow:SetPoint("TOPLEFT", 6, -76)
    head.edit = Flat(head, "Edit profile", W - 12, 14, "secondary", function() API.Open("profile") end)
    head.edit:SetPoint("TOPLEFT", 6, -76)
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
                cell:SetPoint("TOPLEFT", (k - 1) * (GRID_W + GRID_GAP), 0)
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
    head.face:SetPlayer(id, prof.class)
    local n = #person.list
    head.count:SetText(tostring(n))
    head.countLabel:SetText(n == 1 and "post" or "posts")
    local info = {}
    if prof.level and prof.level > 0 then info[#info + 1] = "Level " .. prof.level end
    local race = prof.raceName
    if not race and prof.race and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
        local r = C_CreatureInfo.GetRaceInfo(prof.race)
        race = r and r.raceName
    end
    if race and race ~= "" then info[#info + 1] = race end
    if prof.guild and prof.guild ~= "" then info[#info + 1] = "<" .. Plain(prof.guild) .. ">" end
    head.info:SetText(table.concat(info, "  "))
    head.name:SetText(Name(id, prof.class))
    head.bio:SetText(prof.bio and prof.bio ~= "" and Plain(prof.bio) or "")
    local me = id == API.Me()
    head.edit:SetShown(me)
    head.follow:SetShown(not me)
    if not me then
        local on = API.Following(id)
        head.follow:SetLabel(on and "Following" or "Follow")
        head.follow:SetStyle(on and "secondary" or "primary")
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
-- Create, as Instagram does it on a phone:
--   1. Edit: the picture fills the page. Every tool of Wowstagram's Studio
--      sits on it, down the left and right edges; Next is in the top bar.
--      Drag the picture to turn it, the wheel zooms.
--   2. A tool opens a full-page list of its choices (the picture is hidden
--      meanwhile, so the 3D model can't draw through it). Pick one: the list
--      closes and the picture shows it. Pick another tool, and so on.
--   3. Next: the Share page (thumbnail, caption, Guild only, Share). Back
--      returns to the picture as you left it.
-- (A tool whose list this Wowstagram doesn't hand out yet is left off.)
---------------------------------------------------------------------------
local make = { look = nil, guild = false, stash = {}, needStart = true,
    mode = nil,      -- nil (drag turns you), "sticker" (place / drag / size stickers) or "text" (drag the text)
    placing = nil }  -- a sticker waiting for a tap on the picture
local EDIT_W, EDIT_H = W, math.floor(W * 5 / 4)  -- 181 x 226: the page is 232 high
local LEFT = {
    { key = "outfit", label = "Outfit", icon = "ToolOutfit" },
    { key = "people", label = "People", icon = "ToolPeople" },
    { key = "pose", list = "poses", field = "pose", label = "Pose", icon = "ToolPose" },
    { key = "frame", list = "framings", field = "frame", label = "Framing", icon = "ToolLens" },
    { key = "bg", list = "backgrounds", field = "bg", label = "Backdrop", icon = "ToolImage" },
    { key = "filter", list = "filters", field = "filter", label = "Filter", icon = "ToolFilter" },
}
local RIGHT = {
    { key = "motion", list = "motions", field = "motion", label = "Motion", icon = "ToolMotion" },
    { key = "overlay", list = "overlays", field = "overlay", label = "Overlay", icon = "ToolSparkle" },
    { key = "sticker", list = "stickers", label = "Stickers", icon = "ToolSticker" },
    { key = "text", list = "textStyles", label = "Text", icon = "ToolText" },
    { key = "deco", list = "decos", field = "deco", label = "Frame", icon = "ToolFrame" },
    { key = "lens", list = "lenses", field = "lens", label = "Lens", icon = "ToolLens" },
    { key = "face", list = "faces", field = "face", label = "Face", icon = "FaceCrown" },
}
local PICK_ROW = 18
local TOOL_H = 31

local function MakeRedraw()
    if make.look then
        make.pic:SetLook(make.look, API.Me())
        if make.thumb then make.thumb:SetLook(make.look, API.Me()) end
    end
end

local function AllOff() return make.look ~= nil and next(make.look.slots or {}) == nil end

-- The banner over the picture while you place or move stickers or text.
local function ShowMode()
    if not make.banner then return end
    local say
    if make.placing then say = "Tap where it goes"
    elseif make.mode == "sticker" then say = "Drag a sticker \194\183 Wheel: size \194\183 Shift: turn"
    elseif make.mode == "text" then say = "Drag the text up or down" end
    make.banner:SetShown(say ~= nil)
    make.banner.fs:SetText(say or "")
    make.hint:SetShown(say == nil)
end

local function SetMode(mode, placing)
    make.mode, make.placing = mode, placing
    ShowMode()
end

-- A round tool on the picture: dark disc, white icon, its name under it.
local function ToolButton(parentFrame, icon, label, onClick)
    local b = CreateFrame("Button", nil, parentFrame)
    b:SetSize(30, TOOL_H - 1)
    b.disc = b:CreateTexture(nil, "BACKGROUND")
    b.disc:SetSize(20, 20)
    b.disc:SetPoint("TOP", 0, 0)
    b.disc:SetTexture(ART .. "Circle")
    b.disc:SetVertexColor(0, 0, 0, 0.6)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(12, 12)
    b.icon:SetPoint("CENTER", b.disc, "CENTER")
    b.icon:SetTexture(ART .. icon)
    b.fs = Text(b, 6, C.text, "OUTLINE")
    b.fs:SetPoint("TOP", b.disc, "BOTTOM", 0, -1)
    b.fs:SetJustifyH("CENTER")
    b.fs:SetText(label)
    b:SetScript("OnEnter", function(self) self.icon:SetAlpha(0.7) end)
    b:SetScript("OnLeave", function(self) self.icon:SetAlpha(1) end)
    b:SetScript("OnClick", onClick)
    return b
end

---------------------------------------------------------------------------
-- The chooser: a full-page list over the picture
---------------------------------------------------------------------------
local picker = {}

local function ClosePicker()
    picker.input:ClearFocus()
    picker.frame:Hide()
    -- (fresh words: drag them where you want them)
    if picker.tool == "text" and not make.mode and make.look and make.look.text and (make.look.text.text or "") ~= "" then
        SetMode("text")
    end
    picker.tool = nil
    make.pic:Show()
    MakeRedraw()
end

-- rows: { { label, chosen, onPick, icon = texture, coords, color, keep = true (stay open), info = true }, ... }
-- input: nil, or { text, hint, onChange } for a text box above the list.
local function OpenPicker(title, rows, input)
    make.pic:Hide()
    picker.title:SetText(title)
    local top = 20
    picker.input:SetShown(input ~= nil)
    if input then
        picker.input:SetText(input.text or "")
        picker.input.hint:SetText(input.hint or "")
        picker.input.onChange = input.onChange
        top = 42
    end
    picker.scroll:ClearAllPoints()
    picker.scroll:SetPoint("TOPLEFT", 0, -top)
    picker.scroll:SetPoint("BOTTOMRIGHT", 0, 2)
    for i, r in ipairs(rows) do
        local b = picker.rows[i]
        if not b then
            b = CreateFrame("Button", nil, picker.content)
            b:SetSize(W - 8, PICK_ROW - 2)
            b:SetPoint("TOPLEFT", 4, -((i - 1) * PICK_ROW))
            b.box = Rounded(b, C.raised, 5)
            b.ico = b:CreateTexture(nil, "ARTWORK")
            b.ico:SetSize(12, 12)
            b.ico:SetPoint("LEFT", 5, 0)
            b.fs = Text(b, 9, C.text)
            b.check = b:CreateTexture(nil, "ARTWORK")
            b.check:SetSize(8, 8)
            b.check:SetPoint("RIGHT", -8, 0)
            b.check:SetTexture(ART .. "Circle")
            b.check:SetVertexColor(C.blue[1], C.blue[2], C.blue[3], 1)
            b:SetScript("OnEnter", function(self) if not self.info then self.box:SetColor(C.raised, 1) end end)
            b:SetScript("OnLeave", function(self) self.box:SetColor(C.raised, self.chosen and 1 or (self.info and 0 or 0.35)) end)
            picker.rows[i] = b
        end
        b.chosen, b.info = r[2], r.info
        b.fs:ClearAllPoints()
        if r.icon then
            b.ico:SetTexture(r.icon)
            if r.coords then b.ico:SetTexCoord(r.coords[1], r.coords[2], r.coords[3], r.coords[4]) else b.ico:SetTexCoord(0, 1, 0, 1) end
            local c = r.color or { 1, 1, 1 }
            b.ico:SetVertexColor(c[1], c[2], c[3], 1)
            b.ico:Show()
            b.fs:SetPoint("LEFT", 22, 0)
        else
            b.ico:Hide()
            b.fs:SetPoint("LEFT", 8, 0)
        end
        b.fs:SetText(r[1])
        local c = (r[2] or r.info) and C.text or C.dim
        if r.info then c = C.dim end
        b.fs:SetTextColor(c[1], c[2], c[3], 1)
        b.box:SetColor(C.raised, r[2] and 1 or (r.info and 0 or 0.35))
        b.check:SetShown(r[2] and true or false)
        b:SetScript("OnClick", function()
            if r.info then return end
            r[3]()
            if r.keep then MakeRedraw() else ClosePicker() end
        end)
        b:Show()
    end
    for i = #rows + 1, #picker.rows do picker.rows[i]:Hide() end
    picker.content:SetHeight(math.max(1, #rows * PICK_ROW))
    -- Open at the chosen one.
    local at = 1
    for i, r in ipairs(rows) do if r[2] then at = i end end
    local viewH = picker.scroll:GetHeight() or 180
    local max = math.max(0, #rows * PICK_ROW - viewH)
    picker.scroll:SetVerticalScroll(math.min(max, math.max(0, (at - 3) * PICK_ROW)))
    picker.frame:Show()
end

local OpenTool -- (forward: some choices open the tool again)

-- A list tool that sets one field of the look (pose, filter, motion...).
local function FieldRows(t)
    local list = make.options[t.list] or {}
    local cur = make.look[t.field]
    local rows = {}
    for i, o in ipairs(list) do
        rows[i] = { o.label, cur == o.key or (cur == nil and i == 1), function() make.look[t.field] = o.key end,
            icon = o.icon, coords = o.coords }
    end
    return rows
end

local function OutfitRows()
    local naked = AllOff() and next(make.stash)
    return {
        { naked and "Put all on" or "Take all off", false, function()
            if naked then
                for slot, sl in pairs(make.stash) do make.look.slots[slot] = sl end
                make.stash = {}
            else
                make.stash = {}
                for slot, sl in pairs(make.look.slots or {}) do make.stash[slot] = sl end
                make.look.slots = {}
            end
        end },
        { "Wear my current outfit", false, function()
            API.CurrentOutfitLook(function(lookString)
                if not make.look then return end
                make.look.slots = API.Decode(lookString).slots
                make.stash = {}
                MakeRedraw()
            end)
        end },
    }
end

local function PeopleRows()
    local rows = {}
    for _, q in ipairs(make.look.people or {}) do
        local id = q.name
        rows[#rows + 1] = { Hex(C.red) .. "Remove|r " .. API.Display(id), false, function() API.RemovePerson(make.look, id) end }
    end
    local max = (make.options.maxPeople or 4) - 1
    local full = #(make.look.people or {}) >= max
    for _, cand in ipairs(API.Candidates and API.Candidates() or {}) do
        local inIt = false
        for _, q in ipairs(make.look.people or {}) do if q.name == cand.id then inIt = true end end
        if not inIt and not full then
            local unit = cand.unit
            rows[#rows + 1] = { Hex(C.blue) .. "Add|r " .. API.Display(cand.id), false, function()
                API.AddPerson(make.look, unit, MakeRedraw)
            end }
        end
    end
    if #rows == 0 then
        rows[1] = { "Target a player, or join a group,", false, nil, info = true }
        rows[2] = { "to put them in your picture.", false, nil, info = true }
    elseif full then
        rows[#rows + 1] = { "The picture is full (" .. (max + 1) .. " people).", false, nil, info = true }
    end
    return rows
end

local function StickerRows()
    local list = make.options.stickers or {}
    local stickers = make.look.stickers or {}
    make.look.stickers = stickers
    local maxS = make.options.maxStickers or 8
    local rows = {}
    if #stickers > 0 then
        rows[#rows + 1] = { Hex(C.blue) .. "Move or resize stickers|r", false, function() SetMode("sticker") end }
        rows[#rows + 1] = { Hex(C.red) .. "Remove the last sticker|r", false, function() table.remove(stickers) end, keep = true }
        rows[#rows + 1] = { Hex(C.red) .. "Remove all stickers|r", false, function() wipe(stickers) end }
    end
    if #stickers >= maxS then
        rows[#rows + 1] = { "A picture can have " .. maxS .. " stickers.", false, nil, info = true }
        return rows
    end
    for _, o in ipairs(list) do
        -- Pick one, then tap the picture where it goes (as in Studio).
        rows[#rows + 1] = { o.label, false, function() SetMode("sticker", o.key) end,
            icon = o.icon, coords = o.coords, color = o.color }
    end
    return rows
end

-- Text: the words in a box at the top, then the style, then where.
local function TextRows()
    local t = make.look.text or { text = "", style = "bar", y = 70 }
    make.look.text = t
    local rows = {}
    for _, o in ipairs(make.options.textStyles or {}) do
        rows[#rows + 1] = { o.label, t.style == o.key, function() t.style = o.key end, keep = true }
    end
    for _, w in ipairs({ { "At the top", 15 }, { "In the middle", 50 }, { "At the bottom", 85 } }) do
        rows[#rows + 1] = { Hex(C.dim) .. "Place:|r " .. w[1], math.abs((t.y or 70) - w[2]) < 18, function() t.y = w[2] end, keep = true }
    end
    rows[#rows + 1] = { Hex(C.blue) .. "Move it on the picture|r", false, function() SetMode("text") end }
    rows[#rows + 1] = { Hex(C.red) .. "Remove the text|r", false, function() make.look.text = nil SetMode(nil) end }
    return rows, { text = t.text, hint = "Type your text...", onChange = function(s)
        t.text = s
        MakeRedraw()
    end }
end

OpenTool = function(t)
    if not make.look then return end
    if make.mode then SetMode(nil) end
    picker.tool = t.key
    local rows, input
    if t.key == "outfit" then rows = OutfitRows()
    elseif t.key == "people" then rows = PeopleRows()
    elseif t.key == "sticker" then rows = StickerRows()
    elseif t.key == "text" then rows, input = TextRows()
    else rows = FieldRows(t) end
    OpenPicker(t.label, rows, input)
    -- (lists that stay open redraw their rows after each pick)
    if t.key == "sticker" or t.key == "text" then
        for i, b in ipairs(picker.rows) do
            local onClick = b:GetScript("OnClick")
            b:SetScript("OnClick", function(self)
                onClick(self)
                if picker.frame:IsShown() then OpenTool(t) end
            end)
        end
    end
end

---------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------
local function Usable(t) return not t.list or (make.options[t.list] and #make.options[t.list] > 0) end

local function BuildCreate(f)
    make.options = API.Options()
    -- A tap on the picture while a sticker waits: it goes right there
    -- (x, y in % of the picture). True when one was placed.
    function make.Place(x, y)
        if not (make.placing and make.look) then return false end
        local stickers = make.look.stickers or {}
        make.look.stickers = stickers
        if #stickers >= (make.options.maxStickers or 8) then return false end
        table.insert(stickers, { key = make.placing, x = x, y = y, s = 22, r = 0 })
        make.pic.stickerSelected = #stickers
        make.placing = nil
        ShowMode()
        MakeRedraw()
        return true
    end
    make.pic = API.NewPicture(f, EDIT_W, EDIT_H, {
        interactive = true,
        onChange = function(look) make.look = look end, -- (turned, zoomed, a sticker or the text moved)
        -- Wowstagram's picture: with "sticker", a tap places (place) and a drag
        -- moves stickers, the wheel sizes them (Shift turns); with "text", a
        -- drag moves the text. Otherwise a drag turns you.
        mode = function() return make.mode end,
        place = function(x, y) return make.Place(x, y) end,
    })
    make.pic:SetPoint("TOP", 0, -2)
    -- Our controls go on the picture's top layer (above the 3D model).
    local over = make.pic.over or make.pic
    local layer = CreateFrame("Frame", nil, over)
    layer:SetAllPoints(make.pic)
    layer:SetFrameLevel(over:GetFrameLevel() + 3)

    local function Column(tools, side)
        local y = -3
        for _, t in ipairs(tools) do
            if (t.key ~= "people" or API.AddPerson) and Usable(t) then
                local tool = t
                local b = ToolButton(layer, t.icon, t.label, function() OpenTool(tool) end)
                b:SetPoint(side == "left" and "TOPLEFT" or "TOPRIGHT", side == "left" and 2 or -2, y)
                y = y - TOOL_H
            end
        end
    end
    Column(LEFT, "left")
    Column(RIGHT, "right")

    local hint = Text(layer, 6, C.text, "OUTLINE")
    hint:SetPoint("BOTTOM", 0, 4)
    hint:SetJustifyH("CENTER")
    hint:SetText("Drag: turn  \194\183  Wheel: zoom")
    make.hint = hint

    -- Sticker / text mode: a banner along the bottom with Done.
    make.banner = CreateFrame("Frame", nil, layer)
    make.banner:SetPoint("BOTTOMLEFT", 34, 2)
    make.banner:SetPoint("BOTTOMRIGHT", -34, 2)
    make.banner:SetHeight(28)
    Rounded(make.banner, { 0, 0, 0 }, 6):SetColor({ 0, 0, 0 }, 0.7)
    make.banner.fs = Text(make.banner, 7, C.text, "")
    make.banner.fs:SetPoint("TOP", 0, -3)
    make.banner.fs:SetWidth(EDIT_W - 76)
    make.banner.fs:SetJustifyH("CENTER")
    local doneMode = Flat(make.banner, "Done", 36, 11, "link", function() SetMode(nil) end)
    doneMode:SetPoint("BOTTOM", 0, 2)
    make.banner:Hide()
    make.wait = Text(layer, 8, C.dim)
    make.wait:SetPoint("CENTER")
    make.wait:SetText("Getting your outfit...")

    -- The chooser covers the whole page.
    picker.frame = CreateFrame("Frame", nil, f)
    picker.frame:SetAllPoints()
    picker.frame:SetFrameLevel(layer:GetFrameLevel() + 5)
    picker.frame:EnableMouse(true)
    Fill(picker.frame, C.bg, "BACKGROUND")
    local close = Glyph(picker.frame, "Close", 9, ClosePicker)
    close:SetPoint("TOPLEFT", 2, -2)
    local done = Flat(picker.frame, "Done", 34, 14, "link", ClosePicker)
    done:SetPoint("TOPRIGHT", -2, -3)
    picker.title = Text(picker.frame, 10, C.text, "")
    picker.title:SetPoint("TOP", 0, -5)
    picker.title:SetJustifyH("CENTER")
    picker.input = Input(picker.frame, W - 8, 18, "", make.options.maxText or 60)
    picker.input:SetPoint("TOPLEFT", 4, -20)
    picker.input:HookScript("OnTextChanged", function(self, user)
        if user and self.onChange then self.onChange(self:GetText() or "") end
    end)
    local sc = CreateFrame("ScrollFrame", nil, picker.frame)
    local content = CreateFrame("Frame", nil, sc)
    content:SetSize(W, 1)
    sc:SetScrollChild(content)
    sc:EnableMouseWheel(true)
    sc:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * PICK_ROW * 2)))
    end)
    picker.scroll, picker.content, picker.rows = sc, content, {}
    picker.frame:Hide()
end

-- Share: a thumbnail, the caption, Guild only, Share.
local function BuildShare(f)
    make.thumb = API.NewPicture(f, 60, 75, {})
    make.thumb:SetPoint("TOPLEFT", 4, -6)
    make.caption = CreateFrame("EditBox", nil, f)
    make.caption:SetPoint("TOPLEFT", make.thumb, "TOPRIGHT", 6, 0)
    make.caption:SetSize(W - 74, 75)
    make.caption:SetMultiLine(true)
    make.caption:SetAutoFocus(false)
    make.caption:SetFont("Fonts\\FRIZQT__.TTF", 8, "")
    make.caption:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    make.caption:SetTextInsets(5, 5, 5, 5)
    make.caption:SetMaxLetters(200)
    Rounded(make.caption, C.raised, 6)
    local hint = Text(make.caption, 8, C.faint)
    hint:SetPoint("TOPLEFT", 5, -5)
    hint:SetText("Write a caption...")
    make.caption:SetScript("OnTextChanged", function(self) hint:SetShown((self:GetText() or "") == "") end)
    make.caption:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local line = Line(f)
    line:SetPoint("TOPLEFT", 0, -88)
    line:SetPoint("TOPRIGHT", 0, -88)

    make.guildSw = CreateFrame("Button", nil, f)
    make.guildSw:SetSize(W - 8, 18)
    make.guildSw:SetPoint("TOPLEFT", 4, -94)
    make.guildSw.fs = Text(make.guildSw, 9, C.text)
    make.guildSw.fs:SetPoint("LEFT")
    make.guildSw.fs:SetText("Guild only")
    make.guildSw.track = make.guildSw:CreateTexture(nil, "BACKGROUND")
    make.guildSw.track:SetSize(24, 13)
    make.guildSw.track:SetPoint("RIGHT")
    make.guildSw.track:SetTexture(ART .. "Pill")
    make.guildSw.knob = make.guildSw:CreateTexture(nil, "ARTWORK")
    make.guildSw.knob:SetSize(11, 11)
    make.guildSw.knob:SetTexture(ART .. "Circle")
    function make.guildSw:Set(on, usable)
        self:SetEnabled(usable)
        self:SetAlpha(usable and 1 or 0.4)
        local c = on and C.blue or C.raised
        self.track:SetVertexColor(c[1], c[2], c[3], 1)
        self.knob:ClearAllPoints()
        self.knob:SetPoint(on and "RIGHT" or "LEFT", self.track, on and "RIGHT" or "LEFT", on and -1 or 1, 0)
    end
    make.guildSw:SetScript("OnClick", function()
        make.guild = not make.guild
        make.guildSw:Set(make.guild, API.HasGuild())
    end)
    local gnote = Text(f, 7, C.dim)
    gnote:SetPoint("TOPLEFT", 4, -114)
    gnote:SetWidth(W - 8)
    gnote:SetText("Only your guildmates see it.")

    make.post = Flat(f, "Share", W - 8, 20, "primary", function()
        if not make.look then return end
        local id = API.Post(API.Encode(make.look), make.caption:GetText() or "", (make.guild and API.HasGuild()) and "guild" or nil)
        if id then
            make.caption:SetText("")
            make.caption:ClearFocus()
            make.needStart = true
            stack = {}
            feed.filter = (make.guild and API.HasGuild()) and "guild" or "all"
            Show("feed", false)
            feed.scroll:Top()
        end
    end)
    make.post:SetPoint("TOPLEFT", 4, -132)
end

-- Create starts fresh when you come in with + (as Wowstagram's does): you,
-- now, as you are. Coming back from Share keeps what you did.
local function StartCreate()
    make.look, make.guild, make.stash = nil, false, {}
    SetMode(nil)
    make.caption:SetText("")
    make.wait:Show()
    picker.frame:Hide()
    make.pic:Show()
    API.CurrentOutfitLook(function(lookString)
        if current ~= "create" then return end
        make.look = API.Decode(lookString)
        make.look.stickers = make.look.stickers or {}
        make.look.people = make.look.people or {}
        make.wait:Hide()
        MakeRedraw()
        Refresh(false)
    end)
end

local function RefreshCreate(fresh)
    if make.needStart then
        make.needStart = false
        StartCreate()
    end
end

local function RefreshShare(fresh)
    if fresh then MakeRedraw() end
    make.guildSw:Set(make.guild and API.HasGuild(), API.HasGuild())
end

---------------------------------------------------------------------------
-- The app
---------------------------------------------------------------------------
local TITLES = { post = "Post", comments = "Comments", create = "New post", share = "Share" }

local function RefreshNav()
    if not navBtns then return end
    navBtns.home:SetIcon(current == "feed" and "HomeFill" or "Home")
    navBtns.create:SetIcon("Plus", (current == "create" or current == "share") and C.text or C.dim)
    local mine = current == "person" and person.id == API.Me()
    navBtns.me.icon:SetAlpha(mine and 1 or 0.6)
end

local function RawRefresh(fresh)
    if not built or not visible or broken then return end
    TopBar(current == "person" and API.Display(person.id) or TITLES[current])
    RefreshNav()
    -- Next (to Share) lives in the top bar while you edit, as on Instagram.
    nextBtn:SetShown(current == "create")
    nextBtn:SetUsable(make.look ~= nil)
    if current == "feed" then RefreshFeed(fresh)
    elseif current == "post" then RefreshPost(fresh)
    elseif current == "comments" then RefreshComments(fresh)
    elseif current == "person" then RefreshPerson(fresh)
    elseif current == "create" then RefreshCreate(fresh)
    elseif current == "share" then RefreshShare(fresh) end
end

Refresh = function(fresh)
    local ok, err = pcall(RawRefresh, fresh)
    if not ok then Fail(err) end
end

-- The error page: over the whole app, calm, with what went wrong.
local brokenFrame
ShowBroken = function()
    if not parent then return end
    if not brokenFrame then
        brokenFrame = CreateFrame("Frame", nil, parent)
        brokenFrame:SetAllPoints()
        brokenFrame:SetFrameLevel(parent:GetFrameLevel() + 50)
        brokenFrame:EnableMouse(true)
        Fill(brokenFrame, C.bg, "BACKGROUND")
        local logo = Text(brokenFrame, 14, C.text, "", LOGO_FONT)
        logo:SetPoint("TOP", 0, -30)
        logo:SetText("Wowstagram")
        brokenFrame.fs = Text(brokenFrame, 8, C.dim)
        brokenFrame.fs:SetPoint("TOP", 0, -60)
        brokenFrame.fs:SetWidth(W - 16)
        brokenFrame.fs:SetJustifyH("CENTER")
    end
    for _, page in pairs(pages) do page:Hide() end
    brokenFrame.fs:SetText("|cffffffffWowstagram isn't working right now.|r\n\nThe rest of your phone is fine. "
        .. "A /reload may help, or open Wowstagram with /wgram.\n\n" .. Hex(C.faint) .. (broken or ""):sub(1, 200) .. "|r")
    brokenFrame:Show()
end

local function Build()
    built = true
    Fill(parent, C.bg, "BACKGROUND")

    -- Top: the logo (feed) or back + title (inside)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(TOP_H)
    logoFs = Text(bar, 14, C.text, "", LOGO_FONT)
    logoFs:SetPoint("LEFT", 6, -1)
    logoFs:SetText("Wowstagram")
    titleFs = Text(bar, 10, C.text, "")
    titleFs:SetPoint("CENTER")
    titleFs:SetJustifyH("CENTER")
    backBtn = Glyph(bar, "ChevronLeft", 11, Back)
    backBtn:SetPoint("LEFT", 2, 0)
    nextBtn = Flat(bar, "Next", 34, 14, "link", function()
        if make.look then Show("share", true) end
    end)
    nextBtn:SetPoint("RIGHT", -2, 0)
    nextBtn:Hide()
    local topLine = Line(bar)
    topLine:SetPoint("BOTTOMLEFT")
    topLine:SetPoint("BOTTOMRIGHT")

    -- Bottom: Home, New, Profile (as on Instagram's phone app)
    local nav = CreateFrame("Frame", nil, parent)
    nav:SetPoint("BOTTOMLEFT")
    nav:SetPoint("BOTTOMRIGHT")
    nav:SetHeight(NAV_H)
    Fill(nav, C.bg, "BACKGROUND")
    local navLine = Line(nav)
    navLine:SetPoint("TOPLEFT")
    navLine:SetPoint("TOPRIGHT")
    navBtns = {}
    navBtns.home = Glyph(nav, "HomeFill", 13, function()
        stack = {}
        if current == "feed" then feed.scroll:Top() else Show("feed", false) end
    end)
    navBtns.home:SetPoint("CENTER", nav, "LEFT", W / 6 + 4, 0)
    navBtns.create = Glyph(nav, "Plus", 13, function()
        -- (+ always starts a new picture)
        make.needStart = true
        if current == "create" then Refresh(true) else Show("create", true) end
    end)
    navBtns.create:SetPoint("CENTER", nav, "CENTER", 0, 0)
    navBtns.me = Avatar(nav, 14)
    navBtns.me.icon = navBtns.me.class
    navBtns.me:SetPoint("CENTER", nav, "RIGHT", -(W / 6 + 4), 0)
    navBtns.me:SetScript("OnClick", function() OpenPerson(API.Me()) end)

    local function Page(key, builder)
        local f = CreateFrame("Frame", nil, parent)
        f:SetPoint("TOPLEFT", 0, -TOP_H)
        f:SetPoint("BOTTOMRIGHT", 0, NAV_H)
        f:Hide()
        pages[key] = f
        builder(f)
    end
    Page("feed", BuildFeed)
    Page("post", BuildPost)
    Page("comments", BuildComments)
    Page("person", BuildPerson)
    Page("create", BuildCreate)
    Page("share", BuildShare)

    -- Wowstagram's data changed (network, or its own window): redraw.
    API.OnChange(function() Refresh(false) end)
    -- The phone's scale changed: pictures are drawn again at the new size.
    if HearthPhoneFrame and hooksecurefunc then
        hooksecurefunc(HearthPhoneFrame, "SetScale", function() if visible then API.RefreshPictures() end end)
    end
end

function App:Init(parentFrame)
    parent = parentFrame
    if App.Available() then API = Guard(WowstagramAPI) end
end

function App:OnShow()
    if not API then return end
    visible = true
    if broken then return ShowBroken() end
    local ok, err = pcall(function()
        if not built then Build() end
        stack = {}
        current = "feed"
        for key, frame in pairs(pages) do frame:SetShown(key == "feed") end
        navBtns.me:SetPlayer(API.Me(), select(2, UnitClass("player")))
    end)
    if not ok then return Fail(err) end
    Refresh(true)
end

function App:OnHide()
    visible = false
end

-- (for the tests)
App._test = {
    broken = function() return broken end,
    OpenCreate = function() make.needStart = true if current ~= "create" then Show("create", true) end end,
    Share = function() local f = make.post:GetScript("OnClick") if f then f(make.post) end end, shareUsable = function() return make.look ~= nil end,
    Pick = function(toolKey, n)
        for _, list in ipairs({ LEFT, RIGHT }) do
            for _, t in ipairs(list) do if t.key == toolKey then OpenTool(t) end end
        end
        local row = picker.rows[n]
        local f = row and row:GetScript("OnClick")
        if f then f(row) end
    end,
    look = function() return make.look end,
    mode = function() return make.mode, make.placing end,
    Place = function(x, y) return make.Place(x, y) end,
    pickerShown = function() return picker.frame:IsShown() end,
    picShown = function() return make.pic:IsShown() end,
    SetCaption = function(t) make.caption:SetText(t) end,
    feedRows = function()
        local n = 0
        for _, row in ipairs(feed.scroll and feed.scroll.rows or {}) do
            if row:IsShown() and row.card and row.card.post then n = n + 1 end
        end
        return n
    end,
    feedView = function() return feed.scroll and feed.scroll.view end,
}
