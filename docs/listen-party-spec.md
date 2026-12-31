# Listen Party: how two to four phones play one song together

Version 1. This file is the same, byte for byte, in the Android and the iOS repository. A change here is a change to both apps.

One phone (the host) plays as usual. Up to three phones in the same room (the guests) join it, and all of them play the same song at the
same moment. Everything stays on the Wi-Fi the phones share: there is no server, no account and nothing leaves the room. Only the host
needs a source for the music; it hands the guests the very bytes it plays, so that every phone decodes the same audio.

## 1. Where the rules live

- Android: the module `:listenparty` (Kotlin, standard library only; the root package is integer-only, `net` holds the sockets).
- iOS: `PixlLibrary/ListenParty` in PixlCore (Swift, Foundation only); the sockets are in the app (`App/Services/ListenParty`).
- Both reproduce the golden scripts in `listenparty/src/test/resources/listenparty-golden` (copied to
  `Packages/PixlCore/Tests/PixlLibraryTests/Fixtures/listenparty`). Regenerate with `./gradlew :listenparty:generateGolden`, never by hand.

All arithmetic is on 64-bit integers, dividing toward zero. Times are microseconds on a phone's own monotonic clock. That clock must keep
running while the phone sleeps: `SystemClock.elapsedRealtimeNanos` on Android, `mach_continuous_time` on iOS.

## 2. Finding a party

A host announces `_pixlparty._tcp` over Bonjour / DNS-SD while its party is open. The instance name is the host's name for itself, the TXT
record has `v=1` and `id=<party id>`. A guest lists what it finds. Alternatively the guest scans the QR code on the host's screen:

`pixlaudio://party?h=<private IPv4 address>&p=<port>&c=<code>`

The code lets that phone in without a question. An address that is not private is refused. The code is made anew for each party, is never
sent over the network by the host, and is not in the TXT record.

## 3. One port, two uses

The host listens on one TCP port (IPv4, any free port). It accepts connections from private addresses only. The first line decides:

- `GET ` or `HEAD `: the media route, `GET /t/<key>.<ext>?k=<token>`, with an optional single `Range: bytes=…`. HTTP/1.1, one request per
  connection. 403 without a good token, 404 for a song that is neither the current nor the next one, 503 when it did not start arriving.
  `ext` is `webm`, `m4a`, `flac`, `mp3` or `bin`. The host serves a song while it is still downloading it.
- anything else: the control channel.

## 4. The control channel

Lines of UTF-8 ending in `\n`: `type key=value key=value`. Values are percent-encoded (everything but `A-Z a-z 0-9 - _ . ~`). At most
8192 bytes and 40 fields. Unknown types and keys are ignored; a malformed line ends the connection.

Guest to host:

| line | meaning |
| --- | --- |
| `hello v id name os [token] [code]` | first line. `id` is random per join. `token` is what `welcome` gave (coming back after a drop), `code` is the QR's |
| `ping t0` | clock question, the guest's clock |
| `state st drift` | how the guest is doing: `loading`, `catching`, `synced`, `paused`, `failed`; the measured difference in µs |
| `bye` | leaving |

Host to guest:

| line | meaning |
| --- | --- |
| `wait host` | the host has been asked |
| `welcome v party host token` | in. The token opens the media route and lets the guest come back, and stays the same when it does |
| `refuse reason` | `full`, `denied`, `busy`, `timeout`, `version`, `bad`. The connection closes |
| `pong t0 t1 t2` | t1 = ping received, t2 = pong written, both on the host's clock |
| `track key title artist album art dur mime` | the current song (bare `track`: nothing is loaded) |
| `next …` | the song after it, for getting it ready (bare `next`: none) |
| `time seq key play pos at rate` | at host time `at` the host hears position `pos` (µs) of `key`; `rate` is ppm, 1000000 = normal |
| `roster n id0 name0 os0 st0 …` | everyone, the host first |
| `end reason` | `over` or `removed` |

