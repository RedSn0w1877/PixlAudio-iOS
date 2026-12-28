# Listen Party on iOS

Branch `redsn0w/listen-party-yt5kbf`, here and in the Android repo. The contract is `docs/listen-party-spec.md` (the same file in
both repos; change both or neither). One phone hosts, up to three others hear the same song at the same moment. Same Wi-Fi only.

## How it hangs together

- **Rules**: `PixlLibrary/ListenParty/`. No clock, socket or player in there; `PartyHost` and `PartyGuest` answer events with
  effects. Numbers from the network go through wrapping arithmetic (`&+ &- &*`): Swift traps where the JVM wraps, and another
  phone must not be able to crash this one.
- **`ListenPartyController`** (app) is the one place that knows whether this phone is in a party. Made on first use through
  `env.listenParty`; the pill and the player's menu read `ListenPartyPresence` instead, so asking never makes it.
- **Host**: ten times a second it reads the active deck's position and gives it to `PartyAnchorTracker`, which decides when a line is
  worth sending. While a seek is under way it says "not playing". Crossfade is suspended (`suspendTransitions(owner:)`): two songs at
  once cannot be followed. Guests get the current and the next song only, by a token.
- **Guest**: `PartyGuestPlayer` is apart from the decks, whose queue stays as it was. `PartySyncController` says load, start, pause or
  speed; a start seeks and prerolls a little ahead of the line and begins on the exact host time. Differences under 60 ms are walked
  off with up to 1.5 % of speed; larger ones are a new start. Starting own music leaves the party.
- **WebM**: AVFoundation does not open it, so a guest fetches the whole file from the host and repackages the Opus into MP4.
  An Android host with YouTube Opus therefore costs an iPhone guest a moment before the first song; the next one is ready ahead.
- **Background**: a silent looping `AVAudioPlayer` keeps the app running through pauses for as long as a party is on. A party with no
  guests and no music closes after 20 minutes.
- **Coming back**: a new connection measures the clock again (about 0.2 s). The controller keeps the last known offset meanwhile, or
  the music would stop for that moment.

## Not proven here

Nothing ran on a phone. CI proves the rules, a real party over the loopback interface and the player against the host's line as
AVFoundation reports it. It cannot prove: what is heard in the room (each phone's own output delay differs; that is what the timing
slider is for), Bonjour and the Local Network question, a locked phone over a long party, and a weak Wi-Fi.

## CI

- Run 52191724240 (`0850073`): `core`, `app` (unit tests and `ListenPartyScreenshotTests`) and the unsigned IPA all green. The app job
  needed a third attempt: twice GitHub found no runner for it.
- Run 52189389146 (`a35f498`): `core` red on the known `BrainLearnerEngineTests.theLearnedWeightsRankOnlyWhileTheGateHasThemOn…`
  flake (its control key hangs on the time of day). `app` red on a race in this branch's own reconnect test, fixed since.
- Nobody has looked at the screenshots yet: the session that built this could not download CI artifacts.
