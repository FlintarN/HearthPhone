# HearthPhone developer notes

Not shipped (`.pkgmeta` ignores `dev/`).

## Working on it

- Tests: `node dev/run.mjs` runs simulated players (wasmoon + `dev/mock.lua`, both copied from Wowstagram) through the Social network: posting, comments, likes, forgeries, the guild feed, a late joiner's sync, migration from the old Social app, and WoW Forever names.
- `dev/wowstagram-api-request.md`: what HearthPhone asked Wowstagram to expose (`WowstagramAPI`) for the Wowstagram phone app.

## Architecture

| File | Role |
| --- | --- |
| `Core\Init.lua` | The shared namespace (`local _, ns = ...` in any HearthPhone file): player ids (`ns.Id`, `ns.Me`, `ns.Display`, `ns.FOREVER`), event bus (`ns.On`), change bus (`ns.Changed` / `ns.OnChange`), the Social network's saved data (`HearthPhoneDB.socialNet`, per character `ns.my`) |
| `Core\Net.lua` | Addon messages, copied from Wowstagram (which took it from Flintar's Fun 'n' Games): chunks, WoW's per-prefix send limit, sender ids written into each message, per-sender rate limits. Channel `HearthPhoneSocial`, prefixes `HPSocial`, `HPSocial2`..`4`, `Net.PROTO = 1` |
| `Core\Social.lua` | A text-only cut of Wowstagram's `Core\Social.lua`: posts, comments, likes, profiles, the hello and sync, tombstones, vouching, strikes |
| `Apps\PhoneSocial.lua` | The phone screens only. They read `ns.Social` and redraw on `ns.OnChange` |
| `Apps\PhoneWowstagram.lua` | Wowstagram at phone size, all through `WowstagramAPI` (v1). Pages: feed, post, comments, person, create. Built on first open; nothing stored |
| `HearthPhone.lua`, `Apps\Phone*.lua` | The phone and the other apps (globals, older style) |

## Player ids

Retail: `Name-Realm`, realm without spaces or dashes (`Bob-ArgentDawn`). WoW Forever (interface version under 100000): the name alone, two words (`First Last`), because Forever has no realms. Build ids from parts (`ns.Id(name, realm)`, `ns.UnitId(unit)`). Never split a name at a space; on Retail only at the LAST dash. Show names with `ns.Display(id)`, which hides your own realm.

Every file uses the same helpers (Core\Init.lua), never its own:

| Helper | For |
| --- | --- |
| `ns.Me()` | your id (never `UnitFullName` + realm: on Forever that adds the ruleset) |
| `ns.SenderId(raw)` | the id behind any name string WoW gives (chat/addon sender, friend list, guild roster, typed names) |
| `ns.IsMe(raw)`, `ns.SameId(a, b)` | comparisons (never `Ambiguate(x, "short")` as identity: namesakes on two realms become one, and a Forever dash name gets cut) |
| `ns.FriendId(char, realm)` | Battle.net / friend-list character + realm (on Forever the realm is a ruleset and is dropped) |
| `ns.SameGame(gameAccountInfo)` | a Battle.net friend in this same game (a Retail friend can't be reached from Forever) |

Whisper and SendAddonMessage targets are ids. Messages conversations are keyed `dm:<id>` and keep `convo.target` (id) apart from `convo.name` (shown).

## Retail and WoW Forever

- `HearthPhone.toc` has `## Interface: 16001, 120100`, plus `HearthPhone_Forever.toc` with `16001` (Forever picks it). Never a `_Mainline.toc`: Forever runs on the Retail engine, picks `_Mainline` and calls the addon incompatible.
- On this machine `_forever_\Interface\AddOns\HearthPhone` (and the private client's) is a junction to the Retail folder (one source).
- Apps that need a system one game lacks have `requires` in `apps` (HearthPhone.lua): Toys (toy box), Camera (S.E.L.F.I.E. toy, Retail only), DPS Meter (`C_DamageMeter`), Wowstagram (the addon).
- The combat log (`COMBAT_LOG_EVENT_UNFILTERED`) is Blizzard-only on Midnight and Forever: registering it gives the "blocked from an action" popup. The DPS Meter reads `C_DamageMeter` only.
- Load-time calls a client might lack are guarded: chat events (`ns.TryRegister`), chat filters (`ns.AddChatFilter`), `SendChatMessage` (`ns.SendChat`), the jump hook, atlas icons (texture fallbacks), toy box / mount journal / flyouts in Uber.
- Unknown until seen in game: whether Forever has `C_DamageMeter`, the toy box, the mount journal, the calendar, and the post-Classic music files (Music app). Each degrades quietly.

## Social wire messages

Everything goes out on the realm channel and `GUILD` (a guild-only post only on `GUILD`). Doubles are ignored on arrival. The Guild feed is posts whose author is on your guild roster. Fields are separated by `\031`.

| Cmd | Data | Notes |
| --- | --- | --- |
| `P` | id, author, class, t, edited, text, likes (`name=t,...`), comments, share (`g`) | A new post, an edit, or a sync (field 8: the latest 20 comments, `author\030class\030t\030edited\030text` joined by `\029`) |
| `C` | postId, author, class, t, edited, text | A comment or a comment edit. Keyed by (author, t) |
| `L` | postId, name, t | Like if t > 0, unlike if t < 0; the bigger \|t\| wins. Only the liker sends it |
| `D` | postId, deletedAt | Delete a post (only from its author) |
| `X` | postId, author, t, deletedAt | Delete a comment (only from its writer) |
| `R` | class, race, level, guild, bio, t | A profile; the sender is the owner |
| `Q` | — | Whisper: "send me your profile" |
| `H` | newest post time | Hello. About `S.ANSWERERS` (3) people answer, with up to 15 posts and recent deletions |
| `V` / `W` | checks / answers | Whispers: vouching for posts, comments and likes passed on by someone else |

Rate limits per sender per minute (`S.RATE`): 6 new posts, 60 passed-on or older posts, 20 comments, 40 likes, 30 deletes, 6 profiles, 4 hellos.

## Apps that need another addon

An entry in `apps` (HearthPhone.lua) can have `requires = function() ... end`. At login, an app whose `requires` is false is taken off the phone (its layout slot freed); when it's true again, the usual "missing app" pass puts it back in a free slot. Wowstagram is in `## OptionalDeps`, so it loads first and `WowstagramAPI` exists by then.

### Wowstagram app

- Pictures are 3D models: a scroll frame doesn't clip them. Every scrolling list with pictures uses Wowstagram's Scroller (`API.NewScroller`): rows only for what's in view, each picture in `row.pics` with `pic.rowY` (its distance from the row's top), cropped at the edges. Never page-flip (user's wish).
- The single-post page is the same card in a one-row scroller. Comments are text, so a normal scroll frame is fine there.
- Create starts fresh every time from `API.CurrentOutfitLook`, as Wowstagram's does.
- Safety: `App.Available()` needs every function in `REQUIRED`; the app uses `Guard(WowstagramAPI)`, where each call is protected and gives back a harmless default (empty lists, stub pictures/scrollers) if it fails. The first failure shows "Wowstagram isn't working right now" over the app; Build, every redraw and OnShow are protected too. Nothing from Wowstagram reaches HearthPhone as an error.
- `RefreshPictures()` after the phone's scale changes (hooked on `HearthPhoneFrame:SetScale`).
- Tests load the real Wowstagram (from `../Wowstagram`) next to HearthPhone in the same simulated client; skipped when it isn't there.

## Games

- Keys: `ns.OwnKeys(frame, keysSet, down, up)` takes only the game's keys, only while held; `ns.KeyEnable`/`ns.KeyProp` do nothing in combat; override bindings go through `ns.Bind`/`ns.Unbind` (cleared after combat if they couldn't be in it).
- Loops: cap dt at 0.1 and run every timed step in a `while` (not `if`), or the game slows down on slow machines.
- Delayed steps (C_Timer) belong to one board/level: a generation counter makes old ones do nothing after Reset or a new level (Candy Crush, Angry Birds).
- Multiplayer: check every incoming message against the state (phase, turn, range, already done); answer a repeated request with the same answer; resend what got no answer (Battleship). Keep under WoW's send limit (Agar.io: 3 prefixes in turn, latest position only).
- Each game has a `_test` table for dev/run.mjs.

## Lessons

- A post counts as **new** (6 a minute) only when it's from its author, unseen, and under 10 minutes old (`S.FRESH`). Otherwise the author answering a hello with 15 of their own posts would lose 9 of them at every receiver. (Wowstagram counts every own post as new; worth porting there.)
- Show raw text in an edit box (emoji shortcodes), never the drawn text with `|T` codes: saving would strip the `|` and store junk.
- New data redraws the open page, except while you're editing a comment in place (`PhoneSocialApp:PostDetailBusy`).
- Join a hidden chat channel only after the game's own (`ns.Net.GameChannelsIn()`: channel 1 exists), or after 30 s. A new channel takes the lowest free number, so joining first steals 1 from General. Every channel join (Social, Agar.io, anything new) follows this; tests in "Chat channel numbers" (the mock numbers channels like WoW).

## HearthPhone.lua is at Lua's 200-local limit
The main chunk has ~200 file-scope locals. One more and the whole file fails to compile in the game (no phone, no /phone). Put new code in a `do ... end` block with at most one outer local. dev/run.mjs compiles every TOC file to catch this.

## WoW's Lua is 5.1: 60 upvalues per function
A function may use at most 60 outside locals (upvalues) in the game; dev/run.mjs runs Lua 5.4 (255), so it can't catch this. Split long Init functions into builders. Before a release, load the whole add-on in the emulator (X:\Dev\WoW\wow-ui-sim, scene `hp\loadall.lua`: opens every game page) and check the log for Lua errors.
