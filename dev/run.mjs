// Runs HearthPhone's Social network outside WoW: one Lua VM per simulated
// player, with addon messages passed between them like the server would
// (realm channel, GUILD, whispers). Copied in spirit from Wowstagram's
// dev/run.mjs.
//   node dev/run.mjs
import { LuaFactory } from 'file:///E:/Projekter/WebAddonDemo/node_modules/wasmoon/dist/index.js';
import { readFileSync } from 'fs';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';

const here = dirname(fileURLToPath(import.meta.url));
const addon = join(here, '..');
// The files the Social app needs, in .toc order.
const FILES = ['Core/Init.lua', 'Core/Net.lua', 'Core/Social.lua', 'Apps/PhoneFriends.lua', 'Apps/PhonePresence.lua', 'Apps/PhoneSocial.lua', 'Apps/PhoneWowstagram.lua', 'Apps/PhoneTetris.lua', 'Apps/PhoneCandyCrush.lua', 'Apps/PhoneMinesweeper.lua', 'Apps/PhoneSnake.lua', 'Apps/PhoneGameChallenge.lua', 'Apps/PhoneTicTacToe.lua', 'Apps/PhoneBattleship.lua', 'Apps/PhoneChess.lua', 'Apps/PhoneBomberman.lua', 'Apps/PhoneLootNinja.lua', 'Apps/PhoneConnectFour.lua', 'Apps/PhoneTrivia.lua', 'Apps/PhoneWorms.lua', 'Apps/PhonePinball.lua', 'Apps/PhoneWordle.lua', 'Apps/PhoneSpaceShooter.lua', 'Apps/PhoneAgario.lua', 'Apps/PhoneAngryBirds.lua', 'Apps/PhoneQuestLog.lua', 'Apps/PhoneStats.lua'];
// Wowstagram, when it's next to HearthPhone (for the Wowstagram app tests).
const WG = join(addon, '..', 'Wowstagram');
let WG_FILES = null;
try {
  WG_FILES = readFileSync(join(WG, 'Wowstagram.toc'), 'utf8').split(/\r?\n/).filter(l => l.trim() && !l.startsWith('##'));
} catch { WG_FILES = null; }
const factory = new LuaFactory();

let failures = 0, passes = 0;
const players = [];

// realm: the player's realm. game: 'retail' (Name-Realm ids) or 'forever'
// (no realms: ids are names, "First Last"). guild: players in the same one
// hear each other on GUILD. old: an old HearthPhoneDB.social to migrate.
async function Player(name, { realm = 'Argent Dawn', game = 'retail', guild = null, roster = [], old = null, wowstagram = false, lateChannels = false } = {}) {
  const lua = await factory.createEngine();
  lua.global.set('PLAYER_NAME', name);
  lua.global.set('REALM_NAME', realm);
  lua.global.set('BUILD_TOC', game === 'forever' ? 16001 : 120001);
  lua.global.set('GAME_CHANNELS_LATE', lateChannels);
  await lua.doString(readFileSync(join(here, 'mock.lua'), 'utf8'));
  // Everyone shares one clock (a newcomer's posts aren't "from the future").
  if (players.length) {
    await players[0].run('__ret = CLOCK');
    lua.global.set('__clock', players[0].lua.global.get('__ret'));
    await lua.doString('CLOCK = __clock');
  }
  await lua.doString(`
    ns = {}
    NOTES = {}
    HearthPhoneNotify = function(title, text, id) table.insert(NOTES, { title = title, text = text, id = id }) end
    GetGuildInfo = function() return ${guild ? JSON.stringify(guild) : 'nil'} end
    IN_GUILD = ${guild ? 'true' : 'false'}
    GUILD_ROSTER = ${JSON.stringify(roster).replace('[', '{').replace(/\]$/, '}')}
    -- Every new global the addon's files create: listed at the end.
    __ADDON_GLOBALS = {}
    setmetatable(_G, { __newindex = function(t, k, v)
      local info = debug.getinfo(2, "S")
      local src = info and info.source or ""
      if src:match("^@Core") or src:match("^@Apps") then __ADDON_GLOBALS[k] = src end
      rawset(t, k, v)
    end })
  `);
  if (wowstagram) {
    // Wowstagram loads first (HearthPhone's OptionalDeps), with its own namespace.
    await lua.doString('wgns = {} WowstagramDB = { v1 = true, demo = false }');
    for (const file of WG_FILES) {
      lua.global.set('__SRC', readFileSync(join(WG, file.replace(/\\/g, '/')), 'utf8'));
      lua.global.set('__NAME', 'WG/' + file);
      await lua.doString(`local fn, err = load(__SRC, "@" .. __NAME) if not fn then error(err) end fn("Wowstagram", wgns)`);
    }
    await lua.doString('Fire("ADDON_LOADED", "Wowstagram")');
  }
  if (old) {
    lua.global.set('__old', JSON.stringify(old));
    await lua.doString(`HearthPhoneDB = { social = ${toLua(old)} }`);
  }
  for (const file of FILES) {
    lua.global.set('__SRC', readFileSync(join(addon, file), 'utf8'));
    lua.global.set('__NAME', file);
    await lua.doString(`local fn, err = load(__SRC, "@" .. __NAME) if not fn then error(err) end fn("HearthPhone", ns)`);
  }
  lua.global.set('__check', (ok, label) => {
    if (ok) passes++; else { failures++; console.log(`  FAIL [${name}] ${label}`); }
  });
  await lua.doString(`
    function check(ok, label) __check(ok and true or false, label) end
    function TakeOutbox()
      local out = {}
      for _, e in ipairs(OUTBOX) do
        local parts = {}
        for i = 1, #e do parts[i] = tostring(e[i]) end
        table.insert(out, table.concat(parts, "\\2"))
      end
      OUTBOX = {}
      return table.concat(out, "\\1")
    end
    Fire("ADDON_LOADED", "HearthPhone")
    Fire("PLAYER_LOGIN")
    PAGE = CreateFrame("Frame", nil, UIParent)
    PhoneSocialApp:Init(PAGE)
    WGPAGE = CreateFrame("Frame", nil, UIParent)
    WGPAGE:SetSize(189, 274)
    PhoneWowstagramApp:Init(WGPAGE)
    PhonePresence:Init()
    Fire("GUILD_ROSTER_UPDATE")
    Fire("PLAYER_ENTERING_WORLD", true, false)
  `);
  // How WoW names this player to others: "Name-Realm" on Retail, the name on Forever.
  const sender = game === 'forever' ? name : `${name}-${realm.replace(/[\s-]/g, '')}`;
  const p = { name, sender, guild, lua, run: (code) => lua.doString(code), get: async (expr) => { await lua.doString(`__ret = ${expr}`); return lua.global.get('__ret'); } };
  players.push(p);
  return p;
}

function toLua(v) {
  if (v === null || v === undefined) return 'nil';
  if (typeof v === 'string') return JSON.stringify(v);
  if (typeof v === 'number' || typeof v === 'boolean') return String(v);
  if (Array.isArray(v)) return '{' + v.map(toLua).join(',') + '}';
  return '{' + Object.entries(v).map(([k, x]) => `[${JSON.stringify(k)}]=${toLua(x)}`).join(',') + '}';
}

// Move the clock on everyone and deliver what they sent, until quiet.
// Returns every message delivered: { from, prefix, msg, chatType }.
async function Tick(seconds = 0.5, rounds = 1) {
  const log = [];
  for (let r = 0; r < rounds; r++) {
    for (const p of players) await p.run(`Advance(${seconds})`);
    let any = true;
    while (any) {
      any = false;
      for (const from of players) {
        const out = await from.get('TakeOutbox()');
        if (!out) continue;
        for (const line of out.split('\x01')) {
          const [kind, prefix, msg, chatType, target] = line.split('\x02');
          if (kind !== 'addon') continue;
          any = true;
          log.push({ from: from.name, prefix, msg, chatType });
          for (const to of players) {
            if (to === from) continue;
            if (chatType === 'WHISPER' && target !== to.sender && target !== to.name) continue;
            if (chatType === 'GUILD' && (!from.guild || from.guild !== to.guild)) continue;
            if (chatType === 'CHANNEL') {
              if (!(await to.get(`CHANNELS[${JSON.stringify(target)}] ~= nil`))) continue;
            }
            to.lua.global.set('__msg', msg);
            to.lua.global.set('__from', from.sender);
            to.lua.global.set('__prefix', prefix);
            await to.run(`Fire("CHAT_MSG_ADDON", __prefix, __msg, ${JSON.stringify(chatType)}, __from)`);
          }
        }
      }
    }
  }
  return log;
}

// Hand a message to one player as if `fromSender` had sent it (a forgery test).
async function Inject(to, fromSender, cmd, fields, chatType = 'CHANNEL', saidFrom = null) {
  const US = '\x1f';
  const data = fields.join(US);
  const said = saidFrom ?? fromSender;
  to.lua.global.set('__msg', `${cmd}:${900 + Math.floor(Math.random() * 99)}:1/1@${said}#1:${data}`);
  to.lua.global.set('__from', fromSender);
  await to.run(`Fire("CHAT_MSG_ADDON", "HPSocial", __msg, ${JSON.stringify(chatType)}, __from)`);
}

function section(title) { console.log(title); }

// ---------------------------------------------------------------------------
section('Ids and names (Retail)');
const A = await Player('Flint', { guild: 'Hearth', roster: ['Flint-ArgentDawn', 'Bram-Silvermoon'] });
await A.run(`
  check(ns.Me() == "Flint-ArgentDawn", "my id has the realm without spaces: " .. tostring(ns.Me()))
  check(ns.Display("Flint-ArgentDawn") == "Flint", "own realm hidden")
  check(ns.Display("Bram-Silvermoon") == "Bram-Silvermoon", "other realm shown")
  check(ns.Id("Bram", "Silver Moon") == "Bram-SilverMoon", "realm spaces dropped")
`);

