# The owner's screenshots, and Listen Party easier to open (iOS), 2026-12-30

Branch `listen-party-polish`, from `redsn0w/listen-party-yt5kbf` (PR 47). The owner sent three screenshots (Home, Library, player; light
mode, iPhone at 390 pt) and asked to make Listen Party "10x better and easier to open".

## What was wrong

| On the screenshot | Cause | Fix |
|---|---|---|
| Library › Songs empty, though the Locate button showed (so the list was full) | Not reproduced; two ways to get exactly this, both gone. The pager sat in `scrollMotionBlur`: a `layerEffect` takes UIKit-backed views out of the hierarchy even while disabled (the player had to drop it for that, CI run 47322377841). And the first 12 rows were at opacity 0 until a display link had run | No layer effect on the pager; rows are hidden only while an entrance runs, and it ends by its own clock |
| "Your mix": tag cut off, no line under the title, shape over the title | The 230 pt shape was a child of the 164 pt card's stack, which grew and was centred: all of it 33 pt too high | Shapes are overlays, smaller, clear of the words, and show the mix's covers |
| Half of the jobs count hidden | An overlay outside the glass, and the `GlassEffectContainer` draws glass over it | The badge is content of the glass |
| Smudges on the mix covers | Android's 26 pt shape badge | Left out on covers |
| Titles under the bars mixed with the bars' words | Clear glass over anything | `BottomBarsFade`, mini player tint 0.34 to 0.5 |
| Shuffle, repeat, like, lyrics, queue nearly invisible in the player | Light palette on the full-bleed cover's dark scrim | The song block uses the album's dark palette |
| Purple play buttons on a blue cover, black play icon | One tint for all shapes of the container | Colours are fills |
| Player's note and quality label, Endless line cut off | Squeezed to one line, or one line only | Two lines; the label shrinks first |

## Listen Party

- **Ways in:** `HomeListenPartyEntry` (Home, under Endless Listening), `PlayerPartyButton` (player's top bar; the ⋯ menu's row is gone),
  Settings as before, and the host's code as a link (`AppEnvironment.open`): the iPhone's Camera opens it. A link never joins by itself,
  the screen asks (`ListenPartyController.invitation`).
- **Parties nearby on Home:** the card looks while Home is in front, and only after Listen Party was opened once on this phone
  (`listen_party_used`), so iOS never asks about the local network out of nowhere. `look(_:for:)` counts who is looking.
- **Somebody wants to join:** asked over the shell and the player with Let in and Not now (`ListenPartyShellOverlay`), no more toast.
- **The screen:** see `ListenPartyView`. The rules, the sockets and the players are untouched, and so is the spec.

## Not proven here

Written on Windows: only parsed locally, CI compiles it. Nobody has seen any of it on a phone. Look at first: the Library, the player in
light mode on a bright and on a dark cover, the bars over dark covers, and the Camera opening a code. Android has none of the new ways in.
