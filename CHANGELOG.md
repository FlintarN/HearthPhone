# Changelog

## 0.7.0 (2026-12-07)

### New
- **Chess:** play a friend (challenge them from the app, like Tic-Tac-Toe) or the computer (Easy or Hard). Every rule: castling, en passant, promotion (you pick the piece), check, mate, stalemate, the 50-move rule, threefold repetition and too little material. Tap a piece to see where it can go. The colours swap each game, Resign any time, and a score line per opponent. A lost whisper no longer stalls a game: each move is resent until your friend's phone confirms it.
- **Bomberman:** you against one to three computer bombers in an arena of walls and bricks. Drop bombs (Space), walk with the arrows or WASD, P pauses. Bricks can hide power-ups: more bombs, a bigger blast, faster feet. Last one standing wins, and your wins are counted. After three minutes the arena closes in. Or challenge a friend from the app: you both play the same arena in real time (the challenger can add up to two computers), with a score line per friend; Space after a round asks for a rematch.
- **Loot Ninja:** fish, herbs and gems are thrown up from below; drag the mouse across them to slice them. Slicing a bomb ends the round, and every piece that falls back down whole costs one of three lives. Three or more in one swipe is a combo (from the third on, each counts double). It speeds up as you go, and your best score is kept.
- **Connect Four:** play a friend (challenge them from the app, like Chess) or the computer (Easy or Hard). Click a column to drop a disc; four in a row across, down or diagonally wins, and the winning four light up. Who starts swaps each game, with a score line per opponent and Resign any time. Each move is resent until your friend's phone confirms it.
- **Trivia:** a World of Warcraft quiz with 139 questions. Ten a round, fifteen seconds each; a right answer scores 500 to 1000 points, more the quicker you are. Solo keeps your best score and doesn't repeat questions until you've seen them all. Against a friend (challenge them from the app) you both get the same ten questions, answer on your own phones and see each other's score as you go; a score line per opponent.
- **Worms:** two worms a side on a hilly island take turns to fire a Bazooka (the wind blows it) or a Grenade (bounces, goes off after three seconds). Blasts dig craters and throw worms about; into the sea and they drown. Aim with the mouse and click, or walk and aim with the arrows/WASD and hold Space for power. Against the computer (Easy or Hard) or a friend (challenge them from the app, like Chess); each shot is checked on both phones and resent until the other confirms it.
- **Pinball (Lok'tar Pinball):** flippers on Left/A/Z and Right/D/M, hold Space to pull the plunger and let go to launch, P pauses (the controls are on the start and pause screens). Bumpers that keep kicking the same ball tire out, so it can't get stuck between them. Gold-coin bumpers and slingshots kick the ball; light all three L-O-K lanes to raise the multiplier (up to x5), knock down the three dragon eggs for +2000. Three balls, and your best score is kept.
- **How to play:** a **?** button in Chess, Bomberman, Loot Ninja, Connect Four, Trivia and Worms opens a card with the controls and the rules (Bomberman and Loot Ninja pause while it's open).
- **Minimap button:** click to open or close the phone, drag it around the minimap. Settings > Display can hide it.
- **Power button:** a button on the phone's right side turns the phone off: it slides off to the right until only its edge peeks out of the screen, with a phone icon on it. Click the edge and the phone slides back, locked. Drag it to move it up or down. `/phone` and the minimap button bring it back too. The home button still only locks it.

### Fixed
- HearthPhone no longer takes chat channel 1 from General on a slow login, which made `/1` stop reaching General. Social and Agar.io now join their hidden channels only after the game's own channels are in (or after half a minute, if you've left General).

## 0.6.0 (2026-10-17)

### New
- **Quests app:** your quest log on the phone. Quests by zone (tap a zone to fold it), what's left on each quest, and All / Tracked / Done filters. Each quest has its own page with objectives, the quest text and rewards, plus Track, Focus (points the waypoint arrow), Map, Share (in a group) and Abandon (tap twice). The home icon shows how many quests are ready to hand in.
- **Stats app**, in the style of SinStats: a live stat sheet with rating and % side by side and a green or red arrow for a few seconds when a stat moves. Retail: item level, move speed, primary stat, crit, haste, mastery, versatility, leech, avoidance, speed, armor, dodge/parry/block. WoW Forever gets the Classic sheet: attributes, attack and spell power, crit and hit, mana regen, defence, resistances. **Edit** picks which lines show, **Pin** keeps a small movable panel on screen.
- **Hide Frame** (Settings > Display): no phone bezel at all, just the screen with a thin rim. Drag the phone by its top bar.

### Changed
- **Compact Frame is gone**: Hide Frame replaces it. If you had Compact Frame on, Hide Frame is switched on for you.

## 0.5.0 (2026-10-15)

### New
- **WoW Forever support.** HearthPhone loads on WoW Forever too. Names work the Forever way (two words, no realms) everywhere: Messages, Phone calls, game challenges, Agar.io, friends and "who has HearthPhone". Apps the game can't support hide themselves: Toys and Camera (toy box), DPS Meter (the game's own damage meter).
- **Wowstagram app** (only when the Wowstagram addon is installed; the icon hides otherwise). A scrolling feed of 3D pictures (Home, Guild, Following), double-click to like, comments, profiles with a picture grid and Follow, and a quick Create: you in your current outfit, with pose, framing, background, filter, caption and Guild only. Edits and the full Studio open in Wowstagram's window.
- **Social: Guild feed.** A Guild tab next to Realm shows posts from your guildmates, on any realm and either faction. A **Guild only** switch on New Post keeps a post (and its likes and comments) inside your guild.
- **Social: likes.** Like a post from its page; the feed shows comment and like counts.
- **Social: notifications** when someone comments on or likes your post (as well as @mentions).
- **Compact Frame** (Settings > Display): trims the top and bottom of the phone so it fits your UI better. The screen stays the same size.

