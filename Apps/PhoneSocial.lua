-- PhoneSocial - Profile/Feed social app for HearthPhone
-- Twitter/Reddit-style: profiles, posts, comments, likes, feed.
-- The screens only draw: posts, the network and the rules live in
-- Core\Social.lua (ns.Social), shared with Wowstagram's way of doing it.
local _, ns = ...

PhoneSocialApp = {}

local S = ns.Social

local parent
local visible = false

-- Sub-pages: "feed", "profile", "post_detail", "new_post", "user_profile"
local currentView = "feed"
local viewStack = {}  -- for back navigation

-- Currently viewed data
local selectedPostId = nil
local viewedUser = nil  -- author id for user_profile view
local editingPostId = nil  -- set when editing a post (reuses new_post view)
local feedScope = "realm"  -- "realm" or "guild"
local postToGuild = false  -- New Post: guild only

-- UI refs
local titleBar, backBtn, titleText
local feedFrame, profileFrame, postDetailFrame, newPostFrame, userProfileFrame
local feedScrollContent, feedRows, feedTabs, feedEmptyFs
local profileBio, profilePostRows
local detailRows
local newPostInput

local function Name(id, class)
    return ns.ColorName(id, class)
end

local FormatTime = ns.Ago

local function CommentCount(post)
    local n = #S.Comments(post)
    local likes = S.Likes(post)
    local parts = {}
    if n > 0 then parts[#parts + 1] = n .. " comment" .. (n > 1 and "s" or "") end
    if likes > 0 then parts[#parts + 1] = likes .. " like" .. (likes > 1 and "s" or "") end
    return table.concat(parts, "  ")
end

---------------------------------------------------------------------------
-- Emoji System: shortcodes → WoW inline textures
---------------------------------------------------------------------------
local EMOJI_SIZE = 14
local EMOJIS = {
    -- Faces / expressions
    { code = ":happy:",   icon = "Interface\\Icons\\INV_Valentinescandy",               label = "Happy" },
    { code = ":sad:",     icon = "Interface\\Icons\\Spell_Shadow_Possession",            label = "Sad" },
    { code = ":angry:",   icon = "Interface\\Icons\\Ability_Warrior_InnerRage",          label = "Angry" },
    { code = ":love:",    icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",        label = "Love" },
    { code = ":lol:",     icon = "Interface\\Icons\\INV_Misc_Note_06",                  label = "LOL" },
    { code = ":cool:",    icon = "Interface\\Icons\\INV_Helm_Goggles_01",               label = "Cool" },
    { code = ":think:",   icon = "Interface\\Icons\\Spell_Shadow_Brainwash",            label = "Think" },
    { code = ":sleep:",   icon = "Interface\\Icons\\Spell_Nature_Sleep",                label = "Sleep" },
    { code = ":cry:",     icon = "Interface\\Icons\\Ability_Druid_Cower",               label = "Cry" },
    -- Reactions
    { code = ":thumbsup:",icon = "Interface\\Icons\\Achievement_PVP_A_01",              label = "Thumbs Up" },
    { code = ":star:",    icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",          label = "Star" },
    { code = ":fire:",    icon = "Interface\\Icons\\Spell_Fire_Immolation",             label = "Fire" },
    { code = ":skull:",   icon = "Interface\\Icons\\Spell_Shadow_DeathCoil",            label = "Skull" },
    { code = ":heart:",   icon = "Interface\\Icons\\INV_ValentinesCandy",               label = "Heart" },
    { code = ":gem:",     icon = "Interface\\Icons\\INV_Misc_Gem_Diamond_02",           label = "Gem" },
    -- WoW themed
    { code = ":sword:",   icon = "Interface\\Icons\\INV_Sword_04",                      label = "Sword" },
    { code = ":shield:",  icon = "Interface\\Icons\\INV_Shield_09",                     label = "Shield" },
    { code = ":potion:",  icon = "Interface\\Icons\\INV_Potion_54",                     label = "Potion" },
    { code = ":gold:",    icon = "Interface\\Icons\\INV_Misc_Coin_01",                  label = "Gold" },
    { code = ":beer:",    icon = "Interface\\Icons\\INV_Drink_04",                      label = "Beer" },
    { code = ":food:",    icon = "Interface\\Icons\\INV_Misc_Food_14",                  label = "Food" },
    { code = ":mount:",   icon = "Interface\\Icons\\Ability_Mount_RidingHorse",         label = "Mount" },
    { code = ":music:",   icon = "Interface\\Icons\\INV_Misc_Drum_01",                  label = "Music" },
    -- Raid markers
    { code = ":rstar:",   icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",   label = "Raid Star" },
    { code = ":rcircle:", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2",   label = "Raid Circle" },
    { code = ":rdiamond:",icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3",   label = "Raid Diamond" },
    { code = ":rtriangle:",icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_4",  label = "Raid Triangle" },
    { code = ":rmoon:",   icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_5",   label = "Raid Moon" },
    { code = ":rsquare:", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_6",   label = "Raid Square" },
    { code = ":rcross:",  icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7",   label = "Raid Cross" },
    { code = ":rskull:",  icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",   label = "Raid Skull" },
}

-- Build a fast lookup from code → icon path
local EMOJI_LOOKUP = {}
for _, e in ipairs(EMOJIS) do
    EMOJI_LOOKUP[e.code] = e.icon
end

-- Replace :shortcodes: with inline textures for display
local function ReplaceEmojis(text)
    if not text then return "" end
    -- Replace emoji shortcodes
    text = text:gsub("(:[%w_]+:)", function(match)
        local icon = EMOJI_LOOKUP[match]
        if icon then
            return "|T" .. icon .. ":" .. EMOJI_SIZE .. "|t"
        end
        return match
    end)
    -- Highlight @mentions in blue (each written form once)
    local done = {}
    for _, m in ipairs(S.Mentions(text)) do
        if not done[m.at] then
            done[m.at] = true
            local pattern = m.at:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
            text = text:gsub(pattern, "|cff40c0ff" .. m.at .. "|r")
        end
    end
    return text
end

-- Reusable emoji module: creates a button that opens a picker for any EditBox
local emojiPickerFrame = nil

local function ShowEmojiPicker(anchorFrame, targetEditBox)
    if emojiPickerFrame then
        emojiPickerFrame:Hide()
        emojiPickerFrame = nil
        return
    end

    local COLS = 8
    local BTN_SIZE = 20
    local PAD = 2
    local rows = math.ceil(#EMOJIS / COLS)
    local width = COLS * (BTN_SIZE + PAD) + PAD
    local height = rows * (BTN_SIZE + PAD) + PAD

    local picker = CreateFrame("Frame", nil, anchorFrame, "BackdropTemplate")
    picker:SetSize(width, height)
    picker:SetPoint("TOPLEFT", anchorFrame, "BOTTOMLEFT", 0, -2)
    picker:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    picker:SetBackdropColor(0.1, 0.1, 0.14, 0.95)
    picker:SetBackdropBorderColor(0.4, 0.4, 0.5, 0.8)
    picker:SetFrameStrata("DIALOG")

    for idx, emoji in ipairs(EMOJIS) do
        local col = (idx - 1) % COLS
        local row = math.floor((idx - 1) / COLS)
        local btn = CreateFrame("Button", nil, picker)
        btn:SetSize(BTN_SIZE, BTN_SIZE)
        btn:SetPoint("TOPLEFT", PAD + col * (BTN_SIZE + PAD), -(PAD + row * (BTN_SIZE + PAD)))

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture(emoji.icon)

        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(emoji.label .. "  " .. emoji.code, 1, 1, 1)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        btn:SetScript("OnClick", function()
            targetEditBox:Insert(emoji.code)
            targetEditBox:SetFocus()
            picker:Hide()
            emojiPickerFrame = nil
        end)
    end

    emojiPickerFrame = picker
end

-- Creates a small emoji button that can be placed anywhere.
-- Returns the button frame so the caller can position it.
local function CreateEmojiButton(parentFrame, targetEditBox, size)
    size = size or 18
    local btn = CreateFrame("Button", nil, parentFrame)
    btn:SetSize(size, size)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetVertexColor(0.3, 0.3, 0.4, 0.9)
    local ico = btn:CreateTexture(nil, "ARTWORK")
    ico:SetSize(size - 4, size - 4)
    ico:SetPoint("CENTER")
    ico:SetTexture("Interface\\Icons\\Spell_Holy_PrayerOfHealing")
    btn:SetScript("OnClick", function()
        ShowEmojiPicker(btn, targetEditBox)
    end)
    return btn
end

---------------------------------------------------------------------------
-- UI Helpers
---------------------------------------------------------------------------
local function CreateSeparator(parentFrame, offsetY)
    local sep = parentFrame:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 4, offsetY)
    sep:SetPoint("TOPRIGHT", -4, offsetY)
    sep:SetTexture("Interface\\Buttons\\WHITE8x8")
    sep:SetVertexColor(0.25, 0.25, 0.30, 0.5)
    return sep
end

local function MakeScrollFrame(parentFrame)
    local scroll = CreateFrame("ScrollFrame", nil, parentFrame)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetVerticalScroll()
        local maxS = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(maxS, math.max(0, cur - delta * 25)))
    end)
    return scroll, content
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
local function ShowView(view, skipPush)
    if not skipPush and currentView ~= view then
        table.insert(viewStack, currentView)
    end
    currentView = view

    if feedFrame then feedFrame:SetShown(view == "feed") end
    if profileFrame then profileFrame:SetShown(view == "profile") end
    if postDetailFrame then postDetailFrame:SetShown(view == "post_detail") end
    if newPostFrame then newPostFrame:SetShown(view == "new_post") end
    if userProfileFrame then userProfileFrame:SetShown(view == "user_profile") end

    backBtn:SetShown(view ~= "feed")

    if view == "feed" then
        titleText:SetText(feedScope == "guild" and "|cff44dd66Guild Feed|r" or "|cff4488ffRealm Feed|r")
    elseif view == "profile" then
        titleText:SetText("|cff44cc88My Profile|r")
    elseif view == "post_detail" then
        titleText:SetText("|cffccccccPost|r")
    elseif view == "new_post" then
        titleText:SetText(editingPostId and "|cffeeee44Edit Post|r" or "|cffeeee44New Post|r")
    elseif view == "user_profile" then
        titleText:SetText("|cff4488ff" .. ns.Display(viewedUser) .. "|r")
    end
end

-- Open a post / a person's profile from anywhere
local function OpenPost(id)
    selectedPostId = id
    ShowView("post_detail")
    PhoneSocialApp:RefreshPostDetail(true)
end

local function OpenUser(id)
    if id == ns.Me() then
        ShowView("profile")
        PhoneSocialApp:RefreshProfile()
        return
    end
    viewedUser = id
    S.AskProfile(id)
    ShowView("user_profile")
    PhoneSocialApp:RefreshUserProfile()
end

local GoBack  -- forward declaration

GoBack = function()
    if #viewStack > 0 then
        local prev = table.remove(viewStack)
        ShowView(prev, true)  -- skipPush
        -- Refresh the view we're going back to
        if prev == "feed" then PhoneSocialApp:RefreshFeed() end
        if prev == "post_detail" then PhoneSocialApp:RefreshPostDetail() end
        if prev == "profile" then PhoneSocialApp:RefreshProfile() end
        if prev == "user_profile" then PhoneSocialApp:RefreshUserProfile() end
    else
        ShowView("feed", true)
        PhoneSocialApp:RefreshFeed()
    end
end

-- Navigate to edit a post (reuses new_post view in edit mode)
local function StartEditPost(id)
    editingPostId = id
    ShowView("new_post")
    PhoneSocialApp:RefreshNewPost()
end

-- Delete a post and refresh current view
local function StartDeletePost(id)
    S.Delete(id)
    if currentView == "post_detail" then
        GoBack()
    elseif currentView == "feed" then
        PhoneSocialApp:RefreshFeed()
    elseif currentView == "profile" then
        PhoneSocialApp:RefreshProfile()
    elseif currentView == "user_profile" then
        PhoneSocialApp:RefreshUserProfile()
    end
end

---------------------------------------------------------------------------
-- Feed View
---------------------------------------------------------------------------
local ROW_HEIGHT = 46
local MAX_ROWS = 40

local function BuildFeed(parentFrame)
    local topBar = CreateFrame("Frame", nil, parentFrame)
    topBar:SetHeight(22)
    topBar:SetPoint("TOPLEFT", 0, 0)
    topBar:SetPoint("TOPRIGHT", 0, 0)

    -- Feed tabs: Realm / Guild (Guild greyed out when not in a guild)
    local function MakeFeedTab(label, scope, anchorTo)
        local btn = CreateFrame("Button", nil, topBar)
        btn:SetSize(40, 18)
        if anchorTo then
            btn:SetPoint("LEFT", anchorTo, "RIGHT", 3, 0)
        else
            btn:SetPoint("LEFT", 4, 0)
        end
        btn.bg = btn:CreateTexture(nil, "BACKGROUND")
        btn.bg:SetAllPoints()
        btn.bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        btn.txt = btn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        btn.txt:SetPoint("CENTER")
        local f = btn.txt:GetFont()
        if f then btn.txt:SetFont(f, 9, "OUTLINE") end
        btn.txt:SetText(label)
        btn:SetScript("OnClick", function()
            feedScope = scope
            viewStack = {}
            ShowView("feed", true)
            PhoneSocialApp:RefreshFeed()
        end)
        return btn
    end
    feedTabs = {}
    feedTabs.realm = MakeFeedTab("Realm", "realm")
    feedTabs.guild = MakeFeedTab("Guild", "guild", feedTabs.realm)

    local profileTabBtn = CreateFrame("Button", nil, topBar)
    profileTabBtn:SetSize(42, 18)
    profileTabBtn:SetPoint("LEFT", feedTabs.guild, "RIGHT", 3, 0)
    local profileTabBg = profileTabBtn:CreateTexture(nil, "BACKGROUND")
    profileTabBg:SetAllPoints()
    profileTabBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    profileTabBg:SetVertexColor(0.2, 0.5, 0.35, 0.8)
    local profileTabTxt = profileTabBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    profileTabTxt:SetPoint("CENTER")
    local ptf = profileTabTxt:GetFont()
    if ptf then profileTabTxt:SetFont(ptf, 9, "OUTLINE") end
    profileTabTxt:SetText("Profile")
    profileTabBtn:SetScript("OnClick", function()
        viewStack = {}
        ShowView("profile", true)
        PhoneSocialApp:RefreshProfile()
    end)

    -- New Post button
    local newBtn = CreateFrame("Button", nil, topBar)
    newBtn:SetSize(14, 14)
    newBtn:SetPoint("RIGHT", -2, 0)
    local newBg = newBtn:CreateTexture(nil, "BACKGROUND")
    newBg:SetAllPoints()
    newBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    newBg:SetVertexColor(0.3, 0.5, 0.8, 0.9)
    local newTxt = newBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    newTxt:SetPoint("CENTER", 0, 1)
    local nf = newTxt:GetFont()
    if nf then newTxt:SetFont(nf, 10, "OUTLINE") end
    newTxt:SetText("+")
    newBtn:SetScript("OnClick", function()
        editingPostId = nil
        postToGuild = feedScope == "guild" and S.HasGuild()
        ShowView("new_post")
        PhoneSocialApp:RefreshNewPost()
    end)

    CreateSeparator(parentFrame, -22)

    -- Scroll area
    local scrollContainer = CreateFrame("Frame", nil, parentFrame)
    scrollContainer:SetPoint("TOPLEFT", 0, -24)
    scrollContainer:SetPoint("BOTTOMRIGHT", 0, 0)

    local scroll, content = MakeScrollFrame(scrollContainer)
    feedScrollContent = content

    feedEmptyFs = scrollContainer:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    feedEmptyFs:SetPoint("TOPLEFT", 8, -16)
    feedEmptyFs:SetPoint("RIGHT", -8, 0)
    feedEmptyFs:SetJustifyH("CENTER")
    feedEmptyFs:SetTextColor(0.5, 0.52, 0.58, 1)
    feedEmptyFs:Hide()

    feedRows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, -((i - 1) * ROW_HEIGHT))
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.12, 0.12, 0.16, (i % 2 == 0) and 0.4 or 0.2)

        local authorFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        authorFs:SetPoint("TOPLEFT", 4, -3)
        local af = authorFs:GetFont()
        if af then authorFs:SetFont(af, 9, "OUTLINE") end
        row.authorFs = authorFs

        local timeFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        timeFs:SetPoint("TOPRIGHT", -4, -3)
        local tf = timeFs:GetFont()
        if tf then timeFs:SetFont(tf, 8, "OUTLINE") end
        timeFs:SetTextColor(0.5, 0.5, 0.5, 1)
        row.timeFs = timeFs

        local textFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        textFs:SetPoint("TOPLEFT", 4, -14)
        textFs:SetPoint("RIGHT", -4, 0)
        textFs:SetJustifyH("LEFT")
        textFs:SetWordWrap(true)
        textFs:SetMaxLines(2)
        local txf = textFs:GetFont()
        if txf then textFs:SetFont(txf, 9, "") end
        textFs:SetTextColor(0.85, 0.85, 0.85, 1)
        row.textFs = textFs

        local commentFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        commentFs:SetPoint("BOTTOMLEFT", 4, 3)
        local cf = commentFs:GetFont()
        if cf then commentFs:SetFont(cf, 8, "OUTLINE") end
        commentFs:SetTextColor(0.5, 0.6, 0.8, 1)
        row.commentFs = commentFs

        -- Edit/Delete buttons (own posts only, wired in RefreshFeed)
        local editPBtn = CreateFrame("Button", nil, row)
        editPBtn:SetSize(28, 14)
        editPBtn:SetPoint("BOTTOMRIGHT", -34, 3)
        local epBg = editPBtn:CreateTexture(nil, "BACKGROUND")
        epBg:SetAllPoints()
        epBg:SetColorTexture(0.3, 0.4, 0.55, 0.5)
        local epFs = editPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        epFs:SetPoint("CENTER")
        local epf = epFs:GetFont()
        if epf then epFs:SetFont(epf, 8, "OUTLINE") end
        epFs:SetText("|cff88aaccEdit|r")
        editPBtn:Hide()
        row.editPostBtn = editPBtn

        local delPBtn = CreateFrame("Button", nil, row)
        delPBtn:SetSize(26, 14)
        delPBtn:SetPoint("BOTTOMRIGHT", -4, 3)
        local dpBg = delPBtn:CreateTexture(nil, "BACKGROUND")
        dpBg:SetAllPoints()
        dpBg:SetColorTexture(0.55, 0.2, 0.2, 0.5)
        local dpFs = delPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        dpFs:SetPoint("CENTER")
        local dpf = dpFs:GetFont()
        if dpf then dpFs:SetFont(dpf, 8, "OUTLINE") end
        dpFs:SetText("|cffcc4444Del.|r")
        delPBtn:Hide()
        row.delPostBtn = delPBtn

        row:SetScript("OnClick", function()
            if row.postId then
                OpenPost(row.postId)
            end
        end)

        row:Hide()
        feedRows[i] = row
    end
end

local function UpdateFeedTabs()
    if not feedTabs then return end
    local inGuild = S.HasGuild()
    if feedScope == "guild" and not inGuild then feedScope = "realm" end
    feedTabs.guild:SetEnabled(inGuild)
    for scope, btn in pairs(feedTabs) do
        if scope == "guild" and not inGuild then
            btn.bg:SetVertexColor(0.18, 0.18, 0.2, 0.6)
            btn.txt:SetTextColor(0.4, 0.4, 0.42)
        elseif scope == feedScope and scope == "guild" then
            btn.bg:SetVertexColor(0.2, 0.5, 0.3, 0.9)
            btn.txt:SetTextColor(1, 1, 1)
        elseif scope == feedScope then
            btn.bg:SetVertexColor(0.2, 0.35, 0.6, 0.9)
            btn.txt:SetTextColor(1, 1, 1)
        else
            btn.bg:SetVertexColor(0.2, 0.22, 0.28, 0.6)
            btn.txt:SetTextColor(0.65, 0.67, 0.72)
        end
    end
end

-- Fill post rows (feed, profiles) from a list of posts.
local function FillPostRows(rows, posts, scrollContent, rowH, showAuthor)
    local contentWidth = scrollContent:GetParent():GetWidth() - 12
    if contentWidth < 20 then contentWidth = 120 end
    scrollContent:SetWidth(contentWidth)

    for i = 1, MAX_ROWS do
        local row = rows[i]
        local post = posts[i]
        if post then
            row:SetWidth(contentWidth)
            if showAuthor then
                local tag = post.share == "guild" and " |cff44dd66(guild)|r" or ""
                row.authorFs:SetText(Name(post.author, post.class) .. tag)
            end
            row.timeFs:SetText(FormatTime(post.t))
            row.textFs:SetText(ReplaceEmojis(post.text))
            row.commentFs:SetText(CommentCount(post))
            row.postId = post.id
            row:Show()

            if S.IsMine(post) then
                row.editPostBtn:Show()
                row.delPostBtn:Show()
                local id = post.id
                row.editPostBtn:SetScript("OnClick", function() StartEditPost(id) end)
                row.delPostBtn:SetScript("OnClick", function() StartDeletePost(id) end)
            else
                row.editPostBtn:Hide()
                row.delPostBtn:Hide()
            end
        else
            row.postId = nil
            row:Hide()
        end
    end

    scrollContent:SetHeight(math.max(1, math.min(#posts, MAX_ROWS) * rowH))
end

function PhoneSocialApp:RefreshFeed()
    UpdateFeedTabs()
    if currentView == "feed" then ShowView("feed", true) end  -- (the title follows the feed)
    local posts = S.List(feedScope == "guild" and "guild" or "all")
    if #posts == 0 then
        feedEmptyFs:SetText(feedScope == "guild"
            and "No guild posts yet.\nGuildmates with HearthPhone see them, on any realm."
            or "No posts yet.\nPosts here reach HearthPhone users on your realm.")
        feedEmptyFs:Show()
    else
        feedEmptyFs:Hide()
    end
    FillPostRows(feedRows, posts, feedScrollContent, ROW_HEIGHT, true)
end

---------------------------------------------------------------------------
-- Profile View
---------------------------------------------------------------------------
local function BuildProfile(parentFrame)
    -- Character info header
    local infoFrame = CreateFrame("Frame", nil, parentFrame)
    infoFrame:SetHeight(124)
    infoFrame:SetPoint("TOPLEFT", 0, 0)
    infoFrame:SetPoint("TOPRIGHT", 0, 0)

    local nameFs = infoFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    nameFs:SetPoint("TOPLEFT", 6, -6)
    local nf = nameFs:GetFont()
    if nf then nameFs:SetFont(nf, 12, "OUTLINE") end
    infoFrame.nameFs = nameFs

    local infoFs = infoFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    infoFs:SetPoint("TOPLEFT", 6, -24)
    local inf = infoFs:GetFont()
    if inf then infoFs:SetFont(inf, 10, "OUTLINE") end
    infoFs:SetTextColor(0.7, 0.7, 0.7, 1)
    infoFrame.infoFs = infoFs

    local guildFs = infoFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    guildFs:SetPoint("TOPLEFT", 6, -38)
    local gf = guildFs:GetFont()
    if gf then guildFs:SetFont(gf, 9, "OUTLINE") end
    guildFs:SetTextColor(0.5, 0.8, 0.5, 1)
    infoFrame.guildFs = guildFs

    -- Bio section
    local bioLabel = infoFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bioLabel:SetPoint("TOPLEFT", 6, -56)
    local bf = bioLabel:GetFont()
    if bf then bioLabel:SetFont(bf, 9, "OUTLINE") end
    bioLabel:SetText("|cff888888Bio:|r")

    -- Edit / Save button
    local editBtn = CreateFrame("Button", nil, infoFrame, "UIPanelButtonTemplate")
    editBtn:SetSize(40, 16)
    editBtn:SetPoint("TOPRIGHT", -4, -54)
    editBtn:SetText("Edit")
    editBtn:SetNormalFontObject("GameFontNormalSmall")
    infoFrame.editBtn = editBtn

    -- Multiline bio box with backdrop
    local bioContainer = CreateFrame("Frame", nil, parentFrame, "BackdropTemplate")
    bioContainer:SetPoint("TOPLEFT", 6, -74)
    bioContainer:SetPoint("RIGHT", -6, 0)
    bioContainer:SetHeight(48)
    bioContainer:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    bioContainer:SetBackdropColor(0.08, 0.08, 0.1, 0.8)
    bioContainer:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.6)

    local bioBox = CreateFrame("EditBox", nil, bioContainer)
    bioBox:SetPoint("TOPLEFT", 4, -4)
    bioBox:SetPoint("BOTTOMRIGHT", -4, 4)
    bioBox:SetAutoFocus(false)
    bioBox:SetMultiLine(true)
    local bbf = bioBox:GetFont() or "Fonts\\FRIZQT__.TTF"
    bioBox:SetFont(bbf, 9, "")
    bioBox:SetTextColor(0.9, 0.9, 0.9, 1)
    bioBox:SetMaxLetters(200)
    bioBox:EnableMouse(false)
    bioBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bioBox:SetScript("OnEditFocusGained", function(self)
        self:SetCursorPosition(#(self:GetText() or ""))
    end)
    profileBio = bioBox

    -- Emoji button for bio (hidden until edit mode)
    local bioEmojiBtn = CreateEmojiButton(parentFrame, bioBox, 16)
    bioEmojiBtn:SetPoint("TOPLEFT", bioContainer, "BOTTOMLEFT", 0, -2)
    bioEmojiBtn:Hide()

    local sepProfile = CreateSeparator(parentFrame, -126)
    local postsLabel = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    postsLabel:SetPoint("TOPLEFT", 6, -132)

    -- Edit mode toggle logic
    local profileEditing = false
    -- Posts scroll
    local scrollContainer = CreateFrame("Frame", nil, parentFrame)
    scrollContainer:SetPoint("TOPLEFT", 0, -146)
    scrollContainer:SetPoint("BOTTOMRIGHT", 0, 0)

    local function UpdateProfileLayout()
        if profileEditing then
            -- Push separator, label, and scroll down to make room for emoji button
            sepProfile:SetPoint("TOPLEFT", 4, -146)
            sepProfile:SetPoint("TOPRIGHT", -4, -146)
            postsLabel:SetPoint("TOPLEFT", 6, -152)
            scrollContainer:SetPoint("TOPLEFT", 0, -166)
        else
            sepProfile:SetPoint("TOPLEFT", 4, -126)
            sepProfile:SetPoint("TOPRIGHT", -4, -126)
            postsLabel:SetPoint("TOPLEFT", 6, -132)
            scrollContainer:SetPoint("TOPLEFT", 0, -146)
        end
    end

    editBtn:SetScript("OnClick", function()
        profileEditing = not profileEditing
        if profileEditing then
            editBtn:SetText("Save")
            bioBox:EnableMouse(true)
            bioBox:SetTextColor(1, 1, 1, 1)
            bioContainer:SetBackdropBorderColor(0.4, 0.6, 1, 0.8)
            bioEmojiBtn:Show()
        else
            editBtn:SetText("Edit")
            S.SetBio(bioBox:GetText())  -- (saved and sent to everyone)
            bioBox:ClearFocus()
            bioBox:EnableMouse(false)
            bioBox:SetTextColor(0.9, 0.9, 0.9, 1)
            bioContainer:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.6)
            bioEmojiBtn:Hide()
        end
        UpdateProfileLayout()
    end)

    -- My posts label
    local plf = postsLabel:GetFont()
    if plf then postsLabel:SetFont(plf, 9, "OUTLINE") end
    postsLabel:SetText("|cffaaaaaamyposts|r")
    infoFrame.postsLabel = postsLabel

    local scroll, content = MakeScrollFrame(scrollContainer)
    infoFrame.scrollContent = content

    profilePostRows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(40)
        row:SetPoint("TOPLEFT", 0, -((i - 1) * 40))
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.12, 0.12, 0.16, (i % 2 == 0) and 0.4 or 0.2)

        local timeFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        timeFs:SetPoint("TOPRIGHT", -4, -2)
        local tf = timeFs:GetFont()
        if tf then timeFs:SetFont(tf, 9, "OUTLINE") end
        timeFs:SetTextColor(0.5, 0.5, 0.5, 1)
        row.timeFs = timeFs

        local textFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        textFs:SetPoint("TOPLEFT", 4, -3)
        textFs:SetPoint("RIGHT", -30, 0)
        textFs:SetJustifyH("LEFT")
        textFs:SetWordWrap(true)
        textFs:SetMaxLines(2)
        local txf = textFs:GetFont()
        if txf then textFs:SetFont(txf, 9, "") end
        textFs:SetTextColor(0.85, 0.85, 0.85, 1)
        row.textFs = textFs

        local commentFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        commentFs:SetPoint("BOTTOMLEFT", 4, 2)
        local cf = commentFs:GetFont()
        if cf then commentFs:SetFont(cf, 9, "OUTLINE") end
        commentFs:SetTextColor(0.5, 0.6, 0.8, 1)
        row.commentFs = commentFs

        -- Edit/Delete buttons (always shown — these are your own posts)
        local editPBtn = CreateFrame("Button", nil, row)
        editPBtn:SetSize(28, 14)
        editPBtn:SetPoint("BOTTOMRIGHT", -34, 2)
        local epBg = editPBtn:CreateTexture(nil, "BACKGROUND")
        epBg:SetAllPoints()
        epBg:SetColorTexture(0.3, 0.4, 0.55, 0.5)
        local epFs = editPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        epFs:SetPoint("CENTER")
        local epf = epFs:GetFont()
        if epf then epFs:SetFont(epf, 8, "OUTLINE") end
        epFs:SetText("|cff88aaccEdit|r")
        row.editPostBtn = editPBtn

        local delPBtn = CreateFrame("Button", nil, row)
        delPBtn:SetSize(26, 14)
        delPBtn:SetPoint("BOTTOMRIGHT", -4, 2)
        local dpBg = delPBtn:CreateTexture(nil, "BACKGROUND")
        dpBg:SetAllPoints()
        dpBg:SetColorTexture(0.55, 0.2, 0.2, 0.5)
        local dpFs = delPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        dpFs:SetPoint("CENTER")
        local dpf = dpFs:GetFont()
        if dpf then dpFs:SetFont(dpf, 8, "OUTLINE") end
        dpFs:SetText("|cffcc4444Del.|r")
        row.delPostBtn = delPBtn

        row:SetScript("OnClick", function()
            if row.postId then
                OpenPost(row.postId)
            end
        end)

        row:Hide()
        profilePostRows[i] = row
    end

    profileFrame = parentFrame
    profileFrame.info = infoFrame
end

function PhoneSocialApp:RefreshProfile()
    local info = profileFrame.info
    local me = S.MyProfile()
    info.nameFs:SetText(Name(ns.Me(), me.class))
    info.infoFs:SetText("Lvl " .. (me.level or 0) .. " " .. (me.race or "") .. " " .. (UnitClass("player") or ""))
    info.guildFs:SetText("<" .. (me.guild ~= "" and me.guild or "No Guild") .. ">")

    -- (the raw text: the box is edited in place, emoji codes and all)
    if not profileBio:HasFocus() then profileBio:SetText(me.bio or "") end

    local myPosts = S.List(ns.Me())
    info.postsLabel:SetText("|cffaaaaaaMy Posts (" .. #myPosts .. ")|r")
    FillPostRows(profilePostRows, myPosts, info.scrollContent, 40, false)
end

---------------------------------------------------------------------------
-- Post Detail View (post + comments)
---------------------------------------------------------------------------
local function BuildPostDetail(parentFrame)
    -- Comment input bar pinned at bottom
    local inputBar = CreateFrame("Frame", nil, parentFrame)
    inputBar:SetHeight(26)
    inputBar:SetPoint("BOTTOMLEFT", 0, 0)
    inputBar:SetPoint("BOTTOMRIGHT", 0, 0)
    inputBar:SetFrameLevel(parentFrame:GetFrameLevel() + 5)
    local inputBg = inputBar:CreateTexture(nil, "BACKGROUND")
    inputBg:SetAllPoints()
    inputBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    inputBg:SetVertexColor(0.15, 0.15, 0.20, 0.9)

    local cmtEmojiBtn = CreateEmojiButton(inputBar, nil, 18)
    cmtEmojiBtn:SetPoint("LEFT", 4, 0)

    local commentBox = CreateFrame("EditBox", nil, inputBar, "InputBoxTemplate")
    commentBox:SetHeight(18)
    commentBox:SetPoint("LEFT", cmtEmojiBtn, "RIGHT", 6, 0)
    commentBox:SetPoint("RIGHT", -34, 0)
    commentBox:SetAutoFocus(false)
    local cbf = commentBox:GetFont()
    if cbf then commentBox:SetFont(cbf, 8, "") end
    commentBox:SetMaxLetters(280)
    commentBox:SetScript("OnEditFocusGained", function(self)
        self:SetCursorPosition(#(self:GetText() or ""))
    end)

    -- Wire emoji button to the comment box now that it exists
    cmtEmojiBtn:SetScript("OnClick", function()
        ShowEmojiPicker(cmtEmojiBtn, commentBox)
    end)

    local sendBtn = CreateFrame("Button", nil, inputBar)
    sendBtn:SetSize(28, 18)
    sendBtn:SetPoint("RIGHT", -3, 0)
    local sendBg = sendBtn:CreateTexture(nil, "BACKGROUND")
    sendBg:SetAllPoints()
    sendBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    sendBg:SetVertexColor(0.2, 0.4, 0.7, 0.9)
    local sendTxt = sendBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sendTxt:SetPoint("CENTER")
    local sf = sendTxt:GetFont()
    if sf then sendTxt:SetFont(sf, 8, "OUTLINE") end
    sendTxt:SetText("Send")

    local function DoSend()
        local txt = commentBox:GetText()
        if txt and txt:trim() ~= "" and selectedPostId then
            S.Comment(selectedPostId, txt)
            commentBox:SetText("")
            commentBox:ClearFocus()
            PhoneSocialApp:RefreshPostDetail()
        end
    end
    sendBtn:SetScript("OnClick", DoSend)
    commentBox:SetScript("OnEnterPressed", DoSend)
    commentBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- Single scroll frame for the entire view (post + comments)
    local scrollContainer = CreateFrame("Frame", nil, parentFrame)
    scrollContainer:SetPoint("TOPLEFT", 0, 0)
    scrollContainer:SetPoint("BOTTOMRIGHT", 0, 28)

    local scroll, content = MakeScrollFrame(scrollContainer)

    postDetailFrame = parentFrame
    postDetailFrame.commentBox = commentBox
    postDetailFrame.scroll = scroll
    postDetailFrame.scrollContent = content

    -- Post section (all inside scroll content)
    local postFrame = CreateFrame("Frame", nil, content)
    postFrame:SetHeight(40)
    postFrame:SetPoint("TOPLEFT", 0, 0)
    postFrame:SetPoint("RIGHT", content, "RIGHT", 0, 0)

    local authorFs = postFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    authorFs:SetPoint("TOPLEFT", 4, -3)
    local af = authorFs:GetFont()
    if af then authorFs:SetFont(af, 9, "OUTLINE") end
    postFrame.authorFs = authorFs

    local authorBtn = CreateFrame("Button", nil, postFrame)
    authorBtn:SetPoint("TOPLEFT", authorFs, "TOPLEFT", -2, 2)
    authorBtn:SetPoint("BOTTOMRIGHT", authorFs, "BOTTOMRIGHT", 2, -2)
    authorBtn:SetScript("OnClick", function()
        local post = S.Find(selectedPostId)
        if post then OpenUser(post.author) end
    end)
    postFrame.authorBtn = authorBtn

    local timeFs = postFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    timeFs:SetPoint("TOPRIGHT", -4, -3)
    local tf = timeFs:GetFont()
    if tf then timeFs:SetFont(tf, 8, "OUTLINE") end
    timeFs:SetTextColor(0.5, 0.5, 0.5, 1)
    postFrame.timeFs = timeFs

    local textFs = postFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    textFs:SetPoint("TOPLEFT", 4, -15)
    textFs:SetPoint("RIGHT", -4, 0)
    textFs:SetJustifyH("LEFT")
    textFs:SetWordWrap(true)
    local txf = textFs:GetFont()
    if txf then textFs:SetFont(txf, 9, "") end
    textFs:SetTextColor(0.9, 0.9, 0.9, 1)
    postFrame.textFs = textFs

    -- Edit/Delete buttons for own post
    local editPBtn = CreateFrame("Button", nil, postFrame)
    editPBtn:SetSize(28, 14)
    editPBtn:SetPoint("BOTTOMRIGHT", -34, 2)
    local epBg = editPBtn:CreateTexture(nil, "BACKGROUND")
    epBg:SetAllPoints()
    epBg:SetColorTexture(0.3, 0.4, 0.55, 0.5)
    local epFs = editPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    epFs:SetPoint("CENTER")
    local epf = epFs:GetFont()
    if epf then epFs:SetFont(epf, 8, "OUTLINE") end
    epFs:SetText("|cff88aaccEdit|r")
    editPBtn:Hide()
    postFrame.editPostBtn = editPBtn

    local delPBtn = CreateFrame("Button", nil, postFrame)
    delPBtn:SetSize(26, 14)
    delPBtn:SetPoint("BOTTOMRIGHT", -4, 2)
    local dpBg = delPBtn:CreateTexture(nil, "BACKGROUND")
    dpBg:SetAllPoints()
    dpBg:SetColorTexture(0.55, 0.2, 0.2, 0.5)
    local dpFs = delPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    dpFs:SetPoint("CENTER")
    local dpf = dpFs:GetFont()
    if dpf then dpFs:SetFont(dpf, 8, "OUTLINE") end
    dpFs:SetText("|cffcc4444Del.|r")
    delPBtn:Hide()
    postFrame.delPostBtn = delPBtn

    -- Like button (everyone's posts; your own like is the only one you can change)
    local likeBtn = CreateFrame("Button", nil, postFrame)
    likeBtn:SetSize(58, 14)
    likeBtn:SetPoint("BOTTOMLEFT", 4, 2)
    likeBtn.bg = likeBtn:CreateTexture(nil, "BACKGROUND")
    likeBtn.bg:SetAllPoints()
    likeBtn.fs = likeBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    likeBtn.fs:SetPoint("CENTER")
    local lbf = likeBtn.fs:GetFont()
    if lbf then likeBtn.fs:SetFont(lbf, 8, "OUTLINE") end
    likeBtn:SetScript("OnClick", function()
        local post = S.Find(selectedPostId)
        if post then
            S.Like(post.id, not S.Liked(post))
            PhoneSocialApp:RefreshPostDetail()
        end
    end)
    postFrame.likeBtn = likeBtn

    postDetailFrame.postInfo = postFrame

    -- Separator (positioned dynamically in Refresh)
    local sep = content:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("LEFT", 4, 0)
    sep:SetPoint("RIGHT", -4, 0)
    sep:SetTexture("Interface\\Buttons\\WHITE8x8")
    sep:SetVertexColor(0.3, 0.3, 0.35, 0.5)
    postDetailFrame.postSep = sep

    -- Comments label (positioned dynamically in Refresh)
    local commLabel = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    local clf = commLabel:GetFont()
    if clf then commLabel:SetFont(clf, 8, "OUTLINE") end
    commLabel:SetTextColor(0.6, 0.6, 0.7, 1)
    postDetailFrame.commLabel = commLabel

    -- Comment rows (inside scroll content, positioned dynamically in Refresh)
    detailRows = {}
    for i = 1, 50 do
        local row = CreateFrame("Frame", nil, content)
        row:SetHeight(28)
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.14, 0.14, 0.18, (i % 2 == 0) and 0.3 or 0.15)

        local cAuthor = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        cAuthor:SetPoint("TOPLEFT", 6, -2)
        local caf = cAuthor:GetFont()
        if caf then cAuthor:SetFont(caf, 8, "OUTLINE") end
        row.authorFs = cAuthor

        local cTime = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        cTime:SetPoint("TOPRIGHT", -4, -2)
        local ctf = cTime:GetFont()
        if ctf then cTime:SetFont(ctf, 8, "OUTLINE") end
        cTime:SetTextColor(0.5, 0.5, 0.5, 1)
        row.timeFs = cTime

        local cText = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        cText:SetPoint("TOPLEFT", 6, -12)
        cText:SetPoint("RIGHT", -4, 0)
        cText:SetJustifyH("LEFT")
        cText:SetWordWrap(true)
        cText:SetMaxLines(2)
        local ctxf = cText:GetFont()
        if ctxf then cText:SetFont(ctxf, 8, "") end
        cText:SetTextColor(0.8, 0.8, 0.8, 1)
        row.textFs = cText

        -- Edit button (only visible on own comments)
        local editCBtn = CreateFrame("Button", nil, row)
        editCBtn:SetSize(28, 14)
        editCBtn:SetPoint("BOTTOMRIGHT", -34, 2)
        local ecBg = editCBtn:CreateTexture(nil, "BACKGROUND")
        ecBg:SetAllPoints()
        ecBg:SetColorTexture(0.3, 0.4, 0.55, 0.5)
        local editCFs = editCBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        editCFs:SetPoint("CENTER")
        local ecf = editCFs:GetFont()
        if ecf then editCFs:SetFont(ecf, 8, "OUTLINE") end
        editCFs:SetText("|cff88aaccEdit|r")
        editCBtn:Hide()
        row.editBtn = editCBtn

        -- Delete button (only visible on own comments)
        local delCBtn = CreateFrame("Button", nil, row)
        delCBtn:SetSize(26, 14)
        delCBtn:SetPoint("BOTTOMRIGHT", -4, 2)
        local dcBg = delCBtn:CreateTexture(nil, "BACKGROUND")
        dcBg:SetAllPoints()
        dcBg:SetColorTexture(0.55, 0.2, 0.2, 0.5)
        local delCFs = delCBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        delCFs:SetPoint("CENTER")
        local dcf = delCFs:GetFont()
        if dcf then delCFs:SetFont(dcf, 8, "OUTLINE") end
        delCFs:SetText("|cffcc4444Del.|r")
        delCBtn:Hide()
        row.delBtn = delCBtn

        -- Inline edit area (hidden by default, shown when editing)
        local editBox = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        editBox:SetPoint("TOPLEFT", 24, -11)
        editBox:SetPoint("RIGHT", -4, 0)
        editBox:SetHeight(18)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEditFocusGained", function(self)
            self:SetCursorPosition(#(self:GetText() or ""))
        end)
        local ebf = editBox:GetFont()
        if ebf then editBox:SetFont(ebf, 8, "") end
        editBox:SetMaxLetters(280)
        editBox:Hide()
        row.editBox = editBox

        local editEmojiBtn = CreateEmojiButton(row, editBox, 14)
        editEmojiBtn:SetPoint("TOPLEFT", 6, -12)
        editEmojiBtn:Hide()
        row.editEmojiBtn = editEmojiBtn

        local saveBtn = CreateFrame("Button", nil, row)
        saveBtn:SetSize(28, 14)
        saveBtn:SetPoint("BOTTOMRIGHT", -34, 2)
        local svBg = saveBtn:CreateTexture(nil, "BACKGROUND")
        svBg:SetAllPoints()
        svBg:SetColorTexture(0.2, 0.5, 0.3, 0.6)
        local svFs = saveBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        svFs:SetPoint("CENTER")
        local svf = svFs:GetFont()
        if svf then svFs:SetFont(svf, 8, "OUTLINE") end
        svFs:SetText("|cff88dd88Save|r")
        saveBtn:Hide()
        row.saveBtn = saveBtn

        local cancelBtn = CreateFrame("Button", nil, row)
        cancelBtn:SetSize(26, 14)
        cancelBtn:SetPoint("BOTTOMRIGHT", -4, 2)
        local cnBg = cancelBtn:CreateTexture(nil, "BACKGROUND")
        cnBg:SetAllPoints()
        cnBg:SetColorTexture(0.4, 0.4, 0.4, 0.5)
        local cnFs = cancelBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        cnFs:SetPoint("CENTER")
        local cnf = cnFs:GetFont()
        if cnf then cnFs:SetFont(cnf, 8, "OUTLINE") end
        cnFs:SetText("|cffaaaaaaCncl|r")
        cancelBtn:Hide()
        row.cancelBtn = cancelBtn

        row:Hide()
        detailRows[i] = row
    end
end

-- fresh: a post was just opened (scroll to the top). Otherwise (new data
-- arrived) the scroll stays where it is.
local editingComment = false  -- an inline comment edit is open: incoming data waits

function PhoneSocialApp:RefreshPostDetail(fresh)
    local post = S.Find(selectedPostId)
    if not post then
        -- (deleted meanwhile, by its author)
        if currentView == "post_detail" then GoBack() end
        return
    end
    editingComment = false

    local content = postDetailFrame.scrollContent
    local scrollW = postDetailFrame.scroll:GetWidth()
    if scrollW and scrollW > 10 then content:SetWidth(scrollW) end
    local info = postDetailFrame.postInfo
    local tag = post.share == "guild" and " |cff44dd66(guild only)|r" or ""
    info.authorFs:SetText(Name(post.author, post.class) .. tag)
    info.authorBtn:SetSize(info.authorFs:GetStringWidth() + 4, info.authorFs:GetStringHeight() + 4)
    info.timeFs:SetText(FormatTime(post.t) .. ((post.edited or 0) > 0 and " (edited)" or ""))
    info.textFs:SetText(ReplaceEmojis(post.text))

    -- Like: green when you like it
    local liked, likes = S.Liked(post), S.Likes(post)
    info.likeBtn.fs:SetText((liked and "|cffffffffLiked|r" or "|cffbbbbbbLike|r") .. (likes > 0 and (" " .. likes) or ""))
    if liked then
        info.likeBtn.bg:SetColorTexture(0.2, 0.5, 0.3, 0.8)
    else
        info.likeBtn.bg:SetColorTexture(0.25, 0.27, 0.33, 0.6)
    end

    -- Show edit/delete on own posts
    if S.IsMine(post) then
        info.editPostBtn:Show()
        info.delPostBtn:Show()
        local id = post.id
        info.editPostBtn:SetScript("OnClick", function() StartEditPost(id) end)
        info.delPostBtn:SetScript("OnClick", function() StartDeletePost(id) end)
    else
        info.editPostBtn:Hide()
        info.delPostBtn:Hide()
    end

    -- Dynamically size post frame based on text height (+ the button row)
    local textH = info.textFs:GetStringHeight() or 12
    local postH = 15 + textH + 18
    info:SetHeight(postH)

    -- Position separator below post frame
    local curY = postH + 2
    postDetailFrame.postSep:ClearAllPoints()
    postDetailFrame.postSep:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -curY)
    postDetailFrame.postSep:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    curY = curY + 4

    -- Comments label
    local comments = S.Comments(post)
    postDetailFrame.commLabel:SetText("Comments (" .. #comments .. ")")
    postDetailFrame.commLabel:ClearAllPoints()
    postDetailFrame.commLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -curY)
    curY = curY + 14

    -- Position comment rows
    local postId = post.id
    for i = 1, 50 do
        local row = detailRows[i]
        local c = comments[i]
        if c then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -curY)
            row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            row.authorFs:SetText(Name(c.author, c.class))
            row.timeFs:SetText(FormatTime(c.t))
            row.textFs:SetText(ReplaceEmojis(c.text))
            row:Show()
            curY = curY + 28

            -- Always hide inline edit state on refresh
            row.editBox:Hide()
            row.editEmojiBtn:Hide()
            row.saveBtn:Hide()
            row.cancelBtn:Hide()
            row.textFs:Show()
            row:SetHeight(28)

            -- Show edit/delete only on own comments
            if c.author == ns.Me() then
                row.editBtn:Show()
                row.delBtn:Show()
                local author, t = c.author, c.t
                local function Save()
                    local newText = row.editBox:GetText()
                    if newText and newText:trim() ~= "" then
                        S.EditComment(postId, t, newText)
                    end
                    PhoneSocialApp:RefreshPostDetail()
                end
                row.editBtn:SetScript("OnClick", function()
                    -- Enter inline edit mode — expand row
                    editingComment = true
                    row.textFs:Hide()
                    row.editBtn:Hide()
                    row.delBtn:Hide()
                    row:SetHeight(42)
                    row.editBox:SetText(c.text)
                    row.editBox:Show()
                    row.editBox:SetFocus()
                    row.editEmojiBtn:Show()
                    row.saveBtn:Show()
                    row.cancelBtn:Show()
                end)
                row.delBtn:SetScript("OnClick", function()
                    S.DeleteComment(postId, author, t)
                    PhoneSocialApp:RefreshPostDetail()
                end)
                row.saveBtn:SetScript("OnClick", Save)
                row.editBox:SetScript("OnEnterPressed", Save)
                row.editBox:SetScript("OnEscapePressed", function()
                    PhoneSocialApp:RefreshPostDetail()
                end)
                row.cancelBtn:SetScript("OnClick", function()
                    PhoneSocialApp:RefreshPostDetail()
                end)
            else
                row.editBtn:Hide()
                row.delBtn:Hide()
            end
        else
            row:Hide()
        end
    end

    -- Set total scroll content height
    content:SetHeight(math.max(1, curY))
    if fresh then postDetailFrame.scroll:SetVerticalScroll(0) end
end

-- New data arrived while a post is open: redraw it, unless you're in the
-- middle of editing one of your comments there.
function PhoneSocialApp:PostDetailBusy()
    return editingComment
end

---------------------------------------------------------------------------
-- New Post View
---------------------------------------------------------------------------
local function BuildNewPost(parentFrame)
    -- Scroll container for the whole new post view
    local scrollContainer = CreateFrame("Frame", nil, parentFrame)
    scrollContainer:SetPoint("TOPLEFT", 0, 0)
    scrollContainer:SetPoint("BOTTOMRIGHT", 0, 0)
    local scroll, content = MakeScrollFrame(scrollContainer)

    local label = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", 4, -6)
    local lf = label:GetFont()
    if lf then label:SetFont(lf, 9, "OUTLINE") end
    label:SetText("|cffccccccWhat's on your mind?|r")

    local editBg = CreateFrame("Frame", nil, content, "BackdropTemplate")
    editBg:SetPoint("TOPLEFT", 4, -18)
    editBg:SetPoint("RIGHT", content, "RIGHT", -4, 0)
    editBg:SetHeight(60)
    editBg:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    editBg:SetBackdropColor(0.08, 0.08, 0.12, 0.9)
    editBg:SetBackdropBorderColor(0.25, 0.25, 0.30, 0.5)

    local editBox = CreateFrame("EditBox", nil, editBg)
    editBox:SetPoint("TOPLEFT", 4, -4)
    editBox:SetPoint("BOTTOMRIGHT", -4, 4)
    editBox:SetAutoFocus(false)
    editBox:SetMultiLine(true)
    editBox:SetMaxLetters(280)
    local ef = editBox:GetFont() or "Fonts\\FRIZQT__.TTF"
    editBox:SetFont(ef, 9, "")
    editBox:SetTextColor(0.9, 0.9, 0.9, 1)
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    editBox:SetScript("OnEditFocusGained", function(self)
        self:SetCursorPosition(#(self:GetText() or ""))
    end)
    -- Make background click focus the edit box
    editBg:SetScript("OnMouseDown", function()
        editBox:SetFocus()
    end)
    newPostInput = editBox

    -- Emoji + Post buttons on same row below text box
    local emojiBtn = CreateEmojiButton(content, editBox, 18)
    emojiBtn:SetPoint("TOPLEFT", editBg, "BOTTOMLEFT", 0, -4)

    local postBtn = CreateFrame("Button", nil, content)
    postBtn:SetSize(60, 18)
    postBtn:SetPoint("TOPRIGHT", editBg, "BOTTOMRIGHT", 0, -4)
    local postBg = postBtn:CreateTexture(nil, "BACKGROUND")
    postBg:SetAllPoints()
    postBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    postBg:SetVertexColor(0.2, 0.5, 0.3, 0.9)
    local postTxt = postBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    postTxt:SetPoint("CENTER")
    local pf = postTxt:GetFont()
    if pf then postTxt:SetFont(pf, 9, "OUTLINE") end
    postTxt:SetText("|cffffffffPost|r")

    -- "Guild only" switch: the post (and its likes and comments) only ever
    -- goes to your guild. Greyed out when you're not in one.
    local guildSw = CreateFrame("Button", nil, content)
    guildSw:SetSize(72, 18)
    guildSw:SetPoint("LEFT", emojiBtn, "RIGHT", 6, 0)
    guildSw.track = guildSw:CreateTexture(nil, "BACKGROUND")
    guildSw.track:SetSize(24, 12)
    guildSw.track:SetPoint("LEFT", 0, 0)
    guildSw.knob = guildSw:CreateTexture(nil, "ARTWORK")
    guildSw.knob:SetSize(10, 10)
    guildSw.fs = guildSw:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    guildSw.fs:SetPoint("LEFT", guildSw.track, "RIGHT", 4, 0)
    local gsf = guildSw.fs:GetFont()
    if gsf then guildSw.fs:SetFont(gsf, 8, "OUTLINE") end
    guildSw.fs:SetText("Guild only")
    function guildSw:Update()
        local usable = S.HasGuild() and not editingPostId
        local on = postToGuild
        if editingPostId then
            local post = S.Find(editingPostId)
            on = post and post.share == "guild" or false
        end
        self:SetEnabled(usable)
        self.knob:ClearAllPoints()
        if on then
            self.track:SetColorTexture(0.2, 0.5, 0.3, usable and 1 or 0.4)
            self.knob:SetColorTexture(0.3, 0.8, 0.4, usable and 1 or 0.4)
            self.knob:SetPoint("RIGHT", self.track, "RIGHT", -1, 0)
        else
            self.track:SetColorTexture(0.25, 0.28, 0.35, usable and 1 or 0.4)
            self.knob:SetColorTexture(0.5, 0.52, 0.58, usable and 1 or 0.4)
            self.knob:SetPoint("LEFT", self.track, "LEFT", 1, 0)
        end
        if usable then self.fs:SetTextColor(0.8, 0.83, 0.9) else self.fs:SetTextColor(0.4, 0.4, 0.42) end
    end
    guildSw:SetScript("OnClick", function(self)
        postToGuild = not postToGuild
        self:Update()
    end)

    local statusFs = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    statusFs:SetPoint("TOP", postBtn, "BOTTOM", 0, -4)
    local sf = statusFs:GetFont()
    if sf then statusFs:SetFont(sf, 8, "OUTLINE") end

    newPostFrame = parentFrame
    newPostFrame.guildSw = guildSw
    newPostFrame.statusFs = statusFs
    newPostFrame.label = label
    newPostFrame.postTxt = postTxt
    newPostFrame.editBg = editBg
    newPostFrame.scrollContent = content
    newPostFrame.scroll = scroll

    -- Grow text box and scroll content as user types
    local function UpdateLayout()
        local numLines = editBox:GetNumLetters() > 0 and editBox:GetHeight() or 0
        -- Measure actual text height
        local textH = editBox:GetHeight()
        if textH < 52 then textH = 52 end
        local boxH = textH + 8
        if boxH < 60 then boxH = 60 end
        editBg:SetHeight(boxH)
        -- Total content: 18(label) + boxH + 4(gap) + 18(buttons) + 4(gap) + 14(status) + 10(pad)
        content:SetHeight(18 + boxH + 4 + 18 + 4 + 14 + 10)
    end

    editBox:SetScript("OnTextChanged", function(self, userInput)
        -- Recalculate height based on text content
        local text = self:GetText() or ""
        local lines = 1
        for _ in text:gmatch("\n") do lines = lines + 1 end
        local lineH = 12  -- approximate line height at font size 9
        local textH = math.max(52, lines * lineH)
        editBg:SetHeight(textH + 8)
        content:SetHeight(18 + textH + 8 + 4 + 18 + 4 + 14 + 10)
    end)

    postBtn:SetScript("OnClick", function()
        local txt = newPostInput:GetText()
        if txt and txt:trim() ~= "" then
            if editingPostId then
                S.Edit(editingPostId, txt)
                editingPostId = nil
                newPostInput:SetText("")
                newPostInput:ClearFocus()
                GoBack()
            else
                S.Post(txt, (postToGuild and S.HasGuild()) and "guild" or nil)
                newPostInput:SetText("")
                newPostInput:ClearFocus()
                GoBack()
            end
        else
            statusFs:SetText("|cffff4444Write something first.|r")
        end
    end)
end

function PhoneSocialApp:RefreshNewPost()
    -- Set scroll content width
    if newPostFrame and newPostFrame.scroll and newPostFrame.scrollContent then
        local scrollW = newPostFrame.scroll:GetWidth()
        if scrollW and scrollW > 10 then newPostFrame.scrollContent:SetWidth(scrollW) end
        newPostFrame.scrollContent:SetHeight(18 + 60 + 4 + 18 + 4 + 14 + 10)
    end
    if newPostInput then
        if editingPostId then
            -- Edit mode: pre-fill with existing post text
            local post = S.Find(editingPostId)
            if post then
                newPostInput:SetText(post.text)
            end
            if newPostFrame.label then
                newPostFrame.label:SetText("|cffccccccEditing post:|r")
            end
            if newPostFrame.postTxt then
                newPostFrame.postTxt:SetText("|cffffffffSave|r")
            end
        else
            newPostInput:SetText("")
            if newPostFrame.label then
                newPostFrame.label:SetText("|cffccccccWhat's on your mind?|r")
            end
            if newPostFrame.postTxt then
                newPostFrame.postTxt:SetText("|cffffffffPost|r")
            end
        end
    end
    if newPostFrame and newPostFrame.statusFs then
        newPostFrame.statusFs:SetText("")
    end
    if newPostFrame and newPostFrame.guildSw then newPostFrame.guildSw:Update() end
end

---------------------------------------------------------------------------
-- User Profile View (view another user's posts)
---------------------------------------------------------------------------
local userProfilePostRows = {}

local function BuildUserProfile(parentFrame)
    -- Profile header
    local nameFs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    nameFs:SetPoint("TOPLEFT", 6, -6)
    local nf = nameFs:GetFont()
    if nf then nameFs:SetFont(nf, 12, "OUTLINE") end
    parentFrame.nameFs = nameFs

    local infoFs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    infoFs:SetPoint("TOPLEFT", 6, -24)
    local inf = infoFs:GetFont()
    if inf then infoFs:SetFont(inf, 10, "OUTLINE") end
    infoFs:SetTextColor(0.7, 0.7, 0.7, 1)
    parentFrame.infoFs = infoFs

    local guildFs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    guildFs:SetPoint("TOPLEFT", 6, -38)
    local gf = guildFs:GetFont()
    if gf then guildFs:SetFont(gf, 9, "OUTLINE") end
    guildFs:SetTextColor(0.5, 0.8, 0.5, 1)
    parentFrame.guildFs = guildFs

    -- Bio display (read-only)
    local bioLabel = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bioLabel:SetPoint("TOPLEFT", 6, -56)
    local bf = bioLabel:GetFont()
    if bf then bioLabel:SetFont(bf, 9, "OUTLINE") end
    bioLabel:SetText("|cff888888Bio:|r")

    local bioFs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bioFs:SetPoint("TOPLEFT", 6, -70)
    bioFs:SetPoint("RIGHT", -6, 0)
    bioFs:SetJustifyH("LEFT")
    bioFs:SetWordWrap(true)
    local bof = bioFs:GetFont()
    if bof then bioFs:SetFont(bof, 9, "") end
    bioFs:SetTextColor(0.85, 0.85, 0.85, 1)
    parentFrame.bioFs = bioFs

    -- Posts count
    local countFs = parentFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    countFs:SetPoint("TOPLEFT", 6, -96)
    local cf = countFs:GetFont()
    if cf then countFs:SetFont(cf, 8, "OUTLINE") end
    countFs:SetTextColor(0.6, 0.6, 0.7, 1)
    parentFrame.countFs = countFs

    CreateSeparator(parentFrame, -108)

    local scrollContainer = CreateFrame("Frame", nil, parentFrame)
    scrollContainer:SetPoint("TOPLEFT", 0, -112)
    scrollContainer:SetPoint("BOTTOMRIGHT", 0, 0)

    local scroll, content = MakeScrollFrame(scrollContainer)
    parentFrame.scrollContent = content

    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 0, -((i - 1) * ROW_HEIGHT))
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.12, 0.12, 0.16, (i % 2 == 0) and 0.4 or 0.2)

        local timeFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        timeFs:SetPoint("TOPRIGHT", -4, -3)
        local tf = timeFs:GetFont()
        if tf then timeFs:SetFont(tf, 8, "OUTLINE") end
        timeFs:SetTextColor(0.5, 0.5, 0.5, 1)
        row.timeFs = timeFs

        local textFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        textFs:SetPoint("TOPLEFT", 4, -3)
        textFs:SetPoint("RIGHT", -30, 0)
        textFs:SetJustifyH("LEFT")
        textFs:SetWordWrap(true)
        textFs:SetMaxLines(2)
        local txf = textFs:GetFont()
        if txf then textFs:SetFont(txf, 9, "") end
        textFs:SetTextColor(0.85, 0.85, 0.85, 1)
        row.textFs = textFs

        local commentFs = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        commentFs:SetPoint("BOTTOMLEFT", 4, 3)
        local ccf = commentFs:GetFont()
        if ccf then commentFs:SetFont(ccf, 8, "OUTLINE") end
        commentFs:SetTextColor(0.5, 0.6, 0.8, 1)
        row.commentFs = commentFs

        -- Edit/Delete buttons (shown only on own posts, wired in RefreshUserProfile)
        local editPBtn = CreateFrame("Button", nil, row)
        editPBtn:SetSize(28, 14)
        editPBtn:SetPoint("BOTTOMRIGHT", -34, 3)
        local epBg = editPBtn:CreateTexture(nil, "BACKGROUND")
        epBg:SetAllPoints()
        epBg:SetColorTexture(0.3, 0.4, 0.55, 0.5)
        local epFs = editPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        epFs:SetPoint("CENTER")
        local epf = epFs:GetFont()
        if epf then epFs:SetFont(epf, 8, "OUTLINE") end
        epFs:SetText("|cff88aaccEdit|r")
        editPBtn:Hide()
        row.editPostBtn = editPBtn

        local delPBtn = CreateFrame("Button", nil, row)
        delPBtn:SetSize(26, 14)
        delPBtn:SetPoint("BOTTOMRIGHT", -4, 3)
        local dpBg = delPBtn:CreateTexture(nil, "BACKGROUND")
        dpBg:SetAllPoints()
        dpBg:SetColorTexture(0.55, 0.2, 0.2, 0.5)
        local dpFs = delPBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        dpFs:SetPoint("CENTER")
        local dpf = dpFs:GetFont()
        if dpf then dpFs:SetFont(dpf, 8, "OUTLINE") end
        dpFs:SetText("|cffcc4444Del.|r")
        delPBtn:Hide()
        row.delPostBtn = delPBtn

        row:SetScript("OnClick", function()
            if row.postId then
                OpenPost(row.postId)
            end
        end)

        row:Hide()
        userProfilePostRows[i] = row
    end

    userProfileFrame = parentFrame
end

function PhoneSocialApp:RefreshUserProfile()
    if not viewedUser then return end

    -- Their profile (asked for when the page opened), else what their posts say
    local prof = S.Profile(viewedUser)
    local class = prof.class
    if not class then
        for _, post in ipairs(S.List(viewedUser)) do
            if post.class then class = post.class break end
        end
    end
    userProfileFrame.nameFs:SetText(Name(viewedUser, class))

    if prof.t then
        local infoLine = ""
        if prof.level and prof.level > 0 then infoLine = "Lvl " .. prof.level end
        if prof.race and prof.race ~= "" then infoLine = infoLine .. " " .. prof.race end
        if class then
            infoLine = infoLine .. " " .. ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class)
        end
        userProfileFrame.infoFs:SetText(infoLine)
        userProfileFrame.guildFs:SetText(prof.guild and prof.guild ~= "" and ("<" .. prof.guild .. ">") or "")
        userProfileFrame.bioFs:SetText(prof.bio and prof.bio ~= "" and ReplaceEmojis(prof.bio) or "|cff555555No bio set.|r")
    else
        userProfileFrame.infoFs:SetText("")
        userProfileFrame.guildFs:SetText("")
        userProfileFrame.bioFs:SetText("|cff555555Profile not yet received.|r")
    end

    local posts = S.List(viewedUser)
    userProfileFrame.countFs:SetText(#posts .. " post" .. (#posts ~= 1 and "s" or ""))
    FillPostRows(userProfilePostRows, posts, userProfileFrame.scrollContent, ROW_HEIGHT, false)
end

---------------------------------------------------------------------------
-- Init / OnShow / OnHide
---------------------------------------------------------------------------
-- New data from the network (or your own change): redraw what's showing.
local function Redraw()
    if not visible then return end
    if currentView == "feed" then
        PhoneSocialApp:RefreshFeed()
    elseif currentView == "post_detail" then
        if not PhoneSocialApp:PostDetailBusy() then PhoneSocialApp:RefreshPostDetail() end
    elseif currentView == "profile" then
        PhoneSocialApp:RefreshProfile()
    elseif currentView == "user_profile" then
        PhoneSocialApp:RefreshUserProfile()
    end
end

function PhoneSocialApp:Init(parentFrame)
    parent = parentFrame

    -- Title bar with back button
    titleBar = CreateFrame("Frame", nil, parent)
    titleBar:SetHeight(16)
    titleBar:SetPoint("TOPLEFT", 0, 0)
    titleBar:SetPoint("TOPRIGHT", 0, 0)

    backBtn = CreateFrame("Button", nil, titleBar)
    backBtn:SetSize(20, 14)
    backBtn:SetPoint("LEFT", 2, 0)
    local backBg = backBtn:CreateTexture(nil, "BACKGROUND")
    backBg:SetAllPoints()
    backBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    backBg:SetVertexColor(0.25, 0.25, 0.30, 0.7)
    local backTxt = backBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    backTxt:SetPoint("CENTER")
    local btf = backTxt:GetFont()
    if btf then backTxt:SetFont(btf, 9, "OUTLINE") end
    backTxt:SetText("<")
    backBtn:SetScript("OnClick", GoBack)
    backBtn:Hide()

    titleText = titleBar:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    titleText:SetPoint("CENTER")
    local tf = titleText:GetFont()
    if tf then titleText:SetFont(tf, 10, "OUTLINE") end
    titleText:SetText("|cff4488ffRealm Feed|r")

    -- Create sub-view frames
    local function MakeSubFrame()
        local f = CreateFrame("Frame", nil, parent)
        f:SetPoint("TOPLEFT", 0, -16)
        f:SetPoint("BOTTOMRIGHT", 0, 0)
        f:Hide()
        return f
    end

    feedFrame = MakeSubFrame()
    profileFrame = MakeSubFrame()
    postDetailFrame = MakeSubFrame()
    newPostFrame = MakeSubFrame()
    userProfileFrame = MakeSubFrame()

    BuildFeed(feedFrame)
    BuildProfile(profileFrame)
    BuildPostDetail(postDetailFrame)
    BuildNewPost(newPostFrame)
    BuildUserProfile(userProfileFrame)

    -- The network, sync and saving are Core\Social.lua's; we only redraw.
    ns.OnChange(Redraw)
end

function PhoneSocialApp:OnShow()
    visible = true
    viewStack = {}
    ShowView("feed", true)
    self:RefreshFeed()
end

function PhoneSocialApp:OnHide()
    visible = false
end

-- Navigate directly to a post by its ID (used by notification click)
function PhoneSocialApp:OpenPostById(postId)
    local post = S.Find(postId)
    viewStack = {}  -- clear nav stack, we're coming from outside
    if post then
        if post.share == "guild" then feedScope = "guild" end  -- (Back lands in its feed)
        OpenPost(post.id)
    else
        -- Post not found, just show feed
        ShowView("feed", true)
        self:RefreshFeed()
    end
end