section('Joining');
const B = await Player('Bram', { realm: 'Silvermoon', guild: 'Hearth', roster: ['Flint-ArgentDawn', 'Bram-Silvermoon'] });
const C = await Player('Cora', { roster: [] });
await Tick(1, 12);
for (const p of [A, B, C]) {
  await p.run(`check(GetChannelName("HearthPhoneSocial") > 0, "joined the realm channel")`);
}

section('Posting reaches everyone');
await A.run(`POST1 = ns.Social.Post("Hello realm :happy: @Bram-Silvermoon").id`);
const id1 = await A.get('POST1');
await Tick(1, 3);
for (const p of [B, C]) {
  await p.run(`
    local post = ns.Social.Find(${JSON.stringify(id1)})
    check(post and post.text == "Hello realm :happy: @Bram-Silvermoon", "post arrived")
    check(post and post.author == "Flint-ArgentDawn" and not post.unv, "from its author, confirmed")
  `);
}
await B.run(`check(#NOTES == 1 and NOTES[1].id == "social:" .. ${JSON.stringify(id1)}, "the mention notifies Bram once")`);

section('Comments, likes, notifications');
await B.run(`ns.Social.Comment(${JSON.stringify(id1)}, "Hi Flint!") ns.Social.Like(${JSON.stringify(id1)}, true)`);
await Tick(1, 3);
await A.run(`
  local post = ns.Social.Find(${JSON.stringify(id1)})
  check(#post.comments == 1 and post.comments[1].author == "Bram-Silvermoon", "comment arrived")
  check(ns.Social.Likes(post) == 1 and ns.Social.Liked(post, "Bram-Silvermoon"), "like arrived")
  check(#NOTES == 2, "comment + like notify the author: " .. #NOTES)
`);
await C.run(`check(ns.Social.Likes(ns.Social.Find(${JSON.stringify(id1)})) == 1, "everyone sees the like")`);

section('Only the owner changes things');
// Cora forges a delete of Flint's post, an edit, and a like in Bram's name.
await Inject(B, 'Cora-ArgentDawn', 'D', [id1, '2000']);
await Inject(B, 'Cora-ArgentDawn', 'P', [id1, 'Flint-ArgentDawn', 'MAGE', '1000', '99999', 'HACKED', '', '', '']);
await Inject(B, 'Cora-ArgentDawn', 'L', [id1, 'Flint-ArgentDawn', '5000']);
await B.run(`
  local post = ns.Social.Find(${JSON.stringify(id1)})
  check(post ~= nil, "a delete from someone else is ignored")
  check(post and post.text ~= "HACKED", "an edit from someone else is ignored")
  check(post and not ns.Social.Liked(post, "Flint-ArgentDawn"), "a like in someone else's name is ignored")
  check(ns.db.strikes["Cora-ArgentDawn"] ~= nil, "and the faker gets strikes")
`);
await A.run(`ns.Social.Edit(${JSON.stringify(id1)}, "Hello realm (edited)")`);
await Tick(1, 3);
await B.run(`check(ns.Social.Find(${JSON.stringify(id1)}).text == "Hello realm (edited)", "the author's edit arrives")`);

section('Guild feed');
await A.run(`GPOST = ns.Social.Post("Raid at 8", "guild").id`);
const gid = await A.get('GPOST');
await Tick(1, 3);
await B.run(`
  local post = ns.Social.Find(${JSON.stringify(gid)})
  check(post and post.share == "guild", "a guildmate on another realm gets the guild-only post")
  local inGuild = false
  for _, p in ipairs(ns.Social.List("guild")) do if p.id == ${JSON.stringify(id1)} then inGuild = true end end
  check(inGuild, "the Guild feed has guildmates' normal posts too")
  local inRealm = false
  for _, p in ipairs(ns.Social.List("all")) do if p.id == ${JSON.stringify(gid)} then inRealm = true end end
  check(not inRealm, "a guild-only post stays out of the Realm feed")
`);
await C.run(`check(ns.Social.Find(${JSON.stringify(gid)}) == nil, "someone outside the guild never gets it")`);
// A guild-only post that comes over the realm channel is refused.
await Inject(C, 'Flint-ArgentDawn', 'P', ['zzz1', 'Flint-ArgentDawn', 'MAGE', '1000', '0', 'sneaky', '', '', 'g']);
await C.run(`check(ns.Social.Find("zzz1") == nil, "a guild-only post on the realm channel is refused")`);

section('Delete');
await A.run(`ns.Social.Delete(${JSON.stringify(id1)})`);
await Tick(1, 3);
for (const p of [B, C]) await p.run(`check(ns.Social.Find(${JSON.stringify(id1)}) == nil, "the author's delete arrives")`);

section('Spam limit: at most 6 new posts a minute per sender');
for (let i = 0; i < 8; i++) await Inject(C, 'Bram-Silvermoon', 'P', [`spam${i}`, 'Bram-Silvermoon', 'MAGE', String(await C.get('time()')), '0', `spam ${i}`, '', '', '']);
await C.run(`
  local n = 0
  for i = 0, 7 do if ns.Social.Find("spam" .. i) then n = n + 1 end end
  check(n == 6, "6 of 8 new posts in a burst are taken: " .. n)
`);

section('A late joiner syncs, and only a few answer');
// Flint posts like a person would (not 6 in a minute), then time passes.
for (let i = 0; i < 8; i++) { await A.run(`ns.Social.Post("post ${i}")`); await Tick(11, 1); }
await Tick(60, 12);
const D = await Player('Dane', { guild: null });
const log = await Tick(1, 40);
const answerers = new Set(log.filter(m => m.msg.startsWith('P:') && m.from !== 'Flint').map(m => m.from));
await D.run(`
  local n = 0
  for _, p in ipairs(ns.db.posts) do if p.author == "Flint-ArgentDawn" then n = n + 1 end end
  check(n >= 8, "the newcomer got Flint's realm posts: " .. n)
  local gotGuild = false
  for _, p in ipairs(ns.db.posts) do if p.share == "guild" then gotGuild = true end end
  check(not gotGuild, "but no guild-only ones")
`);
if (answerers.size <= 3) passes++; else { failures++; console.log(`  FAIL only a few answer the hello: ${[...answerers]}`); }
// Relayed posts are checked with their author (vouching) and confirmed.
await Tick(20, 6);
await D.run(`
  local unv = 0
  for _, p in ipairs(ns.db.posts) do if p.unv then unv = unv + 1 end end
  check(unv == 0, "relayed posts were confirmed by their author: " .. unv .. " left")
`);

section('The author alone answers with all his older posts');
// Only Flint answers this time (the others stay quiet): his own posts in a
// sync must not hit the 6-a-minute limit for new posts.
for (const p of [B, C, D]) await p.run(`ns.Social.Answer = function() end`);
const H = await Player('Hale', { guild: null });
await Tick(1, 40);
await H.run(`
  local n = 0
  for _, p in ipairs(ns.db.posts) do if p.author == "Flint-ArgentDawn" then n = n + 1 end end
  check(n >= 8, "all of Flint's posts arrived from Flint himself: " .. n)
`);

section('Profiles');
await A.run(`ns.Social.SetBio("Gnome mage :cool:")`);
await Tick(1, 3);
await B.run(`
  local prof = ns.Social.Profile("Flint-ArgentDawn")
  check(prof.bio == "Gnome mage :cool:" and prof.class == "WARRIOR", "the bio and class arrive")
`);

section('The phone screens');
await B.run(`
  PhoneSocialApp:OnShow()
  local shown = 0
  for _, f in ipairs(PAGE._children) do end
  PhoneSocialApp:RefreshFeed()
  PhoneSocialApp:OpenPostById(${JSON.stringify(gid)})
  check(true, "feed and post page draw without errors")
`);
await C.run(`
  PhoneSocialApp:OnShow()
  PhoneSocialApp:RefreshFeed()
  PhoneSocialApp:RefreshProfile()
  check(true, "a player without a guild: feed and profile draw")
`);

section('Text from anyone is cleaned');
await Inject(C, 'Bram-Silvermoon', 'P', ['evil1', 'Bram-Silvermoon', 'MAGE', '1001', '0', '|cffff0000red|r |Hitem:1|h[x]|h line\nbreak', '', '', '']);
await C.run(`
  local post = ns.Social.Find("evil1")
  check(post and not post.text:find("|", 1, true) and not post.text:find("\\n"), "no colour codes, links or line breaks: " .. tostring(post and post.text))
`);

section('Migrating the old Social app');
const E = await Player('Eve', {
  realm: 'Argent Dawn',
  old: {
    posts: [
      { id: 1712345678123, author: 'Eve-Argent Dawn', authorClass: 'PRIEST', text: 'my old post', timestamp: 900, comments: [
        { author: 'Flint-Argent Dawn', authorClass: 'MAGE', text: 'old comment', timestamp: 905 }] },
      { id: 1712345678456, author: 'Flint-Argent Dawn', authorClass: 'MAGE', text: 'theirs', timestamp: 800, comments: [] },
    ],
    profile: { bio: 'old bio' },
  },
});
await E.run(`
  check(HearthPhoneDB.social == nil, "the old data is converted and removed")
  local mine = ns.Social.List("Eve-ArgentDawn")
  check(#mine == 1 and mine[1].text == "my old post", "my old post is mine, with the new id form")
  check(mine[1] and mine[1].comments[1].author == "Flint-ArgentDawn", "comment authors converted")
  check(ns.my.me.bio == "old bio", "the bio came along")
  check(#ns.Social.List("Flint-ArgentDawn") >= 1, "others' old posts kept")
`);