### Changed
- **Games, after a review against Flintar's Fun 'n' Games:**
  - Tetris follows the official rules: 7-bag, SRS rotation both ways with wall kicks, hold (C/Shift), lock delay, the real speed curve, T-spins, back-to-backs, combos, pause (P), best score.
  - Tic-Tac-Toe: play the computer on Easy or Hard (it starts every other game); a score line per opponent.
  - Battleship: boards are sealed at Ready and checked at the end ("Their board checks out"); a smarter computer; rematches alternate who fires first.
  - Agar.io: grows by area and shows mass; smooth movement of other players; practice bots while you're alone.
  - Candy Crush: swapping a bomb sets it off; bombs chain; a bomb from a match of 4 lands where you swapped.
  - Minesweeper: chording; the mines are flagged when you win; best time.
  - Snake: speeds up as it grows; quick double turns; pause (P); best score.
  - Wordle: type with the keyboard; a bigger word list that doesn't repeat until all words are played; wins and streaks; giving up counts as a loss.
  - Flappy Bird: a fixed gap (it used to shrink to near impossible), a snappier jump, a fairer hitbox.
  - Space Invaders: only the lowest alien in a column shoots; landing ends the game; a moment of safety after a hit; best score.
  - Angry Birds: towers collapse when you knock out their support; five layouts; a bonus for birds left.
- **Social is rebuilt on Wowstagram's network.** Only the author can edit or delete a post or comment, and that's checked for every message. Posts passed on by others are checked with their author, and anyone caught faking is shut out. Logging in no longer makes everyone online answer at once (about three do), long posts aren't cut off, and messages stay under WoW's send limit instead of being dropped. Your old posts, comments and bio come along. Players on older HearthPhone versions are on the old network and won't see new posts until they update.
- **Phone:** the Dial page and call screen now say plainly that calls are roleplay only, with no audio (addons can't start voice chat). For real voice, group up and use party voice chat.

### Fixed
- Tetris, Snake and Space Invaders no longer take every key while open (chat and movement work), and no game touches the keyboard in combat.
- Space Invaders runs at the same speed on slow and fast machines.
- Angry Birds: a hit counts once (not once per frame); levels can't skip twice.
- Candy Crush: Reset or the next level stops the old board's cascade; a stuck board always gets a move after the shuffle.
- Minesweeper: the clock keeps going after closing and reopening the app.
- Battleship: shots out of turn or off the board are ignored; a shot that got lost is fired again.
- Tic-Tac-Toe: moves out of turn are ignored; a timed-out challenge is cancelled on both sides.
- Agar.io: positions no longer go over WoW's send limit; "I ate you" is only believed from a bigger player close by.
- Messages: whispers with players on other realms go to the right person, and your sent whispers land in the conversation you typed them in (no more duplicate conversations for the same player).
- Same-named players on different realms are no longer mixed up (calls, game challenges, your own messages in group chats).
- Battle.net friends playing another game no longer show as callable or whisperable.
- One app failing no longer stops the others from opening or closing.
- Social: @mention notifications no longer repeat every time the post comes back in a sync.
- Social: colour codes, links and textures typed into posts are removed.
- Social: editing your bio no longer saves emoji as broken texture text.
