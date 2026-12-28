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
- **Guest**: `PartyGuestPlayer` is apart from the decks, whose queue stays as it was, and it is not an AVPlayer (below).
  `PartyFetch` gets the song once, first byte to last. `PartySongFeed` decodes it 15 s ahead into a `PartyReel` on a thread of its own:
  FLAC while it still arrives (Core Audio with callbacks that wait for the bytes), anything else once the file is whole.
  `PartyMixer` (PixlCore, tested sample by sample) hands `AVAudioSourceNode` the sample that belongs to each moment.
  `PartySyncController(seamless: true)` says load, start, pause or speed. Starting own music leaves the party.
- **WebM**: AVFoundation does not open it, so a guest repackages the Opus into MP4 (`OpusRemuxer`) once the file is whole.
  An Android host with YouTube Opus therefore costs an iPhone guest a moment before the first song; the next one is ready ahead.
- **Sync details** on the guest's screen (`PartySyncDetails`, Android writes the same lines), with a button that copies them. Ask for
  this text first when a party misbehaves.
- **Background**: a silent looping `AVAudioPlayer` keeps the app running through pauses for as long as a party is on. A party with no
  guests and no music closes after 20 minutes.
- **Coming back**: a new connection measures the clock again (about 0.2 s). The controller keeps the last known offset meanwhile, or
  the music would stop for that moment.

## The first real party (Dec 28)

A Pixel 10 Pro hosted, an iPhone 16 Pro joined, both on their speakers: "90 % of the time catching up, and when it works it stutters".
A correction was pause, seek, preroll and start on an AVPlayer. On a song that is still coming over the network that throws away what
was loaded: measured on a simulator with a FLAC arriving at 900 kB/s, the first jump took 7.2 s to sound and later ones 0.2 to 0.55 s.
The rules gave up on it after 2.5 s and began again. When it did play, the speed changed up to twice a
second, each time a possible dropout. Android's `RealRoomTest` reproduces both with the old rules (table in the Android handoff). The
player and the rules were both replaced. Nobody measured the phones themselves.

## Not proven here

Nothing ran on a phone. CI proves the rules, a real party over the loopback interface and the player against the host's line as
AVFoundation reports it. It cannot prove: what is heard in the room (each phone's own output delay differs; that is what the timing
slider is for; an AAC file that does not name its encoder padding is cut by 48 ms by AVFoundation and, as far as we know, not by
ExoPlayer), Bonjour and the Local Network question, a locked phone over a long party, and a weak Wi-Fi.

## CI

- Run 52191724240 (`0850073`): `core`, `app` (unit tests and `ListenPartyScreenshotTests`) and the unsigned IPA all green. The app job
  needed a third attempt: twice GitHub found no runner for it.
- Run 52189389146 (`a35f498`): `core` red on the known `BrainLearnerEngineTests.theLearnedWeightsRankOnlyWhileTheGateHasThemOn…`
  flake (its control key hangs on the time of day). `app` red on a race in this branch's own reconnect test, fixed since.
- Nobody has looked at the screenshots yet: the session that built this could not download CI artifacts.