section('WoW Forever: two-word names, no realms');
const F = await Player('Zal Arer', { game: 'forever', realm: 'Normal' });
const G = await Player('Tor Vane', { game: 'forever', realm: 'Normal' });
await Tick(1, 12);
await F.run(`
  check(ns.FOREVER and ns.Me() == "Zal Arer", "the id is the name: " .. tostring(ns.Me()))
  FPOST = ns.Social.Post("hey @Tor Vane").id
`);
await Tick(1, 3);
await G.run(`
  local post = ns.Social.Find(FPOST or "")
  local found
  for _, p in ipairs(ns.db.posts) do if p.author == "Zal Arer" then found = p end end
  check(found and found.text == "hey @Tor Vane", "the post arrives with a two-word author")
  check(#NOTES >= 1, "a two-word @mention notifies")
`);

section('Names on Retail: realms');
await A.run(`
  check(ns.SenderId("Bram-Silvermoon") == "Bram-Silvermoon", "Name-Realm stays")
  check(ns.SenderId("Cid") == "Cid-ArgentDawn", "a bare name is on your own realm")
  check(ns.IsMe("Flint") and ns.IsMe("Flint-ArgentDawn") and not ns.IsMe("Flint-Silvermoon"), "me with or without my realm, not a namesake elsewhere")
  check(PhonePresence.NamesMatch("Bob", "Bob-ArgentDawn") and not PhonePresence.NamesMatch("Bob-Silvermoon", "Bob-ArgentDawn"), "same-named players on two realms are two people")
  check(ns.FriendId("Bram", "Silver Moon") == "Bram-SilverMoon" and ns.FriendId("Cid", "Argent Dawn") == "Cid-ArgentDawn", "friend ids from character + realm names")
  FRIENDS = { "Bram-Silvermoon", "Cid" }
  local list = PhoneFriends:GetList()
  local ids = {}
  for _, f in ipairs(list) do ids[f.id] = PhoneFriends:WhisperTarget(f) end
  check(ids["Bram-Silvermoon"] == "Bram-Silvermoon" and ids["Cid-ArgentDawn"] == "Cid-ArgentDawn", "friends are whispered by their full id")
`);

section('Names on WoW Forever: two words, no realms');
await F.run(`
  check(ns.SenderId("Tor Vane") == "Tor Vane", "a two-word name stays whole")
  check(ns.SenderId("Ann-Marie Lee") == "Ann-Marie Lee", "a dash in a name is never a realm")
  check(ns.FriendId("Tor Vane", "Normal") == "Tor Vane", "a friend's ruleset never becomes part of their id")
  check(ns.IsMe("Zal Arer") and not ns.IsMe("Zal"), "me by my whole name")
  check(not ns.Me():find("Normal"), "my id has no ruleset: " .. ns.Me())
  FRIENDS = { "Tor Vane", "Ann-Marie Lee" }
  local list = PhoneFriends:GetList()
  local ok = 0
  for _, f in ipairs(list) do
    if (f.id == "Tor Vane" or f.id == "Ann-Marie Lee") and PhoneFriends:WhisperTarget(f) == f.id and f.charName == f.id then ok = ok + 1 end
  end
  check(ok == 2, "friend names stay whole, and are whispered as they are: " .. ok)
`);

section('Presence: who has HearthPhone (Forever names)');
await G.run(`FRIENDS = { "Zal Arer" } C_FriendList.GetFriendInfoByIndex = function(i) return FRIENDS[i] and { name = FRIENDS[i], connected = true } or nil end`);
await F.run(`FRIENDS = { "Tor Vane" } C_FriendList.GetFriendInfoByIndex = function(i) return FRIENDS[i] and { name = FRIENDS[i], connected = true } or nil end`);
await G.run(`PhonePresence:PingFriends()`);
await Tick(1, 3);
await G.run(`check(PhonePresence:HasAddon("Zal Arer"), "the ping's answer marks my friend as a HearthPhone user")`);
await F.run(`check(PhonePresence:HasAddon("Tor Vane") and not PhonePresence:HasAddon("Tor"), "and they know me, by my whole name only")`);

section('Tetris: Guideline rules');
await A.run(`
  HearthPhoneDB = HearthPhoneDB or {}
  local T = PhoneTetrisGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 259)
  PhoneTetrisGame:Init(page)
  page._scripts.OnUpdate(page, 0.01)        -- builds the grid
  T.Start()
  local g = T.g
  -- 7-bag: the first 7 pieces are all different
  local seen, kinds = {}, { g.piece.kind }
  for i = 1, 6 do kinds[#kinds + 1] = g.queue[i] end
  for _, k in ipairs(kinds) do seen[k] = true end
  local n = 0 for _ in pairs(seen) do n = n + 1 end
  check(n == 7, "7-bag: one of each piece in the first seven: " .. table.concat(kinds, ""))
  -- The Guideline gravity curve
  check(math.abs(T.Gravity(1) - 1) < 1e-9 and T.Gravity(10) < 0.07 and T.Gravity(10) > 0.06, "gravity: 1 s per row at level 1, ~0.064 s at level 10")
  -- Turning both ways (a T in open space)
  g.piece = { kind = "T", rot = 0, x = 3, y = 5, resets = 0, lockT = 0, lowest = 5 }
  T.Key("UP") T.KeyUp("UP")
  check(g.piece.rot == 1, "Up turns right")
  T.Key("Z") T.KeyUp("Z") T.Key("Z") T.KeyUp("Z")
  check(g.piece.rot == 3, "Z turns left")
  -- Hold: once per piece
  local before = g.piece.kind
  T.Key("C") T.KeyUp("C")
  check(g.hold == before and g.holdUsed, "C holds the piece")
  local now = g.piece.kind
  T.Key("C") T.KeyUp("C")
  check(g.piece.kind == now, "only one hold per piece")
  -- Lock delay: resting on the floor, it doesn't lock at once
  g.piece = { kind = "O", rot = 0, x = 4, y = 18, resets = 0, lockT = 0, lowest = 18 }
  g.fall = 0
  T.Step(0.2)
  check(g.piece and g.piece.kind == "O" and g.piece.y == 18, "a landed piece waits (lock delay)")
  T.Key("LEFT") T.KeyUp("LEFT")
  T.Step(0.4)
  check(g.piece and g.piece.kind == "O", "moving resets the lock delay")
  T.Step(0.2)
  check(g.board[19][3] == "O", "then it locks")
  -- A line clear: fill row 19 but two cells, drop an O into them
  for y = 0, 19 do g.board[y] = {} end
  for x = 0, 9 do if x ~= 4 and x ~= 5 then g.board[19][x] = "J" g.board[18][x] = "J" end end
  g.piece = { kind = "O", rot = 0, x = 4, y = 0, resets = 0, lockT = 0, lowest = 0 }
  g.lines, g.level, g.score = 9, 1, 0
  T.Key("SPACE") T.KeyUp("SPACE")
  check(g.flashRows and #g.flashRows == 2, "a hard drop fills two lines")
  T.Step(0.5)
  check(g.lines == 11 and g.level == 2, "lines counted, level 2 after 10 lines: " .. g.lines .. "/" .. g.level)
  check(g.score >= 300, "a Double scores 300 x level: " .. g.score)
  check(next(g.board[19]) == nil, "the cleared rows are gone")
`);

section('Candy Crush: bombs, levels, reset');
await A.run(`
  local C = PhoneCandyCrushGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneCandyCrushGame:Init(page)
  C.StartLevel(1)
  local grid = C.grid()
  -- Two bombs next to each other: setting off one sets off the other
  for c = 1, 7 do for r = 1, 8 do grid[c][r] = ((c + r) % 6) + 1 end end
  grid[3][3], grid[4][3] = C.BOMB, C.BOMB
  local cleared, gone = C.Explode({ { c = 3, r = 3 } })
  check(#gone == 2 and grid[4][3] == 0 and grid[5][4] == 0, "a bomb in a blast goes off too (chain)")
  -- Level complete happens once, however many times it's checked
  C.StartLevel(1)
  C.setScore(999999)
  C.CheckLevelComplete()
  C.CheckLevelComplete()
  check(C.state().processing, "the board takes no moves after Level Complete")
  Advance(2)
  check(C.state().level == 2, "and goes up one level, not two: " .. C.state().level)
  -- Reset cancels a running cascade
  C.StartLevel(1)
  grid = C.grid()
  for c = 1, 7 do for r = 1, 8 do grid[c][r] = ((c * 2 + r) % 6) + 1 end end
  grid[1][1], grid[2][1], grid[3][2] = 1, 1, 1  -- swapping (3,1)/(3,2) makes a row of three
  grid[3][1] = 2
  C.TrySwap(3, 1, 3, 2)
  check(C.state().processing, "a matching swap starts the cascade")
  C.StartLevel(1)
  Advance(3)
  check(C.state().score == 0 and not C.state().processing, "Reset stops the old cascade: no points land on the new board")
`);

section('Minesweeper: first click, chording, winning, the clock');
await A.run(`
  local M = PhoneMinesweeperGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  PhoneMinesweeperGame:Init(page)
  PhoneMinesweeperGame:OnShow()
  M.Left(4, 5)
  local safe = true
  for dc = -1, 1 do for dr = -1, 1 do if M.grid[4 + dc][5 + dr] == -1 then safe = false end end end
  check(safe and M.revealed[4][5], "the first click and its neighbours are never mines")
  -- Chording: flag every mine next to an open number, then click the number
  local cc, rr
  for c = 1, 8 do for r = 1, 10 do
    if not cc and M.revealed[c][r] and M.grid[c][r] > 0 then cc, rr = c, r end
  end end
  if cc then
    for dc = -1, 1 do for dr = -1, 1 do
      local nc, nr = cc + dc, rr + dr
      if nc >= 1 and nc <= 8 and nr >= 1 and nr <= 10 and M.grid[nc][nr] == -1 then M.Right(nc, nr) end
    end end
    M.Left(cc, rr)
    local closed = 0
    for dc = -1, 1 do for dr = -1, 1 do
      local nc, nr = cc + dc, rr + dr
      if nc >= 1 and nc <= 8 and nr >= 1 and nr <= 10 and not M.revealed[nc][nr] and not M.flagged[nc][nr] then closed = closed + 1 end
    end end
    check(closed == 0 and not M.state().over, "clicking a number with its flags placed opens the rest around it")
  end
  -- Leaving and coming back keeps the clock going
  PhoneMinesweeperGame:OnHide()
  check(not M.state().ticking, "the clock stops while the app is closed")
  PhoneMinesweeperGame:OnShow()
  check(M.state().ticking, "and starts again when it's opened mid-game")
  -- Win: open every safe cell
  for c = 1, 8 do for r = 1, 10 do if M.grid[c][r] ~= -1 and not M.revealed[c][r] then M.Left(c, r) end end end
  local mineShown = false
  for c = 1, 8 do for r = 1, 10 do if M.grid[c][r] == -1 and (M.revealed[c][r] or not M.flagged[c][r]) then mineShown = true end end end
  check(M.state().won and not mineShown, "a win shows the mines flagged, not blown up")
  check(HearthPhoneDB.minesBest ~= nil, "the best time is saved")
`);

