# HearthPhone

A smartphone addon for World of Warcraft. Gives your character a fully functional phone with apps, games, messaging, and social features — all inside the game.

![WoW](https://img.shields.io/badge/World%20of%20Warcraft-Retail-blue) ![WoW Forever](https://img.shields.io/badge/WoW-Forever-orange)

Works on **Retail** and **WoW Forever**. Apps that need something one game doesn't have hide themselves there: Toys (toy box), Camera (the S.E.L.F.I.E. toy, Retail only), DPS Meter (the game's built-in damage meter) and Wowstagram (needs the Wowstagram addon).

## Installation

1. Download the latest release from [Releases](../../releases)
2. Extract the folder into your game's `Interface/AddOns/` folder (`_retail_` for Retail, the WoW Forever client's own folder for Forever)
3. Make sure the folder is named `HearthPhone`
4. Restart WoW or type `/reload`

## Slash Commands

| Command | Description |
|---------|-------------|
| `/phone` | Toggle the phone on/off |
| `/phonereset` | Reset phone scale to default |

## Apps

### Communication
- **Messages** — Guild, Party, Raid, Instance chat and DM whispers in one unified inbox
- **Phone** — Simulated call UI. Ring a friend and they get a popup on their phone. Roleplay only — there is no audio, because addons can't start voice chat. For real voice, group up and use WoW's party voice chat.
- **Social Network** — Twitter/Reddit-style feed with posts, comments, likes, emoji, @mention tagging, and profile pages. Two feeds:
  - **Realm** — posts from HearthPhone users on your realm and faction
  - **Guild** — posts from your guildmates, on any realm and either faction. Flip **Guild only** when posting and only your guild ever sees it
  - Notifications when someone comments on or likes your post, or @mentions you
  - Only you can edit or delete your posts and comments; HearthPhone checks this for every message, and anyone caught faking posts is shut out
