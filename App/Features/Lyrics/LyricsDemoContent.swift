import CoreGraphics
import Foundation
import PixlModel

/// Lyrics launch arguments for UI and screenshot tests (only read with `-uiTest`):
///
///     -lyricsDemo words|duet|lines|plain|none|stress|scripts   which demo lyrics the current song gets (default words)
///     -lyricsFreezeMs <ms>                      freeze the lyrics clock at this song position (no drift, no motion)
///     -lyricsBrightArt                          use a pale artwork (bright-art blending and scrim)
///     -lyricsHighContrast                       force the increased-contrast look
///     -lyricsImmersive                          start with the controls hidden (immersive mode)
///     -lyricsWidth <pt>                         lay the lyric lines out this wide, centred (a smaller phone's width)
nonisolated struct LyricsLaunchOptions: Sendable, Equatable {
    var demo: LyricsDemoContent.Variant
    var freezeMs: Int64?
    var brightArt: Bool
    var highContrast: Bool
    var immersive: Bool
    /// The lyric lines' width in points (a smaller phone on the CI simulator); nil = the screen's width.
    var width: CGFloat?

    init(arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        demo = value(after: "-lyricsDemo").flatMap(LyricsDemoContent.Variant.init(rawValue:)) ?? .words
        freezeMs = value(after: "-lyricsFreezeMs").flatMap(Int64.init)
        brightArt = arguments.contains("-lyricsBrightArt")
        highContrast = arguments.contains("-lyricsHighContrast")
        immersive = arguments.contains("-lyricsImmersive")
        width = value(after: "-lyricsWidth").flatMap(Double.init).map { CGFloat($0) }
    }

    static let current = LyricsLaunchOptions(arguments: ProcessInfo.processInfo.arguments)
}

