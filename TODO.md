# HearthPhone TODO

Ideas parked for later — one feature at a time.

## The plan (in this order)

1. ~~**Social app rewrite on Wowstagram's core.**~~ Done (Core/Init, Core/Net, Core/Social; tests in dev/run.mjs). Waiting for an in-game check with a second player. Undo the first guild-feed attempt. Copy Wowstagram's `Core/Net.lua`, plus a text-only cut of its Social core: owner-only edits and deletes, a hello that only a few answer, chunked messages, protocol version, cleaned text, mention alerts once. Guild feed the Wowstagram way: everything sent on realm + GUILD, Guild tab = roster authors, optional guild-only posts. New channel/format, so old versions need to update. Keep the phone screens.
2. ~~**Wowstagram app on the phone.**~~ Done (Apps/PhoneWowstagram.lua, tested against the real Wowstagram in dev/run.mjs). Waiting for an in-game look at the pictures at phone size and their cropping while scrolling. Shows only when Wowstagram is installed and loaded. It uses Wowstagram's data and picture drawing, with its pages rebuilt at phone size: feed, post + comments, profile, create. The feed SCROLLS (pictures move up and down, cropped at the edges, like Wowstagram's Home), no page flipping. Waits on Wowstagram exposing `WowstagramAPI`; the request for its agent is in `dev/wowstagram-api-request.md`.
3. ~~**HearthPhone on WoW Forever.**~~ Done (both tocs, shared name helpers in every app, guarded APIs, apps hide where unsupported; 85 test checks). Waiting for a first load on the Forever client: which apps show, and whether the DPS Meter (C_DamageMeter) is there. A Forever .toc (Interface 16001). Check every API against the Forever client (it has modern APIs, with gaps). Fix every place that handles names: on Forever there are no realms, a player is "First Last" (two words, one ruleset), so never add or split realms. Covers Social, Phone, Messages, Friends/Presence, Tic-Tac-Toe, Battleship, Agar.io, DPS Meter.
4. ~~**Games: learn from Flintar's Fun 'n' Games.**~~ Done 2026-10-15 (all below, 157 test checks). Not done: Game challenges through ns.Net (their traffic is light; resends cover lost shots). Reviewed plan:
   - All keyboard games: take only their own keys (chat and movement keep working), never touch key capture in combat (`ns.Keys`, copied from FnG's `K.Keys`); cap dt.
   - Tetris (M): 7-bag, SRS rotation both ways with wall kicks, hold, lock delay, real gravity curve, hidden spawn rows, level shown.
   - Candy Crush (M): cancel old timers on Reset/level change, no input after level complete, FnG's shuffle (always a move, no match), swapping a bomb detonates it, bombs chain, bomb on the swapped cell.
   - Minesweeper (S): ticker restarts on reopen, a win flags the mines, best time saved, chording.
   - 2048: keep.
   - Snake (S): tail isn't a wall, two-turn queue, speed-up, pause, best score, no instant restart.
   - Tic-Tac-Toe (S): check remote moves (their turn, empty cell), New only after the game, Easy/Hard computer, alternate starter, score line.
   - Battleship (M): validate FIRE (phase, turn, 1-8, new cell), board fingerprint at Ready + check at the end, alternate first shot, better computer, resend lost FIRE.
   - Agar.io (M): send through ns.Net (latest position only), smooth others, repeat EAT in positions for 3 s, victim checks the eater, FnG's mass maths, bots when alone.
   - Flappy Bird (S): fixed gap/spacing, snappier jump + fall cap, forgiving hitbox, no flap-restart for 0.5 s.
   - Space Invaders (M): dt-correct ticks, lowest alien fires, bottom = game over, waves start lower, 1.5 s invulnerability, best score.
   - Angry Birds (M): one hit per contact + min speed, substeps, blocks fall when unsupported, FnG-style level strings, leftover-bird bonus, timer/dot fixes.
   - Wordle (S): typing, FnG's word list as a no-repeat bag, stats + streaks saved, no free re-roll.
   - Game challenges: send through ns.Net.Whisper (WoW's send limit), CANCEL when a challenge times out. 12 games exist in both: Agar.io, Angry Birds, Battleship, Candy Crush, Flappy Bird, 2048, Minesweeper, Space Invaders (FnG "Shooter"), Snake, Tetris, Tic-Tac-Toe, Wordle. Compare each pair. Bring over what's better (gameplay, rules, bugs fixed, multiplayer networking), keep the phone size and controls, or leave it as it is with a reason. Temple Run, Subway Surfers, Survivor and Tower Defense are HearthPhone-only: keep as they are.

## For Wowstagram (found here)
- Its "P" handler counts every post from its author as new (6 a minute), so an author answering a hello with 15 of their own pictures loses 9 at every receiver. HearthPhone's fix: only fresh (under 10 min), unseen posts count as new (`S.FRESH` in Core/Social.lua).

## From CurseForge comments (planned 2026-10-17, Quest Log first)

Both built 2026-10-17 (tests in dev/run.mjs). Waiting for an in-game look on Retail and Forever. Not done: a search box in Quests; whether stats come back secret in combat on Midnight (the sheet keeps the last value if a read fails).

### 5. ~~Quest Log app~~ (`Apps/PhoneQuestLog.lua`, page "quests")
Both clients have the modern quest APIs (`C_QuestLog`); guard each call, fall back to `GetQuestLogTitle` & co. where Forever has gaps.
- **List:** zone headers (collapsible, phone-side only, Blizzard's log untouched), quest rows with level colour, `(Complete)` / `Failed` tags, daily/weekly icon, a progress line under each (first unfinished objective, "3/8"). Scrolls (never pages). Counter "17/35" at the top.
- **Detail:** title, objectives with ticks (`C_QuestLog.GetQuestObjectives`), the description (`SetSelectedQuest` + `GetQuestLogQuestText`, restore the old selection after), rewards (money, XP, items as icons with tooltips).
- **Actions on the detail page:** Track/Untrack (`AddQuestWatch`/`RemoveQuestWatch`), Focus (`C_SuperTrack.SetSuperTrackedQuestID`; the waypoint arrow), Show on map, Share (when grouped and shareable), Abandon (behind a confirm; Blizzard's own popup).
- **Filter switch:** All / Tracked / Complete. Search box maybe later.
- **Live:** redraw on `QUEST_LOG_UPDATE`, `QUEST_WATCH_LIST_CHANGED`, `QUEST_TURNED_IN`, only while the app is open (throttled).
- **Home badge:** number of quests ready to hand in.
- **Tests:** a mock quest log in dev/mock.lua (headers, complete, failed, objectives); list, collapse, filter, detail, Track/Focus calls, missing-API fallbacks.
- Open: is anything protected in combat (abandon, share)? Then grey those out in combat.

### 6. ~~Character Stats app~~, SinStats-style (`Apps/PhoneStats.lua`, page "stats")
A live stat sheet like SinStats: rating and % side by side, grouped, updated as buffs and gear change.
- **Retail:** item level (equipped/overall), primary stat, Crit, Haste, Mastery, Versatility (dmg/dr), Leech, Avoidance, Speed, Armor, Dodge/Parry/Block for tanks; movement speed live.
- **Forever:** the Classic-style sheet (Forever plays by Classic rules): AP/SP, crit (melee/ranged/spell), hit, expertise if there, haste, mana regen (casting/not), armor, defence, dodge/parry/block, resistances. Each line only when its API answers, so a missing stat hides instead of erroring.
- **Layout:** groups (Attributes, Offence, Defence, General), one line each: name, rating, %. Up/down arrows in green/red for a few seconds when a value changes (procs, buffs), as SinStats does.
- **Options in the app:** pick which lines show; a "Pin" button that shows the sheet as a small movable panel next to the phone (the SinStats way to keep it on screen).
- **Live:** `UNIT_STATS`, `COMBAT_RATING_UPDATE`, `UNIT_AURA` (player), `PLAYER_EQUIPMENT_CHANGED`, `MASTERY_UPDATE`, `SPEED_UPDATE`, throttled to ~4 per second.
- **Risk to check first in-game:** Midnight may hand back secret values for some stats in combat. If so, show them with `SetText` (allowed on secrets) and turn off the up/down arrows in combat instead of maths.
- **Tests:** mock stat functions for both clients, groups/lines hide when an API is missing, change arrows.

## App ideas
- Bank app
- Stock Market app
- Transmog Shopping app (online store UI showing drop locations and vendors)
- IKEA catalogue app (housing furniture browser)

## Multiplayer
- Heartbeat: periodic guild ping so contacts show who has HearthPhone installed (online indicator, smarter game invites, call reachability)
- Phone call: "Invite to group" button on an active call, so friends can jump into party voice chat

## Game ideas (2026-12-07, one at a time)
- ~~**Connect Four** and **Trivia**~~: done (2026-12-07).
- ~~**Worms**~~: done (2026-12-07).
- ~~**Slice game**~~: done as Loot Ninja (2026-12-07).
- ~~**Pinball**~~: done as Lok'tar Pinball (2026-12-07).