section('Snake: tail, quick turns, restart');
await A.run(`
  local S = PhoneSnakeGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  PhoneSnakeGame:Init(page)
  PhoneSnakeGame:OnShow()
  S.Key("SPACE")
  check(S.state().running, "Space starts a game")
  -- A square snake chasing its own tail: the tail moves away, so no crash
  S.setSnake({ { x = 5, y = 5 }, { x = 5, y = 6 }, { x = 6, y = 6 }, { x = 6, y = 5 } })
  S.state().dir.x, S.state().dir.y = 1, 0   -- (heading right, into where the tail is now)
  S.setFood(1, 1)
  S.Tick()
  check(S.state().running and S.state().snake[1].x == 6 and S.state().snake[1].y == 5, "moving into the tail's old cell is fine")
  -- Two quick turns both count (up, then left)
  S.setSnake({ { x = 8, y = 10 }, { x = 7, y = 10 }, { x = 6, y = 10 } })
  S.state().dir.x, S.state().dir.y = 1, 0
  S.Key("UP") S.Key("LEFT")
  check(#S.state().turns == 2, "a quick double turn is queued, not lost")
  S.Tick() S.Tick()
  check(S.state().snake[1].x == 7 and S.state().snake[1].y == 9, "and both are taken, one per step")
  -- Crash into the wall; a held arrow key doesn't restart
  S.setSnake({ { x = 1, y = 3 }, { x = 2, y = 3 } })
  S.state().dir.x, S.state().dir.y = -1, 0
  S.Tick()
  check(S.state().over, "the wall ends the game")
  S.Key("LEFT")
  S.Key("SPACE")
  check(S.state().over, "no restart from a held key or right after the crash")
  Advance(1)
  S.Key("SPACE")
  check(S.state().running and not S.state().over, "Space a moment later starts again")
`);

section('Tic-Tac-Toe: the easy computer, checked moves, score');
await A.run(`
  local T = PhoneTicTacToeGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneTicTacToeGame:Init(page)
  -- Easy computer: takes a win, blocks a loss
  local b = T.board
  for i = 1, 9 do b[i] = nil end
  b[1], b[2] = "O", "O"  b[4], b[5] = "X", "X"
  check(T.Easy() == 3, "it wins when it can")
  for i = 1, 9 do b[i] = nil end
  b[1], b[2] = "X", "X"  b[5] = "O"
  check(T.Easy() == 3, "it blocks your win")
  -- A game against a friend: I'm X and go first
  T.StartPvP("Bram-Silvermoon", true)
  T.Data("Bram-Silvermoon", "5")
  check(T.board[5] == nil, "a move from them on my turn is ignored")
  T.Click(1)
  T.Data("Bram-Silvermoon", "1")
  check(T.board[1] == "X", "a move on a taken square is ignored")
  T.Data("Bram-Silvermoon", "5")
  check(T.board[5] == "O" and T.state().turn == "X", "their move on their turn counts")
  T.Data("Bram-Silvermoon", "RESET")
  check(T.board[1] == "X", "a rematch can't wipe a game in progress")
  -- Play it out: X 1,2,3 wins
  T.Click(2) T.Data("Bram-Silvermoon", "9") T.Click(3)
  check(T.state().over and T.state().tally.me == 1, "a win counts in the score line")
`);

section('Chess: the rules, a friend, the computer');
await A.run(`
  local T = PhoneChessGame._test
  local R, Sq = T.R, T.Sq
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneChessGame:Init(page)
  -- The rules: move counts from the start (perft)
  local function Perft(pos, d)
    if d == 0 then return 1 end
    local n = 0
    for _, m in ipairs(R.Moves(pos)) do n = n + Perft(R.Apply(pos, m), d - 1) end
    return n
  end
  local start = R.NewPosition()
  check(Perft(start, 1) == 20 and Perft(start, 2) == 400 and Perft(start, 3) == 8902, "perft 20 / 400 / 8902 from the start")
  local function Click(name) T.Click(Sq(name)) end
  -- A friend: I'm White (I challenged), Fool's mate against me
  T.Friend("Bram-Silvermoon", true)
  check(T.state().mySide == "w" and T.state().gameNo == 1, "the challenger plays White")
  T.Data("Bram-Silvermoon", "M:1:1:e7e5")
  check(T.state().ply == 0, "a move from them on my turn is ignored")
  Click("f2") Click("f3")
  check(T.state().ply == 1 and T.state().pending and T.state().pending.text == "f2f3", "my move waits for their answer")
  T.Data("Bram-Silvermoon", "M:1:2:e7e4")
  check(T.state().ply == 1, "an illegal move from them is ignored")
  T.Data("Bram-Silvermoon", "M:1:3:e7e5")
  check(T.state().ply == 1, "a move with the wrong number is ignored")
  T.Data("Bram-Silvermoon", "A:1:1")
  check(T.state().pending == nil, "their answer clears my waiting move")
  T.Data("Bram-Silvermoon", "M:1:2:e7e5")
  check(T.state().ply == 2 and T.state().pos.board[Sq("e5")] == "p", "their move counts")
  T.Data("Bram-Silvermoon", "M:1:2:e7e5")
  check(T.state().ply == 2, "a resent move is played once")
  Click("g2") Click("g4")
  T.Data("Bram-Silvermoon", "M:1:4:d8h4")
  local st = T.state()
  check(st.over and st.tally.them == 1 and st.result:find("Checkmate"), "Fool's mate: they win, the score counts it")
  -- Rematch: colours swap; a NEW of theirs mid-game changes nothing
  T.New()
  check(T.state().gameNo == 2 and T.state().mySide == "b" and not T.state().over, "rematch: I play Black")
  T.Data("Bram-Silvermoon", "NEW:3")
  check(T.state().gameNo == 2, "no rematch while a game runs")
  T.Data("Bram-Silvermoon", "M:1:1:e2e4")
  check(T.state().ply == 0, "a move from the old game is ignored")
  T.Data("Bram-Silvermoon", "M:2:1:e2e4")
  check(T.state().ply == 1, "their first move as White")
  T.Data("Bram-Silvermoon", "RESIGN:2")
  check(T.state().over and T.state().tally.me == 1, "they resign: I win")
  -- Promotion: a click asks which piece
  T.New()
  local pos = T.state().pos
  for i = 1, 64 do pos.board[i] = "" end
  pos.board[Sq("e1")], pos.board[Sq("h8")], pos.board[Sq("a7")] = "K", "k", "P"
  pos.castle, pos.side = "", "w"
  check(T.state().mySide == "w", "White again")
  Click("a7") Click("a8")
  check(T.PromoShown() and T.state().ply == 0, "promotion asks first")
  T.Promo(2)
  check(T.state().pos.board[Sq("a8")] == "R" and T.state().pending.text == "a7a8r", "a rook, sent as a7a8r")
  -- The computer answers; resigning counts as a loss
  T.SetLevel("hard")
  T.Computer()
  Click("e2") Click("e4")
  Advance(1)
  check(T.state().ply == 2 and not T.state().pvp, "the computer answers")
  local before = T.state().tally.them
  T.Resign()
  check(T.state().over and T.state().tally.them == before + 1, "resigning to the computer counts")
  T.New()
  check(T.state().mySide == "b", "the colours swap against the computer too")
  Advance(1)
  check(T.state().ply == 1, "the computer opens as White")
`);

section('Bomberman: the arena, bombs, keys, the computers');
await A.run(`
  local G = PhoneBombermanGame._test
  local BM = G.BM
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneBombermanGame:Init(page)
  PhoneBombermanGame:OnShow()
  -- The arena
  local st = BM.New({ seed = 7, seats = 4, cpus = { [2] = true, [3] = true, [4] = true } })
  check(st.grid[1][1] == "#" and st.grid[3][3] == "#" and st.grid[2][2] == "" and st.grid[2][3] == "" and st.grid[3][2] == "", "walls, and the start corners are clear")
  -- A bomb: breaks the brick next to it after the fuse, and catches whoever stands in it
  local t = BM.New({ seed = 1, seats = 2 })
  t.grid[2][4] = "b"
  t.players[2].alive = true
  BM.Command(t, 1, { type = "bomb" })
  BM.Step(t)
  check(#t.bombs == 1, "a bomb is dropped")
  for i = 1, BM.FUSE do BM.Step(t) end
  check(t.grid[2][4] == "" and #t.bombs == 0, "the blast breaks the brick")
  check(not t.players[1].alive and t.over and t.winner == 2, "standing on your own bomb: you're out, the other wins")
  -- Keys: the last direction held wins; letting go stands still
  G.New()
  G.Key("RIGHT")
  check(G.state().dir == "R" and G.state().st.players[1].want == "R", "an arrow key walks")
  G.Key("S")
  check(G.state().dir == "D", "the last key pressed wins")
  G.KeyUp("S")
  check(G.state().dir == "R", "back to the key still held")
  G.KeyUp("RIGHT")
  check(G.state().dir == "" and G.state().st.players[1].want == "", "nothing held: stand still")
  G.Key("P")
  check(G.state().paused, "P pauses")
  local time = G.state().st.time
  G.Loop(0.5)
  check(G.state().st.time == time, "a paused round doesn't run")
  G.Key("P")
  G.Loop(0.07)
  check(G.state().st.time == time + 1, "and goes on")
  -- Winning counts
  local wins = G.state().wins
  for seat = 2, #G.state().st.players do G.state().st.players[seat].alive = false end
  G.Loop(0.06)
  check(not G.state().running and G.state().wins == wins + 1, "last one standing: a win is counted")
  -- The computers play a whole round on their own and it ends
  local c = BM.New({ seed = 99, seats = 4, cpus = { [1] = true, [2] = true, [3] = true, [4] = true } })
  local steps = 0
  while not c.over and steps < BM.LIMIT + 3000 do BM.Step(c) steps = steps + 1 end
  check(c.over, "a computers-only round ends (" .. steps .. " steps)")
  -- Leaving the app pauses
  G.New()
  PhoneBombermanGame:OnHide()
  check(G.state().paused, "leaving the app pauses the round")
`);