At most four phones including the host. The host's listener answers each request (Let in / Not now); after "Not now" the same phone is turned
away for a minute. A guest that is silent for 10 s is dropped; a guest that hears nothing for 6 s reconnects with its token for up to 30 s
and keeps playing meanwhile.

## 5. The clock

Four timestamps per ping: offset = ((t1 - t0) + (t2 - t3)) / 2, round trip = (t3 - t0) - (t2 - t1). One answer does not say when in between
the host answered: the true offset is within half the round trip of the middle, and that range widens by 100 ppm as the answer ages (two
crystals drift). `ClockSync` keeps up to 32 answers, dropping the widest, and holds the offset where all their ranges overlap. It moves only
when an answer proves it wrong, and then only as far as it has to. An answer that waited for a sleeping radio has a wide range and moves
nothing: phones sleep between Wi-Fi beacons, so most answers are like that, and all late in the same direction. When the ranges stop
overlapping (a clock was set anew) the oldest answers go.

Ten pings on joining, then three every two seconds. After a reconnect the last known offset is used until the new one is measured.
Timestamps are taken where the line is read and written, never on a UI thread.

## 6. The timeline (host)

Ten times a second the host reads what is audible: key, playing, position, rate. Every move of the line is a correction each guest has to
make, so `AnchorTracker` moves it only for a reason: at once for a pause, another song or another speed; for a seek (more than 400 ms) with
the second reading that shows it; for 80 to 400 ms when it lasts for eight readings, because a player's own word about its position wanders
for a second or two after a start; otherwise to the median of nine readings when that is more than 6 ms away. The unmoved line is repeated
every two seconds. While a party runs the host does not crossfade.

## 7. Staying on it (guest)

The music comes first: a correction nobody asked for must not be heard. `SyncController` runs ten times a second. Target = host position now
+ the listener's own correction.

- A song is loaded silent and put on the line when it can play. It is silent until its place is known the first time; once it is heard it is
  not muted or stopped again for a small difference.
- After sound begins the player's position is believed only when two medians of five readings agree within 12 ms.
- A small difference is walked off with one steady change of speed until it is gone, not a new one with every look.
- A large one is a jump. Every jump makes the next one wait twice as long (up to a minute, until half a minute went well).
- Told to play and silent: it is left alone for 3, then 6, 12 and 24 s before it is started again. A start that is slow must not be cancelled
  by the next one, or it never comes.
- The next song is queued in the guest's player and follows by itself; the `time` line then confirms it.
- 30 ms or less counts as in sync, and still does up to 45.

There are two kinds of player, and `seamless` says which:

| | stops for a jump (ExoPlayer) | seamless (`PartyMixer`) |
| --- | --- | --- |
| position believed after | 700 ms | 200 ms |
| walks off from / until | 15 ms / 5 ms | 8 ms / 2 ms |
| at most | 1.2 % | 1 % |
| jumps beyond | 90 ms | 60 ms |
| first wait between jumps | 4 s | 1 s |
| learns how late its starts are | yes | no, it knows |

**iOS** plays a party through its own player and not through AVPlayer, which throws its buffer away for every change of place and drops out
for a moment at a change of speed. The song is fetched once, first byte to last, decoded ahead into memory (`PartySongFeed`; FLAC while it
still arrives) and handed out by `PartyMixer`, which knows at which moment each sample is heard: a jump is a 15 ms cross-fade, a change of
speed is resampling, and after running dry it takes up its place on the line by itself once half a second is there.

**Sync details** on a guest's screen says how it keeps time and what it did last (`SyncDetails`, the same lines on both), with a button that
copies them. It names no song, phone or address.

## 8. The timing slider

A phone cannot know how late its own speaker is, least of all over Bluetooth. Each guest has a slider of ±500 ms (steps of 5 ms), positive =
earlier. It is saved on that phone.

## 9. What a party does not do

- No party over the internet, and none on a network that keeps its devices apart (guest Wi-Fi in hotels and schools).
- Guests hear the song itself, not Sing's vocal-free version or a Spatial audio render the host may be using.
- Guests cannot change the music.