- **Wowstagram** — only with the [Wowstagram](https://github.com/FlintarN/wowstagram) addon installed (the icon hides otherwise). Wowstagram at phone size: a scrolling feed of 3D pictures (Home / Guild / Following), likes (double-click a picture), comments, profiles with a picture grid and Follow, and a quick Create (you in your current outfit, with pose, framing, background, filter and caption). The full Studio opens in Wowstagram's own window

### Games
- **Snake** — Classic snake: speeds up as it grows, quick double turns, pause (P), best score
- **Tetris** — By the official rules: 7-bag, SRS rotation both ways (Up/X, Z), hold (C), lock delay, ghost piece, T-spins, back-to-backs, combos, levels, pause (P), best score
- **Tic-Tac-Toe** — Challenge friends, or the computer (Easy or Hard); score line per opponent
- **Battleship** — Challenge friends or the computer; boards are sealed at Ready and checked at the end, so nobody can lie about hits
- **Chess** — Challenge a friend or the computer (Easy or Hard); every rule (castling, en passant, promotion, stalemate and the draw rules), colours swap each game, score line per opponent
- **Bomberman** — You against 1–3 computer bombers, or challenge a friend (plus up to two computers): blow up bricks, grab power-ups (more bombs, bigger blasts, faster feet), last one standing wins; wins counted
- **Loot Ninja** — Fish, herbs and gems fly up; drag the mouse to slice them. Don't touch the bombs, don't let loot fall (three lives), three in one swipe is a combo; best score kept
- **Connect Four** — Challenge a friend or the computer (Easy or Hard); drop discs, four in a row wins, who starts swaps each game, score line per opponent
- **Trivia** — A Warcraft quiz: ten questions, fifteen seconds each, 500–1000 points for a right answer (quicker is more); solo for a best score, or head to head with a friend on the same questions
- **Worms** — Two worms a side on a hilly island: Bazooka (mind the wind) or Grenade, blasts dig craters, the sea drowns; against the computer (Easy/Hard) or challenge a friend, score line per opponent
- **Pinball** — Lok'tar Pinball, a WoW-themed table: gold-coin bumpers, slingshots, L-O-K lanes raise the multiplier, knock down the three dragon eggs for a bonus; 3 balls, best score kept
- **Candy Crush** — Match-3 with levels, blockers and bombs (swap a bomb to set it off; bombs chain)
- **2048** — Sliding number tiles
- **Minesweeper** — Safe first click, chording (click a number with its flags placed), best time
- **Flappy Bird** — Tap to fly through pipes
- **Wordle** — Type or click; WoW-themed words that don't repeat until all have been played; wins and streaks
- **Angry Birds** — Slingshot physics: towers collapse, five layouts, bonus for birds left
- **Space Invaders** — Retro arcade shooter with waves, best score
- **Temple Run** — Endless runner
- **Subway Surfers** — Lane-dodge runner
- **Agar.io** — Multiplayer blob eating game (players on your realm and faction); practice bots when nobody else is there
- **Survivor** — Top-down roguelike shooter with WASD movement, mouse aiming, wave-based spawning, 3 monster types, and loot power-ups
- **Tower Defense** — Grid-based TD with 3 tower types (Arrow, Cannon, Ice), upgrades, AoE splash, and cubic HP scaling

### Tools
- **Calculator** — Basic math calculator
- **Calendar** — In-game calendar view
- **Timer** — Stopwatch and countdown timer
- **Notes** — Write and save notes
- **Weather** — Shows your current zone weather
- **Camera** — Screenshot tool
- **Quests** — Your quest log on the phone: quests by zone (zones fold), what's left on each, All / Tracked / Done filters, and a page per quest with objectives, text and rewards. Track, Focus (the waypoint arrow), Map, Share and Abandon (tap twice). The icon shows how many quests are ready to hand in
- **Stats** — A live stat sheet in the style of SinStats: rating and % side by side, grouped, with a green/red arrow when a value moves. Retail shows crit, haste, mastery, versatility and more; WoW Forever shows the Classic sheet (attack and spell power, hit, mana regen, defence, resistances). Edit picks the lines; Pin keeps a small movable panel on screen
- **DPS Meter** — Full combat dashboard with personal DPS/HPS, group leaderboards (Damage, Healing, Damage Taken, Deaths), and a Death Recap tab mirroring Blizzard's built-in recap with timestamps, overkill, and absorbed damage
- **Fitness Tracker** — Tracks steps, distance, and activity with route planning on the world map
- **Music Player** — Play custom MP3 files
- **Uber** — Flight map using hearthstones
- **Gallery** — Browse, add, and set custom images as lock screen or home screen backgrounds

## Features

- Draggable phone frame with realistic bezel
- Hide Frame option (Settings > Display) — no phone bezel at all, just the screen with a thin rim
- Minimap button — click to open or close the phone, drag it around the minimap; hide it in Settings > Display
- Power button on the phone's right side — turns the phone off: it slides to the screen edge until only its edge peeks out, with a phone icon; click the edge to turn it back on (locked), drag it up or down
- Lock screen with PIN code and swipe to unlock
- Multi-page home screen with swipe/scroll navigation and page indicator dots
- App reordering — enter edit mode to rearrange apps with iOS-style wiggle animation
- Status bar with clock, gold, and zone info
- Notification banners with click-to-open routing
- Settings app with display, sound, security, and wallpaper options
- Multiplayer games and social features sync via hidden addon channels
- Games only take their own keys while open (chat and movement keep working), and never touch the keyboard in combat
- Cross-realm friend calling and presence detection via BNet
- Persistent data saved across sessions (highscores, notes, posts, gallery images, app layout)

## Custom Content

### Music
Place `.mp3` files in the `HearthPhone/Music/` folder. They will appear in the Music app under "My Music". Requires a client restart to detect new files.

### Images
Place `.png`, `.tga`, or `.blp` image files in the `HearthPhone/Gallery/` folder. They will appear in the Gallery app for use as lock screen or home screen backgrounds. Requires a client restart to detect new files.

## For Addon Developers

HearthPhone uses hidden addon message channels for multiplayer features:
- `HearthPhoneSocial` channel + `GUILD` — Social network (prefixes `HPSocial`, `HPSocial2`..`4`). The same network rules as [Wowstagram](https://github.com/FlintarN/wowstagram); details in `dev/NOTES.md`
- `xtHearthAgar` — Agar.io game state

The Wowstagram app uses Wowstagram's public `WowstagramAPI` (version 1) and stores nothing itself.

Tests: `node dev/run.mjs` runs simulated players through the Social network (posting, syncing, forgeries, guild, WoW Forever names).

## License

This project is licensed under the [MIT License](LICENSE).