section('Loot Ninja: slicing, bombs, lives, combos');
await A.run(`
  local G = PhoneLootNinjaGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 273)
  PhoneLootNinjaGame:Init(page)
  G.Start()
  G.clear()
  -- A piece cut by the blade scores
  local o = G.Spawn("loot", 90, 0, 0)
  o.y = 100
  G.NewSwipe()
  G.Swipe(60, 100, 120, 100)
  check(o.cut and G.state().score == 1, "a slice through a piece scores")
  G.Swipe(60, 100, 120, 100)
  check(G.state().score == 1, "a piece is cut only once")
  G.Swipe(60, 140, 120, 140)
  -- A miss: the blade passes too far away
  local m = G.Spawn("loot", 90, 0, 0)
  m.y = 60
  G.Swipe(60, 100, 120, 100)
  check(not m.cut, "the blade far away misses")
  -- Falling back down whole costs a life; cut pieces don't
  G.Loop(0.1) for i = 1, 30 do G.Loop(0.1) end
  check(G.state().lives == 2, "whole loot falling down costs a life (lives " .. G.state().lives .. ")")
  check(#G.state().objs == 0, "fallen pieces are gone")
  -- A combo: three in one swipe
  G.clear()
  local before = G.state().score
  for i = 1, 3 do local p = G.Spawn("loot", 40 + i * 30, 0, 0) p.y = 120 end
  G.NewSwipe()
  G.Swipe(20, 120, 170, 120)
  check(G.state().score == before + 4, "three in one swipe: the third counts double")
  -- A bomb ends the round
  G.clear()
  local b = G.Spawn("bomb", 90, 0, 0)
  b.y = 80
  G.Swipe(60, 80, 120, 80)
  check(G.state().over and not G.state().running, "slicing a bomb ends the round")
  check(G.state().best >= G.state().score and G.state().best > 0, "the best score is kept")
  -- Three lives lost ends it too
  G.Start()
  G.clear()
  for i = 1, 3 do local p = G.Spawn("loot", 30 * i, 0, 0) p.y = -30 p.vy = -10 end
  G.Loop(0.05)
  check(G.state().lives == 0 and G.state().over, "three pieces dropped: game over")
  -- Waves come by themselves
  G.Start()
  for i = 1, 40 do G.Loop(0.05) end
  check(#G.state().objs > 0, "loot is thrown up")
  PhoneLootNinjaGame:OnHide()
  check(G.state().paused, "leaving the app pauses the round")
`);

section('Battleship: checked shots, sealed boards, the computer');
await A.run(`
  local B = PhoneBattleshipGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneBattleshipGame:Init(page)
  local sent = {}
  local origSend = PhoneGameChallenge.SendGameData
  PhoneGameChallenge.SendGameData = function(_, d) table.insert(sent, d) end
  -- My fleet; it's their turn
  local grid, ships = B.MkGrid(), {}
  B.AutoPlace(grid, ships)
  B.set({ phase = "battle", myTurn = false, myGrid = grid, myShips = ships, myHits = B.MkEmpty() })
  B.Data("Bram", "FIRE,9,1")
  B.Data("Bram", "FIRE,0,3")
  check(#sent == 0, "shots off the board are ignored (no error)")
  -- A ship cell
  local sr, sc
  for r = 1, 8 do for c = 1, 8 do if not sr and grid[r][c] ~= 0 then sr, sc = r, c end end end
  B.Data("Bram", "FIRE," .. sr .. "," .. sc)
  check(#sent == 1 and sent[1]:match("^HIT") or sent[1]:match("^SUNK"), "a shot on their turn is answered: " .. tostring(sent[1]))
  local hitsBefore = ships[grid[sr][sc]].hits
  B.Data("Bram", "FIRE," .. sr .. "," .. sc)
  check(#sent == 2 and sent[2] == sent[1] and ships[grid[sr][sc]].hits == hitsBefore, "the same shot again gets the same answer, not a second hit")
  B.set({ myTurn = true })
  -- A square not shot yet (a repeat of an earlier shot is answered again, on purpose)
  local fr, fc = 1, 1
  if fr == sr and fc == sc then fc = 2 end
  B.Data("Bram", "FIRE," .. fr .. "," .. fc)
  check(#sent == 2, "a shot on my turn is ignored")
  -- Answers only for the shot I fired
  B.set({ pendingShot = { r = 4, c = 4, tries = 1 }, enemyView = B.MkEmpty(), theirAnswers = {} })
  B.Data("Bram", "HIT,2,2")
  check(B.get().enemyView[2][2] == nil, "an answer for a shot I didn't fire is ignored")
  B.Data("Bram", "MISS,4,4")
  check(B.get().enemyView[4][4] == "miss" and B.get().pendingShot == nil, "the answer to my shot counts")
  -- Sealed boards: honest, changed board, lying answers
  local board = string.rep("0", 62) .. "11"
  B.set({ theirSeal = B.Hash("salt1", board), theirAnswers = { ["8,8"] = "hit", ["1,1"] = "miss" } })
  check(B.CheckReveal("salt1", board) == true, "an honest board checks out")
  check(B.CheckReveal("salt1", string.rep("0", 64)) == false, "a different board than the sealed one doesn't")
  B.set({ theirAnswers = { ["8,8"] = "miss" } })
  check(B.CheckReveal("salt1", board) == false, "a 'miss' on a ship cell is caught")
  -- The computer: two hits in a line -> keeps going along the line
  local g2, s2 = B.MkGrid(), {}
  for c = 2, 5 do g2[3][c] = 1 end
  s2[1] = { name = "Battleship", size = 4, cells = { {3,2}, {3,3}, {3,4}, {3,5} }, hits = 2, sunk = false }
  local shots, hits = B.MkEmpty(), B.MkEmpty()
  shots[3][3], shots[3][4], hits[3][3], hits[3][4] = true, true, "hit", "hit"
  B.set({ myGrid = g2, myShips = s2, aiShots = shots, myHits = hits })
  local r, c = B.Pick()
  check(r == 3 and (c == 2 or c == 5), "after two hits in a row it follows the line: " .. r .. "," .. c)
  -- Hunting: checkerboard cells
  local even = true
  B.set({ myShips = {}, aiShots = B.MkEmpty(), myHits = B.MkEmpty() })
  for i = 1, 20 do local rr, cc = B.Pick() if (rr + cc) % 2 ~= 0 then even = false end end
  check(even, "hunting, it fires on a checkerboard")
  PhoneGameChallenge.SendGameData = origSend
`);

section('Wordle: word bag, stats, no free re-roll');
await A.run(`
  local W = PhoneWordleGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneWordleGame:Init(page)
  PhoneWordleGame:OnShow()
  local seen, repeats = {}, 0
  for i = 1, #W.WORDS do
    local w = W.word()
    if seen[w] then repeats = repeats + 1 end
    seen[w] = true
    W.New()
  end
  check(repeats == 0, "no word comes twice until all have been played")
  local st = W.Stats()
  local before = st.played
  local w = W.word()
  for i = 1, 5 do W.Type(w:sub(i, i)) end
  W.Enter()
  check(st.won >= 1 and st.streak >= 1, "a win counts, with a streak")
  W.New()
  W.Type("A")
  W.New()
  check(st.streak == 0 and st.played == before + 2, "giving up on a started word counts as a loss")
`);

section('Space Invaders: frame rate, who shoots, landing');
await A.run(`
  local S = PhoneSpaceShooterGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneSpaceShooterGame:Init(page)
  -- The same second at 10 fps and at 100 fps moves the aliens the same
  local function Run(fps)
    math.randomseed(7)
    S.Start()
    for i = 1, fps * 3 do S.Tick(1 / fps) end
    local a = S.state().aliens[1]
    return a.x .. "," .. a.y
  end
  local slow, fast = Run(10), Run(100)
  check(slow == fast, "3 seconds at 10 fps = 3 seconds at 100 fps: " .. slow .. " / " .. fast)
  -- Only the lowest alien of a column shoots
  S.Start()
  local st = S.state()
  for _, a in ipairs(st.aliens) do a.alive = (a.x == st.aliens[1].x) end
  local lowestY = 0
  for _, a in ipairs(st.aliens) do if a.alive and a.y > lowestY then lowestY = a.y end end
  local seen, ok = 0, true
  for i = 1, 40 do
    S.Tick(0.05)
    for _, b in ipairs(S.state().bullets) do
      seen = seen + 1
      if b.y < lowestY + 2 then ok = false end
    end
  end
  ok = ok and seen > 0
  check(ok, "shots come from the lowest alien in the column")
  -- Landing ends it at once
  S.Start()
  for _, a in ipairs(S.state().aliens) do a.y = 22 end
  for i = 1, 60 do S.Tick(0.1) if S.state().over then break end end
  check(S.state().over, "aliens reaching the bottom end the game")
  S.Key("LEFT")
  check(S.state().over, "a held key doesn't restart")
`);

