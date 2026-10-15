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
const FILES = ['Core/Init.lua', 'Core/Net.lua', 'Core/Social.lua', 'Apps/PhoneSocial.lua'];
const factory = new LuaFactory();

let failures = 0, passes = 0;
const players = [];

// realm: the player's realm. game: 'retail' (Name-Realm ids) or 'forever'
// (no realms: ids are names, "First Last"). guild: players in the same one
// hear each other on GUILD. old: an old HearthPhoneDB.social to migrate.
async function Player(name, { realm = 'Argent Dawn', game = 'retail', guild = null, roster = [], old = null } = {}) {
  const lua = await factory.createEngine();
  lua.global.set('PLAYER_NAME', name);
  lua.global.set('REALM_NAME', realm);
  lua.global.set('BUILD_TOC', game === 'forever' ? 16001 : 120001);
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

section('No stray globals');
for (const p of players) {
  const extra = await p.get(`(function() local t = {} for k, src in pairs(__ADDON_GLOBALS) do if k ~= "PhoneSocialApp" and k ~= "HearthPhoneDB" then t[#t + 1] = k .. " (" .. src .. ")" end end return table.concat(t, ", ") end)()`);
  if (!extra) passes++; else { failures++; console.log(`  FAIL [${p.name}] new globals: ${extra}`); }
}

console.log(`\n${passes} passed, ${failures} failed`);
process.exit(failures ? 1 : 0);
