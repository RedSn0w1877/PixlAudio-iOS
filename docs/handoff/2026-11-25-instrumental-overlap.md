# Instrumental overlap fix (iOS)

Branch `fix-instrumental-overlap`. Owner's report: turning instrumental mode on played the instrumental on top of the
normal version.

## Cause

`DualDeckEngine.switchAudio` (Sing's switch, also Spatial audio's rendition switch) had three ways to let both
versions play at full gain at once:

1. The instrumental's fade-in curve was published only after the idle deck was prerolled. The preroll renders the
   first buffers through the tap, so those went out at full gain over the song.
2. The swap started 0.5 s ahead of the playhead, but the song's tap renders further ahead than that on Bluetooth
   and AirPlay. Its fade-out curve then began only where the tap had got to (`max(target, processedMediaTime)`), so the
   song kept full gain after the instrumental had faded in.
3. Two switches could run at the same time (Sing and Spatial audio, or two quick taps). Both loaded the same idle
   deck, and the first to finish could start the other's audio while its own was dropped.

## Fix

- The incoming curve is published before `deck.load`, so the item is silent until the start. It is published again
  whenever the start moves. The paused swap clears it, so the instrumental plays at full gain.
- Every start (the first target, a placement's earliest start, a re-plan) is measured from what the song's tap has
  already rendered (`renderedUpTo`: the tap's processed time, capped at 3 s ahead of the playhead) rather than from
  the playhead. The preroll loop only starts when the target is still 0.12 s past that point. The two curves then
  begin at the same media time and always add up to one.
- `audioSwitchInFlight`: a second switch waits for the first (up to 6 s). `prepareIncoming` parks nothing for the next
  song on the idle deck while a switch holds it. Before `deck.start`, the switch checks that the idle deck still holds
  its own item.

## Tests

`DualDeckEngineInstrumentalTests`:

- `testTheOtherAudioIsSilentOnTheIdleDeckBeforeTheSwapStarts`: fails on the old code (no curve at placement time).
- `testTheTwoAudiosNeverPlayTogetherAtFullGainAndOnlyOneIsLeft`: checks the gains from the tap logs and that one deck
  is left.
- `testTwoSwitchesAtOnceTakeTurnsAndLeaveOneDeckPlaying`

## Left

A `play()` that arrives while a placed swap is waiting for its host-clock start (about 0.5 s) still starts the
incoming deck right away. It is not on the toggle path.