/// Deterministic demo lyrics for the UI tests: word-synced lines with explicit word ends (so long words get the
/// emphasis glow), a long instrumental gap (interlude dots), a duet with background vocals, line-synced and plain
/// variants. The screenshot tests freeze the clock at the times below. Android's render test draws the same songs
/// (`app/src/test/.../lyrics/render/LyricsDemoContent.kt`, line for line), so both apps can be put side by side.
///
/// - `stress`: long wrapped lines, very long single words, accented Latin and Vietnamese, translation rows.
/// - `scripts`: Japanese, Korean, Arabic, Chinese, Vietnamese and Cyrillic lines with romanisation and translation.
nonisolated enum LyricsDemoContent {
    enum Variant: String, Sendable, CaseIterable {
        case words, duet, lines, plain, none, stress, scripts
    }

    /// Mid-line word fill: 1.3 s into line 10 ("Paper lanterns drifting over the bay").
    static let midLineMs: Int64 = 42_300
    /// Peak of the emphasis on "higher" (word starts 45 760, effective duration 2 880 ms as the last word).
    static let emphasisPeakMs: Int64 = 47_600
    /// Inside the instrumental gap 56 000 … 67 000 (breathing dots).
    static let interludeMs: Int64 = 61_000

    // stress: inside the 19-word line (three rows), the over-wide emphasised word, the 58-letter place name, the
    // Vietnamese line with its translation, upper-case Vietnamese (stacked marks), the emphasis peak on "higher".
    static let stressLongLineMs: Int64 = 8_000
    static let stressLongWordMs: Int64 = 14_200
    static let stressPlaceNameMs: Int64 = 17_000
    static let stressVietnameseMs: Int64 = 21_000
    static let stressCapsMs: Int64 = 29_000
    static let stressEmphasisMs: Int64 = 34_600

    // scripts
    static let scriptsJapaneseMs: Int64 = 2_500
    static let scriptsKoreanMs: Int64 = 7_000
    static let scriptsArabicMs: Int64 = 12_000
    static let scriptsChineseMs: Int64 = 19_000
    static let scriptsEmphasisMs: Int64 = 29_600

    private static let verses: [String] = [
        "Under the glow of a paper moon",
        "We traced our names in the morning dew",
        "Every street was singing back to us",
        "Every window held a different blue",
        "Carry the night in a folded hand",
        "Over the rooftops and into the sand",
        "Nobody told us the colours would stay",
        "Running in circles to find our way",
        "Count every heartbeat and let it go",
        "Follow the river wherever it flows",
        "Paper lanterns drifting over the bay",
    ]

    private static let after: [String] = [
        "Light up the harbour and call my name",
        "Nothing between us will be the same",
        "Golden and gentle the morning came",
        "Hold me forever and fan the flame",
        "We were the echo inside the rain",
    ]

    static func lyrics(_ variant: Variant) -> Lyrics? {
        switch variant {
        case .none: return nil
        case .plain: return Lyrics(plain: plainLines, synced: nil)
        case .lines:
            let synced = wordSyncedLines(duet: false).map { line in
                SyncedLine(time: line.time, line: line.line, words: nil, translation: line.translation, endTime: nil,
                           voiceRole: line.voiceRole)
            }
            return Lyrics(plain: synced.map(\.line), synced: synced)
        case .words: return Lyrics(plain: nil, synced: wordSyncedLines(duet: false))
        case .duet: return Lyrics(plain: nil, synced: wordSyncedLines(duet: true))
        case .stress: return Lyrics(plain: nil, synced: stressLines)
        case .scripts: return Lyrics(plain: nil, synced: scriptLines)
        }
    }

    private static let wordMs = 380

    /// `chars`: one timed word per character (CJK lines have no spaces).
    private static func line(_ text: String, at start: Int, role: String = "lead", longLast: Int? = nil,
                             translation: String? = nil, romanization: String? = nil, chars: Bool = false) -> SyncedLine {
        let parts = chars ? text.filter { $0 != " " }.map(String.init) : text.split(separator: " ").map(String.init)
        var t = start
        var words: [SyncedWord] = []
        for (i, part) in parts.enumerated() {
            let duration = (i == parts.count - 1 ? longLast : nil) ?? wordMs
            words.append(SyncedWord(time: t, word: part, startsNewWord: true, endTime: t + duration))
            t += duration
        }
        return SyncedLine(time: start, line: text, words: words, translation: translation, romanization: romanization,
                          endTime: t, voiceRole: role)
    }

    private static var stressLines: [SyncedLine] {
        [
            line("Under the glow of a paper moon", at: 1_000),
            line("We were dancing in the kitchen with the radio playing loud and every window open to the summer night",
                 at: 5_000),
            line("Supercalifragilisticexpialidocious", at: 13_000, longLast: 2_400),
            line("Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", at: 16_000),
            line("Người ơi người ở đừng về", at: 20_000, translation: "Darling, stay, don't go home"),
            line("Señorita, ¿bailamos otra vez?", at: 24_000, translation: "Miss, shall we dance again?"),
            line("ẨN MÌNH TRONG NHỮNG GIẤC MƠ", at: 28_000, translation: "Hiding inside our dreams"),
            line("Take me higher", at: 32_000, longLast: 2_400),
            line("Café au lait, déjà vu, naïve façade", at: 36_000),
            line("Stay till the stars run out of light", at: 40_000),
        ]
    }

    private static var scriptLines: [SyncedLine] {
        [
            line("夜空に光る星を数えて", at: 1_000, translation: "Counting the stars that shine in the night sky",
                 romanization: "Yozora ni hikaru hoshi wo kazoete", chars: true),
            line("사랑해 my love, 오늘 밤만은", at: 6_000, translation: "I love you, my love, just for tonight",
                 romanization: "Saranghae my love, oneul bammaneun"),
            line("حبيبي يا نور العين", at: 11_000, translation: "My love, light of my eyes"),
            line("我们一起走过的那些日子永远不会忘记", at: 16_000, translation: "The days we walked together, I will never forget",
                 romanization: "Wǒmen yīqǐ zǒuguò de nàxiē rìzi yǒngyuǎn bú huì wàngjì", chars: true),
            line("Người ơi người ở đừng về", at: 23_000, translation: "Darling, stay, don't go home"),
            line("Take me higher", at: 27_000, longLast: 2_400),
            line("Сердце бьётся в такт", at: 31_000, translation: "My heart beats in time"),
        ]
    }

    private static func wordSyncedLines(duet: Bool) -> [SyncedLine] {
        var lines: [SyncedLine] = []
        for (k, text) in verses.enumerated() {
            let role = duet && k % 2 == 1 ? "duet" : "lead"
            lines.append(line(text, at: 1_000 + 4_000 * k, role: role))
        }
        if duet {
            // Background vocals answering lines 9 and 10.
            lines.append(line("(let it go)", at: 38_400, role: "background"))
            lines.append(line("(over the bay)", at: 41_900, role: "background"))
        }
        lines.append(line("Take me higher", at: 45_000, role: duet ? "duet" : "lead", longLast: 2_400))
        lines.append(line("Say it again in the softest way", at: 49_000,
                          translation: duet ? nil : "Dilo otra vez de la forma más suave"))
        lines.append(line("Stay till the stars run out of light", at: 53_000, role: duet ? "duet" : "lead"))
        // Instrumental gap 56 000 … 67 000.
        for (k, text) in after.enumerated() {
            let role = duet && k % 2 == 1 ? "duet" : "lead"
            lines.append(line(text, at: 67_000 + 4_000 * k, role: role))
        }
        return lines.sorted { $0.time < $1.time }
    }

    private static let plainLines: [String] = [
        "[Verse 1]",
        "Under the glow of a paper moon",
        "We traced our names in the morning dew",
        "Every street was singing back to us",
        "Every window held a different blue",
        "",
        "[Chorus]",
        "Take me higher",
        "Say it again in the softest way",
        "Stay till the stars run out of light",
        "",
        "[Verse 2]",
        "Light up the harbour and call my name",
        "Nothing between us will be the same",
        "Golden and gentle the morning came",
        "Hold me forever and fan the flame",
    ]
}

/// Demo artwork for the lyrics screenshots.
enum LyricsDemoArt {
    /// A pale, almost white cover: its graded luma is above 0.6, so the screen takes the bright-art path (normal
    /// blending, inactive alpha 0.50, 35 % scrim).
    static let bright: CGImage? = {
        let size = 96
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let colors = [CGColor(srgbRed: 1, green: 0.97, blue: 0.9, alpha: 1),
                      CGColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: 1)] as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size, y: size),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.setFillColor(CGColor(srgbRed: 1, green: 0.85, blue: 0.75, alpha: 1))
        context.fillEllipse(in: CGRect(x: 20, y: 24, width: 44, height: 44))
        return context.makeImage()
    }()
}