section('Agar.io: mass, send limit, checked eats, bots');
await A.run(`
  local G = PhoneAgarioGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneAgarioGame:Init(page)
  Advance(3)                                  -- (joins the arena channel)
  PhoneAgarioGame:OnShow()
  check(G.Mass(8) == 10, "you start at mass 10")
  check(G.Grow(8, 9) > 8.4 and G.Grow(8, 9) < 8.7 and G.Grow(40, 9) - 40 < 0.15, "food grows you by area: big blobs grow slowly")
  -- 20 seconds of play: nothing refused by WoW's send limit
  local refused = SENDS_REFUSED or 0
  OUTBOX = {}
  G.me.r, G.me.alive = 25, true  -- (big enough that the bots flee)
  for i = 1, 400 do G.Step(0.05) if i % 20 == 0 then Advance(1) end end
  local agarSent = 0
  for _, e in ipairs(OUTBOX) do if tostring(e[2]):match("^PhoneAgar") then agarSent = agarSent + 1 end end
  check(agarSent >= 30, "positions are sent (" .. agarSent .. " in 20 s)")
  check((SENDS_REFUSED or 0) == refused, "positions stay under WoW's send limit (none dropped)")
  -- Bots while alone
  local bots = 0
  for name, p in pairs(G.others) do if p.bot then bots = bots + 1 end end
  check(bots == 3, "alone in the arena: three practice bots")
  for name, p in pairs(G.others) do if p.bot then p.x, p.y = 590, 590 end end
  -- A real player shows up: the bots go
  G.me.x, G.me.y, G.me.r, G.me.alive = 100, 100, 10, true
  G.Msg("PhoneAgar2", "POS\\001Bram-Silvermoon\\001MAGE\\001500\\001500\\0019", "CHANNEL", "Bram-Silvermoon")
  G.Step(0.05)
  bots = 0
  for name, p in pairs(G.others) do if p.bot then bots = bots + 1 end end
  check(bots == 0 and G.others["Bram-Silvermoon"], "a real player arrives, the bots leave")
  -- A small, far player says they ate me: not believed
  G.Msg("PhoneAgar", "EAT\\001Bram-Silvermoon\\001Flint-ArgentDawn", "CHANNEL", "Bram-Silvermoon")
  check(G.me.alive, "an eat from someone small and far away is ignored")
  -- Big and right here, and the eat rides in their position: I'm gone
  G.Msg("PhoneAgar3", "POS\\001Bram-Silvermoon\\001MAGE\\001105\\001100\\00130\\001Flint-ArgentDawn", "CHANNEL", "Bram-Silvermoon")
  check(not G.me.alive, "a big blob next to me that says it ate me (in its position update): eaten")
`);

section('Angry Birds: levels stand, one hit per touch, collapse, clear once');
await A.run(`
  local B = PhoneAngryBirdsGame._test
  local page = CreateFrame("Frame", nil, UIParent)
  page:SetSize(189, 274)
  PhoneAngryBirdsGame:Init(page)
  PhoneAngryBirdsGame:OnShow()
  local stable = true
  for l = 1, 5 do
    B.Build(l)
    if B.Settle() then stable = false print("   level " .. l .. " moved") end
  end
  check(stable, "all five layouts stand on their own")
  B.Build(1)
  check(B.state().birds == math.min(5, #B.pigs + 1), "birds: one more than the pigs")
  -- A fast bird inside a plank: one hit, however many frames it overlaps
  local b = B.blocks[1]
  local hp = b.hp
  B.shoot(b.x, b.y + b.h / 2, 300, 0)
  B.Collide() B.Collide() B.Collide()
  check(b.hp == hp - 1, "a block takes one hit per touch, not one per frame")
  -- A slow bird bounces off
  b.touching = nil
  B.shoot(b.x, b.y + b.h / 2, 40, 0)
  B.Collide()
  check(b.hp == hp - 1, "a slow bird doesn't break it")
  -- Knock out both pillars: the roof and its pig fall
  B.Build(1)
  local roof = B.blocks[4]
  local roofY = roof.y
  B.blocks[2].hp, B.blocks[3].hp = 0, 0
  B.Settle()
  check(roof.y < roofY, "a plank without support falls")
  -- Clear the level: bonus once, next level once
  B.Reset()
  for _, pg in ipairs(B.pigs) do pg.hp = 0 end
  local before = B.state().score
  B.Landed()
  B.Landed()
  check(B.state().score > before and B.state().cleared, "clearing pays a bonus for the birds left")
  Advance(2)
  check(B.state().level == 2, "and goes up one level, not two: " .. B.state().level)
  -- Reset right after a clear: the old timer doesn't change the new game
  for _, pg in ipairs(B.pigs) do pg.hp = 0 end
  B.Landed()
  B.Reset()
  Advance(2)
  check(B.state().level == 1, "Reset stops the level-clear timer")
`);

section('Wowstagram app: hidden without Wowstagram');
await A.run(`
  check(not PhoneWowstagramApp.Available(), "no Wowstagram: the app says it isn't available")
  PhoneWowstagramApp:OnShow()
  check(#(WGPAGE._children or {}) == 0, "and draws nothing")
`);

if (!WG_FILES) {
  console.log('  (Wowstagram not found next to HearthPhone: its app tests are skipped)');
} else {
  section('Wowstagram app: posting from the phone');
  const W1 = await Player('Wren', { realm: 'Argent Dawn', wowstagram: true });
  const W2 = await Player('Wade', { realm: 'Argent Dawn', wowstagram: true });
  await Tick(1, 12);
  await W1.run(`
    check(PhoneWowstagramApp.Available(), "with Wowstagram the app is there")
    PhoneWowstagramApp:OnShow()
    check(#WowstagramAPI.Feed() == 0, "an empty feed to start")
  `);
  // Create: you as you are now, then Share.
  await W1.run(`PhoneWowstagramApp._test.OpenCreate()`);
  await Tick(0.5, 6);
  await W1.run(`
    -- Find the Share button and a caption box on the create page.
    local function Find(frame, test, depth)
      if test(frame) then return frame end
      if (depth or 0) > 8 then return nil end
      for _, c in ipairs(frame._children or {}) do
        local hit = Find(c, test, (depth or 0) + 1)
        if hit then return hit end
      end
    end
    local T = PhoneWowstagramApp._test
    check(T.shareUsable(), "Next is usable once your outfit is read")
    -- A tool opens a full-page list over the picture; a pick closes it and shows the picture
    local poses = WowstagramAPI.Options().poses
    T.Pick("pose", 3)
    check(not T.pickerShown() and T.picShown(), "picking closes the list and shows the picture again")
    check(T.look().pose == poses[3].key, "and the pick is on the picture: " .. tostring(T.look().pose))
    local filters = WowstagramAPI.Options().filters
    T.Pick("filter", 2)
    check(T.look().filter == filters[2].key, "another tool, another pick")
    -- Studio's other tools, right here on the phone
    local o = WowstagramAPI.Options()
    T.Pick("motion", 2)
    check(T.look().motion == o.motions[2].key, "Motion: " .. tostring(T.look().motion))
    T.Pick("deco", 3)
    check(T.look().deco == o.decos[3].key, "Frame: " .. tostring(T.look().deco))
    T.Pick("lens", 2)
    check(T.look().lens == o.lenses[2].key, "Lens: " .. tostring(T.look().lens))
    T.Pick("sticker", 1)
    local mode, placing = T.mode()
    check(mode == "sticker" and placing == o.stickers[1].key and #T.look().stickers == 0, "picking a sticker waits for a tap on the picture")
    check(T.Place(30, 40), "a tap places it")
    local st = T.look().stickers[1]
    check(st and st.key == o.stickers[1].key and st.x == 30 and st.y == 40, "right where you tapped")
    check(select(2, T.mode()) == nil and T.mode() == "sticker", "then it can be dragged and sized (sticker mode stays)")
    check(not T.Place(60, 60), "a tap without a sticker waiting places nothing")
    T.Pick("text", 2)
    check(T.look().text and T.look().text.style == o.textStyles[2].key, "Text: a style")
    T.look().text.text = "Hello Azeroth"
    T.SetCaption("From my phone #hearthphone")
    T.Share()
    local feed = WowstagramAPI.Feed()
    check(#feed == 1 and feed[1].author == WowstagramAPI.Me(), "the picture is posted as me")
    check(feed[1] and feed[1].caption == "From my phone #hearthphone", "with the caption")
    local posted = WowstagramAPI.Decode(feed[1].look)
    check(posted.motion and #posted.stickers == 1 and posted.text and posted.text.text == "Hello Azeroth",
        "motion, sticker and text are in the posted picture")
  `);
  await Tick(1, 4);
  await W2.run(`
    PhoneWowstagramApp:OnShow()
    local feed = WowstagramAPI.Feed()
    check(#feed == 1 and feed[1].author == "Wren-ArgentDawn", "the other phone gets it over the network")
  `);

  section('Wowstagram app: the feed scrolls');
  // A few more pictures, then scroll the phone's feed.
  for (let i = 0; i < 4; i++) {
    await W1.run(`WowstagramAPI.CurrentOutfitLook(function(s) WowstagramAPI.Post(s, "pic ${i}") end)`);
    await Tick(15, 1);
  }
  await Tick(1, 4);
  await W2.run(`
    PhoneWowstagramApp:OnShow()
    check(#WowstagramAPI.Feed() == 5, "five pictures in the feed: " .. #WowstagramAPI.Feed())
    -- The scroller: rows exist only for what's in view, filled with cards.
    local function Find(frame, test, depth)
      if test(frame) then return frame end
      if (depth or 0) > 12 then return nil end
      for _, c in ipairs(frame._children or {}) do
        local hit = Find(c, test, (depth or 0) + 1)
        if hit then return hit end
      end
    end
    local view = PhoneWowstagramApp._test.feedView()
    check(view ~= nil, "the feed is a scroll frame")
    local before = PhoneWowstagramApp._test.feedRows()
    check(before >= 1 and before <= 3, "only the rows in view are filled: " .. before)
    -- Scroll down with the wheel and let it glide.
    view._scripts.OnMouseWheel(view, -1)
    view._scripts.OnMouseWheel(view, -1)
    for _, c in ipairs(view._children or {}) do if c._scripts.OnUpdate then Pump(c, 2) end end
    local y = view._scroll or 0
    check(y > 0, "the wheel scrolls the feed smoothly: " .. tostring(y))
  `);

  section('Wowstagram app: like and comment from the phone');
  await W2.run(`
    local post = WowstagramAPI.Feed()[1]
    WowstagramAPI.Like(post.id, true)
    WowstagramAPI.Comment(post.id, "Nice look!")
    WG_ID = post.id
  `);
  await Tick(1, 4);
  await W1.run(`
    local post
    for _, p in ipairs(WowstagramAPI.Feed()) do if p.author == WowstagramAPI.Me() then post = p break end end
    local liked = false
    for _, p in ipairs(WowstagramAPI.List("all")) do if WowstagramAPI.Likes(p) > 0 then liked = true end end
    check(liked, "the like arrives on the author's phone")
    local commented = false
    for _, p in ipairs(WowstagramAPI.List("all")) do if #WowstagramAPI.Comments(p) > 0 then commented = true end end
    check(commented, "and the comment")
  `);
}

