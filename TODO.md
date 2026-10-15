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

## From CurseForge comments
- **Quest Log app** — the player's quest log on the phone (requested by a user)
- **Character stats app** — a SinStats-style stat sheet (requested by a user)

## App ideas
- Bank app
- Stock Market app
- Transmog Shopping app (online store UI showing drop locations and vendors)
- IKEA catalogue app (housing furniture browser)

## Multiplayer
- Heartbeat: periodic guild ping so contacts show who has HearthPhone installed (online indicator, smarter game invites, call reachability)
- Phone call: "Invite to group" button on an active call, so friends can jump into party voice chat
