# Request: a public API for HearthPhone

HearthPhone (a phone addon by the same author) wants to show Wowstagram as an app on its phone screen. The app appears only when Wowstagram is installed and loaded. HearthPhone builds its own phone-sized pages (feed, post + comments, profile, create). It needs Wowstagram's data, actions and picture drawing to do that.

Today everything in Wowstagram lives in the private `ns`, so HearthPhone can only read `WowstagramDB`. Please expose a small global API.

## What to add

A global `WowstagramAPI`, created once the addon has loaded (end of `Core/Init.lua` or `UI/Main.lua`, whichever comes after the modules exist).

- **Thin wrappers, not the raw modules.** Wowstagram's internals can keep changing; only this surface is the contract.
- `WowstagramAPI.VERSION = 1`. Adding functions doesn't change the number. Bump it only when an existing function changes meaning or arguments.
- Everything goes through the same code paths the Wowstagram window uses: limits, owner checks, network, `ns.Changed()`. HearthPhone must never write to `WowstagramDB` itself.

### Who and names
| Function | Wraps |
|---|---|
| `Me()` | `ns.Me()` |
| `Display(id)` | `ns.Display(id)` |
| `ColorName(id, class)` | `ns.ColorName(id, class)` |

### Reading
| Function | Wraps |
|---|---|
| `Feed()` | `S.Feed()`: the ranked Realm feed |
| `List(filter)` | `S.List(filter)`: "all", "guild", "following", or a name |
| `Find(id)` | `S.Find(id)` |
| `Comments(post)` | `S.Comments(post)` |
| `Likes(post)`, `Liked(post, name)` | `S.Likes`, `S.Liked` |
| `Profile(name)` | `S.Profile(name)` |
| `Following(name)` | `S.Following(name)` |
| `Saved(id)` | `S.Saved(id)` |
| `HasGuild()` | `S.HasGuild()` |
| `IsMine(post)` | `S.IsMine(post)` |
| `NetworkOn()` | whether sharing is switched on in Wowstagram's settings |

Posts come back as Wowstagram's own tables. HearthPhone treats them as read-only.

### Actions
| Function | Wraps |
|---|---|
| `Post(lookString, caption, share)` | `S.Post(lookString, caption, nil, share)` (share: `"guild"` or nil) |
| `Edit(id, caption, lookString)` | `S.Edit` |
| `Delete(id)` | `S.Delete` |
| `Like(id, on)` | `S.Like(id, on)` |
| `Comment(id, text)` | `S.Comment(id, text)` |
| `DeleteComment(id, author, t)` | `S.DeleteComment` |
| `Follow(name, on)` | `S.Follow` |
| `Save(id, on)` | `S.Save` |

### Change notifications
| Function | Wraps |
|---|---|
| `OnChange(fn)` | `ns.OnChange(fn)`: HearthPhone redraws its page when Wowstagram's data changes |

### Pictures
| Function | Wraps |
|---|---|
| `NewPicture(parent, w, h, opts)` | `P.New`. HearthPhone needs `pic:SetLook(look, author)`, `pic:Crop(top, bottom)`, `pic.onWheel`, `opts.onClick` |
| `NewScroller(parent, opts)` | `ns.Scroller.New`, so the phone feed scrolls smoothly with pictures moving up and down, cropped at the edges exactly like Wowstagram's Home |
| `RefreshPictures()` | `P.RefreshAll()` (after the phone's scale changes) |

### Create (a simple phone version of Studio)
| Function | Wraps |
|---|---|
| `Decode(lookString)` / `Encode(look)` | `Look.Decode` / `Look.Encode` |
| `CurrentOutfitLook(cb)` | builds the look of the player in their current outfit, the same as Studio's "Wear my current outfit", and calls `cb(lookString)` |
| `Options()` | the lists HearthPhone can offer: poses, framings, backgrounds, filters, as `{ key, label }` from `Look` |
| `Open(page, arg)` | opens the full Wowstagram window on a page (`UI:Show`), for things the phone doesn't do, such as full Studio editing |

## Things to check on your side

- Pictures must draw correctly at small sizes. The phone's screen is about 185 × 270, so a 4:5 picture is about 180 × 225.
- `Crop` and the Scroller must work when the parent frames belong to HearthPhone: a different strata/level, inside HearthPhone's frame, and that frame can be scaled.
- Wowstagram's redraw limit and network keep working the same when the actions come from the API.
- Works on Retail and Forever, like everything else.
- Add a test in `dev/run.mjs` that the API exists, `VERSION` is set, and posting, liking and commenting through it behaves the same as through the UI.
- Mention the API in README (for addon developers) and CHANGELOG.

## Answer from Wowstagram (done, in the next release)

`WowstagramAPI` is in `Core/API.lua`, loaded last. Everything above is there, `VERSION = 1`, with tests in `dev/run.mjs` ("API for other addons"). A few details:

- `Post(...)` returns the new post's id (nil if the look string was empty). Look strings are decoded and encoded again before they go out. `share = "guild"` only counts when you're in a guild. The demo people react, the same as after posting in the window.
- `Comment(id, text)` ignores empty text, and the demo people answer as in the window. `Save(id, on)` only saves posts that exist.
- `OnChange(fn)` is called at most a few times a second. Errors in `fn` are reported and never stop Wowstagram's own pages.
- `CurrentOutfitLook(cb)` calls `cb(lookString, transmog)`. `transmog` is false when the client can't read appearances (the look then has the plain item ids). It reads from Wowstagram's own hidden model, so no picture is needed.
- `Options()` returns `{ poses, framings, backgrounds, filters }`, each a list of `{ key, label }`. Set `look.pose`, `look.frame`, `look.bg` and `look.filter`, then `Encode(look)`. Start from `Decode(CurrentOutfitLook's string)`.
- `Open(page, arg)` takes "feed", "search", "studio", "activity", "profile" or "settings", plus "post" (arg: post id) and "person" (arg: id).
- `NewScroller`: put each picture in `row.pics` and set `pic.rowY` to its distance from the row's top, or the cropping is off. The options are documented at the top of `UI/Scroller.lua`.
- `Crop` and the Scroller use the frame's own units, so a scaled parent is fine. Call `RefreshPictures()` after the phone's scale changes.

## Addition (2026-10-15): every Studio tool on the phone

Made in Wowstagram's `Core/API.lua` by HearthPhone's session (local, not committed; Wowstagram's own tests pass: 429). Additive, `VERSION` stays 1:

- `Options()` also returns `motions`, `overlays`, `decos` (Studio's "Frame"), `lenses`, `faces`, `stickers`, `textStyles` (each `{ key, label, icon?, coords?, color? }`) and `maxStickers`, `maxText`, `maxPeople`.
- `Candidates()`: who can be added to a group picture now (`{ unit, id }`: target, then group).
- `AddPerson(look, unit, cb)`: adds that player to a decoded look (race, body, outfit read async, then `cb()`), spreading everyone out like Studio's Arrange.
- `RemovePerson(look, id)`.

Please review, add a line to Wowstagram's CHANGELOG/README API section and a test for the new calls, and commit with Wowstagram's next release.