if (WG_FILES) {
  section('Wowstagram app: a broken Wowstagram never breaks the phone');
  const W3 = await Player('Wynn', { realm: 'Argent Dawn', wowstagram: true });
  await W3.run(`
    -- Missing a function: the app isn't offered at all
    local keep = WowstagramAPI.NewScroller
    WowstagramAPI.NewScroller = nil
    check(not PhoneWowstagramApp.Available(), "a Wowstagram without a function we need: no app")
    WowstagramAPI.NewScroller = keep
    check(PhoneWowstagramApp.Available(), "with everything there: the app")
    -- Wowstagram's feed throws: the app shows its error page, nothing escapes
    WowstagramAPI.Feed = function() error("boom in Wowstagram") end
    local ok, err = pcall(function() PhoneWowstagramApp:OnShow() end)
    check(ok, "no error reaches HearthPhone: " .. tostring(err))
    check(PhoneWowstagramApp._test.broken() and PhoneWowstagramApp._test.broken():find("boom"), "the app knows it's broken (and why)")
    local ok2 = pcall(function() PhoneWowstagramApp:OnHide() PhoneWowstagramApp:OnShow() end)
    check(ok2, "opening it again is calm too")
  `);
}

section('Chat channel numbers');
{
  const ON_TIME = await Player('Chanel', { realm: 'Argent Dawn' });
  const SLOW = await Player('Slowpoke', { realm: 'Argent Dawn', lateChannels: true });
  const NOGEN = await Player('Nogen', { realm: 'Argent Dawn', lateChannels: true });
  await Tick(1, 12);
  await ON_TIME.run(`
    check(select(2, GetChannelName(1)) == "General", "a normal login: General is still channel 1")
    check(GetChannelName(ns.Net.CHANNEL) >= 5, "ours comes after the game's own: " .. GetChannelName(ns.Net.CHANNEL))
    PhoneAgarioGame:Init(CreateFrame("Frame", nil, UIParent))
  `);
  await SLOW.run(`
    check(not ns.Net.Online(), "a slow login: we wait for General")
    PhoneAgarioGame:Init(CreateFrame("Frame", nil, UIParent))
  `);
  await Tick(1, 6);
  await SLOW.run(`
    check(GetChannelName("xtHearthAgar") == 0, "Agar.io waits too")
    JoinGameChannels()
  `);
  await Tick(1, 8);
  await SLOW.run(`
    check(ns.Net.Online() and select(2, GetChannelName(1)) == "General" and GetChannelName(ns.Net.CHANNEL) >= 5,
      "then joins after it: General 1, ours " .. GetChannelName(ns.Net.CHANNEL))
    check(GetChannelName("xtHearthAgar") >= 5, "and Agar.io after it too")
  `);
  await Tick(1, 30);
  await NOGEN.run(`check(ns.Net.Online(), "no General at all (left it): joined after half a minute anyway")`);
  await ON_TIME.run(`check(GetChannelName("xtHearthAgar") >= 5, "Agar.io on a normal login: after the game's channels")`);
}

section('Quest Log: the list, folding, filters');
const QP = await Player('Questa', { realm: 'Argent Dawn' });
await QP.run(`
  -- A small quest log, the C_QuestLog way.
  LOG = {
    { isHeader = true, title = "Elwynn Forest" },
    { questID = 1, title = "Kobold Camp Cleanup", level = 5 },
    { questID = 2, title = "Wolves Across the Border", level = 4 },
    { isHeader = true, title = "Westfall" },
    { questID = 3, title = "The Defias Brotherhood", level = 14, frequency = 1 },
    { questID = 9, title = "A world quest", isTask = true },
  }
  OBJ = { [1] = { { text = "Kobold Vermin slain: 4/10", finished = false } },
          [2] = { { text = "Tough Wolf Meat: 8/8", finished = true } },
          [3] = { { text = "Defias Messenger slain: 0/1", finished = false } } }
  DONE = { [2] = true }
  WATCH, SELECTED, ABANDONED, ABANDON_SET = {}, 0, nil, false
  C_QuestLog = {
    GetNumQuestLogEntries = function() return #LOG, 4 end,
    GetInfo = function(i) return LOG[i] end,
    IsComplete = function(id) return DONE[id] or false end,
    IsFailed = function() return false end,
    GetQuestObjectives = function(id) return OBJ[id] or {} end,
    GetQuestWatchType = function(id) return WATCH[id] and 0 or nil end,
    AddQuestWatch = function(id) WATCH[id] = true return true end,
    RemoveQuestWatch = function(id) WATCH[id] = nil return true end,
    GetSelectedQuest = function() return SELECTED end,
    SetSelectedQuest = function(id) SELECTED = id end,
    SetAbandonQuest = function() ABANDON_SET = SELECTED end,
    AbandonQuest = function()
      ABANDONED = ABANDON_SET
      for i, e in ipairs(LOG) do if e.questID == ABANDONED then table.remove(LOG, i) break end end
    end,
    IsPushableQuest = function() return true end,
    GetMaxNumQuestsCanAccept = function() return 35 end,
  }
  SUPER = 0
  C_SuperTrack = { SetSuperTrackedQuestID = function(id) SUPER = id end, GetSuperTrackedQuestID = function() return SUPER end }
  GetQuestLogQuestText = function() return "Kobolds have been stealing candles.", "Kill 10 Kobold Vermin." end
  GetQuestLogRewardMoney = function(id) return id == 1 and 350 or 0 end
  GetQuestLogRewardXP = function() return 450 end
  GetNumQuestLogRewards = function() return 1 end
  GetQuestLogRewardInfo = function() return "Candle", "tex", 2 end
  GetNumQuestLogChoices = function() return 0 end

  local T = PhoneQuestLogApp._test
  QPAGE = CreateFrame("Frame", nil, UIParent)
  PhoneQuestLogApp:Init(QPAGE)
  PhoneQuestLogApp:OnShow()
  check(T.shown() == 5, "two zones, three quests (world quests left out): " .. tostring(T.shown()))
  check(T.ui.count:GetText() == "3/35", "the count: " .. tostring(T.ui.count:GetText()))
  check(T.row(2).sub:GetText() == "Kobold Vermin slain: 4/10", "a quest shows what's left: " .. tostring(T.row(2).sub:GetText()))
  check(T.row(3).sub:GetText() == "Ready to turn in", "a done quest says so")
  check(T.row(5).tag:GetText() == "Daily", "dailies are tagged")
  check(PhoneQuestLogApp.Badge() == 1, "the home badge counts quests to hand in")

  T.Click(1)
  check(T.shown() == 3, "a zone folds on a tap: " .. T.shown())
  check(T.row(1).title:GetText():find("^%+ Elwynn"), "and shows it's folded")
  T.Click(1)
  check(T.shown() == 5, "and opens again")

  T.SetFilter("done")
  check(T.shown() == 2 and T.row(2).data.id == 2, "Done: only quests to hand in, under their zone")
  T.SetFilter("tracked")
  check(T.shown() == 0 and T.ui.empty:IsShown(), "Tracked: nothing tracked yet, and it says so")
  T.SetFilter("all")
`);

