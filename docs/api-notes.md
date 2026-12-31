# Apple API ledger

Every Apple API the app uses, with its documentation page and minimum OS. Add a row the first time you use
an API (AGENTS.md). "CI" = proven to compile on the `xcode-27` lane (Xcode 27.0, iOS 27 SDK) and the
`fallback-xcode26` lane (Xcode 26.6) unless noted. Paths are under https://developer.apple.com.

## App structure and navigation (SwiftUI)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `App`, `WindowGroup`, `@main` | 14 | /documentation/swiftui/app | `PixlAudioApp` | Scene life cycle (required by the iOS 27 SDK). |
| `@Observable` macro, `@ObservationIgnored` | 17 | /documentation/observation/observable() | stores, `DiagnosticsModel` | Fine-grained stores. |
| `View.environment(_:)` (Observable object), `@Environment(T.self)`, `@Bindable` | 17 | /documentation/swiftui/view/environment(_:)-4516h | shell | |
| `TabView(selection:)` + `Tab(_:systemImage:value:content:)` | 18 | /documentation/swiftui/tab | `RootTabView` |  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `Tab(value:role:content:)`, `TabRole.search` | 18 | /documentation/swiftui/tabrole/search | `RootTabView` | Search tab sits at the trailing end, glass search field.  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `View.searchable(text:isPresented:prompt:)` | 17 | /documentation/swiftui/view/searchable(text:ispresented:placement:prompt:) | `RootTabView` | On the `TabView` (WWDC25 session 323 code). **iOS 27.0 simulator: a search-role tab shows no idle search field** (with or without the bottom accessory, on the TabView or the tab's stack — CI experiments on s00-bootstrap); the field appears only while search is presented, so selecting the Search tab sets `isPresented = true`.  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `View.tabBarMinimizeBehavior(_:)`, `.onScrollDown` | 26.0 | /documentation/swiftui/view/tabbarminimizebehavior(_:) | `RootTabView` |  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `View.tabViewBottomAccessory(isEnabled:content:)` | **26.1** | /documentation/swiftui/view/tabviewbottomaccessory(isenabled:content:) | `RootTabView` | Reason for the 26.1 deployment target.  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `EnvironmentValues.tabViewBottomAccessoryPlacement`, `TabViewBottomAccessoryPlacement.inline/.expanded` | 26.0 | /documentation/swiftui/tabviewbottomaccessoryplacement | `MiniPlayerAccessory` | Optional value (nil outside an accessory).  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `View.onChange(of:initial:_:)` (two-parameter closure) | 17 | /documentation/swiftui/view/onchange(of:initial:_:)-4psgg | `RootTabView` | |
| `NavigationStack(path:)`, `navigationDestination(for:destination:)`, `NavigationLink(value:)` | 16 | /documentation/swiftui/navigationstack | shell | Value types used as routes are `nonisolated` so `Hashable` isn't main-actor isolated. |
| `ToolbarItem(placement: .topBarTrailing)`, `Menu` | 17 / 14 | /documentation/swiftui/toolbaritemplacement/topbartrailing | Home, Library | Toolbar items get system glass. |
| `List`, `Section(_:content:)`, `Section(content:header:footer:)`, `Form`, `LabeledContent` | 13–16 | /documentation/swiftui/list | screens | Content layer, never glass.  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `LazyVGrid`, `GridItem` | 14 | /documentation/swiftui/lazyvgrid | Search |  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `ContentUnavailableView`, `.search(text:)` | 17 | /documentation/swiftui/contentunavailableview | Library, Search |  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `swipeActions(edge:content:)`, `contextMenu(menuItems:)` | 15 / 13 | /documentation/swiftui/view/swipeactions(edge:allowsfullswipe:content:) | `SongRow` |  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `Button(_:systemImage:role:action:)` | 17 | /documentation/swiftui/button | screens | |
| `symbolEffect(_:isActive:)`, `.variableColor.iterative` | 17 | /documentation/swiftui/view/symboleffect(_:options:isactive:) | `SongRow` | Now-playing indicator.  **No longer used since stage 4** (decision 10: PixlAudio's custom shell and screens replace the system tab bar, accessory and plain lists; kept as the record of stage 0). |
| `contentTransition(.symbolEffect(.replace))` | 17 | /documentation/swiftui/contenttransition/symboleffect(_:options:) | mini player | |
| `fileImporter(isPresented:allowedContentTypes:allowsMultipleSelection:onCompletion:)` | 14 | /documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:allowsmultipleselection:oncompletion:) | Diagnostics | Result is `Result<[URL], any Error>`. |
| `UTType.folder` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/folder | Diagnostics | |
| `preferredColorScheme(_:)` | 13 | /documentation/swiftui/view/preferredcolorscheme(_:) | UI-test appearance | |
| `accessibilityIdentifier(_:)`, `accessibilityLabel(_:)` | 14 / 13 | /documentation/swiftui/view/accessibilityidentifier(_:) | UI tests, VoiceOver | |

## Playback, Now Playing, audio session
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVAudioSession.setCategory(_:mode:policy:options:)`, `.playback`, `.longFormAudio` | 13 | /documentation/avfaudio/avaudiosession/setcategory(_:mode:policy:options:) | Diagnostics tone | Architecture: `.longFormAudio` (fallback `.default` if AirPlay misbehaves). |
| `AVAudioSession.setActive(_:options:)`, `.notifyOthersOnDeactivation` | 6 | /documentation/avfaudio/avaudiosession/setactive(_:options:) | Diagnostics tone | |
| `AVQueuePlayer`, `AVPlayerItem(url:)`, `AVPlayerLooper(player:templateItem:)`, `disableLooping()` | 10 | /documentation/avfoundation/avplayerlooper | Diagnostics tone | |
| `MPNowPlayingInfoCenter.default().nowPlayingInfo` | 5 | /documentation/mediaplayer/mpnowplayinginfocenter | Diagnostics tone | Keys: `MPMediaItemPropertyTitle`, `MPMediaItemPropertyArtist`, `MPNowPlayingInfoPropertyIsLiveStream` (10.0), `MPNowPlayingInfoPropertyPlaybackRate`. |
| `MPRemoteCommandCenter.shared()`, `playCommand`/`pauseCommand`/`togglePlayPauseCommand`, `addTarget(handler:)`, `removeTarget(_:)` | 7.1 | /documentation/mediaplayer/mpremotecommandcenter | Diagnostics tone | Handler bodies wrapped in `MainActor.assumeIsolated` (delivered on main). |
| Info.plist `UIBackgroundModes: audio` | — | /documentation/bundleresources/information-property-list/uibackgroundmodes | project.yml | Also `fetch`, `processing` + `BGTaskSchedulerPermittedIdentifiers`. |

## Storage, security, files
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `SecItemAdd` / `SecItemCopyMatching` / `SecItemDelete`, `kSecClassGenericPassword`, `kSecAttrAccessibleAfterFirstUnlock` | 2 / 4 | /documentation/security/secitemadd(_:_:) | `KeychainStore` | No access group (sideloaded builds). |
| `URL.bookmarkData(options: .minimalBookmark, …)`, `URL(resolvingBookmarkData:options:relativeTo:bookmarkDataIsStale:)` | 4 | /documentation/foundation/url/bookmarkdata(options:includingresourcevaluesforkeys:relativeto:) | Diagnostics | iOS has no `.withSecurityScope`; pattern from "Providing access to directories" (/documentation/uikit/providing-access-to-directories). |
| `URL.startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()` | 8 | /documentation/foundation/url/startaccessingsecurityscopedresource() | Diagnostics | |
| `UserDefaults` | 2 | /documentation/foundation/userdefaults | Diagnostics | Bookmark storage for the diagnostics check only. |

## Device, intelligence
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `UIWindowScene.screen`, `UIScreen.maximumFramesPerSecond` | 13 / 10.3 | /documentation/uikit/uiscreen/maximumframespersecond | Diagnostics | 120 on ProMotion with `CADisableMinimumFrameDurationOnPhone`. |
| Info.plist `CADisableMinimumFrameDurationOnPhone` | 15 | /documentation/quartzcore/optimizing-promotion-refresh-rates-for-iphone-13-pro-and-ipad-pro | project.yml | Unlocks >60 Hz for custom animations. |
| `SystemLanguageModel.default.availability` (`.available`, `.unavailable(.deviceNotEligible / .appleIntelligenceNotEnabled / .modelNotReady)`) | 26.0 | /documentation/foundationmodels/systemlanguagemodel/availability-swift.enum | Diagnostics | Runtime-gated; UI text never names the vendor. |
| `UIDevice.current.systemVersion` | 2 | /documentation/uikit/uidevice/systemversion | Diagnostics | |

## Info.plist keys (project.yml)
| Key | Docs | Notes |
|---|---|---|
| `CFBundleURLTypes` (`pixlaudio`) | /documentation/bundleresources/information-property-list/cfbundleurltypes | Spotify redirect `pixlaudio://spotify-callback`. |
| `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace` | /documentation/bundleresources/information-property-list/uifilesharingenabled | Documents folder in Files. |
| `CFBundleDocumentTypes`, `UTImportedTypeDeclarations`, `UTExportedTypeDeclarations` | /documentation/uniformtypeidentifiers/defining-file-and-data-types-for-your-app | .lrc, .ttml, .m3u/.m3u8, .pxpl (exported). Audio types were dropped with the local library. |
| `NSLocalNetworkUsageDescription` | /documentation/bundleresources/information-property-list/nslocalnetworkusagedescription | Ollama on the LAN; Listen Party (phones on the same Wi-Fi). |
| `NSAppTransportSecurity.NSAllowsArbitraryLoads` | /documentation/bundleresources/information-property-list/nsapptransportsecurity | **Deviation:** `NSAllowsLocalNetworking` omitted — when present, iOS ignores `NSAllowsArbitraryLoads`, which would block user-typed HTTP AI endpoints. |
| `UILaunchScreen`, `UIApplicationSceneManifest` | /documentation/bundleresources/information-property-list/uilaunchscreen | Launch image and colour since 2026-10-07 (› Logo and launch screen). |

## Foundation and the standard library in PixlCore (Windows + macOS)
PixlCore must build on swift-corelibs-foundation, so it sticks to these. Swift Testing is listed under Testing.
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `exp`, `log`, `sin`, `cos`, `acos`, `pow`, `cbrt` (C math re-exported by Foundation) | 2 | /documentation/foundation (Darwin libm) | `PixlFoundation` springs, Bézier, decay | Windows uses the UCRT libm; the Compose reference vectors are bit-identical on Windows (720/720 springs, 2508/2508 Bézier samples). |
| `Date().timeIntervalSince1970` | 2 | /documentation/foundation/date/timeintervalsince1970 | `currentTimeMillis()` (PixlModel) | Kotlin `System.currentTimeMillis()` defaults. |
| `JSONEncoder` / `JSONDecoder` (`Codable`) | 7 | /documentation/foundation/jsondecoder | PixlModel Codable conformances, `PreferencesModule.customPresets/pinnedPresets` (PixlBackup: kotlinx-encoded EQ presets into `EqualizerPreset`), tests | Not used for the Android wire format (key order and escaping are not guaranteed): `JSONWriter`/`JSONParser` in PixlFoundation do that. |
| `Bundle.module`, `Bundle.url(forResource:withExtension:subdirectory:)`, `String(contentsOf:encoding:)` | 2 | /documentation/foundation/bundle/url(forresource:withextension:subdirectory:) | PixlCore test fixtures | Verified on Windows (stage 2a). |
| `Unicode.Scalar.Properties.generalCategory`, `Character` (extended grapheme clusters) | — (stdlib) | /documentation/swift/unicode/scalar/properties-swift.struct/generalcategory | `TextScripts`, `TextSegmentation` | The stdlib has no Script or Bidi_Class property: those ranges are tabulated in `TextScripts`. |
| `cbrt`, `pow`, `log` (C math via Foundation) | 2 | (Darwin libm) | `PaletteExtractor` (Oklab), recommendation scores (PixlLibrary) | Recommendation scores are bit-identical to the JVM on Windows (stage 3a). |
| `cos`, `sin`, `pow`, `log`, `log10`, `exp`, `tanh` (C math via Foundation) | 2 | (Darwin libm) | `TransitionEnvelope` (S-curve), `ReplayGain.gainDbToVolume`, `BiquadDesigner`, `EqualizerResponse`, `SoftLimiter`, `Fft` twiddles (PixlAudioCore); `ReplayGainTags.gainDbToVolume` (PixlTags) | FFT, envelope and ReplayGain vectors are bit-identical to the JVM on Windows (UCRT libm) and macOS arm64; tests allow 2 ulps where `cos`/`pow` feed the result. PixlTags' `gainDbToVolume` is bit-identical for all 494 vectors. |
| `Unicode.Scalar.Properties`: `isAlphabetic`, `isLowercase`, `isUppercase`, `isCased`, `isCaseIgnorable`, `lowercaseMapping`, `uppercaseMapping`, `titlecaseMapping`, `numericValue` | — (stdlib) | /documentation/swift/unicode/scalar/properties-swift.struct | PixlLyrics `ParseKit`, romanisers, `capitalizeFirstLetter`; PixlLibrary `KotlinText`, `SearchIndex.queryTokens` | Java `Character.getType`/`isLetterOrDigit`/`isLowerCase`/`titlecase`/`Character.digit`/`toUpperCase`/`toLowerCase`, Kotlin `lowercase()` with Java's Final_Sigma rule, `equals(ignoreCase)`, regex UNICODE_CASE folding, Java `\p{L}\p{N}`. |
| `String.decomposedStringWithCanonicalMapping` (NFD) | 2 | /documentation/foundation/nsstring/decomposedstringwithcanonicalmapping | `LrcLibMatching.normalizeForMatch` | Java `Normalizer.normalize(…, NFD)`. Hangul syllables decompose to conjoining jamo, as on Android. |
| `String.decomposedStringWithCompatibilityMapping` (NFKD) | 2 | /documentation/foundation/nsstring/decomposedstringwithcompatibilitymapping | `CatalogText.normalized` (AMLL/NetEase matching), `TrackMatcher.normalize` (PixlNet) | Java `Normalizer.normalize(…, NFKD)`. |
| `String.precomposedStringWithCanonicalMapping` / `precomposedStringWithCompatibilityMapping` | 2 | /documentation/foundation/nsstring/precomposedstringwithcanonicalmapping | `KotlinText.nfc` / `nfkc` (metadata repair, recommendation keys) | Java `Normalizer` NFC/NFKC; ASCII strings skip the call. |
| `String.replacingOccurrences(of:with:)` | 2 | /documentation/foundation/nsstring/replacingoccurrences(of:with:) | `ParseKit.parseDouble`, `JavaNumbers.parseDouble`, `JavaNumberText.format` (ASCII literal tidy-up only); PixlNet parsing helpers and AI response cleaner | Not used on user text in PixlLyrics/PixlTags/PixlBackup (it compares by canonical equivalence). |
| `String(decoding:as:)` (`UTF8`, `UTF16`) | — (stdlib) | /documentation/swift/string/init(decoding:as:) | `TagText` (ID3v2/Vorbis/MP4 text, PixlTags), `ContentSanitizer.sanitizeString` (PixlBackup) | Replacement-character decoding like TagLib's lenient `String` constructors (results cut at the first NUL like TagLib); rebuilds strings after Kotlin-style UTF-16 truncation. |
| `String(validating:as:)` (`UTF8`, `UTF16`) | 18 (Swift 6.0 stdlib) | /documentation/swift/string/init(validating:as:) | `LyricsImportSecurity.decodeText` | Strict decoding (malformed input → nil), like Java's `CharsetDecoder` with `REPORT`. |
| `String.withUTF8(_:)`, `Hasher.combine(bytes:)`, `memcmp` | — (stdlib / C library) | /documentation/swift/string/withutf8(_:) | `KotlinKey`, `KotlinText.equals` | Code-unit string equality/hashing (Kotlin semantics) without per-byte overhead. |
| `Float(_: String)` (`LosslessStringConvertible`), `Float.description`, `Double.description` | — (stdlib) | /documentation/swift/float/init(_:)-5wmm8 | `LyricsSyncDraftCodec`; `KotlinText.toFloatOrNull` (ReplayGain tags, PixlAudioCore + PixlTags); `KotlinText.formatFixed` (PixlTags); `JavaNumberText` (PixlBackup) | Decimal parsing for kotlinx `decodeFloat` (Java `parseFloat` subset) and Kotlin `toFloatOrNull` (correctly rounded; out-of-range literals fall back to `Double` → ±∞/±0 like Java). **Hex literals need a lower-case `0x…p…`: on Windows "0X1P-2" reads as 0**, so literals are lower-cased first. `description` gives the shortest round-trip digits, laid out like Java's `Float/Double.toString` and Java's `%.2f` (`FormattedFloatingDecimal` half-up on the shortest digits). |
| `SIMD4<Float>` | — (stdlib) | /documentation/swift/simd4 | `LyricsBackgroundGrade`, `LyricsBackgroundMotion.shaderUniforms` | CPU reference of the lyrics background shader's float4 maths and uniforms. |
| `Synchronization.Mutex` (`withLock`) | 18 (Swift 6 stdlib; also on Windows) | /documentation/synchronization/mutex | `LyricsSprings.normal(gapMs:)`; `Fft` Bluestein plan cache (PixlAudioCore) | Guards the process-wide normal-spring cache, which mirrors Android's `normalCache`. Not on a per-frame path except a line change. |
| `Task.yield()` | — (Swift concurrency) | /documentation/swift/task/yield() | `QueueUtils` async shuffle | Cooperative yield every 512 steps (Kotlin `yield()`). |
| `TimeZone(identifier:)`, `TimeZone.secondsFromGMT(for:)` | 2 | /documentation/foundation/timezone/secondsfromgmt(for:) | `ZoneClock` (stats day boundaries) | Only offsets are read; java.time's gap/overlap rules for `atStartOfDay` are implemented on top. IANA zones incl. historical rules (São Paulo 2018, Lord Howe, Chatham) match java.time on Windows. |
| `UUID().uuidString` | 6 | /documentation/foundation/uuid/uuidstring | `LyricsSyncDraftStore` temp file names | |
| `Data(contentsOf:)`, `Data.write(to:)` | 7 | /documentation/foundation/data/init(contentsof:options:) | `LyricsSyncDraftStore`, tests | |
| `URL.appendingPathComponent(_:isDirectory:)`, `URL.lastPathComponent` | 2 | /documentation/foundation/url/appendingpathcomponent(_:isdirectory:) | `LyricsSyncDraftStore` | |
| `FileManager.fileExists(atPath:isDirectory:)` (`ObjCBool`) | 2 | /documentation/foundation/filemanager/fileexists(atpath:isdirectory:) | `LyricsSyncDraftStore` | Paths from `URL.path`; works on Windows. |
| `FileManager.isReadableFile(atPath:)` | 2 | /documentation/foundation/filemanager/isreadablefile(atpath:) | `LyricsImportSecurity.validateLocalLyricsFile(at:)` | |
| `FileManager.attributesOfItem(atPath:)`, `FileAttributeKey.size`, `.modificationDate` | 2 | /documentation/foundation/filemanager/attributesofitem(atpath:) | `LyricsImportSecurity.validateLocalLyricsFile(at:)`, `LyricsSyncDraftStore` | `.size` read as `NSNumber` (both Foundations box it). |
| `FileManager.createDirectory(at:withIntermediateDirectories:attributes:)` | 5 | /documentation/foundation/filemanager/createdirectory(at:withintermediatedirectories:attributes:) | `LyricsSyncDraftStore.save` | |
| `FileManager.createFile(atPath:contents:attributes:)` | 2 | /documentation/foundation/filemanager/createfile(atpath:contents:attributes:) | `LyricsSyncDraftStore.save` | Creates the `draft-<uuid>.tmp` file. |
| `FileManager.contentsOfDirectory(atPath:)` | 2 | /documentation/foundation/filemanager/contentsofdirectory(atpath:) | `LyricsSyncDraftStore.pruneOlderThan` | |
| `FileManager.moveItem(at:to:)`, `removeItem(at:)` | 4 | /documentation/foundation/filemanager/moveitem(at:to:) | `LyricsSyncDraftStore` | |
| `FileManager.replaceItemAt(_:withItemAt:backupItemName:options:)` | 4 | /documentation/foundation/filemanager/replaceitemat(_:withitemat:backupitemname:options:) | `LyricsSyncDraftStore.replace` | Atomic replace of the draft. **Not implemented in swift-corelibs-foundation on Windows (traps)** — `#if os(Windows)` uses remove + move there (tests only). |
| `FileManager.setAttributes(_:ofItemAtPath:)`, `FileManager.temporaryDirectory` | 2 / 10 | /documentation/foundation/filemanager/setattributes(_:ofitematpath:) | tests | Back-dates a draft for the prune test; per-test temp folders (both work on Windows). |
| `FileHandle(forReadingFrom:)`, `read(upToCount:)`, `close()` | 13.4 | /documentation/foundation/filehandle/read(uptocount:) | `LyricsImportSecurity.validateLocalLyricsFile(at:)` | Reads at most the size cap + 1 byte. |
| `FileHandle(forWritingTo:)`, `write(contentsOf:)`, `synchronize()` | 4 / 13.4 / 13 | /documentation/foundation/filehandle/write(contentsof:) | `LyricsSyncDraftStore.save` | Throwing variants; `synchronize()` is the fsync Android does before the rename. |
| `XMLParser(data:)`, `shouldProcessNamespaces`, `XMLParserDelegate` | 2 | /documentation/foundation/xmlparser | `LyricsExportTests` (`XMLTree`), **tests only** | `import FoundationXML` under `#if canImport(FoundationXML)` (Windows/Linux). Namespaced attribute keys are looked up by qualified name with a local-name fallback. |
| `Unicode.Scalar.Properties.generalCategory` (`.spaceSeparator`, `.lineSeparator`, `.paragraphSeparator`) | — (stdlib) | /documentation/swift/unicode/scalar/properties-swift.struct/generalcategory | `KotlinText.isWhitespace` (Kotlin `trim()`, PixlAudioCore) | |
| `Array.withUnsafeMutableBufferPointer`, `UnsafeMutablePointer<Float>` | — (stdlib) | /documentation/swift/array/withunsafemutablebufferpointer(_:) | `BiquadCascade`, `Fft.Workspace`, per-buffer processors (PixlAudioCore) | Per-buffer functions take caller buffers and never allocate (uniquely owned storage). |
| `withUnsafeTemporaryAllocation(of:capacity:_:)` | — (Swift 5.6 stdlib) | /documentation/swift/withunsafetemporaryallocation(of:capacity:_:) | `SHA256` message schedule (PixlBackup) | Stack scratch space for the 64-word schedule (no heap allocation per block). |
| `CancellationError`, `withCheckedThrowingContinuation(_:)`, `withTaskCancellationHandler(operation:onCancel:)`, `withThrowingTaskGroup`, `withTaskGroup`, `Task.sleep(nanoseconds:)`, `Task.checkCancellation()` | 13 | /documentation/swift/withcheckedthrowingcontinuation(isolation:function:_:) | `CtcAlignmentCore.align(checkCancelled:)` callers (PixlAudioCore); `URLSessionHTTPClient`, `withTimeout(seconds:_:)`, `LrcLibClient.runStrategiesFast`, retries (PixlNet) | Kotlin `withTimeoutOrNull`, `suspendCancellableCoroutine`, `CancellationException` and the "first non-empty batch wins" channel race. The app passes `{ try Task.checkCancellation() }` to the CTC aligner. |
| `URLSession.dataTask(with:completionHandler:)`, `URLRequest` (`httpMethod`, `addValue(_:forHTTPHeaderField:)`, `httpBody`, `timeoutInterval`), `HTTPURLResponse.statusCode`/`allHeaderFields`, `URLSessionTask.cancel()` | 7 | /documentation/foundation/urlsession/datatask(with:completionhandler:) | `URLSessionHTTPClient` (PixlNet) | Imported via `#if canImport(FoundationNetworking)` off Apple platforms. Completion-handler API (not `data(for:)`) so it builds on corelibs too; cancellation bridged with `withTaskCancellationHandler`. The app may use it directly or inject its own `HTTPClient`. Tests never touch the network. |
| `NSRegularExpression(pattern:options:)`, `firstMatch(in:options:range:)`, `NSTextCheckingResult.range(at:)`, `NSRegularExpression.escapedPattern(for:)`, `NSString.substring(with:)` | 4 | /documentation/foundation/nsregularexpression | `SignatureCipher` (base.js extraction, PixlNet) | Android's patterns used verbatim (ICU and java.util.regex agree on them for ASCII JavaScript; golden vectors pass). UTF-16 ranges, like Kotlin indices. |
| `NSLock` | 2 | /documentation/foundation/nslock | `URLSessionHTTPClient` task box (PixlNet) | Only in synchronous helpers (Swift 6 forbids `lock()` in async contexts). |
| `String.trimmingCharacters(in:)`, `CharacterSet(charactersIn:)`, `String.components(separatedBy:)`, `String.range(of:options:)` | 2 | /documentation/foundation/nsstring/trimmingcharacters(in:) | org.json number coercion, parsing helpers, AI response cleaner (PixlNet) | |
| `Data(base64Encoded:)`, `Data.base64EncodedString()` | 7 | /documentation/foundation/data/init(base64encoded:options:) | `VorbisComment` (`METADATA_BLOCK_PICTURE`, `COVERART`), `FLACPicture.vorbisPictureBlock` (PixlTags); PixlBackup tests (inflate fixtures) | Android's `Base64.NO_WRAP` = no options. PixlBackup's sources use their own `BackupBase64` (follows `android.util.Base64`). |
| `String.data(using:)` | 2 | /documentation/foundation/nsstring/data(using:) | `PreferencesModule` (UTF-8 for `JSONDecoder`, PixlBackup) | |
| `ProcessInfo.processInfo.environment` | 2 | /documentation/foundation/processinfo/environment | `InteropDumpTests` (PixlTags, **tests only**) | Enables the dev-only interop dump. |
| `String(format:)`, `NSString.deletingPathExtension`/`.pathExtension`, `String.range(of:)`/`replacingCharacters(in:with:)`, `Date.timeIntervalSince(_:)` | 2 | /documentation/foundation/nsstring/init(format:_:) | **tests only** (PixlTags hex dumps; PixlBackup fixture names, clock masking, inflate timing bound) | |

Deliberately **not** used in PixlCore sources:
- FoundationXML `XMLParser` (libxml2 on Windows, a different engine on Apple platforms, and neither rejects a DOCTYPE
  the way the Android configuration does): PixlLyrics has its own strict XML reader (`LyricsXML.swift`).
- Swift `Regex` / `NSRegularExpression` (ICU/JDK regex semantics differ in places): every pattern is hand-written in
  `ParseKit`, the parsers, `ArtistParsing`, `LyricsSheetLogic`, PixlTags' `KotlinText` (the two ReplayGain regexes)
  and PixlNet's `NetText` (java.util.regex ASCII classes), with the Java/device semantics documented there.
  **One exception:** PixlNet's `SignatureCipher` runs Android's base.js patterns through `NSRegularExpression`
  (see the table).
- CryptoKit: tap-sync draft file names and SAPISIDHASH use a plain-Swift SHA-1 (internal), not a security primitive.
  SHA-256 is injected by the app where it matters (PixlNet `SHA256Function` for PKCE, synthetic YouTube ids and AI
  cache keys, plus `randomBytes`); PixlBackup has a pure-Swift SHA-256 (`Archive/Checksums.swift`, NIST vectors) for
  module checksums, replaceable through `SHA256Hasher` (`BackupManager(hasher:)`, `BackupReader(hasher:)`,
  `BackupWriter.write(hasher:)`).
- **zlib / the Compression framework** (the architecture first planned to inject inflate from the app): Swift on
  Windows has neither, so PixlBackup has its own RFC 1951 inflater (`Archive/Inflate.swift`, checked against 44 JDK
  `Deflater` streams) and writes stored ZIP/gzip entries; PixlTags keeps compressed ID3v2 frames opaque. The app can
  keep using the inflater on iOS (backups are small JSON).
- `JSONSerialization` / `JSONEncoder` for Android wire formats: Gson's field order, escaping and number printing are
  reproduced by `GsonWriter`/`JavaNumberText` (PixlBackup), org.json's by `OrgJSONWriter` (PixlNet).
- `replacingOccurrences`/`components(separatedBy:)` on user text in PixlTags (canonical-equivalence matching differs
  from Kotlin's per-char replace).

For the app (stage 9, done — see "Stage 9" below): the lyrics engine's intended driver is a `CADisplayLink`
(/documentation/quartzcore/cadisplaylink) calling `LyricsEngine.step(frameNanos:positionMs:offsetMs:)`, pushing
`changedRows` into per-row observable state, then `clearChanges()` and pausing the link while `needsFrame` is false.
`rowBlurSigma` is meant for SwiftUI `View.blur(radius:opaque:)` (radius treated as σ in points; calibrate against
Android screenshots on device). Neither is in the ledger yet: add them when stage 9 first uses them.

For the app (playback stage 5, EQ screen 7d), from PixlAudioCore (stage 3b):
- `BiquadCoefficients.vDSPOrder` is `[b0, b1, b2, a1, a2]` normalised by a0 (ledgered in "Stage 5": the Float setup
  is `vDSP_biquadm_CreateSetup`, and multichannel coefficients are transposed per coefficient).
- `CrossfadeRamp.apply` / `ReplayGainStage.process` / `EqualizerProcessor.process` / `MidSideVocal.process` operate in
  place on interleaved (or planar) Float buffers from a processing tap; state structs must be uniquely owned by the tap
  context so array storage is never copied on the render thread.

For the app (stages 11–13), from PixlNet (stage 3c): SHA-256 and random bytes are injected (`SHA256Function`,
`randomBytes`); JavaScript (signature/`n` functions) runs through `JavaScriptEvaluating` (JavaScriptCore `JSContext` in
stage 11). PixlNet deviations from Android:
- Gson/kotlinx DTO decoding is lenient: a field of the wrong JSON type reads as absent instead of failing the whole
  response (Spotify, Google OAuth, AI responses). Gemini/OpenAI responses whose required fields are missing are still
  treated as failures, with the same error classes.
- `HTTPResponse` has no reason phrase: provider errors use the standard HTTP/1.1 phrase (`HTTPReason`) as OkHttp's
  `response.message` fallback.
- LRCLIB User-Agent is `PixlAudio/1.0 (iOS; Music Player)` (Android's OkHttp interceptor sent
  `PixelPlayer/1.0 (Android; Music Player)` to every non-YouTube host); AMLL/NetEase send `LyricsHTTP.userAgent`.
- Spotify redirect is `pixlaudio://spotify-callback` (`SpotifyAuth.redirectURI`); Android's is kept as
  `androidRedirectURI`. `SpotifyTrackRecord.toSong()` ids use the iOS `sp:` prefix.
- Formats: `AudioFormatPolicy.iOS` (default for `ChainedYouTubeStreamResolver`) only picks AAC/MP4 (141/140/139) then
  itag 18; Piped picks AAC audio streams by default (`aacOnly`). Android's `pickBestAudio` is kept as `.android`.
- `InnerTubeRequests.nextBody`/`browseBody` are Swift-only builders (Android never called `next`/`browse`).
- The Spotify session keeps a rotated refresh token in memory when persisting it fails (and reports the failure), so the
  next refresh in the same process still uses the newest token.
- User-facing diagnostic strings keep Android's wording (some Spanish, e.g. "respondió HTTP 400", "Refresco de token
  fallido"); the UI stages decide what to show.

For the app (stage 6), from PixlTags (stage 3d): MP4/M4A tag write-back goes through AVFoundation
(`AVAssetExportSession` passthrough with `metadata`). Stage 6 reads tags with PixlTags first (over the file's tag
region only) and uses `AVURLAsset` for duration, format and formats PixlTags can't read — see the Stage 6 section.

## Stage 4 — design system, shell, persistence, artwork
Proven on the `xcode-27` lane by the stage-4 build (fallback lane: its next weekly run).

### Liquid Glass and SwiftUI
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.glassEffect(_:in:)` | 26.0 | /documentation/swiftui/view/glasseffect(_:in:) | `pixlGlass`, every design-system component | Default shape is a capsule; we always pass the shape. |
| `Glass` `.regular`, `.tint(_:)` (`Color?`), `.interactive(_:)` | 26.0 | /documentation/swiftui/glass | `GlassStyle.swift` | Tint = the PixlAudio role Android filled with (`GlassTint` strengths). |
| `GlassEffectContainer(spacing:content:)` | 26.0 | /documentation/swiftui/glasseffectcontainer | `GlassPillRow`, Home quick actions, Library action row | Spacing below the visual gap so capsules never blend at rest. |
| `View.glassEffectID(_:in:)` (`(some Hashable & Sendable)?`) | 26.0 | /documentation/swiftui/view/glasseffectid(_:in:) | `GlassPillRow` | One shared id for the selected capsule → its tinted glass morphs to the new selection. The id enum is `nonisolated` (Sendable under default MainActor isolation). |
| `@Namespace`, `View.matchedGeometryEffect(id:in:properties:anchor:isSource:)` | 14 | /documentation/swiftui/view/matchedgeometryeffect(id:in:properties:anchor:issource:) | (formerly `GlassNavBar`) | The iOS-style tab bar (2026-10-01) moves one pill with `offset` instead. |
| `UnevenRoundedRectangle(topLeadingRadius:bottomLeadingRadius:bottomTrailingRadius:topTrailingRadius:style:)` | 16 | /documentation/swiftui/unevenroundedrectangle | `MiniPlayerBar`, player sheet morph | Per-corner radii of the mini player card while it morphs into the full player. |
| `RoundedRectangle(cornerRadius:style: .continuous)`, `Capsule`, `Circle`, `contentShape(_:)` | 13 | /documentation/swiftui/roundedrectangle | components | |
| `@Entry` (custom `EnvironmentValues`), `View.environment(_:_:)` (key path) | 13 (macro back-deploys; Xcode 16+) | /documentation/swiftui/entry() | `\.appTheme`, `\.playerTheme` | Change only on song / scheme change. |
| `View.safeAreaInset(edge:alignment:spacing:content:)` | 15 | /documentation/swiftui/view/safeareainset(edge:alignment:spacing:content:)-6gwby | `RootView` | Mini player + bar float over content; scroll views inset automatically. |
| `View.sheet(item:onDismiss:content:)`, `View.fullScreenCover(item:onDismiss:content:)` | 14 | /documentation/swiftui/view/sheet(item:ondismiss:content:) | `RootView`; `LyricsView`, `EditSongSheet` (the sync editor's nested cover) | `AppSheet` / `AppCover` are `Identifiable`. The sync editor is a cover presented from *inside* the lyrics cover and Edit song (`LyricsSyncRequest`, id = song id), not a swap of the root cover (2026-10-07). |
| `View.sheet(isPresented:onDismiss:content:)` | 13 | /documentation/swiftui/view/sheet(ispresented:ondismiss:content:) | `LyricsView` More sheet | `onDismiss` opens the sync editor once the More sheet has gone (the row only records the request), so two presentations never race. Apple documents it only as "the closure to execute when dismissing the sheet"; `LyricsSyncEntryTests` checks the path on the simulator. |
| `presentationDetents(_:)`, `presentationDragIndicator(_:)` | 16 | /documentation/swiftui/view/presentationdetents(_:) | `.pixlSheet()` | The system sheet keeps its glass background. |
| `View.sensoryFeedback(_:trigger:)` (`.selection`, `.impact(weight:)`) | 17 | /documentation/swiftui/view/sensoryfeedback(_:trigger:) | bar, pill row, mini player | Android `TextHandleMove` haptics. |
| `symbolEffect(.variableColor.iterative.reversing, isActive:)` | 17 | /documentation/swiftui/view/symboleffect(_:options:isactive:) | `PlayingIndicator` | System-driven: no per-frame view updates. |
| `View.scrollClipDisabled(_:)`, `scrollIndicators(_:)` | 17 / 16 | /documentation/swiftui/view/scrollclipdisabled(_:) | pill rows | Glass edges aren't clipped by the horizontal scroll view. |
| `toolbar(_:for:)` (`.hidden`, `.navigationBar`), `navigationBarTitleDisplayMode(_:)`, `ToolbarItem(placement: .cancellationAction / .confirmationAction)` | 16 / 14 | /documentation/swiftui/view/toolbar(_:for:) | tab roots, placeholders | Root screens draw PixlAudio's own headers. |
| `EnvironmentValues.dynamicTypeSize`, `DynamicTypeSize` | 15 | /documentation/swiftui/dynamictypesize | `PixlFontModifier` | sp-like scaling of PixlAudio's fixed sizes (cap 1.6×). |
| `Font.system(size:weight:)`, `tracking(_:)`, `lineSpacing(_:)`, `minimumScaleFactor(_:)` | 13–16 | /documentation/swiftui/font/system(size:weight:design:) | `Typography.swift`, headers | SF Pro only. |
| `Image(decorative:scale:orientation:)` (CGImage), `interpolation(_:)` | 13 | /documentation/swiftui/image/init(decorative:scale:orientation:) | `ArtworkView` | |
| `View.task(id:priority:_:)` | 15 | /documentation/swiftui/view/task(id:priority:_:) | `ArtworkView`, `RootView` theme update | Cancelled when the id changes. |
| `ButtonStyle` (`configuration.isPressed`) | 13 | /documentation/swiftui/buttonstyle | `PressScaleButtonStyle` | Press feedback for fills sitting on glass. |
| `accessibilityElement(children:)`, `accessibilityAddTraits(_:)`, `accessibilityHint(_:)` | 14 | /documentation/swiftui/view/accessibilityaddtraits(_:) | components | |

### SwiftData
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `VersionedSchema` (`versionIdentifier`, `models`), `Schema.Version`, `Schema(versionedSchema:)` | 17 | /documentation/swiftdata/versionedschema | `SchemaV1` | Store-only models, string ids. |
| `SchemaMigrationPlan` (`schemas`, `stages`), `MigrationStage` | 17 | /documentation/swiftdata/schemamigrationplan | `PixlMigrationPlan` | v1 to v2 (search history grew). |
| `@Model`, `@Attribute(.unique)` | 17 | /documentation/swiftdata/model() | `SchemaV1` | Models are `nonisolated` (SE-0449) so the model actor can use them under default MainActor isolation. |
| `#Index<T>(_:)` | 18 | /documentation/swiftdata/index(_:)-74ia2 | hot fields (title, albumId, playlistId, …) | |
| `ModelContainer(for:migrationPlan:configurations:)` | 17 | /documentation/swiftdata/modelcontainer | `PersistenceActor.makeContainer` | |
| `ModelConfiguration(_:schema:isStoredInMemoryOnly:allowsSave:groupContainer:cloudKitDatabase:)` | 17 | /documentation/swiftdata/modelconfiguration | same | `groupContainer: .none`, `cloudKitDatabase: .none` (free signing); in memory for UI tests. |
| `@ModelActor` / `ModelActor` (`modelContext`, `init(modelContainer:)`) | 17 | /documentation/swiftdata/modelactor() | `PersistenceActor` | All reads/writes off the main thread; hands out value types only. |
| `FetchDescriptor(predicate:sortBy:)`, `fetchLimit`, `#Predicate`, `SortDescriptor`, `ModelContext.fetch/insert/save`, `delete(model:where:includeSubclasses:)` | 17 | /documentation/swiftdata/fetchdescriptor | `PersistenceActor` | Saves every 500 inserts. |

### Images, colour, caches
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `CGImageSourceCreateWithURL` / `CreateWithData`, `CGImageSourceCreateThumbnailAtIndex` + `kCGImageSourceCreateThumbnailFromImageAlways`, `…WithTransform`, `kCGImageSourceShouldCacheImmediately`, `kCGImageSourceThumbnailMaxPixelSize` | 4 | /documentation/imageio/cgimagesourcecreatethumbnailatindex(_:_:_:) | `ArtworkPipeline` | Decode at display size, off the main thread. |
| `CGImageDestinationCreateWithURL`, `CGImageDestinationAddImage`, `CGImageDestinationFinalize`, `kCGImageDestinationLossyCompressionQuality` | 4 | /documentation/imageio/cgimagedestinationcreatewithurl(_:_:_:_:) | disk cache (JPEG thumbnails in Caches/Artwork) | |
| `CGContext(data:width:height:bitsPerComponent:bytesPerRow:space:bitmapInfo:)`, `draw(_:in:)`, `makeImage()`, `drawLinearGradient`, `drawRadialGradient`, `strokeEllipse(in:)`, `CGGradient(colorsSpace:colors:locations:)`, `CGColor(srgbRed:green:blue:alpha:)`, `CGColorSpace(name: CGColorSpace.sRGB)` | 2–13 | /documentation/coregraphics/cgcontext | `ArtworkPipeline.argbPixels`, `GeneratedArtwork` | RGBA8 premultiplied → ARGB for the ported seed selection. |
| `UTType.jpeg` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/jpeg | disk cache | |
| `SHA256.hash(data:)` (CryptoKit) | 13 | /documentation/cryptokit/sha256 | disk-cache file names | Not a security use. |
| `Synchronization.Mutex` (`withLock`) | 18 | /documentation/synchronization/mutex | `ArtworkPipeline.MemoryCache` | Synchronous memory-cache hits for a cell's first frame. |
| `URLSession.data(from:delegate:)` | 15 | /documentation/foundation/urlsession/data(from:delegate:) | remote artwork | |
| `PropertyListEncoder` (`outputFormat = .binary`) / `PropertyListDecoder` | 8 | /documentation/foundation/propertylistencoder | `SnapshotLoader` | Launch reads the binary-plist snapshot before SwiftData. |
| `UserDefaults(suiteName:)`, `removePersistentDomain(forName:)`, `object(forKey:)` | 7 | /documentation/foundation/userdefaults | `SettingsStore` | Android preference keys; isolated suite for UI tests. |
| `AsyncStream.makeStream(of:bufferingPolicy:)` | 17 (Swift 5.9) | /documentation/swift/asyncstream/makestream(of:bufferingpolicy:) | `DemoPlaybackEngine` | Engine → store events. |

## Stage 5 — playback engine
Signatures checked against developer.apple.com (the JSON behind each page) before use; proven by the stage-5 CI build.

### Audio session
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVAudioSession.setCategory(_:mode:policy:options:)`, `.playback`, `.default`, `RouteSharingPolicy.longFormAudio` | 11 | /documentation/avfaudio/avaudiosession/setcategory(_:mode:policy:options:) | `AudioSessionController.configure` | Falls back to `setCategory(_:mode:options:)` if long-form is refused. |
| `AVAudioSession.setActive(_:options:)`, `.notifyOthersOnDeactivation` | 6 | /documentation/avfaudio/avaudiosession/setactive(_:options:) | activate / deactivate | |
| `AVAudioSession.interruptionNotification`, `AVAudioSessionInterruptionTypeKey`, `AVAudioSessionInterruptionOptionKey`, `InterruptionType`, `InterruptionOptions.shouldResume` | 6 | /documentation/avfaudio/avaudiosession/interruptionnotification | interruptions → `AudioFocusResumeState` | Observed with `queue: .main` + `MainActor.assumeIsolated`; payload parsed in a `nonisolated` helper. |
| `AVAudioSession.routeChangeNotification`, `AVAudioSessionRouteChangeReasonKey`, `RouteChangeReason.oldDeviceUnavailable / .newDeviceAvailable` | 6 | /documentation/avfaudio/avaudiosession/routechangenotification | pause on unplug, optional resume | Android "becoming noisy" + `resume_on_headset_reconnect`. |
| `AVAudioSession.mediaServicesWereResetNotification` | 6 | /documentation/avfaudio/avaudiosession/mediaserviceswereresetnotification | `rebuildAfterMediaServicesReset` | New decks, taps and items; position and play state kept. |
| `AVAudioSession.sampleRate`, `currentRoute.outputs` (`portName`, `portType`) | 6 | /documentation/avfaudio/avaudiosession/currentroute | EQ design rate, route description | |

### Players, items, taps
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVQueuePlayer` `insert(_:after:)`, `canInsert(_:after:)`, `remove(_:)`, `removeAllItems()`, `advanceToNextItem()` | 4.1 | /documentation/avfoundation/avqueueplayer/insert(_:after:) | `Deck` | Each deck holds its current item (and `advanceToNextItem` for skips). **Not used for gapless joins**: with a processing tap on the items, AVQueuePlayer leaves ~0.45–0.5 s of silence between them (measured, `GaplessDiagnosticsTests`); see the hand-over row. |
| `AVPlayer` `playImmediately(atRate:)`, `defaultRate` (16), `rate`, `pause()`, `timeControlStatus`, `actionAtItemEnd`, `allowsExternalPlayback`, `automaticallyWaitsToMinimizeStalling`, `seek(to:toleranceBefore:toleranceAfter:)` | 6–16 | /documentation/avfoundation/avplayer/defaultrate | `Deck` | `allowsExternalPlayback = false` keeps the taps running on AirPlay. KVO on `currentItem` / `timeControlStatus` with `@Sendable` handlers hopping to the main queue. |
| `AVPlayerItem(asset:)`, `audioMix`, `audioTimePitchAlgorithm` + `.spectral`, `status`, `error`, `timebase`, `currentTime()`, `didPlayToEndTimeNotification`, `failedToPlayToEndTimeNotification` | 4–7 | /documentation/avfoundation/avplayeritem/audiotimepitchalgorithm | `DeckItemFactory`, `Deck` | Spectral = pitch-preserving rate for the sync editor (0.75 / 0.5). Seeks before `readyToPlay` are deferred. |
| `AVPlayerItem.forwardPlaybackEndTime` | 4.0 | [AVPlayerItem.forwardPlaybackEndTime](https://developer.apple.com/documentation/avfoundation/avplayeritem/forwardplaybackendtime) | `DeckItem` | Ends an overlong catalog rendition at the duration used by the scrubber, Now Playing and the queue. |
| `AVPlayer.preroll(atRate:) async -> Bool`, `setRate(_:time:atHostTime:)` (needs `automaticallyWaitsToMinimizeStalling = false`, else it raises), `CMClockGetHostTimeClock()`, `CMClockGetTime(_:)`, `CMTimeAdd(_:_:)` | 6 / 15 (async) | /documentation/avfoundation/avplayer/setrate(_:time:athosttime:) | `Deck.preroll` / `Deck.start`, `DualDeckEngine.fireHandOver` | **Gapless hand-over**: the next item is prerolled on the idle deck and started at the host time of the current item's last frame (`now + remaining / rate`); measured within 30 ms on the player clock. Stall waiting is restored when the deck is next loaded or the start is cancelled. preroll raises unless player and item are `readyToPlay` (checked first). |
| `CMTimebaseGetTime(_:)` | 6 | /documentation/coremedia/cmtimebasegettime(_:) | `DeckItem.positionSeconds` | Position read on demand, never observed. |
| `AVURLAsset(url:)`, `loadTracks(withMediaType:)` (async, 15), `load(.duration)` (15), `resourceLoader`, `AVAssetResourceLoader.setDelegate(_:queue:)` | 6–15 | /documentation/avfoundation/avasset/loadtracks(withmediatype:completionhandler:) | `DeckItemFactory`, `StreamingResourceLoaderRegistry` | The registry is stage 11's hook (custom schemes); no YouTube code here. |
| `AVMutableAudioMixInputParameters(track:)`, `audioTapProcessor`, `AVMutableAudioMix.inputParameters` | 4 / 6 | /documentation/avfoundation/avmutableaudiomixinputparameters/audiotapprocessor | `ProcessingTap.makeAudioMix` | One new tap per item. |
| `MTAudioProcessingTapCreate(_:_:_:_:)` (`tapOut: UnsafeMutablePointer<MTAudioProcessingTap?>`), `MTAudioProcessingTapCallbacks(version:clientInfo:init:finalize:prepare:unprepare:process:)`, `kMTAudioProcessingTapCallbacksVersion_0`, `kMTAudioProcessingTapCreationFlag_PreEffects`, `MTAudioProcessingTapGetStorage(_:)`, `MTAudioProcessingTapGetSourceAudio(_:_:_:_:_:_:)` (with `CMTimeRange` out) | 6 | /documentation/mediatoolbox/mtaudioprocessingtapcreate(_:_:_:_:) | `ProcessingTap`, `TapContext` | `import MediaToolbox` (added to the CI allow-list). Callbacks are closure literals in a `nonisolated` function (C function pointers); the context is `Unmanaged.passRetained` and released in `finalize`. Pre-effects, so the time range is the item's own media time. |
| `UnsafeMutableAudioBufferListPointer`, `AudioStreamBasicDescription`, `kAudioFormatLinearPCM`, `kAudioFormatFlagIsFloat`, `kAudioFormatFlagIsNonInterleaved` | 2 | /documentation/coreaudio/unsafemutableaudiobufferlistpointer | `TapContext` | Interleaved and planar float layouts both handled (strided channel views). |
| `vDSP_biquadm_CreateSetup` (double coefficients → **Float** setup; `CreateSetupD` is the double-precision setup for `vDSP_biquadmD`), `vDSP_biquadm`, `vDSP_biquadm_SetTargetsDouble`, `vDSP_biquadm_ResetState`, `vDSP_biquadm_DestroySetup` | 7–9 | /documentation/accelerate/vdsp_biquadm_createsetup | `TapContext` | **One single-channel setup per channel** (`__N = 1`), whose coefficient order is unambiguous: section → b0 b1 b2 a1 a2, i.e. PixlAudioCore's mono block as is. The first stage-5 CI run used one 2-channel setup with the order Apple's page documents (section → coefficient → channel) and the filters blew up (identity sections turned into 1 + z⁻¹ on one channel and silence on the other — the behaviour of section → channel → coefficient), so the multichannel layout is avoided. Swift types: `X: UnsafeMutablePointer<UnsafePointer<Float>>`, `Y: UnsafeMutablePointer<UnsafeMutablePointer<Float>>`; in place, stride = channels for interleaved audio. `SetTargetsDouble` (rate 0.25 per call, threshold 1e-6) glides to new EQ settings without clicks and does not allocate. `ProcessingTapTests.testPerChannelBiquadmMatchesTheReferenceCascade` pins this against `BiquadCascade`. Corrects the stage-3b note that named `CreateSetupD`. |
| `kMTAudioProcessingTapFlag_EndOfStream` (`MTAudioProcessingTapFlags`) | 6 | /documentation/mediatoolbox/kmtaudioprocessingtapflag_endofstream | `ProcessingTap` process callback | The player keeps pulling silent buffers after an item's last frame; the meters count only frames inside the item's duration (or, without one, not flagged end-of-stream). |
| `AVPlayer.seek(to:toleranceBefore:toleranceAfter:completionHandler:)` (`@Sendable (Bool) -> Void`) | 5 | /documentation/avfoundation/avplayer/seek(to:tolerancebefore:toleranceafter:completionhandler:) | `Deck.seek` | Position reports the seek target until the completion (generation-checked, hopped to the main queue): a paused item's timebase only moves once the seek lands. |
| `Synchronization.Atomic` (`load(ordering:)`, `store(_:ordering:)`, `wrappingAdd(_:ordering:)`), `Mutex` | 18 | /documentation/synchronization/atomic | `TapParameters` | Render-thread reads are atomics or slots of preallocated rings published with release/acquire. |
| `Atomic.exchange(_:ordering:)` with `.acquiringAndReleasing` | 18 (Swift 6 standard library) | https://developer.apple.com/documentation/synchronization/atomic/exchange(_:ordering:)-ycta | `TapEqualizerCoefficients` | Transfers a preallocated coefficient block between the settings writer and each tap at a render buffer boundary. |
| `AVAudioBuffer.mutableAudioBufferList`, `AVAudioFormat(standardFormatWithSampleRate:channels:)` | 8 | https://developer.apple.com/documentation/avfaudio/avaudiobuffer/mutableaudiobufferlist and https://developer.apple.com/documentation/avfaudio/avaudioformat/init(standardformatwithsamplerate:channels:) | `ProcessingTapTests` | Exercises live EQ edits against prepared 44.1 and 48 kHz buffers. |
| `mach_absolute_time()`, `mach_timebase_info(_:)` | 2 | /documentation/kernel/1462446-mach_absolute_time | tap meter log, gapless test | |
| `AVAssetReader(asset:)`, `AVAssetReaderAudioMixOutput(audioTracks:audioSettings:)`, `audioMix`, `copyNextSampleBuffer()`, `CMSampleBufferGetDataBuffer`, `CMBlockBufferCopyDataBytes` | 4.1 | /documentation/avfoundation/avassetreaderaudiomixoutput/audiomix | AppTests (`TapOfflineRenderer`) | The tap also runs offline on the reader's audio mix: the tests measure the DSP chain without an audio device. |

### Now Playing and routes
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `MPNowPlayingInfoCenter.default().nowPlayingInfo` with `MPMediaItemPropertyTitle/Artist/AlbumTitle/AlbumArtist/Genre/PlaybackDuration/Artwork`, `MPNowPlayingInfoPropertyElapsedPlaybackTime/PlaybackRate/DefaultPlaybackRate/MediaType/PlaybackQueueIndex/PlaybackQueueCount/ExternalContentIdentifier` | 3–10 | /documentation/mediaplayer/mpnowplayinginfocenter | `NowPlayingController.update` | Published on changes only; the system extrapolates elapsed time from the rate. |
| `MPMediaItemArtwork(boundsSize:requestHandler:)` | 10 | /documentation/mediaplayer/mpmediaitemartwork/init(boundssize:requesthandler:) | `NowPlayingController.makeArtwork` | Built in a `nonisolated` function: the handler runs on a system queue. |
| `MPRemoteCommandCenter.shared()` play / pause / togglePlayPause / nextTrack / previousTrack / changePlaybackPosition (`MPChangePlaybackPositionCommandEvent.positionTime`) / changeShuffleMode (`shuffleType`, `currentShuffleType`) / changeRepeatMode (`repeatType`, `currentRepeatType`) / like (`MPFeedbackCommand.isActive`, `localizedTitle`); `addTarget(handler:)`, `removeTarget(_:)`, `isEnabled` | 7.1–8 | /documentation/mediaplayer/mpremotecommandcenter | `NowPlayingController.install` | `@Sendable` handlers extract the event's values, then `MainActor.assumeIsolated` (handlers arrive on the main queue, as in `DiagnosticsModel`). Like toggles the playing song's favourite through `LibraryEditor` (wired in `AppEnvironment`, 2026-10-07); `isActive` follows favourite edits made anywhere via `NowPlayingController.followFavorites` (`withObservationTracking` on `LibraryStore.revision`). Where the system shows Like (Lock Screen menu, CarPlay, the watch) is up to iOS. |
| `AVRoutePickerView` (`prioritizesVideoDevices`, `activeTintColor`, `tintColor`) | 11 / 13 | /documentation/avkit/avroutepickerview | `AirPlayRoutePicker` (stage 8 places it) | The cast-button equivalent. |
| `UIApplication.didEnterBackgroundNotification` / `willEnterForegroundNotification` / `willTerminateNotification` | 4 | /documentation/uikit/uiapplication/didenterbackgroundnotification | `PlaybackServices` | Snapshot save, sleep-timer clock check, final stats session. |
| `withObservationTracking(_:onChange:)` | 17 | /documentation/observation/withobservationtracking(_:onchange:) | `PlaybackServices.observeSettings` | Re-arms itself on the main actor after each change. |

### Stage 5 decisions
- **Gapless = host-clock hand-over, not an AVQueuePlayer pre-insert** (deviation from architecture §2): every item
  carries an `MTAudioProcessingTap`, and with a tap AVQueuePlayer drains the old item's queue before starting the next
  (~0.45–0.5 s of silence, measured on the player clock; 0 s without a tap). The engine prerolls the next item on the
  idle deck and starts it with `setRate(_:time:atHostTime:)` at the current item's last frame, 1 s ahead; if it is not
  ready in time, the item's end loads the next one (a short gap).
- **ReplayGain duplication** (PixlAudioCore `ReplayGain` vs PixlTags `ReplayGainTags`): playback uses PixlAudioCore's
  `ReplayGain.values(fromTags:)` fed with PixlTags' property map (`AudioTagReader.read(_:).properties.dictionary`),
  in `ReplayGainReader`. PixlTags reads every container; PixlAudioCore owns the maths (incl. the R128 Q7.8
  conversion PixlTags' Android-exact copy lacks). PixlTags' `ReplayGainTags.values(from:)` stays for the tag editor.
- ReplayGain is applied per item inside the tap (not as one shared player volume), so `ReplayGainVolumeController`'s
  volume bookkeeping is not used: the crossfade's incoming curve × the item's ReplayGain gain equals Android's
  `volIn × incomingTrackReplayGainVolume`. Boosts stay capped at unity (Android parity; `allowReplayGainBoost`).
- The crossfade countdown and the fade monitor only run while playing (no timers while paused).
## Stage 6 — library import
Signatures checked against Apple's documentation JSON (developer.apple.com/tutorials/data/documentation/…); proven on
CI by the stage-6 build. Paths are under https://developer.apple.com.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `FileHandle(forReadingFrom:)`, `read(upToCount:)`, `seek(toOffset:)`, `seekToEnd()`, `close()` | 4 / 13.4 | /documentation/foundation/filehandle/read(uptocount:) | `TagRegionReader` | Reads only the tag region (ID3v2, FLAC metadata blocks, MP4 `ftyp`+`moov`, WAV `id3 `, ID3v1). |
| `URL(resolvingBookmarkData:options:relativeTo:bookmarkDataIsStale:)` stale refresh, `bookmarkData(options: .minimalBookmark, …)`, `start/stopAccessingSecurityScopedResource()` | 4 / 8 | /documentation/foundation/url/bookmarkdata(options:includingresourcevaluesforkeys:relativeto:) | `DiagnosticsModel` | The Spotify-only build keeps no music-folder bookmarks; Diagnostics still round-trips one to check the capability. |
| `AVAudioFile(forWriting:settings:commonFormat:interleaved:)`, `AVAudioPCMBuffer`, `kAudioFormatMPEG4AAC` | 8 | /documentation/avfaudio/avaudiofile/init(forwriting:settings:commonformat:interleaved:) | AppTests (`TestAudioFiles`) | Generates an AAC `.m4a` at test time. |

## Stage 7a — Library, detail and playlist screens
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.containerRelativeFrame(_:)`, `scrollTargetLayout()`, `scrollTargetBehavior(.paging)`, `scrollPosition(id:anchor:)` | 17 | /documentation/swiftui/view/scrollposition(id:anchor:) | `LibraryView` pager | Android `HorizontalPager` of the tab pages; the selected tab and the page stay in sync through the bound id. |
| `ScrollViewReader` / `ScrollViewProxy.scrollTo(_:anchor:)` | 14 | /documentation/swiftui/scrollviewreader | tab row, pager, locate button, breadcrumbs | |
| `View.onScrollGeometryChange(for:of:action:)`, `ScrollGeometry` (`contentOffset`, `contentInsets`) | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | `trackingHeaderScroll` (detail headers) | Only the header reads the offset (`HeaderScrollState`), so scrolling never re-renders the list. |
| `View.onScrollVisibilityChange(threshold:_:)` | 18 | /documentation/swiftui/view/onscrollvisibilitychange(threshold:_:) | Songs page | Shows the locate button only while the current song is off screen (Android `LibraryActionRow`). |
| `View.refreshable(action:)` | 15 | /documentation/swiftui/view/refreshable(action:) | Library pages | Android pull-to-refresh → `LibraryStore.refresh()`. |
| `View.fileImporter(isPresented:allowedContentTypes:onCompletion:)`, `UTType.m3uPlaylist`, `.plainText`, `URL.startAccessingSecurityScopedResource()` | 14 | /documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:oncompletion:) | Library › Playlists › Import | M3U import (PixlLibrary `M3U.parse`). |
| `ShareLink(item:label:)`, `ShareLink(items:label:)` | 16 | /documentation/swiftui/sharelink | song options, multi-selection, playlist options | Share song files / export `.m3u` (temporary file). |
| `View.draggable(_:)`, `View.dropDestination(for:action:isTargeted:)` | 16 | /documentation/swiftui/view/dropdestination(for:action:istargeted:) | playlist custom order, tab reorder, playlist song reorder | Android `ReorderableItem` drag handles; the payload is the item id (`String` is `Transferable`). |
| `View.confirmationDialog(_:isPresented:titleVisibility:actions:)`, `alert(_:isPresented:actions:message:)` with a `TextField` | 15 / 16 | /documentation/swiftui/view/alert(_:ispresented:actions:message:)-8dvt8 | delete confirmations, merge / new playlist names | Android `AlertDialog`s. |
| `contentTransition(.numericText())`, `contentTransition(.symbolEffect(.replace))` | 16 / 17 | /documentation/swiftui/contenttransition | selection count, storage-filter icon | |
| `Color.mix(with:by:in:)` | 18 | /documentation/swiftui/color/mix(with:by:in:) | genre header | Android `lerp` of the header content colour. |
| `LazyVGrid`, `GridItem(.flexible / .adaptive)` | 14 | /documentation/swiftui/lazyvgrid | albums grid, quick-fill genres, editor colours/icons | Android `LazyVerticalGrid` / `FlowRow`. |
| `View.photosPicker(isPresented:selection:matching:)`, `PhotosPickerItem.loadTransferable(type:)` (PhotosUI) | 16 | /documentation/swiftui/view/photospicker(ispresented:selection:matching:preferreditemencoding:) | playlist editor cover | Android `GetContent()`; the data is copied to Application Support/PlaylistCovers. No photo-library permission is needed (out-of-process picker). |
| `Slider(value:in:step:)`, `ProgressView(value:)`, `Toggle` | 13–14 | /documentation/swiftui/slider | shape parameters, lyric-sync card, sort sheet toggles | System controls (Material `Slider` / `Switch` → native). |
| `View.scrollDismissesKeyboard(_:)`, `submitLabel(_:)`, `monospacedDigit()` | 16 / 15 / 15 | /documentation/swiftui/view/scrolldismisseskeyboard(_:) | song picker, editor | |
| `View.onLongPressGesture(minimumDuration:perform:)` | 13 | /documentation/swiftui/view/onlongpressgesture(minimumduration:maximumdistance:perform:onpressingchanged:) | song cards, album cards, playlist rows | Android long press → multi-selection. |

## Stage 7b — Home, Stats, mixes
Proven on the `xcode-27` lane by the stage-7b build.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.onScrollGeometryChange(for:of:action:)`, `ScrollGeometry` (`contentOffset`, `contentInsets`) | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | Home top-bar scrim, Stats collapsing header | The transform returns a `Bool` / a fraction rounded to 0.01, so the action fires only on real changes. |
| `View.visualEffect(_:)`, `VisualEffect.offset(x:y:)` / `.opacity(_:)`, `GeometryProxy.frame(in: .scrollView)` | 17 | /documentation/swiftui/view/visualeffect(_:) | Mix and Recently Played header parallax | Scroll-driven effect without state updates (no re-render while scrolling). |
| `Text.fontWidth(_:)` (`Font.Width.expanded`) | 16 | /documentation/swiftui/text/fontwidth(_:) | YOUR MIX / Recently Played titles | SF Pro's wide width for Android's wide variable-font titles. |
| `Text.lineLimit(_:reservesSpace:)` | 16 | /documentation/swiftui/view/linelimit(_:reservesspace:) | mix cards, shelf cards | Android's `minLines = maxLines = 2`. |
| `RadialGradient(colors:center:startRadius:endRadius:)`, `LinearGradient(stops:startPoint:endPoint:)` | 13 | /documentation/swiftui/radialgradient | greeting washes, scrims, YOUR MIX header | Content colour (Android's own gradients), never a glass substitute. |
| `TimelineView(.animation(minimumInterval:paused:))`, `Canvas` | 15 | /documentation/swiftui/timelineview | `HomeSineWaveLine` in the Beta / Changelog sheets | Only that small canvas redraws; paused with Reduce Motion. |
| `EnvironmentValues.accessibilityReduceMotion`, `EnvironmentValues.openURL` | 13 / 14 | /documentation/swiftui/environmentvalues/openurl | sheets | |
| `ProgressView(value:total:)`, `ProgressView().controlSize(.large)` | 14 / 15 | /documentation/swiftui/progressview | jobs sheet, loading states | Android `LoadingIndicator` / `LinearProgressIndicator`. |
| `View.refreshable(action:)` | 15 | /documentation/swiftui/view/refreshable(action:) | Stats | Android `PullToRefreshBox`. |
| Swift Charts `Chart`, `BarMark(x:yStart:yEnd:width:)`, `MarkDimension.fixed(_:)`, `ChartContent.cornerRadius(_:style:)`, `.foregroundStyle(_:)` | 16 | /documentation/charts/barmark | Stats timeline | One capsule track + one capsule value bar per segment, numeric x (`chartXScale(domain: -0.5...n-0.5)`) so labels laid out at `itemWidth + 10` line up exactly. |
| `chartXScale(domain:)`, `chartYScale(domain:)`, `chartXAxis(.hidden)`, `chartYAxis(.hidden)`, `chartLegend(.hidden)` | 16 | /documentation/swiftui/view/chartxscale(domain:type:) | Stats charts | Axes drawn as SwiftUI text, like Android. |
| `SectorMark(angle:innerRadius:outerRadius:angularInset:)`, `MarkDimension.ratio(_:)` / `.inset(_:)` | 17 | /documentation/charts/sectormark | Track concentration donut | 18 pt ring of rounded sectors (Android `drawArc` with round caps). |
| `DateFormatter.dateFormat(fromTemplate:options:locale:)` | 4 | /documentation/foundation/dateformatter/dateformat(fromtemplate:options:locale:) | `HomeLogic.uses24HourClock` | Android `DateFormat.is24HourFormat`. |
| `Layout` (`sizeThatFits(proposal:subviews:cache:)`, `placeSubviews(in:proposal:subviews:cache:)`), `LayoutSubview.sizeThatFits(_:)` / `.place(at:anchor:proposal:)`, `ProposedViewSize` | 16 | /documentation/swiftui/layout | `StatsFlowLayout` (Stats metric / dimension chips) | Compose `FlowRow`; declared `nonisolated` (same shape as stage 7c's `SearchFlowLayout`, proven on CI). |
| `String(format:locale:_:)` | 2 | /documentation/swift/string/init(format:locale:_:) | Stats ("%.1f", Locale.US like Android) | |

## Stage 7c — Search
Proven on the `xcode-27` lane by the stage-7c build (fallback lane: its next weekly run).

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `TextField(_:text:prompt:)`, `@FocusState`, `View.focused(_:)`, `submitLabel(.search)`, `onSubmit(of:_:)` | 15 | /documentation/swiftui/textfield | `SearchView` field | Prompt styled with `foregroundStyle` (Android `primary` placeholder). |
| `autocorrectionDisabled(_:)`, `textInputAutocapitalization(_:)` | 13 / 15 | /documentation/swiftui/view/textinputautocapitalization(_:) | `SearchView` field | Android `KeyboardOptions` default (no capitalisation). |
| `Layout` (`sizeThatFits(proposal:subviews:cache:)`, `placeSubviews(in:proposal:subviews:cache:)`), `LayoutSubview.sizeThatFits(_:)` / `place(at:anchor:proposal:)` | 16 | /documentation/swiftui/layout | `SearchFlowLayout` | Compose `FlowRow` for the filter chips. `Layout` is `Sendable`, so the type is `nonisolated`. |
| `LazyVGrid`, `GridItem(.flexible(), spacing:)` | 14 | /documentation/swiftui/lazyvgrid | `GenreBrowseView` | 2 / 1 columns (grid / list toggle). |
| `View.onGeometryChange(for:of:action:)` | 16 | /documentation/swiftui/view/ongeometrychange(for:of:action:) | `GenreCard` | Card width → title typography, once per width. |
| `Font.width(_:)`, `Font.Width` (`.compressed/.condensed/.standard/.expanded`), `View.fontWidth(_:)`, `italic(_:)`, `tracking(_:)` | 16 | /documentation/swiftui/font/width | genre titles | SF Pro stand-ins for Google Sans Flex's width / slant axes. |
| `UIFont.systemFont(ofSize:weight:width:)`, `UIFont.Width`, `UIFontDescriptor.withSymbolicTraits(.traitItalic)`, `UIFont(descriptor:size:)`, `lineHeight` | 16 / 7 | /documentation/uikit/uifont/systemfont(ofsize:weight:width:) | `GenreTitleTypography` | Measuring only. |
| `NSString.size(withAttributes:)` (`.font`, `.kern`) | 7 | /documentation/foundation/nsstring/size(withattributes:) | `GenreTitleTypography` | Port of Compose's `TextMeasurer` checks. |
| `LinearGradient(stops:startPoint:endPoint:)`, `Gradient.Stop` | 13 | /documentation/swiftui/lineargradient | Search bottom scrim | Android's bottom gradient. Not glass — a scrim like Android's. |
| `ProgressView()`, `controlSize(_:)` | 14 / 15 | /documentation/swiftui/progressview | catalogue / YouTube Music rows | Android `CircularProgressIndicator` while importing. |
| `AnyTransition.asymmetric(insertion:removal:)`, `.offset(x:y:)`, `.opacity`, `.scale`, `.combined(with:)` | 13 | /documentation/swiftui/anytransition | browse ↔ results, clear button | Android `AnimatedContent` fade + 1/10 slide. |
| `rotationEffect(_:anchor:)` | 13 | /documentation/swiftui/view/rotationeffect(_:anchor:) | category cards | Glyph at −14°. |
| `Image(_:)` from an asset catalog with SVG + `preserves-vector-representation` + `template-rendering-intent` | 13 (SVG in catalogs: Xcode 12) | /documentation/xcode/asset-management | `GenreArt.xcassets` | Genre glyphs converted from the Android vector drawables (`renderingMode(.template)`). |
| `XCUIElement.typeText(_:)`, `XCUIApplication.textFields` | — | /documentation/xctest/xcuielement/typetext(_:) | `UITests/SearchScreenshotTests` | Typing screenshot. |
| `View.onReceive(_:perform:)`, `NotificationCenter.publisher(for:object:)`, `UIResponder.keyboardWillShowNotification` / `keyboardWillHideNotification` | 13 / 13 / 2 | /documentation/swiftui/view/onreceive(_:perform:), /documentation/uikit/uiresponder/keyboardwillshownotification | `RootView` (shared shell, small change) | Bars step aside while the keyboard is up instead of riding above it — on Android they stay under the IME. |

## Stage 7d — settings, equalizer, transitions, about, easter egg
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.onScrollGeometryChange(for:of:action:)`, `ScrollGeometry.contentOffset/contentInsets` | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | `SettingsScaffold` | Collapsing header offset; read only by the header. |
| `ScrollTargetBehavior.updateTarget(_:context:)`, `View.scrollTargetBehavior(_:)` | 17 | /documentation/swiftui/scrolltargetbehavior | `SettingsHeaderSnap` | Snap a mid-collapse release to expanded/collapsed (Android `animateTo`). |
| `UIViewControllerRepresentable`, `UINavigationController.interactivePopGestureRecognizer`, `UIGestureRecognizerDelegate.gestureRecognizerShouldBegin(_:)` | 13 / 7 | /documentation/uikit/uinavigationcontroller/interactivepopgesturerecognizer | `SettingsBackSwipeEnabler` | Keeps the edge back swipe with the system bar hidden. |
| `Group(subviews:transform:)`, `Subview` | 18 | /documentation/swiftui/group/init(subviews:transform:) | `SettingsGroup` | Corner radii by position in a group. |
| `Layout` (`sizeThatFits`, `placeSubviews`) | 16 | /documentation/swiftui/layout | `FlowChips` | Android `FlowRow`. |
| `Toggle(_:isOn:)`, `Slider(value:in:step:onEditingChanged:)`, `.labelsHidden()` | 13 | /documentation/swiftui/slider | settings rows | System controls on glass rows (no glass on glass). |
| `View.alert(_:isPresented:actions:message:)` with a `TextField` | 16 | /documentation/swiftui/view/alert(_:ispresented:actions:message:)-8dvt8 | `EqualizerView` (save / rename preset) | Android `SavePresetDialog` / `RenamePresetDialog`. |
| `List` + `ForEach.onMove(perform:)`, `moveDisabled(_:)`, `EnvironmentValues.editMode` | 13 | /documentation/swiftui/dynamicviewcontent/onmove(perform:) | `ReorderPresetsView` | Drag to reorder pinned presets. |
| `TabView` + `.tabViewStyle(.page(indexDisplayMode:))` | 14 | /documentation/swiftui/pagetabviewstyle | EQ slider pages, hybrid band pages | Android `HorizontalPager`. |
| `Canvas`, `GraphicsContext` | 15 | /documentation/swiftui/canvas | EQ sliders, response curve, wavy arc, Brick Breaker | |
| `TimelineView(.animation(minimumInterval:paused:))` | 15 | /documentation/swiftui/animationtimelineschedule | `EasterEggView` | Frames only while the ball flies or particles fall. |
| `View.onGeometryChange(for:of:action:)` | 16 (back-deployed) | /documentation/swiftui/view/ongeometrychange(for:of:action:) | `WavyArcSlider`, Brick Breaker | |
| `View.accessibilityAdjustableAction(_:)` | 13 | /documentation/swiftui/view/accessibilityadjustableaction(_:) | EQ band sliders, effect arcs | VoiceOver swipe up/down. |
| `View.onLongPressGesture(minimumDuration:perform:)` | 13 | /documentation/swiftui/view/onlongpressgesture(minimumduration:maximumdistance:perform:onpressingchanged:) | About version capsule | Opens the easter egg. |
| `ShareLink(item:subject:message:label:)` | 16 | /documentation/swiftui/sharelink | Device Capabilities report | Android share intent. |
| `UIPasteboard.general.string` | 3 | /documentation/uikit/uipasteboard | Device Capabilities report | Copy. |
| `View.textSelection(.enabled)` | 15 | /documentation/swiftui/view/textselection(_:) | report, notices | Android `SelectionContainer`. |
| `EnvironmentValues.openURL` | 14 | /documentation/swiftui/openurlaction | About (release page), licences | |
| `UIApplication.openSettingsURLString` | 8 | /documentation/uikit/uiapplication/opensettingsurlstring | Appearance › App language | iOS sets the app language in system Settings. |
| `MPVolumeView(frame:)` | 2 | /documentation/mediaplayer/mpvolumeview | EQ volume card | Apps can't set the system volume; the system slider can. |
| `AVAudioSession.outputVolume` (KVO), `NSObject.observe(_:options:changeHandler:)` | 6 / Swift 4 | /documentation/avfaudio/avaudiosession/outputvolume | `SystemVolumeObserver` | Handler built nonisolated; hops to the main actor. |
| `AVAudioSession.sampleRate`, `ioBufferDuration`, `currentRoute.outputs` (`portName`, `portType`) | 6 | /documentation/avfaudio/avaudiosession/currentroute | Device Capabilities | |
| `AudioFormatGetPropertyInfo` / `AudioFormatGetProperty`, `kAudioFormatProperty_Decoders`, `AudioClassDescription`, `kAppleHardwareAudioCodecManufacturer` | 2 | /documentation/audiotoolbox/1503220-audioformatgetproperty | Device Capabilities | Installed decoders per format; hardware codec flag. |
| `os_proc_available_memory()` | 13 | /documentation/os/3191911-os_proc_available_memory | Device Capabilities | |
| `ProcessInfo.physicalMemory`, `activeProcessorCount`, `thermalState`, `isLowPowerModeEnabled`; `uname(_:)` | 2–11 | /documentation/foundation/processinfo | Device Capabilities, report | |
| `URLResourceValues.volumeAvailableCapacityForImportantUsage`, `volumeTotalCapacity` | 11 | /documentation/foundation/urlresourcevalues/volumeavailablecapacityforimportantusage | Device Capabilities | |
| `URLSession.data(for:delegate:)` | 15 | /documentation/foundation/urlsession/data(for:delegate:) | `AppUpdateChecker` | GitHub latest release, once per visit (not in UI tests). |
| `UIImpactFeedbackGenerator(style:)`, `impactOccurred()` | 10 | /documentation/uikit/uiimpactfeedbackgenerator | Brick Breaker | Respects the haptics setting. |
| `DateFormatter.setLocalizedDateFormatFromTemplate(_:)`, `ISO8601DateFormatter` | 8 / 10 | /documentation/foundation/dateformatter/setlocalizeddateformatfromtemplate(_:) | diagnostics expiry, report | |

## Stage 8 — player sheet, full player, queue, timer, song editor, devices
Signatures checked against Apple's documentation JSON (developer.apple.com/tutorials/data/documentation/…) before use;
proven by the s08-player CI build. Paths are under https://developer.apple.com.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `Animatable` (`animatableData`) on a `ViewModifier` | 13 | /documentation/swiftui/animatable | `PlayerSheetMorph` | The sheet's springs interpolate the expansion fraction; frame, corners, glass/fill fades and the layers' fades (published through `playerSheetMetrics`) follow Android's curves every frame. `animatableData` is a `nonisolated` stored property (SE-0434) so the MainActor modifier satisfies the nonisolated protocol. |
| `Animation.interpolatingSpring(mass:stiffness:damping:initialVelocity:)` | 13 | /documentation/swiftui/animation/interpolatingspring(mass:stiffness:damping:initialvelocity:) | `PlayerSheetMotion`, playback controls, carousel | Compose `spring(dampingRatio, stiffness)` maps 1:1 with unit mass (`damping = 2ζ√k`); the drag's release velocity carries over. |
| `Transaction.disablesAnimations`, `withTransaction(_:_:)` | 13 | /documentation/swiftui/transaction/disablesanimations | `PlayerSheetController` | Drag frames set the fraction without animation. |
| `DragGesture(minimumDistance:coordinateSpace:)`, `Value.translation` / `.velocity` / `.location` | 13 (velocity 17) | /documentation/swiftui/draggesture/value/velocity | sheet drag, edge swipe, seek bar, queue handle and swipe-to-remove, crop | `velocity` in points per second feeds Android's 150 px/s (≈ 55 pt/s) threshold. |
| `View.simultaneousGesture(_:including:)`, `View.gesture(_:including:)`, `Optional: Gesture` | 13 | /documentation/swiftui/view/simultaneousgesture(_:including:) | sheet card, queue rows | The sheet's vertical drag runs alongside the carousel and buttons; it locks to an axis on its first movement and stands aside while the seek bar scrubs. |
| `MagnifyGesture`, `Gesture.simultaneously(with:)` | 17 / 13 | /documentation/swiftui/magnifygesture | `CoverArtCropperSheet` | Pinch (1–4×) + pan, clamped like Android's `clampOffset`. |
| `ScrollTargetBehavior.viewAligned` (`ViewAlignedScrollTargetBehavior`) | 17 | /documentation/swiftui/scrolltargetbehavior/viewaligned | `AlbumCarousel` | One cover per swipe for all three peek styles. |
| `View.contentMargins(_:_:for:)` (`CGFloat?` length, `.scrollContent`) | 17 | /documentation/swiftui/view/contentmargins(_:_:for:) | `AlbumCarousel` | Focused cover at the start (one peek) or centred (two peeks). |
| `View.onScrollPhaseChange(_:)`, `ScrollPhase` (`.interacting`, `.idle`) | 18 | /documentation/swiftui/view/onscrollphasechange(_:) | `AlbumCarousel` | Only a settle after a real user drag plays the entry (Android `userDragSettlePending`). |
| `View.scrollDisabled(_:)` | 16 | /documentation/swiftui/view/scrolldisabled(_:) | queue | No scrolling while a row is dragged. |
| `TimelineView(.animation(minimumInterval: 0.25, paused:))` | 15 | /documentation/swiftui/animationtimelineschedule | `PlayerSeekBar`, ambient backgrounds | The seek bar samples `PlaybackStore.clock` at most 4×/s while playing; paused = no ticks. Ambient styles at 30 fps only while playing and visible. |
| `Canvas`, `GraphicsContext.fill/stroke`, `.radialGradient` | 15 | /documentation/swiftui/canvas | seek bar, ambient backgrounds, crop grid | |
| `Glass.clear` | 26.0 | /documentation/swiftui/glass/clear | `playerGlass(in:tint:)`, transport | The player sits over media (orchestrator notes: clear only over media). |
| `PrimitiveButtonStyle.glass` / `.glassProminent` | 26.0 | /documentation/swiftui/primitivebuttonstyle/glass | timer custom duration, crop dialog | Dialog actions. |
| `View.accessibilityAction(_:_:)` (`.escape`), `accessibilityAction(named:_:)`, `accessibilityAdjustableAction(_:)` | 13 | /documentation/swiftui/view/accessibilityaction(_:_:) | full player (escape collapses), queue rows, seek bar | |
| `AVRouteDetector` (`isRouteDetectionEnabled`, `multipleRoutesDetected`), `.AVRouteDetectorMultipleRoutesDetectedDidChange` | 11 | /documentation/avfoundation/avroutedetector | `AudioRouteMonitor` | "Available" outputs in the devices sheet; detection runs only while the sheet is open. |
| `AVAudioSession.Port` `.builtInSpeaker/.builtInReceiver/.headphones/.usbAudio/.lineOut/.bluetoothA2DP/.bluetoothLE/.bluetoothHFP/.airPlay/.carAudio` | 7 | /documentation/avfaudio/avaudiosession/port | `AudioRouteMonitor` | Output kind and name for the player's output pill and the devices hero (with `routeChangeNotification`, already ledgered). |
| `AVRoutePickerView` (stage 5's `AirPlayRoutePicker`) | 11 | /documentation/avkit/avroutepickerview | `DevicesSheet` | Placed visibly (the picker circles) and invisibly over the tiles/rows (tint `.clear`) so they open the system picker. |
| `MPVolumeView(frame:)` | 2 | /documentation/mediaplayer/mpvolumeview | devices hero | The phone-volume slider (apps can't set the volume). |
| `CIImage(cgImage:)`, `clampedToExtent()`, `applyingGaussianBlur(sigma:)`, `cropped(to:)`, `CIContext(options:)` + `.cacheIntermediates`, `createCGImage(_:from:)` | 8–10 | /documentation/coreimage/ciimage/applyinggaussianblur(sigma:) | `BlurredArtworkCache` | The blended-cover background is blurred once off the main thread (128 px, σ 14) — no live blur while the sheet moves. |
| `Picker` + `.pickerStyle(.wheel)` | 13 | /documentation/swiftui/wheelpickerstyle | custom timer duration | Android's `TimePicker` used as a duration. |
| `Slider(value:in:step:onEditingChanged:)`, `Toggle` | 13 | /documentation/swiftui/slider | `SleepTimerSheet` | Discrete stops; commits on release like Android's `onValueChangeFinished`. |
| `PresentationDetent.height(_:)` | 16 | /documentation/swiftui/presentationdetent/height(_:) | timer sheet, custom duration | |
| `View.fullScreenCover(isPresented:onDismiss:content:)` | 14 | /documentation/swiftui/view/fullscreencover(ispresented:ondismiss:content:) | song editor, save queue as playlist | Android full-screen dialogs. |
| `TextEditor`, `View.scrollContentBackground(_:)`, `View.keyboardType(_:)` | 14 / 16 / 13 | /documentation/swiftui/texteditor | song editor lyrics / numeric fields | |
| `UIGraphicsImageRenderer(size:format:)`, `UIGraphicsImageRendererFormat.scale`, `UIImage.draw(in:)`, `UIImage.jpegData(compressionQuality:)`, `UIImage(data:)` | 10 / 2 | /documentation/uikit/uigraphicsimagerenderer | `CoverArtCropperSheet` | The crop renders at 1000 px, JPEG 95 % (orientation handled by `UIImage.draw`). |
| `Data(contentsOf:options: .mappedIfSafe)` | 7 | /documentation/foundation/data/init(contentsof:options:) | `SongEditForm.embeddedMetadata` | Composer, ReplayGain and embedded lyrics (PixlTags `AudioMetadataMapper.read`) for the editor, read off the main thread. |

### Stage 8 decisions
- **The player is not a full-screen cover.** `AppCover.nowPlaying` is a request the sheet consumes (the shell's cover
  binding skips it), so the mini player morphs into the full player in place, the drag follows the finger, and other
  covers (lyrics, the sync editor) open above the expanded player and return to it.
- **Edge swipe = predictive back.** iOS has no back gesture for an overlay: a 20 pt leading strip collapses the
  expanded player interactively (Android's `PlayerSheetPredictiveBackHandler`).
- **Seek bar without the wave.** Android's wavy slider animates every frame; the port uses Android's glass-mode
  scrubber shape with the wavy slider's geometry, redrawn at most 4×/s (performance rules).
- **Audio waveform background** shows Android's idle bars: iOS offers no capture of the app's own output outside the
  processing tap.

## Stage 9 — karaoke lyrics, lyrics services
Signatures checked against the developer.apple.com documentation JSON (`/tutorials/data/documentation/...`) before use.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `CADisplayLink(target:selector:)`, `preferredFrameRateRange`, `CAFrameRateRange(minimum:maximum:preferred:)`, `add(to:forMode:)`, `isPaused`, `targetTimestamp`, `invalidate()` | 3.1 / 15 | /documentation/quartzcore/cadisplaylink | `LyricsDriver` | Up to 120 Hz (`CADisableMinimumFrameDurationOnPhone`); paused while playback is paused and the engine is at rest; invalidated on disappear (the link retains its target). |
| `OSSignposter(subsystem:category:)`, `beginInterval(_:)`, `endInterval(_:_:)` | 15 | /documentation/os/ossignposter | `LyricsDriver` | Interval "LyricsEngine.step" (target < 0.5 ms); Instruments › os_signpost. |
| `Timer(timeInterval:repeats:block:)`, `RunLoop.main.add(_:forMode: .common)` | 10 | /documentation/foundation/timer/init(timeinterval:repeats:block:) | `LyricsDriver` | 150 ms poll only while visible, paused and settled (Android `IDLE_POLL_MS`). |
| `TextRenderer` (`draw(layout:in:)`, `displayPadding`), `View.textRenderer(_:)` | 18 | /documentation/swiftui/textrenderer | `KaraokeTextRenderer` | `nonisolated struct` (Animatable with empty data). Only hot lines change renderer inputs per frame. |
| `TextAttribute`, `Text.customAttribute(_:)`, `Text.Layout.Run[_:]` (attribute subscript) | 18 | /documentation/swiftui/textattribute | `KaraokePieceAttribute` | Each syllable / emphasis grapheme is its own tagged run, so the renderer finds its glyphs without character offsets. |
| `Text.Layout`, `.Line`, `.Run`, `typographicBounds.rect` | 18 | /documentation/swiftui/text/layout | `KaraokeTextRenderer` | Sweep box = the syllable's runs on one visual line. |
| `GraphicsContext.draw(_: Text.Layout.Line / Run, options:)`, `drawLayer(content:)`, `blendMode = .destinationIn`, `fill(_:with: .linearGradient(...))`, `addFilter(.shadow(color:radius:x:y:))`, `opacity`, `translateBy`, `scaleBy` | 15 / 18 | /documentation/swiftui/graphicscontext | `KaraokeTextRenderer` | Soft edge = destination-in ramp over the run; glow = white shadow, radius = CSS blur / 2. |
| `LocalizedStringKey` interpolation of `Text` (`Text("\(a)\(b)")`) | 14 | /documentation/swiftui/localizedstringkey/stringinterpolation | `KaraokeModel` | Concatenates the tagged runs (`Text + Text` is deprecated in the iOS 26 SDK). |
| `ShaderLibrary` dynamic member → `ShaderFunction`, `Shader.Argument.image(_:)` / `.float(_:)` / `.float2(_:_:)` / `.float4(_:_:_:_:)`, `Rectangle().fill(Shader)` | 17 | /documentation/swiftui/shader | `LyricsArtworkBackground`, `LyricsScene.metal` | Fill signature `[[ stitchable ]] half4 name(float2 position, args...)`; the image arrives as `texture2d<half>` (one 2×2 sprite atlas, so a single texture argument). Returns premultiplied colour in the destination's colour space. |
| `TimelineView(.animation(minimumInterval:paused:))`, `TimelineView(.periodic(from:by:))` | 15 | /documentation/swiftui/timelineview | background (30 fps), spinning art, playing bars, seek bar (4 Hz) | Paused when hidden / Low Power Mode / frozen UI tests. |
| `Glass.clear` | 26.0 | /documentation/swiftui/glass/clear | lyrics chrome | Clear glass over the artwork (HIG: media); black 35 % tint over bright art. |
| `View.blur(radius:opaque:)` | 13 | /documentation/swiftui/view/blur(radius:opaque:) | karaoke rows | Radius = the engine's σ in points (`rowBlurSigma`), quantised to 0.3 pt so layers aren't re-rasterised every frame. |
| `View.blendMode(.plusLighter)`, `compositingGroup()`, `mask(alignment:_:)` | 13 / 15 | /documentation/swiftui/blendmode/pluslighter | `KaraokeLyricsView` | One offscreen group for all lines; normal blending over bright art / increased contrast. |
| `Animatable` on a `View` (`animatableData`) | 13 | /documentation/swiftui/animatable | edge-fade masks | The bottom fade follows the hiding control cluster. |
| `DragGesture.Value.velocity`, `.time` | 17 / 13 | /documentation/swiftui/draggesture/value/velocity | `KaraokeLyricsView` | Fling velocity for the engine's decay. |
| `View.accessibilityAction(named:_:)`, `accessibilityScrollAction(_:)`, `accessibilityAdjustableAction(_:)` | 13 | /documentation/swiftui/view/accessibilityaction(named:_:) | rows ("Play from here"), seek bar | |
| `EnvironmentValues.colorSchemeContrast` (`.increased`), `accessibilityReduceMotion`, `scenePhase` | 13 / 14 | /documentation/swiftui/environmentvalues/colorschemecontrast | `LyricsView` | Increased contrast → §1.2 high-contrast lyrics. |
| `UIApplication.isIdleTimerDisabled` | 2 | /documentation/uikit/uiapplication/isidletimerdisabled | `ScreenAwake` (`LyricsView`, `LyricsSyncEditorView`) | Keep screen on: since 2026-10-07 always while the lyrics screen or the sync editor is open (owner; Android's `keep_screen_on_lyrics` switch is gone), claimed again when the app becomes active (the docs don't say whether the flag survives the background) and released on disappear. One app-wide flag, so `ScreenAwake` keeps one claim per owner: the sync editor closing over the lyrics screen never turns it off under lyrics that still want it on. |
| `View.allowsHitTesting(_:)` | 13 | /documentation/swiftui/view/allowshittesting(_:) | sync editor notice pill, scrims | The notice pill over the tap pad lets taps through unless it offers Undo (Android: only the Undo box is clickable). |
| `FileDocument`, `View.fileExporter(isPresented:document:contentType:defaultFilename:onCompletion:)`, `View.fileImporter(isPresented:allowedContentTypes:onCompletion:)`, `UTType(filenameExtension:)` | 14 | /documentation/swiftui/view/fileexporter(ispresented:document:contenttype:defaultfilename:oncompletion:) | Save lyrics (.lrc), import lyrics | Imports go through PixlLyrics' `LyricsImportSecurity`. |
| `TranslationSession.Configuration(source:target:)`, `invalidate()`, `View.translationTask(_:action:)`, `TranslationSession.translations(from:)`, `Request(sourceText:clientIdentifier:)`, `Response.targetText` / `.clientIdentifier` | 18 | /documentation/translation/translationsession | REMOVED 2026-10-26 (owner: no on-device translate, Translate via AI stays): was "Translate on device" in the lyrics More sheet | On-device; the system asks to download languages. The action closure is `(TranslationSession) async -> Void` (not Sendable) and main-actor isolated (formed in `body`); `TranslationSession` and `Request` are not Sendable, so the session is passed as a `nonisolated(unsafe)` local into the `@concurrent` `LyricsTranslator.translate`, which builds the requests itself. |
| `CFStringTokenizerCreate`, `CFStringTokenizerAdvanceToNextToken`, `CFStringTokenizerCopyCurrentTokenAttribute(_:kCFStringTokenizerAttributeLatinTranscription)` | 3 | /documentation/corefoundation/cfstringtokenizer | `AppleCJKRomanization` | Japanese romaji for PixlLyrics' romaniser (Android kuromoji). |
| `String.applyingTransform(.mandarinToLatin / .stripDiacritics, reverse:)` | 9 | /documentation/foundation/stringtransform/mandarintolatin | `AppleCJKRomanization` | Toneless pinyin, `ü` → `u:` (pinyin4j form). |
| `UnevenRoundedRectangle`, `.contentTransition(.symbolEffect(.replace))`, `sensoryFeedback(_:trigger:)` | 16 / 17 | (see stage 4) | lyrics chrome | |

### BiniLyrics source
BiniLyrics (https://lyrics.binimum.org) is reached over HTTPS only (`lyrics-api.binimum.org` → 307 → `lrc.red`), so
App Transport Security needs no change. Signatures checked against the developer.apple.com documentation JSON.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `URLSessionTaskDelegate.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)` (`completionHandler: @escaping @Sendable (URLRequest?) -> Void`) | 7 | /documentation/foundation/urlsessiontaskdelegate/urlsession(_:task:willperformhttpredirection:newrequest:completionhandler:) | `RedirectRefusingDelegate` (`LyricsNetwork`) | Answers `nil`, so the 3xx itself is delivered; `BiniLyricsClient` follows a hop only to an allowlisted HTTPS host. Session delegates get this callback for completion-handler tasks too. |
| `URLSession(configuration:delegate:delegateQueue:)`, `URLSessionConfiguration.ephemeral`, `timeoutIntervalForRequest`, `timeoutIntervalForResource` | 7 | /documentation/foundation/urlsession/init(configuration:delegate:delegatequeue:) | `LyricsNetwork.noRedirectSession` | No cookie storage; 6 s request / 15 s resource timeouts. |
| `Locale.preferredLanguages` | 2 | /documentation/foundation/locale/preferredlanguages | `LyricsService` | Picks among a BiniLyrics document's translations. |
| `URL(string:relativeTo:)`, `URL.absoluteURL`, `scheme`, `host`, `port`, `user`, `password` (PixlCore) | 2 | /documentation/foundation/url/init(string:relativeto:) | `BiniLyricsMatching.isAllowedURL` / `redirectTarget` (PixlLyrics) | The host allowlist; corelibs on Windows behave the same in the tests. |
| `String.range(of:options: .caseInsensitive / .backwards)`, `components(separatedBy:)` (PixlCore) | 2 | /documentation/foundation/stringprotocol/range(of:options:range:locale:) | `BiniLyricsMatching.credits` / `searchQuery` | |

## Stage 10 — lyrics sync editor
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `UIResponder.touchesBegan(_:with:)` / `touchesEnded` / `touchesCancelled`, `UIView.isMultipleTouchEnabled` | 2 | /documentation/uikit/uiresponder/touchesbegan(_:with:) | `TapPadTouchView` (in a `UIViewRepresentable`) | The tap pad stamps on touch *down*; extra fingers during a hold are taps too (Android `awaitEachGesture`). SwiftUI gestures carry neither the touch timestamp nor extra fingers. |
| `UITouch.timestamp`, `ProcessInfo.systemUptime` | 2 / 4 | /documentation/uikit/uitouch/timestamp | `LyricsSyncSession.onTapDown` | Same clock (seconds since boot): `now − timestamp` is the touch's latency, removed from the player position like Android's `uptimeMillis` (`LyricsTapSync.rawTapPositionMs`). |
| `Layout` (`sizeThatFits`, `placeSubviews`), `LayoutValueKey`, `View.layoutValue(key:value:)` | 16 | /documentation/swiftui/layoutvaluekey | `SyncWeightedColumn`, `SyncFlowLayout` | Compose `Modifier.weight` (context 1, pad 1.25 with a 200 pt minimum) and `FlowRow`. |
| `View.scrollBounceBehavior(_:axes:)`, `.basedOnSize` | 16.4 | /documentation/swiftui/view/scrollbouncebehavior(_:axes:) | `SyncCardScreen` | Short screens only scroll when their content is taller than the screen. |
| `Animation.timingCurve(_:_:_:_:duration:)` | 13 | /documentation/swiftui/animation/timingcurve(_:_:_:_:duration:) | `SyncWordChip` | Compose `FastOutSlowInEasing` = cubic-bézier(0.4, 0, 0.2, 1), 260 ms word fill sweep. |
| `Animation.snappy(duration:extraBounce:)`, `contentTransition(.numericText(value:))` | 17 | /documentation/swiftui/contenttransition/numerictext(value:) | nudge value | |
| `Shape.trim(from:to:)`, `StrokeStyle(lineWidth:lineCap:)` | 13 | /documentation/swiftui/shape/trim(from:to:) | music-break ring | Ring redrawn from a `TimelineView(.animation(minimumInterval:paused:))` only while the break shows. |
| `Menu(content:label:)` with `Label(_:systemImage:)` items | 14 | /documentation/swiftui/menu | speed pill | Android `DropdownMenu` with a check on the current speed. |
| `UTType(filenameExtension:conformingTo:)` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/init(filenameextension:conformingto:) | share `.ttml` | `.lrc` goes out as `.plainText`, like stage 9's Save Lyrics. |
| `DualDeckEngine.beginExactTimingSession()` / `endExactTimingSession()` (ours) | — | — | `LyricsSyncPlayer` | No hand-over or crossfade into the next song; at the end the engine reloads the song paused at its end and calls `onExactTimingItemEnded` (Android `beginExactTimingSession`). |

## Stage 11 — YouTube playback
Signatures checked against the developer.apple.com documentation JSON (2026-10-01).

### Streaming (resource loader, cache, transport)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVAssetResourceLoaderDelegate.resourceLoader(_:shouldWaitForLoadingOfRequestedResource:)`, `resourceLoader(_:didCancel:)` | 6 / 7 | /documentation/avfoundation/avassetresourceloaderdelegate | `YouTubeResourceLoader` | Registered for `pixlstream` through stage 5's `StreamingResourceLoaderRegistry` (callbacks on its serial queue); one task per loading request, cancelled on `didCancel`. |
| `AVAssetResourceLoadingRequest.request`, `contentInformationRequest`, `dataRequest`, `finishLoading()`, `finishLoading(with:)` | 6–7 | /documentation/avfoundation/avassetresourceloadingrequest | `YouTubeResourceLoader` | Answered from a detached task (the request objects are wrapped `@unchecked Sendable`). |
| `AVAssetResourceLoadingContentInformationRequest.contentType` / `contentLength` / `isByteRangeAccessSupported` | 7 | /documentation/avfoundation/avassetresourceloadingcontentinformationrequest | `YouTubeResourceLoader` | Type = `AVFileType.m4a` (AAC) or `AVFileType.mp4` (muxed itag 18). |
| `AVAssetResourceLoadingDataRequest.requestedOffset` / `requestedLength` / `currentOffset` / `requestsAllDataToEndOfResource` (9) / `respond(with:)` | 7 | /documentation/avfoundation/avassetresourceloadingdatarequest | `YouTubeResourceLoader` | Answered in pieces: cached bytes up to 2 MiB at once; network fetches ramp 128 KiB → 512 KiB → 2 MiB per loading request (streaming speed R2, 2026-10-07; was ≤ 1 MiB). `respond(with:)` "may be invoked multiple times on the same instance … to provide the full range of requested data incrementally". |
| `AVFileType.m4a`, `.mp4` | 4 | /documentation/avfoundation/avfiletype | `StreamFetcher.Info` | |
| `URLSessionConfiguration.ephemeral`, `httpCookieStorage = nil`, `httpShouldSetCookies`, `httpCookieAcceptPolicy`, `urlCache`, `requestCachePolicy`, `httpMaximumConnectionsPerHost` | 7 | /documentation/foundation/urlsessionconfiguration | `YouTubeNetwork.makeSession` | No cookie jar: a cookie must never reach the native InnerTube clients (HTTP 400). |
| `URLSession.data(for:delegate:)` | 15 | /documentation/foundation/urlsession/data(for:delegate:) | `StreamFetcher` | Ranged GETs with the client's User-Agent. |
| `FileHandle(forUpdating:)`, `seek(toOffset:)` (13), `write(contentsOf:)` (13.4), `read(upToCount:)` (13.4), `close()` (13) | 4–13.4 | /documentation/foundation/filehandle | `StreamCache` | Sparse file written at the requested offsets. |

### Downloads
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `URLSessionConfiguration.background(withIdentifier:)`, `isDiscretionary`, `sessionSendsLaunchEvents` | 8 / 7 | /documentation/foundation/urlsessionconfiguration/background(withidentifier:) | `DownloadManager` | Identifier `io.github.redsn0w1877.pixlaudio.downloads`; recreated at launch to collect finished transfers. |
| `URLSession.downloadTask(with:)` (URLRequest), `URLSessionTask.taskDescription`, `URLSession.allTasks` (async, 15), `getAllTasks(completionHandler:)` | 7 / 9 / 15 | /documentation/foundation/urlsession/getalltasks(completionhandler:) | `DownloadManager` | The video id travels in `taskDescription`. |
| `URLSessionDownloadDelegate.urlSession(_:downloadTask:didFinishDownloadingTo:)`, `…didWriteData:totalBytesWritten:totalBytesExpectedToWrite:`, `URLSessionTaskDelegate.urlSession(_:task:didCompleteWithError:)` | 7 | /documentation/foundation/urlsessiondownloaddelegate | `DownloadManager.DownloadDelegate` | The file is moved before `didFinishDownloadingTo` returns; state hops to the main actor. |

### JavaScript, BotGuard, sign-in
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `JSVirtualMachine()`, `JSContext(virtualMachine:)`, `evaluateScript(_:)`, `JSContext.exception`, `JSValue.toString()` / `isUndefined` / `isNull` | 7 | /documentation/javascriptcore/jscontext | `JavaScriptCoreEvaluator` | Signature / `n` functions from base.js (Android `JsEvaluator`). One VM, a fresh context per call, serialised by an actor. |
| `WKWebView(frame:configuration:)`, `WKWebViewConfiguration.websiteDataStore`, `WKWebsiteDataStore.nonPersistent()`, `customUserAgent` | 8–9 | /documentation/webkit/wkwebview | `PoTokenGenerator`, `YouTubeSignInWebView` | Private data store per use. |
| `WKWebView.loadHTMLString(_:baseURL:)`, `WKNavigationDelegate.webView(_:didFinish:)` / `didFail` / `didFailProvisionalNavigation` | 8 | /documentation/webkit/wkwebview/loadhtmlstring(_:baseurl:) | `PoTokenGenerator.PageLoader` | `po_token.html` with the www.youtube.com origin (Android `loadDataWithBaseURL`). |
| `WKWebView.callAsyncJavaScript(_:arguments:in:contentWorld:) async throws -> Any?`, `WKContentWorld.page` | 15 | /documentation/webkit/wkwebview/callasyncjavascript(_:arguments:in:contentworld:) | `PoTokenGenerator` | `runBotGuard` (awaits its promise), the integrity token as `[Int]` → `Uint8Array`, `obtainPoToken` → `Array.from(token)` (`[NSNumber]`). Replaces Android's `@JavascriptInterface` callbacks. |
| `WKWebView.evaluateJavaScript(_:in:contentWorld:) async throws -> Any?` | 15 | /documentation/webkit/wkwebview/evaluatejavascript(_:in:contentworld:) | `YouTubeSignInWebView` | Reads `window.yt.config_.VISITOR_DATA`. |
| `WKHTTPCookieStore.allCookies() async` (`getAllCookies(_:)`) | 11 | /documentation/webkit/wkhttpcookiestore/getallcookies(_:) | `YouTubeSignInWebView` | Android `CookieManager.getCookie`; accepted only once `SAPISID` is present. |
| `WKWebView.allowsBackForwardNavigationGestures`, `load(_:)` | 8 | /documentation/webkit/wkwebview | `YouTubeSignInWebView` | |
| `UIWindowScene.keyWindow` (15), `UIView.addSubview(_:)` | 15 | /documentation/uikit/uiwindowscene/keywindow | `PoTokenGenerator.hostWindow` | The 1×1 BotGuard web view sits in the window (alpha 0.01) so its page is not treated as hidden. |
| `UIPasteboard.general.string` (get/set) | 3 | /documentation/uikit/uipasteboard/string | device-code sheet, cookie sheet, playback test | Copy code / paste cookie / copy report. |
| `TextEditor(text:)`, `scrollContentBackground(.hidden)`, `textInputAutocapitalization(.never)`, `autocorrectionDisabled()` | 14–16 | /documentation/swiftui/texteditor | `CookiePasteSheet` | |
| `ProgressView(value:total:)`, `.progressViewStyle(.linear)`, `controlSize(.small)` | 14 | /documentation/swiftui/progressview | `OfflineDownloadCard`, playback test | Android `LinearProgressIndicator` / `CircularProgressIndicator`. |
| `UIViewRepresentable` (`makeCoordinator`, `makeUIView`, `updateUIView`) | 13 | /documentation/swiftui/uiviewrepresentable | `YouTubeSignInWebView` | |
| `Environment.init(_:)` for an optional `Observable` object (`@Environment(T.self) var x: T?`) | 17 | /documentation/swiftui/environment/init(_:)-8slkf | `SongCard` (`DownloadBadges`) | nil where no badge model is injected (previews). |

## Stage 12 — Spotify
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `EnvironmentValues.webAuthenticationSession`, `WebAuthenticationSession.authenticate(using:callbackURLScheme:preferredBrowserSession:)`, `WebAuthenticationSession.BrowserSession.shared` | 16.4 | /documentation/authenticationservices/webauthenticationsession/authenticate(using:callbackurlscheme:preferredbrowsersession:) | `SpotifyDashboardView`, `AccountsView` | ASWebAuthenticationSession through SwiftUI (no presentation anchor). Callback scheme `pixlaudio` (`pixlaudio://spotify-callback`); the shared browser session keeps the user's Spotify login like Android's Custom Tabs. Throws on cancel. |
| `Scene.backgroundTask(_:action:)`, `BackgroundTask.appRefresh(_:)` | 16 | /documentation/swiftui/scene/backgroundtask(_:action:) | `PixlAudioApp` | Handler for `io.github.redsn0w1877.pixlaudio.spotify-sync` (listed in `BGTaskSchedulerPermittedIdentifiers`; needs `UIBackgroundModes: fetch`). SwiftUI registers the identifier — no `BGTaskScheduler.register`. |
| `BGTaskScheduler.shared.submit(_:)`, `cancel(taskRequestWithIdentifier:)`, `BGAppRefreshTaskRequest(identifier:)`, `BGTaskRequest.earliestBeginDate` | 13 | /documentation/backgroundtasks/bgtaskscheduler/submit(_:) | `SpotifyService.scheduleBackgroundRefresh` | Next refresh ≥ 6 h out; a sync runs only when the last complete one is > 12 h old (~22 s budget per run). |
| `SecRandomCopyBytes(_:_:_:)`, `kSecRandomDefault` | 2 | /documentation/security/secrandomcopybytes(_:_:_:) | `SpotifyPlatform.randomBytes` | PKCE verifier and `state`. |
| `SHA256.hash(data:)` (CryptoKit) | 13 | /documentation/cryptokit/sha256 | `SpotifyPlatform.sha256` | PKCE `code_challenge` (RFC 7636 vector in `SpotifyTests`) and synthetic YouTube Music ids, injected into PixlNet. |
| `ModelContext.transaction(block:)` | 17 | /documentation/swiftdata/modelcontext/transaction(block:) | `PersistenceActor.replaceSongs(playlistId:with:)` | Delete + insert of a playlist's rows commit together (Android `@Transaction replaceSongsForPlaylist`). |
| `LazyHStack(alignment:spacing:)` in a horizontal `ScrollView` | 14 | /documentation/swiftui/lazyhstack | `SpotifyBrowseView` artist bubbles | Android `LazyRow`. |
| `Animation.repeatForever(autoreverses:)` | 13 | /documentation/swiftui/animation/repeatforever(autoreverses:) | `SpotifyIndeterminateProgress` | Runs only while the loading line is on screen. |
| `InsettableShape.strokeBorder(_:lineWidth:antialiased:)` | 17 | /documentation/swiftui/insettableshape/strokeborder(_:linewidth:antialiased:) | `SpotifyOutlinedButton` | Material `OutlinedButton` outline. |

## Stage 13 — AI (services, AI playlist sheet and Lab, TAIS DJ chat)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `LanguageModelSession(instructions:)` (String overload), `respond(to:options:)` → `Response<String>.content` | 26.0 | /documentation/foundationmodels/languagemodelsession | `OnDeviceAiClient` | One fresh session per request; the orchestrator's layered system prompt is the instructions. Signatures from Apple's sample on the page (`LanguageModelSession(instructions: "…")`, `session.respond(to: prompt)` with a `String`). |
| `respond(to:generating:includeSchemaInPrompt:options:)` with a `@Generable` type | 26.0 | /documentation/foundationmodels/languagemodelsession/respond(to:generating:includeschemainprompt:options:) | `OnDeviceAiClient` | Guided generation for playlist / Daily Mix prompts (`OnDevicePlaylistSelection.songIds`), re-serialised to the JSON array PixlNet parses. |
| `@Generable(description:)`, `@Guide(description:)` | 26.0 | /documentation/foundationmodels/generable(description:) | `OnDevicePlaylistSelection` | Declared `nonisolated` so its generated conformances aren't main-actor isolated. |
| `GenerationOptions(sampling:temperature:maximumResponseTokens:)` | 26.0 | /documentation/foundationmodels/generationoptions/init(sampling:temperature:maximumresponsetokens:) | `OnDeviceAiClient` | `sampling: nil` passed explicitly (the current page shows no default for it). Temperature from the AI settings; tokens capped 256…4096. |
| `LanguageModelSession.GenerationError` (`.exceededContextWindowSize`, `.guardrailViolation`, `.refusal`, `.unsupportedLanguageOrLocale`, `.assetsUnavailable`, `.rateLimited`, `.concurrentRequests`) | 26.0 | /documentation/foundationmodels/languagemodelsession/generationerror | `OnDeviceAiClient` | Mapped to user-facing provider errors (no vendor names). |
| `View.keyframeAnimator(initialValue:repeating:content:keyframes:)`, `KeyframeTrack`, `CubicKeyframe` | 17 | /documentation/swiftui/view/keyframeanimator(initialvalue:repeating:content:keyframes:) | `AIBadge` | Spin (3 s) + breathe while generating; `repeating: false` parks it at rest. Content closure is `@Sendable` (modifiers are `nonisolated`). |
| `TimelineView(.animation)` | 15 | /documentation/swiftui/timelineschedule/animation | `ThinkingDots` | Only while a DJ prompt is in flight (the row exists only then). |
| `View.defaultScrollAnchor(_:)` | 17 | /documentation/swiftui/view/defaultscrollanchor(_:) | DJ chat list | Opens at the latest message; `ScrollViewReader.scrollTo` follows new ones. |
| `View.interactiveDismissDisabled(_:)` | 15 | /documentation/swiftui/view/interactivedismissdisabled(_:) | AI Playlist Lab | Android ignores dismiss while generating. |
| `TextField(_:text:prompt:axis:)`, `lineLimit(_:)` (range) | 16 | /documentation/swiftui/textfield/init(_:text:prompt:axis:) | AI playlist prompt | Android `minLines = 2, maxLines = 4`. |
| `View.keyboardType(_:)` (`.numberPad`) | 13 | /documentation/swiftui/view/keyboardtype(_:) | min / max songs | Android `KeyboardType.Number`; input also filtered to digits. |
| `Bindable(_:)` (wrapping an `@Observable` from the environment) | 17 | /documentation/swiftui/bindable | DJ chat field | Binding to `TaisChatModel.inputText`. |
| `Locale.localizedString(forLanguageCode:)`, `Locale.Language.languageCode` | 2 / 16 | /documentation/foundation/locale/localizedstring(forlanguagecode:) | `AILyricsTranslator` | Android `locales[0].displayLanguage` (the translation target). |
| `JSONSerialization.data(withJSONObject:)` / `jsonObject(with:)` | 5 | /documentation/foundation/jsonserialization | `AIPromptShape` | Id arrays for guided output, the scripted provider's candidate pool. |

## Testing and tooling
| API / tool | Docs | Notes |
|---|---|---|
| Swift Testing (`@Test`, `@Suite`, `#expect`, `#require`) | /documentation/testing | PixlCore (Windows + macOS). |
| `XCUIApplication.launchArguments`, `XCTAttachment(screenshot:)`, `.lifetime = .keepAlways`, `swipeUp(velocity:)` | /documentation/xctest/xctattachment | `UITests/ScreenshotTests`. |
| `XCUIElement.coordinate(withNormalizedOffset:)`, `XCUICoordinate.press(forDuration:thenDragTo:)`, `XCUIElement.frame` | /documentation/xctest/xcuicoordinate/press(forduration:thendragto:) | `UITests/LibraryImportScreenshotTests`: short drags that bring a row clear of the floating mini player before tapping it. |
| `xcrun xcresulttool export attachments` / `get test-results summary` | `man xcresulttool` (Xcode 16+) | `ci/export-shots.sh`, `ci/xcerrors.sh`. |
| `xcrun simctl list -j`, `boot`, `bootstatus -b`, `status_bar … override` | `xcrun simctl help` | `ci/pick-sim.sh`, shots job. |

## Stage 15 — backup, onboarding, updates, localisation
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `UTType(exportedAs:conformingTo:)` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/init(exportedas:conformingto:) | `BackupDocument` | `io.github.redsn0w1877.pixlaudio.backup` (`.pxpl`), declared in `project.yml` `UTExportedTypeDeclarations`. |
| `UTType.gzip`, `.json`, `.data` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/gzip | backup file picker | Android v1 `.json.gz` / `.json` backups; the reader sniffs the bytes. |
| `FileDocument` (`readableContentTypes`, `init(configuration:)`, `fileWrapper(configuration:)`), `FileWrapper(regularFileWithContents:)` | 14 | /documentation/swiftui/filedocument | `BackupFileDocument` | Value type, `nonisolated` (SwiftUI calls it off the main actor). |
| `fileExporter(isPresented:document:contentType:defaultFilename:onCompletion:)` | 14 | /documentation/swiftui/view/fileexporter(ispresented:document:contenttype:defaultfilename:oncompletion:) | `BackupExportFlowView` | Cancel arrives as `CocoaError.userCancelled` and is ignored. |
| `fileImporter(isPresented:allowedContentTypes:onCompletion:)` (single URL) | 14 | /documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:oncompletion:) | backup picker, setup | `Result<URL, any Error>`; the URL is security-scoped (`startAccessingSecurityScopedResource`). |
| `CryptoKit.SHA256.hash(data:)` | 13 | /documentation/cryptokit/sha256/hash(data:) | `BackupService.sha256` | Injected into PixlBackup as its `SHA256Hasher` (module-qualified: PixlBackup has its own `SHA256`). |
| `withObservationTracking(_:onChange:)` | 17 | /documentation/observation/withobservationtracking(_:onchange:) | `BackupService` | Re-registers after each change to retry the pending playlist restore after library scans. |
| `AsyncStream.makeStream(of:bufferingPolicy:)` | 17 | /documentation/swift/asyncstream/makestream(of:bufferingpolicy:) | `BackupService.export` | Progress from the detached export task to the main actor. |
| `UserDefaults.dictionaryRepresentation()` | 2 | /documentation/foundation/userdefaults/dictionaryrepresentation() | `SettingsBackup` | Filtered to Android-named portable keys only. |
| `uname(_:)` / `utsname.machine` | 2 | /documentation/kernel/1387506-uname | `BackupService` | Device model in the backup manifest (`iPhone17,1`). |
| `DateFormatter.setLocalizedDateFormatFromTemplate(_:)` | 8 | /documentation/foundation/dateformatter/setlocalizeddateformatfromtemplate(_:) | `BackupDates` | Android's "MMM d, yyyy 'at' h:mm a" in the device locale. |
| `MeshGradient(width:height:points:colors:)` in a 20 fps `TimelineView` | 18 | /documentation/swiftui/meshgradient | `SetupBackdrop` | The setup's drifting background; still under Reduce Motion. |
| `phaseAnimator(_:content:animation:)` | 17 | /documentation/swiftui/view/phaseanimator(_:content:animation:) | `SetupWelcomePage` | The logo's breathing and the floating chips. |
| `scrollTransition(_:axis:transition:)` + `matchedGeometryEffect` | 17 | /documentation/swiftui/view/scrolltransition(_:axis:transition:) | `SetupThemePage` | Cards shrink at the page edge; the selection ring slides between cards. |
| `DragGesture(minimumDistance:)` + `onEnded` | 13 | /documentation/swiftui/draggesture | `SetupView` | Swipe right steps back a setup page (as a simultaneous gesture over the scrolling page). |
| `Canvas` + `Path.addCurve(to:control1:control2:)` | 15 | /documentation/swiftui/canvas | `WelcomeArt` | The Android vector `welcome_art` (16 paths of M/C/Z) parsed once, filled with palette roles. |
| `AVAudioSession.routeChangeNotification` via `NotificationCenter.publisher(for:)` + `onReceive` | 6 / 13 | /documentation/avfaudio/avaudiosession/routechangenotification | `DeviceCapabilitiesView` | Re-measures route and sample rate live (`receive(on: RunLoop.main)`). |
| String Catalog (`Localizable.xcstrings`) with `String(localized:defaultValue:)` keys | 16 / Xcode 15 | /documentation/xcode/localizing-and-varying-text-with-a-string-catalog | all screens | Generated by `tools/localization/android_strings_to_xcstrings.py` from Android's 11 translated locales. |

## Integration (wave A)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.onOpenURL(perform:)` | 14 | /documentation/swiftui/view/onopenurl(perform:) | `PixlAudioApp` → `AppEnvironment.open(_:)` | Files opened in PixlAudio (declared document types, `LSSupportsOpeningDocumentsInPlace`): `.pxpl` / `.json.gz` backups open the restore flow; the URL is security-scoped (`BackupService.inspect` brackets the read). |

## iOS-style tab bar (2026-10-01)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `DragGesture(minimumDistance: 0)` with `onChanged` / `onEnded` | 13 | /documentation/swiftui/draggesture | `GlassNavBar` | One gesture handles taps and press-and-drag along the bar; tab items are plain views with `accessibilityAction` + `.isButton`. |
| `Animation.interactiveSpring(response:dampingFraction:blendDuration:)` | 13 | /documentation/swiftui/animation/interactivespring(response:dampingfraction:blendduration:) | `GlassNavBar` | The pill trails the finger; retargets smoothly on every drag update. |
| `glassEffect(_:in:)` with `Glass.regular.tint(_:)` on a `Capsule` | 26.0 | /documentation/swiftui/view/glasseffect(_:in:) | `GlassNavBar` | Bar = untinted regular glass; pill = accent-tinted glass drawn on it (owner-requested exception to "no glass on glass"). |
| `View.safeAreaBar(edge:alignment:spacing:content:)` (`VerticalEdge`) | 26.0 | /documentation/swiftui/view/safeareabar(edge:alignment:spacing:content:) | `RootView` (until 2026-10-02: now an overlay, see Transition performance) | Like `safeAreaInset`, and it extends the scroll edge effect of scroll views under the bar — content softly fades beneath the tab bar and mini player (replaces Home's and Search's Android gradients). |

## On-device ML (stage 14)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `MLModel.compileModel(at:)` (async) | 16 | /documentation/coreml/mlmodel/compilemodel(at:)-6442s | `ModelManager.install` | The downloaded `.mlpackage` is compiled on the phone; the temporary `.mlmodelc` is moved into `Application Support/Models/<id>/`. |
| `MLModel(contentsOf:configuration:)`, `MLModelConfiguration.computeUnits = .cpuOnly` | 11 / 12 | /documentation/coreml/mlmodel/init(contentsof:configuration:) | `Wav2Vec2Aligner`, `MdxStemSeparator` | CPU only: the configuration the CI parity gate measured, and it keeps working in the background (background GPU needs an entitlement free signing can't carry). |
| `MLModel.prediction(from:)`, `MLDictionaryFeatureProvider(dictionary:)`, `MLFeatureValue(multiArray:)` | 11 | /documentation/coreml/mlmodel/prediction(from:) | aligner, separator | One prediction per 10 s window / 256-frame chunk, inside the owning actor. |
| `MLMultiArray(shape:dataType:)`, `strides`, `withUnsafeMutableBufferPointer(ofType:_:)`, `withUnsafeBufferPointer(ofType:_:)` | 11 / 15.4 | /documentation/coreml/mlmultiarray/withunsafemutablebufferpointer(oftype:_:) | aligner, separator | Inputs filled in place; outputs read through their strides (non-contiguous outputs fall back to the subscript). |
| `URLSessionDownloadTask.countOfBytesClientExpectsToReceive` | 11 | /documentation/foundation/urlsessiontask/countofbytesclientexpectstoreceive | `ModelManager.download` | Size hint for the background session (the catalog pins every model's size). |
| `SHA256()` + `update(data:)` + `finalize()` (CryptoKit, streamed) | 13 | /documentation/cryptokit/sha256 | `ModelManager.sha256Hex` | Every model archive is checked against the SHA-256 pinned in `ModelCatalog` before it is extracted. |
| `URLResourceValues.isExcludedFromBackup` | 5.1 | /documentation/foundation/urlresourcevalues/isexcludedfrombackup | `ModelManager`, `InstrumentalFiles` | Models and rendered instrumentals can be fetched / rendered again. |
| `AVAssetReaderTrackOutput(track:outputSettings:)` with `AVSampleRateKey` / `AVNumberOfChannelsKey` (LPCM float32) | 4.1 | /documentation/avfoundation/avassetreadertrackoutput | `AudioPCMReader` | Decoding, mix-down and sample-rate conversion in one pass: 16 kHz mono for wav2vec2, 44.1 kHz stereo for MDX-Net (Android decodes with MediaCodec and resamples linearly). |
| `vDSP_DFT_zop_CreateSetup`, `vDSP_DFT_Execute`, `vDSP_DFT_DestroySetup`, `vDSP_vsmul` | 4 | /documentation/accelerate/1449930-vdsp_dft_zop_createsetup | `VDSPTransform` | The 6144-point (3 × 2¹¹) complex DFTs of the MDX STFT; inverse scaled by 1/n like PixlAudioCore's `Fft`. |
| `BGContinuedProcessingTaskRequest(identifier:title:subtitle:)`, `.strategy = .fail`, `BGTaskScheduler.submit(_:)` | **26.0** | /documentation/backgroundtasks/bgcontinuedprocessingtaskrequest | `TaisBackgroundRun` | Android's foreground service: a TAIS Studio run continues in the background with a system Live Activity (title, subtitle, progress, cancel). Identifier `io.github.redsn0w1877.pixlaudio.tais-studio` in `BGTaskSchedulerPermittedIdentifiers`; registered lazily before the first submit, as Apple's "Performing long-running tasks on iOS and iPadOS" does. |
| `BGTaskScheduler.register(forTaskWithIdentifier:using:launchHandler:)`, `BGContinuedProcessingTask` (`progress`, `updateTitle(_:subtitle:)`, `expirationHandler`, `setTaskCompleted(success:)`) | 13 / 26.0 | /documentation/backgroundtasks/bgcontinuedprocessingtask | `TaisBackgroundRun` | Registered once (a second registration kills the app). The expiration handler (the person cancelled in the Live Activity) cancels the jobs. |
| `UIApplication.beginBackgroundTask(withName:expirationHandler:)`, `endBackgroundTask(_:)` | 4 | /documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:) | `TaisBackgroundRun` | Fallback when the continued-processing request can't be submitted. |
| `AVPlayer.setRate(_:time:atHostTime:)` with an item time | 6 | /documentation/avfoundation/avplayer/setrate(_:time:athosttime:) | `Deck.start(rate:at:atHostTime:)` | The in-sync switch between a song and its instrumental: the idle deck starts at the playing deck's future media time on the host clock. |

## Transition performance (2026-10-02, branch perf-transitions)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `XCTestCase.measure(metrics:options:block:)`, `XCTMeasureOptions.iterationCount` | 13 | /documentation/xctest/xctestcase/measure(metrics:options:block:) | `UITests/TransitionPerformanceTests` | Five iterations per transition; each iteration returns to its start state. |
| `XCTHitchMetric(application:)` | **26.0** | /documentation/xctest/xcthitchmetric | `TransitionPerformanceTests` | Hitches in the app during the block ("Understanding hitches in your app"). Simulator numbers are indicative only. |
| `XCTOSSignpostMetric.navigationTransitionMetric` | 14 | /documentation/xctest/xctossignpostmetric/navigationtransitionmetric | `TransitionPerformanceTests` (push/pop) | The system's navigation-transition signposts (NavigationStack pushes). |
| `XCTClockMetric()`, `XCTCPUMetric(application:)` | 13 | /documentation/xctest/xctcpumetric | `TransitionPerformanceTests` | Wall clock; the app's CPU time, cycles and instructions. |
| `CGImageDestinationCreateWithData(_:_:_:_:)` + `Data.write(to:options: .atomic)` | 4 | /documentation/imageio/cgimagedestinationcreatewithdata(_:_:_:_:) | `ArtworkPipeline.writeJPEG` | JPEG thumbnails are encoded in memory and written atomically, so the second disk tier never reads a half-written file. |
| `XCUIElement.ElementType.toggle`, `.switch`, `XCUIElementTypeQueryProvider.buttons` / `.sliders` | Xcode 16.3 (module docs) | /documentation/xcuiautomation/xcuielement/elementtype/toggle | `GlassAccessibilityTests` | Controls inside the new glass containers keep their element types: a Toggle combined into its row is a switch (or a toggle). |
| `XCUIElement.waitForNonExistence(timeout:)` | Xcode 16 | /documentation/xcuiautomation/xcuielement/waitfornonexistence(timeout:) | `TransitionPerformanceTests` | A push/pop iteration ends when the pushed page is gone; the song options sheet has closed. |
| `View.animation(_:body:)`, `PlaceholderContentView` | 17.0 | /documentation/swiftui/view/animation(_:body:) | `RootView.tab` | The tab cross-fade's own curve: applies only to the modifiers in `body` (the opacity); the tab bar keeps the selection spring of the same transaction. |
| `Animation.timingCurve(_:_:_:_:duration:)` | 13 | /documentation/swiftui/animation/timingcurve(_:_:_:_:duration:) | `PixlMotion.tabFade` | (0.25, 0.05, 0.45, 0.85) over 0.21 s: a fit of the clamped selection spring's visible part (max error 0.74 % opacity). |
| `View.transaction(value:_:)` | 17.0 | /documentation/swiftui/view/transaction(value:_:) | `RootView.tab` | Hidden tabs drop the 0.45 s album-colour animation (only when `albumPair` changes). |
| `View.overlay(alignment:content:)` | 15.0 | /documentation/swiftui/view/overlay(alignment:content:) | `RootView` | The mini player and tab bar, in place of the `safeAreaBar` around the three stacks: same position, no layout space. That bar's inset never reached the `NavigationStack` pages (Home scrolled to its end and the pushed pages' screenshots show none); since the final review each page reserves the bars' room itself (`BottomBarsClearance`, `safeAreaPadding`). |
| `Shader.compile(as:)`, `Shader.UsageType.shapeStyle` | 18.0 | /documentation/swiftui/shader/compile(as:) | `LyricsShaderWarmup` | Compiles the lyrics background shader ahead of the first lyrics open, built and compiled in a `Task.detached` (off the main actor); arguments match the real call (image, float2, 5 × float4, 5 × float). |
| `UIImage.byPreparingForDisplay()` (async form of `prepareForDisplay(completionHandler:)`) | 15.0 | /documentation/uikit/uiimage/preparefordisplay(completionhandler:) | `EditSongSheet` | A picked photo is decoded off the main thread before the crop sheet presents. |
| `UIGraphicsImageRenderer`, `UIGraphicsImageRendererFormat`, `UIImage` (all `Sendable`) off the main actor | 10 | /documentation/uikit/uigraphicsimagerenderer | `CoverArtCropperSheet.render` | The 1000 px crop and its JPEG are made in a detached task. |
| `UIApplication.beginBackgroundTask(withName:expirationHandler:)`, `endBackgroundTask(_:)` | 4 | /documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:) | `PlaybackServices` | Backgrounding encodes the queue snapshot off the main actor inside a background task. |
| `UIApplication.didReceiveMemoryWarningNotification` | 2 | /documentation/uikit/uiapplication/didreceivememorywarningnotification | `ArtworkPipeline` | Empties the decoded-artwork cache. |

## Liquid-lens tab bar (2026-10-02)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `UISegmentedControl` (`init(items:)`, `selectedSegmentTintColor`, `selectedSegmentIndex`, `sendActions(for:)`) | 13 | /documentation/uikit/uisegmentedcontrol | `LiquidTabBar` | On iOS 26+ its selection is the system liquid lens (clear, swelling, magnifying on touch). Touches overridden so the lens moves on touch down (FabBar technique). |
| `UIGlassEffect` (`isInteractive`), `UIVisualEffectView` | 26.0 | /documentation/uikit/uiglasseffect | `LiquidLensBarView` | The bar's capsule of interactive glass. |
| `UIView.cornerConfiguration` (`.capsule()`) | 26.0 | /documentation/uikit/uiview/cornerconfiguration | `LiquidLensBarView` | Capsule shape of the glass view. |
| `CADisplayLink`, `CAShapeLayer` masks, `CALayer.presentation()` | 3.1 | /documentation/quartzcore/cadisplaylink | `LiquidLensSegmentedControl` | Masks the accent glyph copies to the lens' animated frame; paused when the lens is still. |
| `UIViewRepresentable` | 13 | /documentation/swiftui/uiviewrepresentable | `LiquidTabBar` | Hosts the UIKit bar in SwiftUI. |
| `UIView.animate(springDuration:bounce:initialSpringVelocity:delay:options:animations:completion:)` | 17 | /documentation/uikit/uiview/animate(springduration:bounce:initialspringvelocity:delay:options:animations:completion:) | `LiquidLensBarView.setShape` | Minimizing / restoring the tab bar (2026-10-03): the capsule's width and height constraints animate in UIKit, so the segments, the lens and the accent masks (read from presentation layers) follow every frame. Skipped under Reduce Motion. |
| `View.onScrollGeometryChange(for:of:action:)` | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | `MinimizesTabBarOnScroll` | The clamped offset of each tab root page; the action keeps its anchor in a reference (no view invalidation) and writes `Router.isTabBarMinimized` only when it flips. |
| `UISegmentedControl` as a picker | 13 | /documentation/uikit/uisegmentedcontrol | `LiquidSegmentedPicker` | The song picker's LOCAL / CLOUD switch on the same liquid lens (inline glyphs). |

## Small system menus (2026-10-02)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `Menu(content:label:)`, `.menuStyle(.button)` | 14 / 16 | /documentation/swiftui/menu | `GlassCircleMenu`, `ShapedGlassMenu` | On iOS 26+ the menu morphs out of its button (Liquid Glass). |
| `ButtonStyle.glass` / `.glassProminent`, `.buttonBorderShape(.circle)` | 26.0 / 15 | /documentation/swiftui/primitivebuttonstyle/glass | `GlassCircleMenu` | Apple's glass button, so the morph starts from the system glass. |
| `Picker` with `.pickerStyle(.inline)` inside a `Menu`, `Section(_:)` | 14 | /documentation/swiftui/inlinepickerstyle | `SortMenuSections`, genre Sort By | Options with a checkmark on the current one. |
| `ShareLink(item:label:)` in a menu | 16 | /documentation/swiftui/sharelink | playlist options | Export Playlist (M3U written in a `.task`). |
| `Button(_:systemImage:role:action:)` (`.destructive`) | 17 | /documentation/swiftui/button/init(_:systemimage:role:action:) | menus | Delete playlist in red. |

## Final review fixes (2026-10-03)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.safeAreaPadding(_:_:)` (edge + length) | 17.0 | /documentation/swiftui/view/safeareapadding(_:_:)-5uy5j | `BottomBarsClearance` (every tab root and route) | The room the floating mini player and tab bar cover, added inside each `NavigationStack` page (an inset around the stacks never reached them). Scroll views still extend under the see-through bars; only the scroll extent grows. |
| `@Entry` environment value | 18.0 (Xcode 16 macro) | /documentation/swiftui/entry() | `EnvironmentValues.bottomBarsClearance` | Set per tab stack by `RootView`; equal values don't invalidate readers. |
| `View.sensoryFeedback(_:trigger:condition:)` | 17.0 | /documentation/swiftui/view/sensoryfeedback(_:trigger:condition:) | `pixlHaptic` (every haptic) | Plays only while Settings › Behavior › Haptic feedback is on. |
| `AccessibilityTraits.isModal` via `accessibilityAddTraits(_:)` | 13.0 | /documentation/swiftui/accessibilitytraits/ismodal | full player, queue ⋯ menu, lyrics dialogs | VoiceOver stays inside the modal element. Only on views that are up: the full player gets it only while expanded (`ModalWhileExpanded`) — it is pre-warmed and stays hidden in the hierarchy while collapsed. |
| `View.accessibilityAction(_:_:)` with `AccessibilityActionKind.escape` / `.default` | 13.0 | /documentation/swiftui/accessibilityactionkind/escape | queue menu, lyrics dialogs, setup pager, rows | Two-finger Z closes the overlay or steps back a setup page; the default action mirrors a row's tap. |
| `View.accessibilityActions(_:)` (`@ViewBuilder` named actions) | 16.0 | /documentation/swiftui/view/accessibilityactions(_:) | `SongCard`, album cards, `QueueSongRow` | Select / Deselect, Move up / Move down, Remove from queue — only where they apply. |
| `View.accessibilityRemoveTraits(_:)`, `accessibilityValue(_:)` | 14.0 | /documentation/swiftui/view/accessibilityremovetraits(_:) | song info rows, artist album headers | Info rows without an action aren't buttons; album sections say Expanded / Collapsed. |
| `UIAccessibility.post(notification:argument:)` with `.announcement` / `.screenChanged`, `UIAccessibility.isVoiceOverRunning`, `isReduceMotionEnabled` | 3.0 / 4.0 / 8.0 | /documentation/uikit/uiaccessibility/post(notification:argument:) | `PixlAccessibility` | Toasts are read out; focus moves to the full player once it is past half way, and back after a collapse. Nothing posted while VoiceOver is off. |
| `NSFileCoordinator.coordinate(writingItemAt:options:error:byAccessor:)` (`.forDeleting`), `coordinate(readingItemAt:options:error:byAccessor:)` | 5.0 | /documentation/foundation/nsfilecoordinator | `SongFileRemoval`, `ExternalFiles.importAudio` | Deleting a song deletes its file; an audio file opened from Files is copied into Documents/Imported. |
| `FileManager.copyItem(at:to:)`, `URL.resolvingSymlinksInPath()` | 4.0 | /documentation/foundation/filemanager/copyitem(at:to:) | `ExternalFiles` | A file already inside Documents (opened in place) is not copied. |
| `UIDevice.isBatteryMonitoringEnabled`, `batteryLevel`, `batteryState` | 3.0 | /documentation/uikit/uidevice/batterylevel | `AutomaticStudioRunner` | Android's 40 % / charging rule for unattended work. |
| `UIApplication.didBecomeActiveNotification`, `willResignActiveNotification` | 2.0 | /documentation/uikit/uiapplication/didbecomeactivenotification | `AutomaticStudioRunner` | Automatic studio work runs only while the app is open: resigning active cancels the running unattended job (retried after Android's 2-minute deferral), so it never runs behind the lock screen while audio keeps the app alive. |
| `withObservationTracking(_:onChange:)` | 17 | /documentation/observation/withobservationtracking(_:onchange:) | `AutomaticStudioRunner.observePlayback` | Watches `PlaybackStore.isPlaying` and re-arms itself on the main actor after each change, so an unattended job is cancelled the moment playback starts instead of on the next 30 s check. Unattended jobs never submit a `BGContinuedProcessingTaskRequest`: that system UI is for work the person started. |
| `Bundle.localizations` | 2.0 | /documentation/foundation/bundle/localizations | `AppLocalizations` | The App Language row shows only with more than one localisation. |
| `Shape.inset(by:)` as a larger `contentShape` | 13.0 | /documentation/swiftui/insettableshape/inset(by:) | small circles (⋮, chevrons, glass circles) | 44 pt touch areas without moving the 28–40 pt visuals. |
| `URLResourceKey.contentModificationDateKey` / `fileSizeKey` with `contentsOfDirectory(at:includingPropertiesForKeys:)` | 4.0 | /documentation/foundation/urlresourcekey/contentmodificationdatekey | `ArtworkPipeline.trimDiskCache` | Settings › Library › Album Art Cache Limit trims the oldest thumbnails. |
| `GeometryProxy.safeAreaInsets` (read through `onGeometryChange(for:of:action:)`) | 13.0 | /documentation/swiftui/geometryproxy/safeareainsets | `PlaylistDetailView` | The page's bottom safe area (home indicator + the mini player's `BottomBarsClearance`): the song list ignores the bottom safe area for its edge-to-edge panel, so it pads its end by this. |
| `View.accessibilityHidden(_:)` with a value that changes | 14.0 | /documentation/swiftui/view/accessibilityhidden(_:) | `RootView` (`TabAccessibilityHidden`, the tab bar), queue list | Hides the tabs and the tab bar while the full player is up. Never wrap views that hide themselves with `accessibilityHidden(false)`: an outer `false` around the three tab stacks overrode the hidden tabs' own `true` (CI run 37090433230: nothing on a pushed screen was hittable, the invisible tabs answered the hit tests). Each stack carries a single `accessibilityHidden(!isSelected \|\| isExpanded)`. |

## Taizo redesign and the always-dark lyrics palette (2026-10-03)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `MeshGradient(width:height:points:colors:)` (`[SIMD2<Float>]` points) | 18.0 | /documentation/swiftui/meshgradient | `TaizoOrb` | 3×3 mesh of the theme's fixed roles; the edge midpoints and the centre drift from a `TimelineView(.animation(minimumInterval: 1/24, paused:))` that pauses off screen, when the sheet is gone, in the background, with Reduce Motion and in UI tests. |
| `EllipticalGradient(colors:center:startRadiusFraction:endRadiusFraction:)` | 15.0 | /documentation/swiftui/ellipticalgradient | `TaizoOrb` | Specular highlight, edge shade and glow, sized as fractions so the orb scales with `matchedGeometryEffect`. |
| `@Namespace`, `View.matchedGeometryEffect(id:in:)` | 14.0 | /documentation/swiftui/view/matchedgeometryeffect(id:in:properties:anchor:issource:) | `TaisChatSheet` | The hero orb flies into the header when the conversation starts (one identity). Applied before the `frame`, so the flexible orb takes the interpolated size. |
| `View.safeAreaBar(edge:alignment:spacing:content:)` | 26.0 | /documentation/swiftui/view/safeareabar(edge:alignment:spacing:content:) | `TaisChatSheet` | The header and the composer: content scrolls under them with the system scroll edge effect, and the composer rides the keyboard. |
| `View.onScrollVisibilityChange(threshold:_:)` | 18.0 | /documentation/swiftui/view/onscrollvisibilitychange(threshold:_:) | `TaisChatSheet` | Pauses the hero orb when it scrolls out of view (keyboard up). |
| `View.symbolEffect(_:options:isActive:)` with `.pulse` | 17.0 | /documentation/swiftui/view/symboleffect(_:options:isactive:) | `TaizoOrb` | The sparkles pulse while Taizo is thinking (system-driven). |
| `Color.gradient`, `symbolRenderingMode(.palette)` | 16.0 / 15.0 | /documentation/swiftui/color/gradient | suggestion chips, track rows | Mood discs; two-tone play circles. |
| `Grid`, `GridRow` | 16.0 | /documentation/swiftui/grid | `TaizoArtworkStack` | 2×2 cover mosaic. |
| `View.preferredColorScheme(_:)` + `environment(\.colorScheme, _:)` with re-resolved palettes | 13.0 | /documentation/swiftui/view/preferredcolorscheme(_:) | `alwaysDarkTheme(_:)` (lyrics, sync editor) | Forcing a scheme must also re-resolve `appTheme` / `playerTheme`: the shell resolves them for the system scheme, so a forced-dark screen otherwise hands light roles to the sheets it presents. |

## More Liquid Glass (2026-10-07, owner request)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `PresentationDetent.fraction(_:)` | 16.0 | /documentation/swiftui/presentationdetent/fraction(_:) | `PresentationDetent.tallGlass` (queue, song sheet, AI Daily Mix, Taizo) | One 0.92 detent. Apple: half sheets are inset so content peeks through, and a sheet expanding to full height "transitions to a more opaque appearance" (/documentation/technologyoverviews/adopting-liquid-glass). No documented threshold for a near-full fraction: CI shots decide (0.85 is the fallback). |
| `View.glassEffectTransition(_:)`, `GlassEffectTransition.materialize` | 26.0 | /documentation/swiftui/view/glasseffecttransition(_:), /documentation/swiftui/glasseffecttransition | `QueueSheet`, lyrics sync-offset row (`LyricsChrome`) | The toolbar circles and the Locate / Clear pills fade their glass in and out instead of matching the geometry of a nearby shape (the default for effects within the container's spacing). Applied outside the `glassEffect`, as `glassEffectID` is. |
| `View.glassEffectID(_:in:)` shared by a removed and an inserted view | 26.0 | /documentation/swiftui/view/glasseffectid(_:in:) | `QueueSheet` | The ⋯ circle (closed) and "Save as playlist" (open) carry the same id in one container that never leaves the tree, so the circle morphs into the pill. Apple's sample gives each effect its own id and lets spacing and geometry decide; one id across an if / else mirrors `matchedGeometryEffect` and `GlassPillRow`'s moving selection. Unverified on device: fallback in docs/design.md › Glass expansion. |
| `Glass.clear` (non-interactive) on a `ProgressView` and a `Text` pill | 26.0 | /documentation/swiftui/glass/clear | full player's loading chip, seek bar's format pill | Clear glass over the player's background, like its neighbours; not interactive because neither is a button. |

## Spotify Connect output (2026-10-03, branch `spotify-connect`)
Spotify Web API facts, checked on 2026-10-03 against developer.spotify.com/documentation/web-api (paths below are
under that root). Every Player endpoint "only works for users who have Spotify Premium" and "the order of execution
is not guaranteed when you use this API with other Player API endpoints" (hence one serial command queue and a short
grace period in which polls may show the state from before a command). All of them answer 204 on success and list
401 / 403 / 429.

| Endpoint | Scope | Docs | Used in | Notes |
|---|---|---|---|---|
| `GET /v1/me/player/devices` | `user-read-playback-state` | /reference/get-a-users-available-devices | `SpotifyConnectClient.devices` | `devices[]`: `id` (nullable; "not guaranteed … any cached device_id should periodically be cleared out and refetched"), `is_active`, `is_private_session`, `is_restricted` ("no Web API commands will be accepted by this device"), `name`, `type` (e.g. "computer", "smartphone", "speaker"), `volume_percent` (nullable, 0–100), `supports_volume`. "Some device models are not supported and will not be listed." Re-fetched every time the sheet opens. |
| `GET /v1/me/player` | `user-read-playback-state` | /reference/get-information-about-the-users-current-playback | poller | 200 with `device`, `repeat_state` (off/track/context), `shuffle_state`, `timestamp`, `progress_ms`, `is_playing`, `item` (track or episode, nullable), `currently_playing_type`; **204 = nothing playing anywhere**. Without `additional_types` an episode arrives as `item: null`. |
| `PUT /v1/me/player` | `user-modify-playback-state` | /reference/transfer-a-users-playback | `SpotifyConnectClient.transfer` | Body `device_ids` (required; "only a single device_id is currently supported. Supplying more than one will return 400") + `play` (false keeps the play state). Sent before `play` when the device isn't active, and after a 404 `NO_ACTIVE_DEVICE`. |
| `PUT /v1/me/player/play?device_id=` | `user-modify-playback-state` | /reference/start-a-users-playback | `SpotifyConnectClient.play` | Body `uris` (track URIs), `offset` (`position` zero-based or `uri`), `position_ms`. **No documented limit on `uris`**: PixlAudio sends at most 100 (the Web API's usual batch size) starting at the current entry and re-sends the next window when the device reaches its last entry. The reference says `offset` is "only available when context_uri corresponds to an album or playlist"; PixlAudio sends `{"position": 0}` with `uris` as the shared spec asks — it equals the default (the window starts at the current entry), so a server that ignores it changes nothing. Without a body it resumes. |
| `PUT /v1/me/player/pause`, `POST /v1/me/player/next`, `POST /v1/me/player/previous` | `user-modify-playback-state` | /reference/pause-a-users-playback, /reference/skip-users-playback-to-next-track, /reference/skip-users-playback-to-previous-track | transport | `device_id` query. next/previous are **POST**. PixlAudio uses `next` only inside the sent window; everything else re-sends `play`. Bodyless PUT/POST send `Content-Length: 0`. |
| `PUT /v1/me/player/seek?position_ms=` | `user-modify-playback-state` | /reference/seek-to-position-in-currently-playing-track | scrubber, lock screen | "Must be a positive number. Passing in a position that is greater than the length of the track will cause the player to start playing the next song." |
| `PUT /v1/me/player/volume?volume_percent=` | `user-modify-playback-state` | /reference/set-volume-for-users-playback | hero slider | 0–100 inclusive; only offered when `supports_volume`. |
| `PUT /v1/me/player/shuffle?state=`, `PUT /v1/me/player/repeat?state=` | `user-modify-playback-state` | /reference/toggle-playback-shuffle, /reference/set-repeat-mode-on-users-playback | session start, repeat button | Shuffle is set **off** at session start (PixlAudio's queue is the order; its shuffle reorders the queue and re-sends). Repeat: `track` for repeat-one, `off` otherwise — `context` would loop the sent window from the current entry, so repeat-all wraps in PixlAudio. |
| `GET /v1/search?q=isrc:<ISRC>&type=track` | — | /reference/search | `SpotifyConnectResolver` | "The isrc and track filters can be used while searching tracks." Since Feb 2026 `limit` is 0–10 (default 5); PixlAudio omits it as stage 12 does. Then `title primaryArtist` as free text; only strict matches are kept. |
| Scopes | — | /concepts/scopes | `SpotifyAuth.scopes` | `user-read-playback-state` ("Read your currently playing content and Spotify Connect devices information"), `user-modify-playback-state` ("Control playback on your Spotify clients and Spotify Connect devices"). Logins from before have neither: `SpotifyTokens.scope` (kept across refreshes that omit `scope`) tells them apart, a 403/401 "scope" message as backup. |
| Error object | — | /concepts/api-calls | `SpotifyConnectError.from` | `{"error": {"status", "message", "reason"}}`; today's docs list only `QUOTA_EXCEEDED` for `reason`. The player reasons (403 `PREMIUM_REQUIRED`, 404 `NO_ACTIVE_DEVICE`, 403 `DEVICE_NOT_CONTROLLABLE`, `REMOTE_CONTROL_DISALLOW`, `VOLUME_CONTROL_DISALLOW`, …) come from the older reference's "Player Error Reasons" (web.archive.org snapshot of /reference/object-model, 2020); matched together with the message text ("Premium required"). |
| Rate limits | — | /concepts/rate-limits, /references/changes/july-2026 | `SpotifyConnectClient` | Rolling 30 s window; 429 "will normally include a Retry-After header with a value in seconds" (clamped 1…60 s, 5 s when absent; every call fails fast until then and the poller sleeps it out). July 2026: quota 429 bodies carry `reason: QUOTA_EXCEEDED`; dev-mode quotas count per developer account. |
| Feb 2026 dev-mode changes | — | /references/changes/february-2026 | — | All Player endpoints above stay available; the user object lost `product`, so Premium can't be checked up front — a 403 is the only signal ("Spotify Connect needs Spotify Premium"). Track `external_ids` (ISRC) were reverted back in March 2026. |

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.contextMenu(menuItems:)` | 13 | /documentation/swiftui/view/contextmenu(menuitems:) | player output pill | Long press on "Playing on <device>": Stop playing on <device> (the system menu). **Caution (CI, 2026-10-07):** on the lyrics Translate segment — an interactive-glass button inside a `GlassEffectContainer` — a context menu never opened; holding the segment ran its tap instead. The lyrics segment moved to `Menu(content:label:primaryAction:)` (next row). The output pill is the same kind of control and has no UI test of its hold yet: check it on the phone. |
| `Menu(content:label:primaryAction:)` | 15 | /documentation/swiftui/menu/init(content:label:primaryaction:) | lyrics Translate segment | A tap runs the primary action (show / hide translations, or Translate via AI; the on-device translator was removed 2026-10-26); touch and hold opens the menu (Translate via AI, Show romanization), which morphs out of the segment's glass like `ShapedGlassMenu`. Same styling as that: `.menuStyle(.button)`, `.buttonStyle(.plain)`, then the glass. UI test: `LyricsScreenshotTests.testTranslateMenu` (`press(forDuration:)`). |
| `Toggle(_:systemImage:isOn:)` | 14.0 | /documentation/swiftui/toggle/init(_:systemimage:ison:) | lyrics Translate segment's menu | "Show romanization" as a checkable menu item with its symbol (2026-10-07). |
| `View.accessibilityRepresentation(representation:)` | 15.0 | /documentation/swiftui/view/accessibilityrepresentation(representation:) | lyrics More sheet's switch rows | "Replaces one or more accessibility elements for this view with new accessibility elements"; the representation is hidden and non-interactive. The rows are buttons (Android: the whole row is `clickable`) showing a non-hit-testable `Toggle`; the representation `Toggle(isOn:label:)` keeps them switches with their titles for VoiceOver and UI tests (2026-10-08). |
| `LabelStyle` (custom `makeBody`) with `Label(_:systemImage:)` | 14 | /documentation/swiftui/labelstyle | `MiniPlayerBar` | The mini player's "Playing on <device>" line with a small speaker icon. |
| `Slider(value:in:step:onEditingChanged:)` | 13 | /documentation/swiftui/slider | `SpotifyConnectVolumeSlider` (devices hero, Equalizer volume card) | Sends the device volume on release (and on a VoiceOver adjustment) through the volume lane (2026-10-07; was a 250 ms debounce); follows the device except under the finger. |
| `View.refreshable(action:)` on the devices page | 15 | /documentation/swiftui/view/refreshable(action:) | `DevicesSheet` | Pull to refresh the Connect devices. |

## Streaming speed (2026-10-07, branch `wt/stream`)
Signatures checked against the developer.apple.com documentation pages below. Nothing here runs on the audio render
path. Not yet compiled on CI when written: the first CI run of the branch proves them.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `URLRequest.allowsConstrainedNetworkAccess` | 13 | /documentation/foundation/urlrequest/allowsconstrainednetworkaccess | `StreamFetcher.fetch` | `false` only for the prefetcher's head bytes (R3): "Limit your app's use of constrained network access to user-initiated tasks, and put off discretionary tasks". Playback requests keep `true`. |
| `URLRequest.assumesHTTP3Capable` | 14.5 | /documentation/foundation/urlrequest/assumeshttp3capable | `StreamFetcher.fetch` | Only for `*.googlevideo.com` hosts (R6): "Enables QUIC racing without HTTP/3 service discovery"; TCP when UDP is blocked. Not for Piped hosts. |
| `OSSignposter.emitEvent(_:id:)` | 15 | /documentation/os/ossignposter/emitevent(_:id:) | `PlaybackStartTimings` | Points (category "Streaming": StartBegin/URL/Tracks/Item/Playing/Failed, StreamResolved, StreamFirstChunk) instead of intervals, because the steps cross tasks and queues. `OSSignposter(subsystem:category:)` is in the stage 9 rows. |
| `ContinuousClock.now`, `ContinuousClock.Instant` (`-`, `<`), `Duration.components` | 16 | /documentation/swift/continuousclock | `PlaybackStartTimings`, `InnerTubeService.resolveFresh` | Milliseconds between steps (`seconds * 1000 + attoseconds / 10^15`). |
| `NWPathMonitor()`, `pathUpdateHandler`, `start(queue:)`, `cancel()` | 12 | /documentation/network/nwpathmonitor | `NetworkConditionsMonitor` | Started the first time music plays (never at launch), updates on a utility queue into a `Mutex`. |
| `NWPath.status` (`.satisfied`), `usesInterfaceType(_:)` (`.wifi`, `.wiredEthernet`, `.cellular`), `isExpensive` | 12 | /documentation/network/nwpath | `NetworkConditionsMonitor.conditions(of:)` | Wi-Fi / Ethernet → 2 songs ahead, cellular or metered → 1 (PixlNet `StreamPrefetchPolicy`). |
| `NWPath.isConstrained` | 13 | /documentation/network/nwpath/isconstrained | `NetworkConditionsMonitor` | Low Data Mode → nothing prepared early. |
| `@concurrent` (Swift 6.2) | — (language) | SE-0461, github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md | `StreamFetcher.prefetch`, `YouTubePrefetcher.prepare` | Prefetch downloads and Spotify matching never run on the main actor (approachable concurrency would put them there). Same pattern as `AudioPCMReader.read`. |
| `withThrowingTaskGroup(of:returning:body:)`, `ThrowingTaskGroup.addTask` / `next()` / `cancelAll()` (PixlNet) | 13 | /documentation/swift/withthrowingtaskgroup(of:returning:isolation:body:) | `ChainedYouTubeStreamResolver.resolveHedged` (R8), `TrackMatcher.findMatchFanOut` (R11) | Standard library; builds and tests on Linux and Windows. |
| `FileManager.setAttributes(_:ofItemAtPath:)` (`.modificationDate`) | 2 | /documentation/foundation/filemanager/setattributes(_:ofitematpath:) | `StreamingSpeedTests` (AppTests only) | Ages the saved client table to test the six-hour gate (R4). |


## On-device AI by default (2026-10-07, local AI phase 1)

The on-device model is the default for every AI feature (`OnDeviceAI`, `OnDevicePlaylistCurator`,
`OnDeviceLyricsTranslator`, `HomeAIGreeter`; plan local-ai option A). Paths under https://developer.apple.com. Nothing
here is exercised on CI's simulators (no system language model): it compiles on both lanes, and the behaviour waits
for Hoa's iPhone (docs/handoff/2026-10-07-local-ai.md).

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `SystemLanguageModel(useCase:guardrails:)`, `.UseCase.general`, `.Guardrails.permissiveContentTransformations` | 26.0 | /documentation/foundationmodels/systemlanguagemodel/guardrails/permissivecontenttransformations | `OnDeviceModel.permissive` | String answers only (chat, intros, greetings, translation): explicit song titles and lyrics don't throw a guardrail violation. Guided output keeps `.default`. `SystemLanguageModel` is `Sendable`, so the two models are shared `static let`s. |
| `SystemLanguageModel.contextSize` | 26.0 (`@backDeployed(before: iOS 26.4)`) | /documentation/foundationmodels/systemlanguagemodel/contextsize | `OnDeviceModel.contextSize` | ≤ 0 is read as the documented 4,096. |
| `SystemLanguageModel.tokenCount(for: Instructions) async throws -> Int`, `Instructions { … }` (builder with a `String`) | **26.4** | /documentation/foundationmodels/systemlanguagemodel/tokencount(for:) | `OnDeviceModel.tokenCount` | `nonisolated(nonsending)`; inside `if #available(iOS 26.4, *)` (not an iOS 27 API, so not in Compat27); below 26.4 `OnDeviceText.estimatedTokens`. The builder form with a `String` expression is the WWDC25 sample's (`Instructions { "…"; landmark.description }`). |
| `SystemLanguageModel.supportsLocale(_:)` (default `Locale.current`) | 26.0 | /documentation/foundationmodels/systemlanguagemodel/supportslocale(_:) | `OnDeviceModelRow` | Preferred over `supportedLanguages` (takes language fallbacks into account). |
| `LanguageModelSession(model:tools:instructions:)` (String instructions), `prewarm(promptPrefix:)` | 26.0 | /documentation/foundationmodels/languagemodelsession/prewarm(promptprefix:) | `OnDeviceAI` | Same String overload as `LanguageModelSession(instructions:)` (row above, stage 13) with the defaulted `model:`/`tools:` passed. Prewarm only when a sheet opens (Apple: at least a second before the request). |
| `Tool` (`name`, `description`, `Arguments: @Generable`, `call(arguments:) async throws -> String`) | 26.0 | /documentation/foundationmodels/tool | `LibraryLookupTool` (Taizo's `searchLibrary`) | `nonisolated struct` so the conformance isn't main-actor isolated; the library is read through a `@MainActor @Sendable` closure and grouped in a `@concurrent` helper. Output `String` as in Apple's `FindPointsOfInterestTool` sample. |
| `DynamicGenerationSchema(type:guides:)`, `(arrayOf:minimumElements:maximumElements:)`, `(name:description:properties:)`, `DynamicGenerationSchema.Property(name:description:schema:isOptional:)` | 26.0 | /documentation/foundationmodels/dynamicgenerationschema | `OnDeviceAI.pickNumbers`, `.plan` | Runtime min/max counts and ranges (a `@Guide` is static). Object root `{"picks":[Int]}`. |
| `GenerationGuide.range(_: ClosedRange<Int>)`, `.anyOf(_: [String])` | 26.0 | /documentation/foundationmodels/generationguide/range(_:) | `OnDeviceAI.pickNumbers`, `.plan` | The `Int` overload is a documented sibling of the `Decimal` one (`range(_:)-1es6b`). `anyOf` restricts the plan's genres and artists to the library's own top values. |
| `GenerationSchema(root:dependencies:) throws` | 26.0 | /documentation/foundationmodels/generationschema/init(root:dependencies:) | `OnDeviceAI` | |
| `LanguageModelSession.respond(to:schema:includeSchemaInPrompt:options:)` → `Response<GeneratedContent>`, `GeneratedContent.jsonString` | 26.0 | /documentation/foundationmodels/generatedcontent/jsonstring | `OnDeviceAI` | The answer is read from `jsonString` with `JSONSerialization` (no reliance on `[Int]`'s `ConvertibleFromGeneratedContent`). String prompt overload like `respond(to:options:)`. |
| `GenerationOptions.SamplingMode.greedy` | 26.0 | /documentation/foundationmodels/generationoptions/samplingmode-swift.struct/greedy | `OnDeviceAI` (intros, plans, translation) | Through `GenerationOptions(sampling:temperature:maximumResponseTokens:)` (deprecated in the iOS 27 SDK for `init(samplingMode:…)`, which is `@backDeployed(before: iOS 27.0)` and so missing from the Xcode 26 lane's SDK: a deprecation warning on xcode-27). |
| `LanguageModelSession.GenerationError` (+ `.decodingFailure`, `.unsupportedGuide` via `default`) | 26.0, deprecated 27.0 | /documentation/foundationmodels/languagemodelsession/generationerror | `OnDeviceModel.failure(for:)` | Mapped first; deprecation warnings on xcode-27 (warnings aren't errors in this project). |
| (Compat27 only) `LanguageModelError` (`.contextSizeExceeded`, `.guardrailViolation`, `.refusal`, `.unsupportedLanguageOrLocale`, `.rateLimited`, `.timeout`; `@nonexhaustive`) | **27.0** | /documentation/foundationmodels/languagemodelerror | `Compat27.onDeviceFailure` | Behind `#if compiler(>=6.4)` + `if #available(iOS 27, *)`; `default` covers the other and future cases. Which error type an app built for 26.1 receives on iOS 27 isn't documented, so both are mapped. |
| (Compat27 only) `LanguageModelSession.Error.concurrentRequests` | **27.0** | /documentation/foundationmodels/languagemodelsession/error | `Compat27.onDeviceFailure` | |
| (Compat27 only) `SystemLanguageModel.Error` (`.assetsUnavailable`) | **27.0** | /documentation/foundationmodels/systemlanguagemodel/error | `Compat27.onDeviceFailure` | Read as "still downloading". |
| `NLLanguageRecognizer()`, `processString(_:)`, `dominantLanguage` (`NLLanguage.rawValue`) | 12 | /documentation/naturallanguage/nllanguagerecognizer | `OnDeviceLyricsTranslator.live` | First use of NaturalLanguage: lyrics already in the device language are recognised without a model call. Codes compared without script or region (`zh-Hans` → `zh`). |
| `withTaskCancellationHandler(operation:onCancel:)`, `withCheckedThrowingContinuation` | 13 | /documentation/swift/withtaskcancellationhandler(operation:oncancel:isolation:) | `OnDeviceAI` per-feature queue | Cancellation-aware waiting, so a Taizo timeout or a closed sheet doesn't leave a request queued behind the model. |

## Accent colour (2026-10-07, iOS-only owner request)
Checked against the developer.apple.com documentation JSON on 2026-10-07 (the plan's research, `accent-color.json`).
None needs iOS 27, so nothing goes through `Compat27.swift`.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `ColorPicker(_:selection:supportsOpacity:)` (`StringProtocol` title, `Binding<Color>`) + `.labelsHidden()` | 14.0 | /documentation/swiftui/colorpicker | `AccentColorRow` (Custom) | `supportsOpacity: false` "strips out opacity from any color set programmatically or selected". The binding changes on every drag step in the system picker, so the row commits after a 180 ms pause (`.task(id: picked)` + `Task.sleep(for:)`; a cancelled sleep commits nothing). |
| `Color.resolve(in:)` → `Color.Resolved` (`red`, `green`, `blue`: `Float`, sRGB, extended range) | 17.0 | /documentation/swiftui/color/resolve(in:), /documentation/swiftui/color/resolved/red | `AccentPalette.hex(_:)` | A picked colour → `"#RRGGBB"`: components clamped to 0…1 and rounded to 8 bits (`linearRed` & co. are the linear ones, not used). |
| `EnvironmentValues.init()` | 13.0 | /documentation/swiftui/environmentvalues/init() | `AccentPalette.hex(_:)` | Resolves the (static, single-variant) picker colour without `@Environment(\.self)`, which would re-render the row on every environment change. |
| `View.tint(_:)` (`Color?`) | 15.0 | /documentation/swiftui/view/tint(_:) | `RootView` (shell, sheets, covers), `alwaysDarkTheme`, ~90 controls | In use since stage 4 but missing from this ledger. "Use this method to override the default accent color for this view". A presentation doesn't take the tint of a modifier inside its `.sheet` / `.fullScreenCover`, so the shell re-applies it in each presentation's content; `alwaysDarkTheme` re-tints with the dark tone. |
| `UIView.tintColor` set on each `UIWindow` | 7.0 | /documentation/uikit/uiview/tintcolor | `WindowTint.apply` (from `RootView`'s `onChange(of: accentPair, initial: true)`) | "The first nondefault tint color value in the view's hierarchy, ascending from … the view itself": UIKit-presented alerts, dialogs and menus can follow the accent. Whether iOS 26/27's glass alerts show it is an on-phone check (fallback: `UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor`). |
| `UIColor(dynamicProvider:)` | 13.0 | /documentation/uikit/uicolor/init(dynamicprovider:) | `AccentPalette.dynamicPrimary` | Light/dark `primary` for the window tint. Built in a nonisolated function from two precomputed `UIColor`s (Sendable), so the provider carries no main-actor check if UIKit resolves it elsewhere. |
| `UIColor(red:green:blue:alpha:)` | 2.0 | /documentation/uikit/uicolor/init(red:green:blue:alpha:) | `AccentPalette.uiColor(argb:)` | sRGB components from ARGB; avoids `UIColor(Color)` in nonisolated code. |
| `UIApplication.connectedScenes`, `UIWindowScene.windows` | 13.0 | /documentation/uikit/uiwindowscene/windows | `WindowTint` | One scene (`UIApplicationSupportsMultipleScenes: false`). |
| `UIColor.resolvedColor(with:)`, `UITraitCollection(userInterfaceStyle:)`, `UIColor.getRed(_:green:blue:alpha:)` | 13.0 / 12.0 / 5.0 | /documentation/uikit/uicolor/resolvedcolor(with:) | `AccentColorTests` | The window tint resolves to the scheme's light and dark `primary`. |
| `XCTNSPredicateExpectation(predicate:object:)`, `XCTWaiter().wait(for:timeout:)`, `XCUIElement.isSelected` | — | /documentation/xctest/xctnspredicateexpectation | `SettingsScreenshotTests.testAppearanceAccentTapGreenLight` | Waits until the tapped swatch reports the `.isSelected` trait. |

## Player fixes (2026-10-07, branch `wt/player`)
No API is new to the app; these are now load-bearing in the full player and were not in the ledger yet.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.layoutPriority(_:)` | 13 | /documentation/swiftui/view/layoutpriority(_:) | `PlayerTopBar` (also `SongOptionsSheet`) | Acts among the siblings of the immediate parent stack only: "A parent layout offers the child views with the highest layout priority all the space offered to the parent minus the minimum space required for all its lower-priority children." So it sits on the top bar's right-hand cluster (the `Spacer`'s sibling), not on the output pill. |
| `View.frame(minWidth:idealWidth:maxWidth:minHeight:idealHeight:maxHeight:alignment:)` with only a minimum width | 13 | /documentation/swiftui/view/frame(minwidth:idealwidth:maxwidth:minheight:idealheight:maxheight:alignment:) | output pill | With a minimum and no maximum the frame hugs its content (at least the minimum); with both, it takes the proposal clamped (the old pill rendered 58 pt icon only). |
| `View.truncationMode(_:)` (`.tail`) | 13 | /documentation/swiftui/view/truncationmode(_:) | output pill (also `GenreBrowseView`) | A long device name ends in an ellipsis. |
| `observationIgnored` lookups read with a tracked property (`_ = revision`) | 17 | /documentation/observation/observationignored() | `LibraryStore.observedSong(id:)` | `@ObservationIgnored` "disables observation tracking of a property": reading the tracked `revision` first makes a body depend on the next edit. |
| `XCTNSPredicateExpectation(predicate:object:)`, `XCTWaiter.wait(for:timeout:)` | Xcode 8 | /documentation/xctest/xctnspredicateexpectation | `UITests/PlayerScreenshotTests` | Waits for `isHittable` / `isSelected == false` on a heart. |

## Logo and launch screen (2026-10-07, branch `wt/logo`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| App icon Dark and Tinted appearances: single-size `AppIcon.appiconset` entries (`idiom` universal, `platform` ios, `size` 1024x1024) with `appearances: [{appearance: luminosity, value: dark}]` / `value: tinted` | 18 (Xcode 16) | /documentation/xcode/configuring-your-app-icon | `AppIcon.appiconset` | "Provide your tinted app icon as a grayscale image. Provide your dark app icon with a transparent background so the system-provided background can show through." Any stays opaque. Same `luminosity` syntax as `AccentColor.colorset`. Validated by actool on CI. |
| Image set with a `luminosity` `dark` appearance (@2x/@3x PNGs), `Image(_:)` | 13 | /documentation/xcode/asset-management | `BrandMark` | Light/dark logo tile; also the launch image. |
| `Image(_:)` SVG template image set + `renderingMode(.template)` | 13 | /documentation/xcode/asset-management | `BrandGlyph` | Same mechanism as `GenreArt.xcassets` (Stage 7c), tinted by `foregroundStyle`. |
| `UILaunchScreen` subkeys `UIImageName`, `UIColorName`, `UIImageRespectsSafeAreaInsets` | 14 | /documentation/bundleresources/information-property-list/uilaunchscreen | `project.yml` | Asset-catalog names `BrandMark` and `LaunchBackground` (a colour set with a dark appearance). iOS caches launch screens; a changed one can need a reboot. |

## Main health (2026-10-07, branch `s21-main-health`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `accessibilityElementsHidden` (UIKit, on a `UIView`) | 5.0 | /documentation/objectivec/nsobject-swift.class/accessibilityelementshidden | `LiquidTabBar` (also `SyncTapScreen`) | Hides the tab bar's UIKit segments while the full player covers them. SwiftUI's `accessibilityHidden(true)` around the `UIViewRepresentable` left them answering accessibility hit tests (CI hierarchy dumps and synthesized-event records, 2026-10-07). |
| `XCUICoordinate.tap()` from `XCUIElement.coordinate(withNormalizedOffset:)` (0.5, 0.5) | Xcode 7 | /documentation/xctest/xcuicoordinate/tap() | `UITests/PlayerScreenshotTests` favourite tests | Taps the element's centre, where a finger lands. `XCUIElement.tap()` taps its *hit point*, which XCUITest picks from accessibility hit tests: with other elements answering under the toggle row it was the frame's top-left corner, outside a toggle that is on. |
| `View.fixedSize()` | 13 | /documentation/swiftui/view/fixedsize() | `QuickFillSheet` toolbar, `SaveQueueAsPlaylistSheet` top bar | The pills keep their one-line ideal size; the flexible sibling (spacer or genre capsule) takes what is left. |
| `ViewThatFits(in: .horizontal)` | 16 | /documentation/swiftui/viewthatfits | No longer used (tried on this branch, removed again) | Picks the first child whose ideal width fits, else the last child. Beside "Deselect all" on a 402 pt iPhone no title style fitted (CI showed the last one, titleLarge, still truncated), so the title moved to its own row as on Android (`MediumTopAppBar`), and Quick Fill's songs step dropped the status, as Android has none. |

## Spotify Connect volume buttons (2026-10-07, branch `s17-connect-volume`)
Owner request: the phone's volume buttons change the Connect speaker's volume while PixlAudio is open. **iOS has no
API for this.** Apple staff point to key-value observing `outputVolume` to *notice* presses
(developer.apple.com/forums/thread/765821) and say it is read-only, so it can't be *set*
(/forums/thread/756484). What PixlAudio does on top of that is long-standing community practice but **undocumented
behaviour**, not an API contract: it can stop working with any iOS update, and the Simulator can't change the volume
at all (MPVolumeView docs), so none of it is proven until Hoa's iPhone runs it. Everything is checked live and
degrades on its own; Settings › Developer › Diagnostics › "Volume Buttons (Spotify Connect)" shows the mode.

- **Re-centre** (option A): set the phone's volume back after each press through the `UISlider` inside a
  `MPVolumeView`. Apple DTS, 2020: "There's no supported way to change the system volume programmatically. Digging
  into the MPVolumeView view hierarchy wasn't a reliable way to do this, and (as you've seen) it generally doesn't
  work now." (/forums/thread/649183, an AirPlay question). Spotify lost its own version of this feature in 2024 (the
  deprecated `MPMusicPlayerController` volume setter, reportedly shut down in iOS 17.6; not used here). PixlAudio
  checks each reset: when `outputVolume` doesn't come back within 500 ms it switches to…
- **Relative** (option B, public APIs only): presses still count, the phone's own volume moves with them, and at
  full or silent no further change is reported, so a toast points to the slider in Devices.
- **System pop-up:** an `MPVolumeView` in the window keeps the system volume pop-up away (b4x 2016/2019,
  JPSVolumeButtonHandler). Not documented, not verified for the iOS 26/27 pop-up. PixlAudio places it 1×1 pt in the
  window's top-left corner, clipped, alpha 0.01 (reports differ on off-screen frames; hidden or alpha 0 never works).
- Known iOS 18+ `outputVolume` problems (stale after a session reactivation, a first read of 0, values rounded to
  ~0.05): the start value is read from the hidden slider after a layout pass, the session is kept through Control
  Center pulls, and the press/echo windows allow for the rounding (`SpotifyConnectVolumeKeys`).

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `NSObject.observe(_:options:changeHandler:)` with `[.old, .new]` on `AVAudioSession.outputVolume`, `NSKeyValueObservedChange.oldValue` | 6 / Swift 4 | /documentation/avfaudio/avaudiosession/outputvolume | `SpotifyConnectVolumeButtons` | Extends the `.new`-only use (`SystemVolumeObserver`). The handler is built nonisolated and hops with `DispatchQueue.main.async` (not `Task`) so changes stay in order for the echo matching. |
| `MPVolumeView(frame:)` added to the key window, `alpha` 0.01, `clipsToBounds`, `isUserInteractionEnabled = false`, `accessibilityElementsHidden` | 2 | /documentation/mediaplayer/mpvolumeview | `SpotifyConnectVolumeButtons` | **Undocumented effect:** keeps the system volume pop-up away while it is in the window (PixlAudio's glass pop-up shows instead). Added on start, removed in the background / when the session ends. Window lookup as `PoTokenGenerator` (`UIWindowScene.keyWindow`). |
| `UISlider.setValue(_:animated:)` + `UIControl.sendActions(for: .valueChanged)` on MPVolumeView's internal slider | 2 / 2 | /documentation/uikit/uislider/setvalue(_:animated:) | `SpotifyConnectVolumeButtons` (re-centre, restore) | **Undocumented hierarchy** (searched recursively, never assumed); DTS says it "generally doesn't work now". Guarded by the 500 ms echo check → relative mode. `sendActions(for:)` was already ledgered (tab bar); this is a new use. |
| `AVAudioSession.secondaryAudioShouldBeSilencedHint`, `silenceSecondaryAudioHintNotification` | 8 | /documentation/avfaudio/avaudiosession/secondaryaudioshouldbesilencedhint | `SpotifyConnectVolumeButtons` | "Whether another app, with a nonmixable audio session, is playing audio": PixlAudio never activates its session over it. The notification reaches only foreground apps with an active session, so a skipped start is retried when the app becomes active again. |
| `UIApplication.applicationState` | 4 | /documentation/uikit/uiapplication/applicationstate | `SpotifyConnectVolumeButtons` (also `AutomaticStudioRunner`, unledgered until now) | Presses count only while `.active` (Control Center makes the app inactive). |
| `UIApplication.willResignActiveNotification` / `didBecomeActiveNotification` / `didEnterBackgroundNotification`, `AVAudioSession.routeChangeNotification` / `interruptionNotification` | 2–6 | (ledgered) | `SpotifyConnectVolumeButtons` | New uses: pause and restore the phone's volume on resign-active, re-read on return, stop in the background; re-anchor on a route change or an interruption's end. |
| `PUT /v1/me/player/volume` | — | developer.spotify.com /reference/set-volume-for-users-playback | `SpotifyConnectController` volume lane | Now driven by the buttons too: the first change at once, then at most one request every 300 ms with the latest value, one in flight, Retry-After waited out quietly (one toast per gate ≥ 3 s), polls ignored for 3 s after a change (1.5 s after the device accepted it). |

## Downloadable local AI model (2026-10-07, local AI phase 2)

Settings › AI features › "Use downloaded AI model" (`LocalModelRuntime`, `CoreMLCausalModel`, `LocalModelAI`): a
stateful Core ML program (Qwen2.5 1.5B Instruct, `ci/ml/convert_llm.py`) run with PixlNet's own tokenizer and sampler.
Paths under https://developer.apple.com. The simulator smoke test (`AppTests/LocalModelTests`) runs a tiny model made
by the same conversion; the real model's speed and answers wait for Hoa's iPhone.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `MLModel.makeState() -> MLState` | 18.0 | /documentation/coreml/mlmodel/makestate() | `CoreMLCausalModel` | A new state is all zeros; one per loaded model, kept across requests (prefix reuse) and replaced by `resetState()`. |
| `MLState` (`Sendable`) | 18.0 | /documentation/coreml/mlstate | `CoreMLCausalModel` | "Predictions that share the same MLState must be serialized": only `LocalModelRuntime`'s serial queue touches it. Its buffers are never read or written by the app (`withMultiArray(for:_:)` unused). |
| `MLModel.prediction(from:using:options:)` (synchronous; `options` has no default) | 18.0 | /documentation/coreml/mlmodel/prediction(from:using:options:) | `CoreMLCausalModel.step` | Called from a non-async function on the runtime's queue, so the synchronous overload is the one picked; `MLPredictionOptions()` passed explicitly. The async overload names its first parameter `input` and defaults `options`. |
| `MLMultiArray(shape:dataType:)` with `.float16`, `withUnsafeMutableBufferPointer(ofType: Float16.self)`, `withUnsafeBufferPointer(ofType: Float16.self)` | 16.0 | /documentation/coreml/mlmultiarraydatatype/float16 | `CoreMLCausalModel` | The causal mask (0 / -inf) and the logits. Output read through its strides; float32 output handled too. |
| `MLModelConfiguration.computeUnits = .cpuAndGPU` / `.cpuOnly` | 12.0 | /documentation/coreml/mlcomputeunits | `LocalModelRuntime` | GPU first (flexible shapes don't suit the Neural Engine); NaN logits once → reload on the CPU (what the CI parity gate measured) for the rest of the launch. Foreground only: background GPU work needs an entitlement free signing can't carry. |
| `MLModelDescription.metadata[.creatorDefinedKey]` (`[String: String]`) | 11.0 | /documentation/coreml/mlmodelmetadatakey/creatordefinedkey | `CoreMLCausalModel` | `pixl.context`, `pixl.maxQuery`, `pixl.vocab` written by the conversion; the catalog's constants are the fallback. |
| `DispatchQueue(label:qos:)`, `async(execute:)`, `asyncAfter(deadline:execute:)` with `DispatchWorkItem` | 8.0 | /documentation/dispatch/dispatchqueue | `LocalModelRuntime` | Generation runs on its own serial queue (never on the main thread or a Swift concurrency thread); bridged with `withCheckedThrowingContinuation` + `withTaskCancellationHandler` (a lock-guarded flag the generator checks before every model step; a request cancelled while it waits for the queue is answered with `CancellationError` at once by `PendingRequest`). Idle unload after 180 s. |
| `NotificationCenter.addObserver(forName:object:queue:using:)` with `"UIApplicationDidReceiveMemoryWarningNotification"` and `"UIApplicationDidEnterBackgroundNotification"` | 4.0 | /documentation/foundation/notificationcenter/addobserver(forname:object:queue:using:) | `LocalModelRuntime` | By name, as `ArtworkPipeline` does (the runtime isn't main-actor isolated). A memory warning or going to the background releases the model. |
| `ByteCountFormatter.string(fromByteCount:countStyle:)` | 6.0 | /documentation/foundation/bytecountformatter | `ModelCatalog.formattedSize` | The download and installed sizes in Settings. |

## Cloud Studio app side (2026-10-07, branch `s20-cloud-studio`; iOS-first)
First uses in the app (several came with the preparer and transfer-session commits on this branch). The worker side
(Python, RunPod) is on `s19-cloud-worker`.

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `Scene.backgroundTask(_:action:)` with `BackgroundTask.urlSession(_:)` (`BackgroundTask<Void, Void>`) | 16 | /documentation/swiftui/backgroundtask/urlsession(_:) | `PixlAudioApp` → `CloudStudio.transferSessionWake()` | Declaration checked on the docs JSON: `static func urlSession(_ identifier: String) -> BackgroundTask<Void, Void>`. SwiftUI completes the system's handler when the action returns, so the action recreates the session (`CloudTransfers.shared`), waits for `urlSessionDidFinishEvents` (20 s cap), then submits what is ready. |
| `BackgroundTask.appRefresh(_:)` for `io.github.redsn0w1877.pixlaudio.refresh` | 16 | /documentation/swiftui/backgroundtask/apprefresh(_:) | `PixlAudioApp` → `CloudStudio.backgroundRefresh()` | The identifier was declared in `BGTaskSchedulerPermittedIdentifiers` and unused; requested about 15 min out (`CloudBackground.scheduleRefresh`, `BGAppRefreshTaskRequest` already in the ledger) only while jobs are in flight. |
| `URLSessionConfiguration.background(withIdentifier:)`, `sessionSendsLaunchEvents`, `isDiscretionary = false`, `allowsConstrainedNetworkAccess = false` | 8 / 7 / 7 / 13 | /documentation/foundation/urlsessionconfiguration/background(withidentifier:) | `CloudTransfers` (`io.github.redsn0w1877.pixlaudio.cloud`) | Only presigned R2 URLs go through it (a background request is persisted with its headers). Transfers created while the app is in the background are discretionary whatever `isDiscretionary` says (/documentation/foundation/urlsessionconfiguration/isdiscretionary). |
| `URLSession.uploadTask(with:fromFile:)`, `URLSessionTaskDelegate.urlSession(_:task:didSendBodyData:totalBytesSent:totalBytesExpectedToSend:)` | 7 | /documentation/foundation/urlsession/uploadtask(with:fromfile:) | `CloudTransfers.upload` | Background sessions take file uploads only; the prepared file lives in `Application Support/CloudStudio/uploads` (inside the container, readable by the daemon). |
| `URLRequest.allowsExpensiveNetworkAccess` | 13 | /documentation/foundation/urlrequest/allowsexpensivenetworkaccess | `CloudTransfers` | Follows Settings › Cloud processing › Use cellular data (off by default). |
| `URLSessionDelegate.urlSessionDidFinishEvents(forBackgroundURLSession:)`, `NSURLErrorBackgroundTaskCancelledReasonKey` / `NSURLErrorCancelledReasonUserForceQuitApplication` | 7 | /documentation/foundation/urlsessiondelegate/urlsessiondidfinishevents(forbackgroundurlsession:) | `CloudTransfers` | A force-quit cancels the transfers; the row then says so. |
| `withCheckedContinuation(isolation:function:_:)` | 13 | /documentation/swift/withcheckedcontinuation(isolation:function:_:) | `CloudTransfers.waitForBackgroundEvents`, `CloudStudio.pump()` | A call while a pass runs waits for that pass (and one more); a `OnceFlag` resumes the wake's continuation once (events or timeout). |
| `HMAC<SHA256>.authenticationCode(for:using:)`, `SymmetricKey(data:)` (CryptoKit) | 13 | /documentation/cryptokit/hmac | `CloudPlatform.hmac` | Injected into PixlNet's `S3Signer` (SigV4 presigning for R2; PixlCore has no CryptoKit). |
| `SHA256()` streamed + `SHA256.hash(data:)` | 13 | /documentation/cryptokit/sha256 | `CloudPlatform.fileDigest` / `sha256Hex` | Uploads and downloaded results are hashed in 1 MiB slices (never the whole song in memory); `lyrics.json` in one go. |
| `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | 4 | /documentation/security/ksecattraccessibleafterfirstunlockthisdeviceonly | `KeychainStore.set(_:for:thisDeviceOnly:)`, `CloudKeychain` | The RunPod key and the R2 key pair never migrate to another device or into a backup, and stay readable by background wakes after the first unlock. |
| `AVAssetReaderTrackOutput(track:outputSettings:)` (float32 interleaved 44.1 kHz stereo) + `AVAudioFile(forWriting:settings:commonFormat:interleaved:)` with `kAudioFormatFLAC` | 4 / 8 (FLAC encode 11) | /documentation/avfoundation/avassetreadertrackoutput | `CloudAudioPreparer` | Everything but AAC-LC is decoded with the player's decoder and written as 16-bit FLAC (falls back to FLAC without the bit-depth hint, then 16-bit WAV). The decoded frame count is the import's priming reference. |
| `AVAudioFile.fileFormat` + `AVAudioFormat.streamDescription` (`mFramesPerPacket`) | 8 | /documentation/avfaudio/avaudioformat/streamdescription | `CloudAudioPreparer.decode` | The FLAC encoder pads a short last packet (CI: a 3-second tone read back as 29 x 4,608 frames, 1,332 more than written) and decoders disagree on trimming it, so the upload ends on a whole packet of silence; when the format gives no packet size, the read-back count sets the silence and the file is written once more. `frames` is always the phone's read-back of the written file. |
| `AVAssetExportSession` passthrough `export(to:as:)` (already in the ledger) | 13 | /documentation/avfoundation/avassetexportsession/export(to:as:isolation:) | `CloudAudioPreparer` | Music-library AAC items; a refused passthrough falls back to the FLAC decode. |
| `CMAudioFormatDescriptionGetStreamBasicDescription`, `CMSampleBufferGetNumSamples`, `CMBlockBufferCopyDataBytes` | 4 | /documentation/coremedia/cmaudioformatdescriptiongetstreambasicdescription(_:) | `CloudAudioPreparer` | AAC-LC detection (format id and core rate ≥ 32 kHz, else possibly HE-AAC) and frame counting. |
| `Calendar.dateInterval(of:for:)` (`.month`) | 10 | /documentation/foundation/calendar/dateinterval(of:for:) | `CloudPlatform.localMonthStartMs` | The $3 monthly cap resets on the 1st of the local month. |
| `FileManager.replaceItemAt(_:withItemAt:)` (already in the ledger) | 4 | — | `CloudStudio.moveAtomically` | A verified result replaces an earlier one in `Stems/` in one step. |
| `URLSessionConfiguration.ephemeral` for RunPod (`Authorization: Bearer`) and the bucket's small presigned requests | 7 | /documentation/foundation/urlsessionconfiguration/ephemeral | `CloudPlatform.apiSession` | No cookies or cache; RunPod calls never go through the background session (design §5). |

## Built-in cloud keys (2026-10-08, branch `s23-baked-keys`)
Unlocks `App/Resources/CloudDefaults.enc` (PixlAudio's built-in cloud keys; format in PixlNet `CloudDefaultsBlob`).

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AES.GCM.SealedBox(nonce:ciphertext:tag:)`, `AES.GCM.Nonce(data:)` (CryptoKit) | 13 | /documentation/cryptokit/aes/gcm/sealedbox/init(nonce:ciphertext:tag:) | `CloudDefaultsCrypto.open` | The blob is `PXCD1` + 12-byte nonce + ciphertext + 16-byte tag (what Node's `aes-256-gcm` writes); a wrong key, a changed byte or a short file all throw and count as no built-in keys. |
| `AES.GCM.open(_:using:)` with `SymmetricKey(data:)` (32 bytes, AES-256) | 13 | /documentation/cryptokit/aes/gcm/open(_:using:) | `CloudDefaultsCrypto.open` (from the `CloudBuiltInKeys` actor, once, off the main thread) | The key comes from the build's XOR shares (`CloudDefaultsKeyShares.combine`); the plaintext is decoded and dropped, only the parsed config stays in memory. |
| `AES.GCM.seal(_:using:nonce:)`, `SealedBox.nonce` / `.ciphertext` / `.tag` | 13 | /documentation/cryptokit/aes/gcm/seal(_:using:nonce:) | `CloudDefaultsCrypto.seal` (AppTests only) | Round trips in `CloudDefaultsTests`; the real blobs are written by `tools/cloud/bake-cloud-keys.mjs`, and a Node-written fixture checks that both agree. |

## Performance batch (2026-10-08, branch `perf-ios-oct8`)
Launch, library, artwork, player and Spotify-matcher speed-ups (docs/performance.md › Launch, library and artwork).

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `ModelContext.fetchCount(_:)` | 17 | /documentation/swiftdata/modelcontext/fetchcount(_:) | `PersistenceActor.librarySongRowCount` | Counts the song table in the store without materialising a row: the rescan's "nothing changed" test compares it with the count the last scan left. |
| `FetchDescriptor.propertiesToFetch` (key paths), `fetchLimit`, `SortDescriptor` | 17 | /documentation/swiftdata/fetchdescriptor/propertiestofetch | `PersistenceActor.countTracks` / `distinctSongCount`, `pendingSongs` | The Spotify counters read only `spotifyId`; the matcher's page is a sorted, limited read on the indexed id. |
| `#Predicate` with `String >` (`$0.spotifyId > boundary`) | 17 | /documentation/foundation/predicate | `PersistenceActor.pendingSongs` | Keyset paging in the store; checked by `SpotifyMatchPerformanceTests` on CI. |
| `withAnimation(_:completionCriteria:_:completion:)`, `AnimationCompletionCriteria.removed` | 17 | /documentation/swiftui/withanimation(_:completioncriteria:_:completion:) | `PlayerSheetController.startExpand` | The shell under the full player is hidden when the expand's animation is gone, not when its model value is 1. Outside a window SwiftUI completes it at once. |
| `withTaskCancellationHandler(operation:onCancel:)`, `withCheckedContinuation` (already in the ledger) | 13 | /documentation/swift/withtaskcancellationhandler(operation:oncancel:isolation:) | `LIFOGate`, `ArtworkPipeline.image`, `ColorExtractor.schemePair` | A request whose view is gone leaves its job; the last one to leave cancels it. |
| `ContinuousClock.now`, `Duration` arithmetic | 16 | /documentation/swift/continuousclock | `RefreshThrottle`, tests | At most one dashboard refresh per interval while matching. |
| `DispatchQueue.global(qos:).asyncAfter(deadline:execute:)` | 8 | /documentation/dispatch/dispatchqueue/asyncafter(deadline:qos:flags:execute:) | `EmbeddedArtworkIdentity` | Writes the picture index a few seconds after its last change, off the main thread. |

## Active jobs and background processing (2026-10-08, branch `s25-active-jobs`)

| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `BGProcessingTaskRequest(identifier:)`, `requiresNetworkConnectivity = true`, `requiresExternalPower = false`, `BGTaskRequest.earliestBeginDate` | 13 | /documentation/backgroundtasks/bgprocessingtaskrequest | `CloudBackground.apply` | The long Cloud Studio pass, asked for only while jobs are outstanding (`CloudBackgroundPlanner`), no sooner than 15 min out. The identifier is in `BGTaskSchedulerPermittedIdentifiers`; `UIBackgroundModes` already has `processing`. A refused submit (Background App Refresh off, the simulator) is ignored. |
| `BGTaskScheduler.register(forTaskWithIdentifier:using:launchHandler:)` for a `BGProcessingTask` (`expirationHandler`, `setTaskCompleted(success:)`) | 13 | /documentation/backgroundtasks/bgprocessingtask | `CloudBackground.registerProcessing` | Registered once, from `AppEnvironment.init` (before launch ends; a second registration of an identifier crashes). `SwiftUI`'s `backgroundTask` has no processing variant. The completion is reported exactly once, whichever of "done" and "expired" comes first (`BackgroundCompletionGate`). |
| `UNUserNotificationCenter.current()`, `getNotificationSettings(completionHandler:)`, `requestAuthorization(options:completionHandler:)`, `add(_:withCompletionHandler:)`, `delegate` | 10 | /documentation/usernotifications/unusernotificationcenter | `LiveCloudNotifier` | Callback forms wrapped in checked continuations so only `Sendable` values (the status) cross out of the callbacks. Authorization (`.alert`, `.sound`) is requested once, when the first batch is sent. Local notifications need no entitlement, so a free Apple ID is enough. |
| `UNMutableNotificationContent` (`title`, `body`, `sound`, `threadIdentifier`, `userInfo`), `UNNotificationRequest(identifier:content:trigger:)` with a nil trigger | 10 | /documentation/usernotifications/unmutablenotificationcontent | `LiveCloudNotifier.notifyBatchFinished` | One request per batch id, so a repeat replaces instead of stacking. `userInfo["pixl.route"]` carries where a tap goes. |
| `UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:)` / `(_:didReceive:)` (async forms) | 10 / 15 | /documentation/usernotifications/unusernotificationcenterdelegate | `CloudNotificationDelegate` | A `nonisolated` class, so the witnesses are nonisolated. `didReceive` hops to the main actor to open the Cloud queue. Nothing is shown while the app is on screen. |
| `View.symbolEffect(_:options:isActive:)` with `.rotate` | 18 | /documentation/swiftui/view/symboleffect(_:options:isactive:) | `ActiveJobsButton` | The jobs button's sync symbol turns while a job runs; inactive with Reduce Motion or when jobs only wait. System-driven. |
| `UIApplication.beginBackgroundTask(withName:expirationHandler:)`, `endBackgroundTask(_:)` (already in the ledger) | 4 | /documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:) | `BackgroundGrace` | One helper for the local jobs that can't truly run in the background (library scan, Spotify import and matching, model install): about 30 s to finish, then the expiry handler checkpoints and ends the assertion. Ended exactly once on every path. |
| `withObservationTracking(_:onChange:)` (already in the ledger) | 17 | /documentation/observation/withobservationtracking(_:onchange:) | `ActiveJobs.track` | Re-arms after each change and writes `badgeCount` / `isWorking` only when they change, so the Home button re-renders on a real change, not on every progress tick. |

## Many jobs at once (2026-10-09)

| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `Synchronization.Mutex.withLock`, `withTaskCancellationHandler`, `withCheckedThrowingContinuation` | 18 / Swift 6 | /documentation/synchronization/mutex | `HeavyJobGovernor` | A FIFO lane of tickets under a `Mutex`; the waiter's continuation is stored under the same lock that decides "cancelled" so a cancel cannot slip between the check and the queueing. |
| `Task(priority: .utility)` | 13 | /documentation/swift/task | `TaisStudio`, `CloudStudio`, `ModelManager` | Minutes-long CPU work stays below the UI. |
| `ContinuousClock.now`, `Duration` comparison | 16 | /documentation/swift/continuousclock | `TaisBackgroundRun` | Gap between Live Activity updates. |
| `NotificationCenter.addObserver(forName:object:queue:using:)` with `UIApplicationDidReceiveMemoryWarningNotification` (by name) | 4 | /documentation/uikit/uiapplication/didreceivememorywarningnotification | `TaisStudio` | Releases the idle Core ML models. |
| `URLSessionConfiguration.background(withIdentifier:)` (already in the ledger): waits for connectivity | 8 | /documentation/foundation/urlsessionconfiguration/1407496-background | `ModelManager`, `DownloadManager`, `StallMonitor` | A background session ignores `waitsForConnectivity` and waits for a network without a deadline (`timeoutIntervalForResource`, 7 days), so offline a task never reports an error. `StallMonitor` ticks every 15 s and fails a download whose bytes written have not changed for 6 ticks (`StallWatchdog`). |
| `URLError.Code.rawValue` (`-1009` not connected, `-1001` timed out, …) | 2 | /documentation/foundation/urlerror/code | `JobFailureText.urlError(code:)` | PixlModel takes the raw `Int` (no networking import); the app passes `error.code.rawValue`. |

## Crash protection and diagnostics (2026-10-10)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `MXMetricManager.shared.add(_:)`, `MXMetricManagerSubscriber.didReceive(_:)` for `[MXMetricPayload]` and `[MXDiagnosticPayload]`, `pastDiagnosticPayloads`, `jsonRepresentation()`, `MXDiagnosticPayload.crashDiagnostics / hangDiagnostics / cpuExceptionDiagnostics / diskWriteExceptionDiagnostics` | 14 | /documentation/metrickit/mxmetricmanagersubscriber | `MetricKitCollector` | Payloads arrive up to a day after a crash (never in the simulator); stored as JSON in Application Support/Diagnostics/metrickit and included in Share logs. |
| `task_info(task_self_trap(), TASK_VM_INFO, …)`, `task_vm_info_data_t.phys_footprint` | 7 | /documentation/kernel/task_vm_info_data_t | `AppHealth.memoryFootprintBytes` | The footprint the system's memory limit is measured on. |
| `DispatchSource.makeMemoryPressureSource(eventMask:queue:)`, `.warning`, `.critical` | 8 | /documentation/dispatch/dispatchsource/makememorypressuresource(eventmask:queue:) | `AppHealth` | `critical` stops all heavy work (`TaisStudio.stopForMemory`); `warning` slows it and releases idle models. |
| `ProcessInfo.thermalState`, `ProcessInfo.thermalStateDidChangeNotification`, `isLowPowerModeEnabled`, `Notification.Name.NSProcessInfoPowerStateDidChange` | 11 / 9 | /documentation/foundation/processinfo/thermalstate | `AppHealth`, `HeavyWorkGate` | Hot phone pauses heavy work (`HeavyWorkPolicy`), Low Power Mode slows it. |
| `UIApplication.willTerminateNotification` | 2 | /documentation/uikit/uiapplication/willterminatenotification | `AppHealth` | Writes the clean-exit marker. |
| `MLModelConfiguration.computeUnits` = `.cpuAndNeuralEngine` / `.cpuOnly` | 16 | /documentation/coreml/mlcomputeunits | `ModelCompute` | Neural Engine + CPU in the foreground on a cool phone, CPU otherwise; the GPU is never used by these models. |
| `UIActivityViewController` in a `UIViewControllerRepresentable`, `Sheet(item:)` | 2 / 14 | /documentation/uikit/uiactivityviewcontroller | `DiagnosticsHealthSection` | Share logs: the report is written to a `.txt` on tap. |
| `uname(_:)`, `utsname.machine` | 2 | /documentation/kernel/1402763-uname | `AppHealth.deviceIdentifier` | "iPhone14,5" in the report. |
| `View.contextMenu(menuItems:)` on a glass capsule, `Button(_:systemImage:role:action:)` | 14 / 17 | /documentation/swiftui/view/contextmenu(menuitems:) | `ActiveJobsButton` | Long press: Open, Cancel all. |
| `DispatchSource.makeTimerSource(queue:)`, `schedule(deadline:repeating:leeway:)` | 8 | /documentation/dispatch/dispatchsource/maketimersource(flags:queue:) | `MainThreadWatchdog` | 10 Hz utility-queue timer that pings the main queue to measure hangs (only while the app is active). |
| `CADisplayLink(target:selector:)`, `timestamp`, `targetTimestamp`, `preferredFrameRateRange` | 3 / 15 | /documentation/quartzcore/cadisplaylink | `HitchMeter` | Per-frame gap vs the frame time it was due in; capped at 60 Hz, only while the app is active. |

## Blocked artists, Find in playlist, Gestures, Music Haptics (2026-10-18)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `CHHapticEngine()`, `start()`, `stop(completionHandler:)`, `playsHapticsOnly`, `stoppedHandler`, `resetHandler`, `currentTime`, `CHHapticEngine.capabilitiesForHardware().supportsHaptics` | 13 | /documentation/corehaptics/chhapticengine | `HapticEnginePlayer` | One engine on a private queue, only while Music Haptics should run; haptics-only so it never plays audio or touches the music's session. `supportsHaptics` is false on iPad and in the Simulator (the setting is hidden). Not provable in CI; first run is on the phone. |
| `CHHapticEvent(eventType:parameters:relativeTime:)` with `.hapticTransient` / `.hapticContinuous` (`duration:`), `CHHapticEventParameter(parameterID: .hapticIntensity / .hapticSharpness, value:)`, `CHHapticPattern(events:parameters:)` | 13 | /documentation/corehaptics/chhapticevent | `HapticEnginePlayer` | Transient taps for kicks and snares; one 30 s looping continuous event for the bass rumble. |
| `engine.makePlayer(with:)` → `CHHapticPatternPlayer.start(atTime:)`, `engine.makeAdvancedPlayer(with:)` → `CHHapticAdvancedPatternPlayer.loopEnabled`, `.start(atTime:)`, `.stop(atTime:)`, `sendParameters(_:atTime:)`, `CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value:relativeTime:)` | 13 | /documentation/corehaptics/chhapticadvancedpatternplayer | `HapticEnginePlayer` | The rumble's loudness is the dynamic intensity control of the looping event (updated about 20 times a second, smoothed). Taps are scheduled `outputLatency` ahead so they land with the sound. |
| `AVAudioSession.outputLatency` | 6 | /documentation/avfaudio/avaudiosession/outputlatency | `MusicHapticsController` | Seconds between the tap's analysis and the sound reaching the output; read when haptics start and on route changes. |
| `CXCallObserver().calls`, `CXCall.hasEnded` | 10 | /documentation/callkit/cxcallobserver | `MusicHapticsController` | Read on demand (no delegate) to pause haptics during a phone call; needs no entitlement. `CallKit` added to `ci/check-forbidden.sh`'s allow-list. |
| `View.simultaneousGesture(_:including:)` with `GestureMask.all` / `.none`, `DragGesture.Value.velocity`, `DragGesture(minimumDistance:coordinateSpace:)` | 13 / 18 | /documentation/swiftui/view/simultaneousgesture(_:including:) | `HorizontalSwipeModifier` | Swipe-to-queue, mini-player swipe. Attached simultaneously so the scroll view's pan is never blocked; `GesturePolicy.intent` decides on the first movement whether the drag is clearly horizontal. |
| `View.onTapGesture(count: 2, perform:)` declared before the single tap | 13 | /documentation/swiftui/view/ontapgesture(count:perform:) | `AlbumCarousel` | Double-tap to like; attached only when the gesture is on, so the album-opening tap does not wait for a second tap otherwise. |
| `EnvironmentValues.accessibilityVoiceOverEnabled` | 13 | /documentation/swiftui/environmentvalues/accessibilityvoiceoverenabled | `SwipeToQueueModifier`, `SongQuickActionsModifier`, player and mini-player gestures | The gestures are off with VoiceOver on; the same actions are `accessibilityActions`. |
| `View.scrollBounceBehavior(_:axes:)` `.always`, `View.scrollDismissesKeyboard(.interactively)`, `View.onScrollGeometryChange(for:of:action:)` | 16.4 / 16 / 18 | /documentation/swiftui/view/scrollbouncebehavior(_:axes:) | `PlaylistDetailView` | Pulling the playlist down past its top (offset below -72 pt) reveals Find in playlist; a list shorter than the page still bounces. |
| `View.confirmationDialog(_:isPresented:titleVisibility:presenting:actions:message:)` | 15 | /documentation/swiftui/view/confirmationdialog(_:ispresented:titlevisibility:presenting:actions:message:) | `RootView` ("Blocked artist" › Play anyway) | The action uses the request captured by `presenting:`; the binding clears the pending request as the dialog goes away. |
| `View.contextMenu(menuItems:)` on the artwork carousel and the mini player | 13 | /documentation/swiftui/view/contextmenu(menuitems:) | `SongQuickActionsModifier` | Long press: add to playlist, share, go to the artist. |
| `UIGestureRecognizerRepresentable` (`makeCoordinator(converter:)`, `makeUIGestureRecognizer`, `updateUIGestureRecognizer`, `handleUIGestureRecognizerAction`), `UIPanGestureRecognizer.velocity(in:)` / `UIGestureRecognizerDelegate.gestureRecognizerShouldBegin` | 18 | /documentation/swiftui/uigesturerecognizerrepresentable | `QueueSheet.HorizontalRowSwipe` | Queue row swipe-to-remove only begins for mostly-horizontal pans, so vertical drags on a row scroll the list. |

## Sing step 4: the preview piece (2026-10-23)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `AVAssetReader.timeRange` (set before `startReading()`), `CMSampleBufferGetPresentationTimeStamp` | 4 | /documentation/avfoundation/avassetreader/timerange | `CloudAudioPreparer.decode(frameRange:)` | Sing's preview piece decodes only its minute (plus 0.5 s of decoder pre-roll on each side); every buffer is placed by its presentation time and cut to the exact 44.1 kHz frames, so the cut matches a decode of the whole song. |
| `AVMutableComposition`, `addMutableTrack(withMediaType:preferredTrackID:)`, `AVMutableCompositionTrack.insertEmptyTimeRange(_:)`, `insertTimeRange(_:of:at:)`, `AVAssetTrack.load(.timeRange)` | 4 / 15 | /documentation/avfoundation/avmutablecompositiontrack | `DeckItemFactory.makeClipItem` | The piece is placed at its start frame inside a composition as long as the song (silent before and after), so the deck item's timeline is the song's: position, seeks, lyrics, Now Playing and the in-sync switch need no offset. The processing tap is attached to the composition track. To be confirmed on the phone: the trailing empty range keeps the item as long as the song. |

## Listening history import (2026-10-23)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `UTType.zip`, `UTType.json` with `fileImporter(isPresented:allowedContentTypes:allowsMultipleSelection:onCompletion:)` | 14 | /documentation/uniformtypeidentifiers/uttype-swift.struct/zip | `ListeningHistoryView` | The Spotify / Google Takeout ZIP or the JSON files inside it; read with PixlBackup's own ZIP reader (no new dependency). |
| `RelativeDateTimeFormatter` (`unitsStyle = .abbreviated`, `localizedString(for:relativeTo:)`) | 13 | /documentation/foundation/relativedatetimeformatter | `ListeningHistoryText.status` | "Last synced 2 hr. ago"; one cached formatter. |

## Claude everywhere and Ask Taizo (2026-10-23)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `URLSession.bytes(for:delegate:)`, `URLSession.AsyncBytes.lines` | 15 | /documentation/foundation/urlsession/bytes(for:delegate:) | `URLSessionClaudeStreamer` | Server-sent events of the Messages API, read line by line; each event's `data:` line is parsed on its own (blank lines aren't needed, so a line splitter that drops them is fine). A non-2xx status reads up to 64 KB of the body for the API's error. |
| `NWPathMonitor`, `NWPath.status == .satisfied` | 12 | /documentation/network/nwpathmonitor | `AIConnectivity` | Already in the ledger (stage 11); here a second passive monitor started the first time an AI feature asks, for the router's "online" input. |
| `Data.WritingOptions.completeFileProtectionUntilFirstUserAuthentication`, `URLResourceValues.isExcludedFromBackup` | 4 / 5.1 | /documentation/foundation/nsdata/writingoptions | `TaizoConversationStore` | The saved conversations stay on the phone and out of device backups. |
| `Menu` with `Section` and `Button(_:systemImage:action:)` | 14 / 15 | /documentation/swiftui/menu | `TaizoChatsMenu` | Ask Taizo's header menu: New chat and the last five conversations. |
| `Link(destination:label:)` | 14 | /documentation/swiftui/link | `TaizoSourceLink` | A cited page opens in the browser. |

## Opus instead of AAC (2026-11-11, branch `audio-opus`)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `kAudioFormatOpus` with `CMFormatDescriptionGetMediaSubType(_:)` | 11 / 4 | /documentation/coreaudiotypes/kaudioformatopus | `OpusPlaybackCheck` | The repackaged file's track must read as Opus. Opus is decoded "only in MP4 files" from iOS 17 (developer forums thread 759210), below our iOS 26 target. |
| `AVURLAssetPreferPreciseDurationAndTimingKey` | 4 | /documentation/avfoundation/avurlassetpreferprecisedurationandtimingkey | `OpusPlaybackCheck` | Exact duration of the edited track (the check compares it with the valid samples within 2 ms). |
| `AVAsset.load(.isPlayable)` | 15 | /documentation/avfoundation/avasset/isplayable | `OpusPlaybackCheck` | The file must be playable before it is renamed into place. |
| `URLRequest.allowsExpensiveNetworkAccess` | 13 | /documentation/foundation/urlrequest/allowsexpensivenetworkaccess | `OpusDownloader` | With `allowsConstrainedNetworkAccess = false`: the whole-file download never runs on cellular, a hotspot or Low Data Mode, even when the network changes half way. |

## Spatial audio: the on-device stage and the player (2026-11-11, ENGINE)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `vDSP_conv` (positive filter stride: correlation with the reversed FIR = convolution over the history) | 4 | /documentation/accelerate/1450516-vdsp_conv | `SpatialStage` (PixlAudioCore, `#if canImport(Accelerate)`) | The two 192-tap FIRs of spec 7; result and inputs never overlap. Windows and Linux run the same stage on plain loops (the PixlCore golden test); `SpatialPlaybackTests` compares the two paths on the simulator. |
| `vDSP_vsma`, `vDSP_vadd`, `vDSP_vsmul` | 4 | /documentation/accelerate/1450025-vdsp_vsma | `SpatialStage` | The sparse room's taps (in place, `C == D`), the FIR sums and the gain. No allocation: every buffer is made in `init`. |
| `UnsafeMutableRawPointer.copyMemory(from:byteCount:)` | Swift stdlib | /documentation/swift/unsafemutablerawpointer/copymemory(from:bytecount:) | `SpatialStage.shiftHistory` | A memmove: the history's source and destination overlap. |
| `AVAudioSession.Port` `.headphones`, `.usbAudio`, `.bluetoothA2DP`, `.bluetoothLE`, `.bluetoothHFP`, `.builtInSpeaker`, `.builtInReceiver`, `.airPlay`, `.carAudio`, `.lineOut`, `.HDMI` | 6 / 7 (`bluetoothLE`) | /documentation/avfaudio/avaudiosession/port | `SpatialOutputRoute` | The route rule's reading of `currentRoute.outputs.first?.portType` (spec 6.1); re-read on every `routeChangeNotification`. |

## Expressive SF Pro type toolkit (2026-11-16, branch `new-ui`)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `ContentTransition.interpolate` via `View.contentTransition(_:)` | 16 | /documentation/swiftui/contenttransition/interpolate | `expressiveEmphasis`, `FitWidthTitle` (collapsing) | Same string, new weight / width: SwiftUI interpolates the variable font during the animation instead of cross-fading. |
| `Font.system(size:weight:)` + `Font.width(_:)`, `Font.monospacedDigit()` | 16 / 15 | /documentation/swiftui/font/width(_:) | `ExpressiveFace.font(scale:)` | Only the four named `Font.Width` stops are used (no custom width values). |
| `UIFont.systemFont(ofSize:weight:width:)`, `NSString.size(withAttributes:)` with `.kern` | 16 / 7 | /documentation/uikit/uifont/systemfont(ofsize:weight:width:) | `ExpressiveFace.measure` | Measuring only, as `GenreTitleTypography`; once per text × width × Dynamic Type size. |
| `View.onScrollGeometryChange(for:of:action:)` | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | `trackingTitleCollapse` | The transform returns a fraction quantized to 0.01; the state publishes only when the collapse stop changes. |
| `View.onGeometryChange(for:of:action:)`, `View.onChange(of:initial:_:)` | 16 / 17 | /documentation/swiftui/view/ongeometrychange(for:of:action:) | `FitWidthTitle` | Available width and inputs → one re-fit; nothing per frame. |

## Split-pill navigation bar (2026-11-16, branch `new-ui`, stage 2)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `@GestureState`, `Gesture.updating(_:body:)` | 13 | /documentation/swiftui/gesturestate | `NavTabsPill` | `isTouching` resets by itself when the system cancels the touch (no `onEnded` then), which clears the lifted selection. The body only sets the state; it touches nothing else. |
| `DragGesture(minimumDistance: 0, coordinateSpace: .local)` with `onChanged` / `onEnded` | 13 | /documentation/swiftui/draggesture | `NavTabsPill` | One gesture for taps and press-and-drag across the segments (the old SwiftUI bar's pattern, ledger above); segments are plain views with `accessibilityAction` + `.isButton`. |
| `FocusState<Bool>.Binding` passed down, `View.focused(_:)` | 15 | /documentation/swiftui/focusstate/binding | `RootView` → `GlassNavBar` → `NavSearchField` | The shell owns the field's focus and drops it when Search is left. |
| `Layout` with `LayoutSubviews.dropFirst()`, `LayoutSubview.place(at:anchor:proposal:)` | 16 | /documentation/swiftui/layout | `NavSegmentsLayout` | First subview = the selection capsule, placed on the emphasized span; a change of `emphasized` inside `withAnimation` animates every placement. `nonisolated`, as `SyncWeightedColumn`. |
| `glassEffect(_:in:)` + `glassEffectID(_:in:)` on two shapes that resize and swap content in a `GlassEffectContainer` | 26.0 | /documentation/swiftui/view/glasseffectid(_:in:) | `GlassNavBar` | The flip keeps each shape's view and id; only frames (fixed ↔ flexible width) and contents change, so the morph doesn't depend on matching an inserted to a removed effect. |

## Now playing and mini player (2026-11-16, branch `new-ui`, stage 3)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `Menu` item labels with a second `Text` (`Button { … } label: { Label(…); Text(…) }`) | 15 | /documentation/swiftui/menu | `PlayerMoreMenu` | The second text is the item's subtitle (the Spatial audio profile, Sing's state). Builds either way; to check on the phone how it renders. |
| `View.mask(alignment:_:)` with a `LinearGradient` of a static `Gradient` | 15 | /documentation/swiftui/view/mask(alignment:_:) | `ProgressiveBlurHero` | Two masks per hero (the blurred copy's ramp, the whole hero's melt); the gradients are built once per profile (`HeroGradients`). |
| `LinearGradient(stops:startPoint:endPoint:)`, `Gradient.Stop(color:location:)` | 13 | /documentation/swiftui/lineargradient | `ProgressiveBlurHero` (veil) | Stops from PixlFoundation `ProgressiveHero.veilMask`, coloured with the page's role. |
| `InsettableShape.inset(by:)` + `Shape.trim(from:to:)` + `stroke(_:style:)` | 13 | /documentation/swiftui/shape/trim(from:to:) | `MiniPlayerProgressRing` | The ring sits inside the 44 pt touch area; `rotationEffect(-90°)` starts it at 12 o'clock. |
| `TimelineView(.animation(minimumInterval:paused:))` | 15 | /documentation/swiftui/timelineview | `MiniPlayerProgressRing` | Already in the ledger (seek bar); here the interval follows the song's length (`ProgressRing.tickInterval`). |
| `View.accessibilitySortPriority(_:)` | 14 | /documentation/swiftui/view/accessibilitysortpriority(_:) | `NowPlayingView` | The top bar reads first although the hero comes first in the stack. |

## Artist page (2026-11-16, branch `new-ui`, stage 4)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `View.visualEffect(_:)` + `VisualEffect.scaleEffect(_:anchor:)` / `.offset(y:)` | 17 | /documentation/swiftui/view/visualeffect(_:) | `ArtistDetailView` (hero) | `visualEffect` + `offset` were already used (Mix headers); `scaleEffect(_:anchor: .bottom)` is new here: the overscroll stretch (PixlFoundation `HeroHeader.scrollEffect`), evaluated in the render phase, no state. |
| `View.onGeometryChange(for:of:action:)` reading `size.height` | 16 | /documentation/swiftui/view/ongeometrychange(for:of:action:) | `ArtistDetailView` | Measures the hero title block and the name once per text / size (sizes don't change while scrolling) to place the collapse window (`HeroHeader.titleCollapse`). |
| `View.background(alignment:content:)` drawn past the view with `offset` | 15 | /documentation/swiftui/view/background(alignment:content:) | `ArtistTopBar` (now the shared `HeroTopBar`) | The page-coloured fade behind the pinned bar extends under the status bar (`offset(y: -safeTop)`); backgrounds aren't clipped. |
| `View.contextMenu(menuItems:)` | 13 | /documentation/swiftui/view/contextmenu(menuitems:) | `ArtistAlbumTile` | Already used (Cloud queue); Play / Go to album on an album cover. |

## Playlist page (2026-11-16, branch `new-ui`, stage 5)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `View.onScrollGeometryChange(for:of:action:)` with an `Equatable` enum | 18 | /documentation/swiftui/view/onscrollgeometrychange(for:of:action:) | `PlaylistDetailView` | Already in the ledger with `CGFloat`; here the transform returns PixlFoundation `PullToFind.Zone`, so the action (open / put away Find in playlist) runs only when the page crosses a threshold, never per frame. |
| `ForEach` inside the branches of a `LazyVStack` | 13 | /documentation/swiftui/lazyvstack | `PlaylistDetailView` | The hero, the card's top, each song row and the card's bottom are separate items of the page's one lazy stack, so a long playlist still lays out only the rows near the screen; the card is plain `surfaceContainerHigh` fills behind each row that tile into one shape. |
| `View.padding(_:_:)` with a negative length inside `background(alignment:content:)` | 13 | /documentation/swiftui/view/padding(_:_:) | `PlaylistDetailView` (Find field) | Extends the page-coloured fade 16 pt below the pinned Find field so rows pass under it softly. |

## Search history (2026-11-20, branch `brain-search-history`)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `MigrationStage.lightweight(fromVersion:toVersion:)` | 17 | /documentation/swiftdata/migrationstage/lightweight(fromversion:toversion:) | `PixlMigrationPlan` | v1 to v2: new properties all have defaults, so nothing runs at launch; the keys are filled on the first history read. |
| `ModelConfiguration(_:schema:url:allowsSave:cloudKitDatabase:)` | 17 | /documentation/swiftdata/modelconfiguration/init(_:schema:url:allowsave:cloudkitdatabase:) | `PersistenceActor.makeContainer(storeURL:)`, `SearchHistoryTests` | An on-disk store at a given file, so a test can create a version-1 store and open it with the plan. |
| `#Index<Model>([\.a], [\.b])` with two single-key indexes | 18 | /documentation/swiftdata/index | `SchemaV2.SearchHistoryRecord` | Already used on `ArtworkThemeRecord`. |
| `GlassEffectContainer`-free single `glassEffect` shape under a `LazyVStack` of plain rows | 26 | /documentation/swiftui/view/glasseffect(_:in:) | `HistoryRowsContainer` | One glass layer for a whole list of rows; only the small X is its own glass circle. |
| `View.scrollDismissesKeyboard(_:)` with `.never` | 16 | /documentation/swiftui/view/scrolldismisseskeyboard(_:) | `SearchRecentList` | Scrolling the recent list keeps the keyboard (the list is shown while the field is focused). |

## Song Tap (2026-11-20, branch `song-tap`, milestone 1)
| API | Min OS | Doc | Used in | Notes |
|---|---|---|---|---|
| `CIFilter.qrCodeGenerator()` (`CIQRCodeGenerator.message`, `.correctionLevel`) | 13 | /documentation/coreimage/cifilter/qrcodegenerator() | `SongTapQrImage` | The code is drawn black on white at error correction `L`, scaled by whole pixels and drawn with `.interpolation(.none)`. |
| `CIContext.createCGImage(_:from:)` | 5 | /documentation/coreimage/cicontext/createcgimage(_:from:) | `SongTapQrImage` | One context per code (a code is made once per text, not per frame). |
| `AVCaptureSession`, `AVCaptureDeviceInput`, `AVCaptureMetadataOutput` (`.metadataObjectTypes = [.qr]`, `setMetadataObjectsDelegate(_:queue:)`) | 10 | /documentation/avfoundation/avcapturemetadataoutput | `SongTapCamera` | The QR detector of AVFoundation; the session is configured, started and stopped on one serial queue; the delegate is `nonisolated` and reads at most six times a second. |
| `AVCaptureVideoPreviewLayer` as a `UIView`'s `layerClass` | 4 | /documentation/avfoundation/avcapturevideopreviewlayer | `SongTapCameraPreview` | The preview behind the Receive card. |
| `AVCaptureDevice.authorizationStatus(for:)`, `requestAccess(for:)` (async) | 7 / 13 | /documentation/avfoundation/avcapturedevice/requestaccess(for:) | `SongTapCameraAccess` | Asked for lazily, when the listener taps Allow camera. Needs `NSCameraUsageDescription` (project.yml). |
| `P256.Signing.PrivateKey`, `.publicKey.x963Representation`, `signature(for:)`, `ECDSASignature.rawRepresentation`, `PublicKey.isValidSignature(_:for:)` | 13 | /documentation/cryptokit/p256/signing | `SongTapSigner`, `SongTapVerifier` | Ephemeral key per session; the key is 65 bytes (x9.63), the signature 64 (r then s), the forms Android's java.security signer writes and reads. |
| `View.sensoryFeedback(trigger:_:)` with an optional feedback | 17 | /documentation/swiftui/view/sensoryfeedback(trigger:_:) | `SongTapView` | The cue (tick, confirm, success, warn) picks the feedback; nil while Haptic feedback is off. |
| `SensoryFeedback.selection`, `.impact(weight:)`, `.success`, `.warning` | 17 | /documentation/swiftui/sensoryfeedback | `SongTapView` | tick = selection, confirm = light impact, success = success, warn = warning. |
| `UIApplication.openSettingsURLString` | 8 | /documentation/uikit/uiapplication/opensettingsurlstring | `SongTapView` | "Open Settings" when the camera is off for the app. |

## Music brain stage 5: audio measurer (2026-11-25, branch `brain-stage5`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVAssetReaderTrackOutput(track:outputSettings:)` with 16-bit interleaved LPCM (`AVLinearPCMBitDepthKey` 16, not float, little-endian), `alwaysCopiesSampleData`, `AVAssetReader.timeRange` | 4.1 | /documentation/avfoundation/avassetreadertrackoutput | `AudioMeasurer` | 42 s from 20% into the song at its native rate and channel count; on a `pixlstream://` asset the registered resource loader serves the bytes. |
| `CMSampleBufferGetFormatDescription`, `CMAudioFormatDescriptionGetStreamBasicDescription`, `CMBlockBufferGetDataLength`, `CMBlockBufferCopyDataBytes` | 4 | /documentation/coremedia/cmblockbuffercopydatabytes(_:atoffset:datalength:destination:) | `AudioMeasurer` | Sample rate and channels from the first buffer; samples copied into one reused array. |

## Library motion (2026-12-03, branch `library-motion`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.layerEffect(_:maxSampleOffset:isEnabled:)`, `SwiftUI::Layer.sample` in a `[[ stitchable ]]` function | 17 | /documentation/swiftui/view/layereffect(_:maxsampleoffset:isenabled:) | `motionBlur(bucket:axis:)`, `MotionBlur.metal` | Disabled (no offscreen pass) whenever the bucket is 0. Glass inside a blurred layer is rasterised for those few fast frames. |
| `ScrollPosition(idType:)`, `ScrollPosition(edge:)`, `scrollTo(id:)`, `scrollTo(x:)`, `View.scrollPosition(_:)` | 18 | /documentation/swiftui/scrollposition | Library pager, the pill's overflowing row | The pill drag puts the pager at an offset; taps travel by id inside `withAnimation` (TRAVEL spring). |
| `View.onScrollPhaseChange(_:)` (`.interacting`, `.idle`) | 18 | /documentation/swiftui/view/onscrollphasechange(_:) | `scrollMotionBlur`, Library pager | Idle drops the blur to 0 and ends a tap's travel. |
| `Font.Width.init(_:)` (custom width value) | 16 | /documentation/swiftui/font/width | `PillLabelFaces` | Widths 0 … 0.1 for Android's wdth 100 … 112 (SF expanded ≈ 0.2). `Font.Weight` has no custom value, so weights step bold → heavy. |
| `UIFont.systemFont(ofSize:weight:width:)` with `UIFont.Width(rawValue:)` | 16 | /documentation/uikit/uifont/systemfont(ofsize:weight:width:) | `PillLabelFaces.width` | Measures labels at the widest face once per title and size. |
| `UISelectionFeedbackGenerator.selectionChanged()`, `UIImpactFeedbackGenerator.impactOccurred(intensity:)` | 10 / 13 | /documentation/uikit/uiselectionfeedbackgenerator | `PillHaptics` | Android SegmentTick / SegmentFrequentTick / Confirm. |
| `CADisplayLink.preferredFrameRateRange` | 15 | /documentation/quartzcore/cadisplaylink/preferredframeraterange | `DisplayLinkTicker` (pill, row entrance) | 80-120 Hz, running only while something moves. |

## Animated covers (live-canvas, 2026-12-03)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `AVPlayerLayer` as a `UIView.layerClass`, `player`, `videoGravity = .resizeAspectFill`, `isReadyForDisplay` (KVO) | 4 / 4 / 4 / 4 | /documentation/avfoundation/avplayerlayer/isreadyfordisplay | `CoverVideoUIView` | The video fades in (0.45 s) once the layer has a frame to show; aspect fill centre-crops a 3:4 video into the square card. |
| `AVQueuePlayer` + `AVPlayerLooper(player:templateItem:)`, `AVPlayerLooper.status` (KVO), `disableLooping()` (already in the ledger) | 10 | /documentation/avfoundation/avplayerlooper | `CoverVideoUIView` | A looper `status == .failed` or the item's `failedToPlayToEndTimeNotification` hides the video; the still stays. |
| `AVPlayer.isMuted`, `preventsDisplaySleepDuringVideoPlayback`, `allowsExternalPlayback`, `audiovisualBackgroundPlaybackPolicy = .pauses` | 7 / 12 / 6 / 15 | /documentation/avfoundation/avplayer/preventsdisplaysleepduringvideoplayback | `CoverVideoUIView` | Muted, never keeps the screen awake, never goes to AirPlay, pauses in the background. The cover player is never the music engine. |
| `AVPlayerItem.preferredForwardBufferDuration` | 10 | /documentation/avfoundation/avplayeritem/preferredforwardbufferduration | `CoverVideoUIView` | 10 s (Android's 10 s max buffer); only matters for a streamed (HLS) cover. |
| `ProcessInfo.isLowPowerModeEnabled`, `Notification.Name.NSProcessInfoPowerStateDidChange` | 9 | /documentation/foundation/processinfo/islowpowermodeenabled | `AnimatedCoverLayer`, `AnimatedCoverController` | Android's battery saver: no cover playback and no next-song video prefetch. |
| `UIWindowScene.screen` (`bounds`, `scale`) | 13 | /documentation/uikit/uiwindowscene/screen | `AnimatedCoverController.targetShortSidePx` | The card's width in pixels picks the rendition. |
| `Data.WritingOptions.completeFileProtectionUntilFirstUserAuthentication`, `FileManager.setAttributes([.modificationDate:])`, `URLResourceKey.fileSizeKey` / `.contentModificationDateKey` | 4 | /documentation/foundation/filemanager/setattributes(_:ofitematpath:) | `FileCanvasCacheStore`, `CanvasVideoCache` | The video folder is an LRU by last use (the modification date is touched on use), capped at 150 MB. |

## Cover Flow (2026-12-03, branch `cover-flow`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `View.projectionEffect(_:)`, `ProjectionTransform(_: CATransform3D)`, `CATransform3DRotate` / `CATransform3DConcat` with `m34` | 13 | /documentation/swiftui/view/projectioneffect(_:) | `CoverFlowCarousel` | One projection per cover: rotation about the cover's centre seen from 2.6 S (Android's camera, 2026-12-04). Core Animation's positive y turn sends the right edge away, as Compose's does, so Android's angle goes over unchanged (`CoverFlowFacingTests` checks it on pixels). |
| `UIApplicationDelegateAdaptor`, `UIApplicationDelegate.application(_:supportedInterfaceOrientationsFor:)` | 14 / 6 | /documentation/swiftui/uiapplicationdelegateadaptor | `PixlAppDelegate` | Portrait everywhere; landscape too while Cover Flow is up. Info.plist lists landscape so the mask can open it. |
| `UIViewController.setNeedsUpdateOfSupportedInterfaceOrientations()`, `UIWindowScene.requestGeometryUpdate(_:errorHandler:)` with `.iOS(interfaceOrientations:)` | 16 | /documentation/uikit/uiwindowscene/requestgeometryupdate(_:errorhandler:) | `InterfaceOrientationLock` | Turns to the landscape side the phone is held on when Cover Flow opened by rotation, back to portrait when it closes. |
| `UIDevice.beginGeneratingDeviceOrientationNotifications()`, `orientationDidChangeNotification`, `UIDevice.orientation` | 2 | /documentation/uikit/uidevice/orientationdidchangenotification | `opensCoverFlowOnRotation` (Library) | The device's own orientation while the interface stays portrait; balanced begin / end with the Library's appearance. |
| `EnvironmentValues.verticalSizeClass` (`.compact` = an iPhone on its side) | 13 | /documentation/swiftui/environmentvalues/verticalsizeclass | `CoverFlowView` | Landscape layout; the turn back closes a Cover Flow opened by rotation. |
| `DragGesture.Value.velocity` | 17 | /documentation/swiftui/draggesture/value/velocity | `CoverFlowCarousel` | The fling's release velocity (pt/s → covers/s over 0.50 S). |
| `GestureState`, `Gesture.updating(_:body:)` | 13 | /documentation/swiftui/gesturestate | `CoverFlowCarousel` (2026-12-04) | A finger on the carousel; resets by itself when the system cancels the touch, so the carousel settles what that touch moved. |
| `ImageRenderer` (`scale`, `isOpaque`, `cgImage`), `UIView.drawHierarchy(in:afterScreenUpdates:)` | 16 / 7 | /documentation/swiftui/imagerenderer | `CoverFlowFacingTests` (tests only) | Renders the cover transform off screen to measure a turned cover's edges; the window path if a renderer flattens the projection. |

## Listen Party (2026-12-27, branch `redsn0w/listen-party-yt5kbf`)
| API | Min iOS | Docs | Used in | Notes |
|---|---|---|---|---|
| `NWListener(using:)`, `.service` (`NWListener.Service(name:type:domain:txtRecord:)`), `newConnectionHandler`, `port` | 13 | /documentation/network/nwlistener | `PartyServer` | One port, picked by the system, for the control lines and the audio; announced over Bonjour. |
| `NWConnection(to:using:)`, `receive(minimumIncompleteLength:maximumLength:completion:)`, `send(content:contentContext:isComplete:completion:)`, `.finalMessage`, `currentPath?.remoteEndpoint` | 12 | /documentation/network/nwconnection | `PartyServer`, `PartyClient` | Everything on one serial queue, so a ping is stamped where it is read. `.contentProcessed` paces the audio to the guest's reading. |
| `NWBrowser(for: .bonjourWithTXTRecord(type:domain:), using:)`, `NWTXTRecord` | 13 | /documentation/network/nwbrowser | `PartyBrowser` | `.waiting(.dns(-65570))` = Local Network is off for the app. |
| `NWParameters` (`prohibitedInterfaceTypes`, `serviceClass`), `NWProtocolTCP.Options.noDelay`, `NWProtocolIP.Options.version` | 12 | /documentation/network/nwparameters | `PartyNetwork` | IPv4 only, never cellular, no Nagle delay. |
| Info.plist `NSBonjourServices` (`_pixlparty._tcp`) | 14 | /documentation/bundleresources/information-property-list/nsbonjourservices | project.yml | Without it browsing and announcing fail. |
| `AVPlayer.setRate(_:time:atHostTime:)`, `preroll(atRate:completionHandler:)`, `cancelPendingPrerolls()`, `automaticallyWaitsToMinimizeStalling = false` | 4.1 / 6 / 10 | /documentation/avfoundation/avplayer/setrate(_:time:athosttime:) | `PartyGuestPlayer` | A start on the exact sample at a moment on the host clock. |
| `AVPlayerItem.timebase`, `CMTimebaseGetTime(_:)` | 6 | /documentation/avfoundation/avplayeritem/timebase | `PartyGuestPlayer` | Where the sound is, finer than `currentTime()`. |
| `AVPlayerItem.audioTimePitchAlgorithm = .varispeed` | 7 | /documentation/avfaudio/avaudiotimepitchalgorithm/varispeed | `PartyGuestPlayer` | Speed corrections of up to 1.5 % by resampling. |
| `AVURLAssetOverrideMIMETypeKey` | 17 | /documentation/avfoundation/avurlassetoverridemimetypekey | `PartyGuestPlayer` | The host says what the file is. |
| `mach_continuous_time()` | 10 | /documentation/kernel/1646199-mach_continuous_time | `PartyClock` | Keeps running while the phone sleeps; turned into a host-clock `CMTime` when a start is scheduled. |
| `getifaddrs(_:)`, `getnameinfo` | 2 | /documentation/system (Darwin) | `PartyNetwork.wifiAddress` | The Wi-Fi address in the invite. |