section('Quest Log: a quest page and its buttons');
await QP.run(`
  local T = PhoneQuestLogApp._test
  T.Click(2)
  check(T.current() and T.current().id == 1, "a tap opens the quest")
  check(T.ui.detail:IsShown() and not T.ui.list:IsShown(), "on its own page")
  check(T.ui.dObj:GetText():find("Kobold Vermin"), "objectives")
  check(T.ui.dDesc:GetText():find("candles"), "the quest text")
  check(SELECTED == 0, "Blizzard's selected quest is put back after reading")
  check(T.ui.icons[1] and T.ui.icons[1]:IsShown() and T.ui.icons[1].count:GetText() == 2, "reward items with counts")

  T.ui.track:GetScript("OnClick")(T.ui.track)
  check(WATCH[1], "Track tracks it")
  check(T.ui.track.fs:GetText() == "Tracked", "and the button says so")
  T.ui.focus:GetScript("OnClick")(T.ui.focus)
  check(SUPER == 1, "Focus points the arrow at it")
  T.ui.focus:GetScript("OnClick")(T.ui.focus)
  check(SUPER == 0, "a second tap lets go")
  check(not T.ui.share:IsEnabled(), "Share is greyed out when you're not in a group")
  GROUP = { "Friend" }
  T.Close() T.Click(2)
  check(T.ui.share:IsEnabled(), "and usable in one")
  GROUP = {}

  T.ui.abandon:GetScript("OnClick")(T.ui.abandon)
  check(ABANDONED == nil and T.ui.abandon.fs:GetText():find("again"), "Abandon asks first (tap again)")
  Advance(5)
  check(T.ui.abandon.fs:GetText() == "Abandon", "and stops asking after a few seconds")
  T.ui.abandon:GetScript("OnClick")(T.ui.abandon)
  T.ui.abandon:GetScript("OnClick")(T.ui.abandon)
  check(ABANDONED == 1, "two taps abandon it")
  check(T.current() == nil and T.ui.list:IsShown(), "back to the list")
  check(T.shown() == 4, "without that quest")
  T.SetFilter("tracked")
  check(T.shown() == 0, "(it was tracked; gone from Tracked too)")
  T.SetFilter("all")
`);

section('Quest Log: the old quest API (fallback)');
await QP.run(`
  local saved = C_QuestLog
  C_QuestLog = nil
  OLD = { { "Durotar", nil, nil, true }, { "Sarkoth", 3, nil, false, false, 1, nil, 790 }, { "Vile Familiars", 4, nil, false, false, nil, nil, 792 } }
  GetNumQuestLogEntries = function() return #OLD end
  GetQuestLogTitle = function(i) return table.unpack(OLD[i], 1, 8) end
  GetNumQuestLeaderBoards = function(i) return i == 3 and 1 or 0 end
  GetQuestLogLeaderBoard = function() return "Vile Familiar slain: 2/12", "monster", false end
  local rows = PhoneQuestLogApp._test.Rows()
  check(#rows == 3, "headers and quests from GetQuestLogTitle: " .. #rows)
  check(PhoneQuestLogApp.Q.State(rows[2]) == "complete", "complete from the old flag")
  check(PhoneQuestLogApp.Q.Progress(rows[3]) == "Vile Familiar slain: 2/12", "objectives from the leader boards")
  C_QuestLog = saved
`);

section('Stats: the Retail sheet');
const SP = await Player('Stato', { realm: 'Argent Dawn' });
await SP.run(`
  UnitClass = function() return "Rogue", "ROGUE", 4 end
  GetAverageItemLevel = function() return 250.4, 248.1 end
  GetUnitSpeed = function() return 0, 7 end
  UnitStat = function(_, i) return 1000, 2000 + i end
  GetSpecialization = function() return 1 end
  GetSpecializationInfo = function() return 259, "Assassination", "", "", "DAMAGER", 2 end
  GetSpecializationRole = function() return "DAMAGER" end
  CRIT = 25.5
  GetCritChance = function() return CRIT end
  GetSpellCritChance = function() return 10 end
  GetRangedCritChance = function() return 5 end
  GetCombatRating = function(id) return 1000 + id end
  GetHaste = function() return 15 end
  GetMasteryEffect = function() return 40 end
  GetCombatRatingBonus = function() return 5 end
  GetVersatilityBonus = function() return 0 end
  GetLifesteal = function() return 2 end
  UnitArmor = function() return 3000, 3100 end
  GetDodgeChance = function() return 3 end

  local T = PhoneStatsApp._test
  local function Line(key)
    for _, d in ipairs(T.Read()) do if d.key == key then return d end end
  end
  check(Line("crit").value == "25.50%" and Line("crit").rating == "1009", "crit: % and rating side by side")
  check(Line("primary").label == "Agility" and Line("primary").value == "2002", "the spec's primary stat, by name")
  check(Line("ilvl").value == "248.1", "equipped item level")
  check(Line("speed").value == "100%", "move speed")
  check(Line("vers").value == "5.00% / 5.00%", "versatility: damage / reduction")
  check(Line("crit").shown and not Line("leech").shown and not Line("dodge").shown, "leech and (for a damage dealer) dodge start hidden")

  CRIT = 30
  check(Line("crit").dir == 1, "a stat that went up gets an up arrow")
  Advance(4)
  check(Line("crit").dir == nil, "for a few seconds")

  local keep = GetMasteryEffect
  GetMasteryEffect = nil
  check(Line("mastery") == nil, "a stat the client can't give is left out")
  GetMasteryEffect = keep
  GetHaste = function() error("secret in combat") end
  check(Line("haste") and Line("haste").value == "15.00%", "a read that fails keeps the last value")
  GetHaste = function() return 15 end

  SPAGE = CreateFrame("Frame", nil, UIParent)
  PhoneStatsApp:Init(SPAGE)
  PhoneStatsApp:OnShow()
  local before = T.shown()
  T.Edit()
  check(T.shown() > before, "Edit shows the hidden lines too")
  local leechRow
  for i = 1, T.shown() do local r = T.row(i) if r.data and r.data.key == "leech" then leechRow = r end end
  leechRow:GetScript("OnClick")(leechRow)
  T.Edit()
  check(Line("leech").shown and HearthPhoneDB.stats.picked.leech == true, "a tap in Edit picks a line, and it's saved")

  T.Pin()
  check(T.pin() and T.pin():IsShown() and HearthPhoneDB.stats.pinned, "Pin puts a panel on screen, and remembers it")
  check(T.pin().lines[1] and T.pin().lines[1].label:GetText() ~= nil, "with the picked lines")
  T.Pin()
  check(not T.pin():IsShown() and not HearthPhoneDB.stats.pinned, "Unpin takes it away")
`);

section('Stats: the Classic sheet on WoW Forever');
const SF = await Player('Mage Lady', { game: 'forever' });
await SF.run(`
  UnitClass = function() return "Mage", "MAGE", 8 end
  UnitStat = function(_, i) return 50, 60 + i end
  GetSpellBonusDamage = function(school) return school == 3 and 300 or 200 end
  GetSpellCritChance = function() return 7.5 end
  GetSpellHitModifier = function() return 3 end
  GetManaRegen = function() return 2, 0.5 end
  UnitAttackPower = function() return 20, 0, 0 end
  GetCritChance = function() return 5 end
  GetMasteryEffect = function() return 40 end
  UnitResistance = function() return 0, 10 end
  local lines = {}
  for _, d in ipairs(PhoneStatsApp._test.Read()) do lines[d.key] = d end
  check(lines.sp and lines.sp.value == "300" and lines.sp.shown, "spell power: the best school")
  check(lines.int and lines.spi, "all five attributes")
  check(lines.mp5 and lines.mp5.value == "10 / 3", "mana regen per 5 s, out of / while casting")
  check(lines.mastery == nil and lines.vers == nil, "no Retail stats")
  check(lines.ap and not lines.ap.shown, "melee lines start hidden for a mage")
  check(lines.res2 and not lines.res2.shown, "resistances are there to pick")
`);

// Per-game test files (dev/tests/<name>.lua), run on Flint like the sections above.
for (const name of ['bomberman_pvp', 'connectfour', 'trivia', 'worms', 'pinball']) {
  const p = join(addon, 'dev', 'tests', name + '.lua');
  let src = null;
  try { src = readFileSync(p, 'utf8'); } catch { src = null; }
  if (src) { section('Tests: ' + name); await A.run(src); }
}

section('No stray globals');
for (const p of players) {
  const extra = await p.get(`(function() local t = {} for k, src in pairs(__ADDON_GLOBALS) do if k ~= "PhoneSocialApp" and k ~= "HearthPhoneDB" and k ~= "PhoneWowstagramApp" and k ~= "PhoneFriends" and k ~= "PhonePresence" and k ~= "PhoneTetrisGame" and k ~= "PhoneCandyCrushGame" and k ~= "PhoneMinesweeperGame" and k ~= "PhoneSnakeGame" and k ~= "PhoneGameChallenge" and k ~= "PhoneTicTacToeGame" and k ~= "PhoneBattleshipGame" and k ~= "PhoneChessGame" and k ~= "PhoneBombermanGame" and k ~= "PhoneLootNinjaGame" and k ~= "PhoneConnectFourGame" and k ~= "PhoneTriviaGame" and k ~= "PhoneWormsGame" and k ~= "PhonePinballGame" and k ~= "PhoneWordleGame" and k ~= "PhoneSpaceShooterGame" and k ~= "PhoneAgarioGame" and k ~= "PhoneAngryBirdsGame" and k ~= "PhoneQuestLogApp" and k ~= "PhoneStatsApp" and not tostring(k):match("^SLASH_") then t[#t + 1] = k .. " (" .. src .. ")" end end return table.concat(t, ", ") end)()`);
  if (!extra) passes++; else { failures++; console.log(`  FAIL [${p.name}] new globals: ${extra}`); }
}

// Files the checks above don't run (HearthPhone.lua and most apps) must at
// least compile: a file over Lua's 200-local limit fails to load in the game.
section('Every file in the TOCs compiles');
{
  const toc = ['HearthPhone.toc', 'HearthPhone_Forever.toc']
    .flatMap(t => readFileSync(join(addon, t), 'utf8').split(/\r?\n/))
    .map(l => l.trim()).filter(l => l.endsWith('.lua'));
  // (an engine per file: one engine for them all runs out of memory)
  for (const file of [...new Set(toc)]) {
    const lua = await factory.createEngine();
    lua.global.set('__SRC', readFileSync(join(addon, file.replace(/\\/g, '/')), 'utf8'));
    lua.global.set('__NAME', file);
    const err = await lua.doString(`local fn, err = load(__SRC, "@" .. __NAME) return err or ""`);
    lua.global.close();
    if (!err) passes++; else { failures++; console.log(`  FAIL ${file}: ${err}`); }
  }
}

console.log(`\n${passes} passed, ${failures} failed`);
process.exit(failures ? 1 : 0);
