import PixlFoundation
import SwiftUI
import UIKit
import XCTest
@testable import PixlAudio

/// Renders the portrait player's extended cover (docs/handoff/2026-12-09-player-extend.md; Android
/// `PlayerExtendRenderShotsTest`, PR #84) off screen: the real `PlayerExtendedCover` / `PlayerCoverContinuation` /
/// `PlayerFullBleedScrim` and the real blur bake (`PlayerCoverBlurBaker.bakePixels`), under a stand-in song block laid
/// out like `NowPlayingView` (block at the bottom, the bottom scrim from 140 pt above it). Three painted covers that look
/// like real ones (a sea at sunset, a figure in a white suit on black, a bright graphic one), a light-theme variant and
/// a tall 3:4 "video" frame, on Android's 411 × 914 stage at 3x. Attached as `player-extend-<name>`; CI exports them to
/// the `renders-<sha>` artifact, for putting next to the Android renders and the owner's reference screenshots.
///
/// Checked on the pixels: the continuation covers the whole player down to its bottom edge (the stage behind it is pure
/// green, which no cover here has; every row of three columns), and below the picture it has no seam (neighbouring rows of an edge column differ
/// only by a little: the reflection, the tail and the scrims all join smoothly).
@MainActor
final class PlayerExtendRenderTests: XCTestCase {
    private struct Shot {
        let name: String
        let cover: () -> CGImage?
        let aspect: Double
        let darkTheme: Bool
    }

    private static let stage = CGSize(width: 411, height: 914)
    private static let scale: CGFloat = 3

    private let shots: [Shot] = [
        Shot(name: "sea-dark", cover: { PaintedCovers.sea(width: 900, height: 900) }, aspect: 1, darkTheme: true),
        Shot(name: "suit-dark", cover: { PaintedCovers.suit() }, aspect: 1, darkTheme: true),
        Shot(name: "graphic-dark", cover: { PaintedCovers.graphic() }, aspect: 1, darkTheme: true),
        Shot(name: "sea-light", cover: { PaintedCovers.sea(width: 900, height: 900) }, aspect: 1, darkTheme: false),
        Shot(name: "video-tall-sea", cover: { PaintedCovers.sea(width: 675, height: 900) }, aspect: 3.0 / 4.0,
             darkTheme: true),
    ]

    func testRendersTheExtendedCoverForEachLook() throws {
        for shot in shots {
            let picture = try XCTUnwrap(shot.cover(), "\(shot.name): no painted cover")
            // What the app does: the cover centre-cropped to 128², a video frame squashed to 128².
            let pixels = try XCTUnwrap(PlayerCoverBlurBaker.squarePixels(picture, crop: shot.aspect == 1))
            let blur = try XCTUnwrap(PlayerCoverBlurBaker.bakePixels(key: "test:\(shot.name)", art: pixels,
                                                                     size: PlayerFullBleed.blurTexels))
            let view = PlayerExtendStage(picture: picture, blur: blur, aspect: shot.aspect, darkTheme: shot.darkTheme)
                .environment(\.colorScheme, shot.darkTheme ? .dark : .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = Self.scale
            renderer.isOpaque = true
            let image = try XCTUnwrap(renderer.cgImage, "\(shot.name) did not render")
            let attachment = XCTAttachment(image: UIImage(cgImage: image, scale: Self.scale, orientation: .up))
            attachment.name = "player-extend-\(shot.name)"
            attachment.lifetime = .keepAlways
            add(attachment)

            let bitmap = try XCTUnwrap(RenderBitmap(image))
            let column = Int(4 * Self.scale)
            let pictureBottom = Int(Self.stage.width / CGFloat(shot.aspect) * Self.scale)
            for x in [column, bitmap.width / 2, bitmap.width - 1 - column] {
                let gap = (0..<bitmap.height).first { bitmap.isStageGreen(x: x, y: $0) }
                XCTAssertNil(gap, "\(shot.name): nothing drawn at x \(x), y \(gap ?? -1) px")
            }
            var worst = 0
            for y in pictureBottom..<(bitmap.height - 1) {
                worst = max(worst, bitmap.difference(x: column, y: y, y + 1))
            }
            XCTAssertLessThan(worst, 40, "\(shot.name): a seam below the picture (rows differ by \(worst))")
        }
    }
}

/// Android's render `Stage`: the extended cover over the whole player, the top scrim (status bar 24 + top bar 64 +
/// 48 pt), the song block at the bottom with the bottom scrim rising 140 pt above it.
private struct PlayerExtendStage: View {
    let picture: CGImage
    let blur: PlayerCoverBlur
    let aspect: Double
    let darkTheme: Bool

    var body: some View {
        let size = CGSize(width: 411, height: 914)
        ZStack(alignment: .top) {
            Color(red: 0, green: 1, blue: 0)
            PlayerExtendedCover(blur: blur, areaAspect: aspect,
                                ramps: aspect == 1 ? PlayerFullBleed.still : PlayerFullBleed.video, size: size) { area in
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: area.width, height: area.height)
                    .clipped()
            }
            PlayerFullBleedScrim(top: true, darkTheme: darkTheme)
                .frame(height: 24 + 64 + PlayerFullBleed.topScrimExtra)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                SongBlock()
                    .background(alignment: .bottom) {
                        PlayerFullBleedScrim(top: false, darkTheme: darkTheme)
                            .padding(.top, -PlayerFullBleed.bottomScrimLead)
                    }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// Stand-in for the song block: title row, progress, transport, pills (the real sizes, roughly; Android's stand-in).
private struct SongBlock: View {
    private static let text = Color(red: 0xE8 / 255, green: 0xEE / 255, blue: 0xF0 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("These walls").font(.system(size: 26, weight: .bold)).foregroundStyle(Self.text)
                Text("Some artist").font(.system(size: 18)).foregroundStyle(Self.text.opacity(0.8))
            }
            .padding(.horizontal, 8)
            VStack(spacing: 6) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Self.text.opacity(0.25))
                        Capsule().fill(Self.text).frame(width: proxy.size.width * 0.55)
                    }
                }
                .frame(height: 6)
                HStack {
                    Text("2:00")
                    Spacer()
                    Text("3:37")
                }
                .font(.system(size: 12))
                .foregroundStyle(Self.text.opacity(0.7))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            HStack {
                Spacer()
                Circle().fill(Color(red: 0x9E / 255, green: 0xCF / 255, blue: 0xD4 / 255)).frame(width: 64, height: 64)
                Spacer()
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0xCD / 255, green: 0xE8 / 255, blue: 0xEB / 255))
                    .frame(width: 120, height: 80)
                Spacer()
                Circle().fill(Color(red: 0x9E / 255, green: 0xCF / 255, blue: 0xD4 / 255)).frame(width: 64, height: 64)
                Spacer()
            }
            .frame(height: 88)
            Spacer().frame(height: 4)
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { _ in Capsule().fill(Self.text.opacity(0.16)).frame(height: 48) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 36)
    }
}

/// An RGBA copy of a rendered picture, row 0 at the top.
private struct RenderBitmap {
    let width: Int
    let height: Int
    private let pixels: [UInt8]

    init?(_ image: CGImage) {
        let w = image.width, h = image.height
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        width = w
        height = h
        pixels = buffer
    }

    private func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * width + x) * 4
        return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
    }

    /// The stage's pure green shows through (darkened by a scrim at most): nothing was drawn there.
    func isStageGreen(x: Int, y: Int) -> Bool {
        let (r, g, b) = rgb(x, y)
        return g - r > 80 && g - b > 80
    }

    /// Sum of the channel differences between rows `a` and `b` of column `x`.
    func difference(x: Int, y a: Int, _ b: Int) -> Int {
        let p = rgb(x, a), q = rgb(x, b)
        return abs(p.0 - q.0) + abs(p.1 - q.1) + abs(p.2 - q.2)
    }
}

/// Covers painted like real ones (Android's render covers, the same shapes and colours). Drawn with y down.
private enum PaintedCovers {
    static let side = 900

    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // y down, like Android's Canvas.
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        return ctx
    }

    private static func color(_ argb: UInt32) -> CGColor {
        CGColor(red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
                blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat(argb >> 24) / 255)
    }

    private static func linear(_ ctx: CGContext, _ colors: [UInt32], _ locations: [CGFloat]?, from: CGPoint,
                               to: CGPoint, clip rect: CGRect) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors.map(color) as CFArray, locations: locations) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// A sea at sunset seen from the water line, a fin on the right (the "these walls" kind of cover).
    static func sea(width w: Int, height h: Int) -> CGImage? {
        guard let c = context(w, h) else { return nil }
        let W = CGFloat(w), H = CGFloat(h)
        let horizon = H * 0.36
        linear(c, [0xFF6F8FB0, 0xFFB9A7B8, 0xFFE8B9AE], nil, from: .zero, to: CGPoint(x: 0, y: horizon),
               clip: CGRect(x: 0, y: 0, width: W, height: horizon))
        c.setFillColor(color(0x66FFF1EA))
        for i in 0..<7 {
            let f = CGFloat(i)
            c.fillEllipse(in: CGRect(x: W * (0.05 + f * 0.14), y: H * (0.15 + CGFloat(i % 3) * 0.04),
                                     width: W * 0.25, height: H * 0.04))
        }
        linear(c, [0xFF4A9AA2, 0xFF2A7F89, 0xFF155A64, 0xFF0C4650], [0, 0.3, 0.7, 1],
               from: CGPoint(x: 0, y: horizon), to: CGPoint(x: 0, y: H),
               clip: CGRect(x: 0, y: horizon, width: W, height: H - horizon))
        c.setFillColor(color(0x334FD0DA))
        for i in 0..<14 {
            let f = CGFloat(i), row = CGFloat(i % 4)
            c.fillEllipse(in: CGRect(x: -W * 0.1 + f * W * 0.09, y: horizon + H * 0.02 + row * H * 0.035,
                                     width: W * 0.35, height: H * 0.03))
        }
        c.setFillColor(color(0xFFB98A6E))
        c.fillEllipse(in: CGRect(x: W * 0.18 - H * 0.035, y: horizon - H * 0.065, width: H * 0.07, height: H * 0.07))
        c.setFillColor(color(0xFFCFC2A8))
        c.fill(CGRect(x: W * 0.12, y: horizon - H * 0.01, width: W * 0.13, height: H * 0.02))
        c.setFillColor(color(0xFF2B2E31))
        c.beginPath()
        c.move(to: CGPoint(x: W * 0.62, y: horizon + H * 0.01))
        c.addCurve(to: CGPoint(x: W * 0.88, y: horizon - H * 0.22),
                   control1: CGPoint(x: W * 0.78, y: horizon - H * 0.06),
                   control2: CGPoint(x: W * 0.86, y: horizon - H * 0.20))
        c.addLine(to: CGPoint(x: W * 0.93, y: horizon + H * 0.01))
        c.closePath()
        c.fillPath()
        return c.makeImage()
    }

    /// A figure in a white suit, reclining on black, a pink neon streak (the "beat it" kind of cover).
    static func suit() -> CGImage? {
        let s = CGFloat(side)
        guard let c = context(side, side) else { return nil }
        c.setFillColor(color(0xFF0B0B0E))
        c.fill(CGRect(x: 0, y: 0, width: s, height: s))
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [color(0xFF2A2A33), color(0xFF0B0B0E)] as CFArray, locations: nil) {
            c.drawRadialGradient(gradient, startCenter: CGPoint(x: s * 0.5, y: s * 0.45), startRadius: 0,
                                 endCenter: CGPoint(x: s * 0.5, y: s * 0.45), endRadius: s * 0.6,
                                 options: [.drawsAfterEndLocation])
        }
        c.setFillColor(color(0xFFEDEDEA))
        c.beginPath()
        c.move(to: CGPoint(x: 0, y: s * 0.55))
        c.addCurve(to: CGPoint(x: s * 0.80, y: s * 0.35), control1: CGPoint(x: s * 0.25, y: s * 0.35),
                   control2: CGPoint(x: s * 0.55, y: s * 0.30))
        c.addLine(to: CGPoint(x: s * 0.95, y: s * 0.75))
        c.addCurve(to: CGPoint(x: 0, y: s * 0.95), control1: CGPoint(x: s * 0.7, y: s * 0.95),
                   control2: CGPoint(x: s * 0.3, y: s * 1.0))
        c.closePath()
        c.fillPath()
        c.setFillColor(color(0xFF1C1C20))
        c.fillEllipse(in: CGRect(x: s * 0.40, y: s * 0.38, width: s * 0.26, height: s * 0.42))
        c.setFillColor(color(0xFF8A5A40))
        c.fillEllipse(in: CGRect(x: s * 0.58, y: s * 0.14, width: s * 0.16, height: s * 0.16))
        c.setFillColor(color(0xFF151010))
        c.fillEllipse(in: CGRect(x: s * 0.57, y: s * 0.07, width: s * 0.18, height: s * 0.18))
        c.setFillColor(color(0xFF8A5A40))
        c.fillEllipse(in: CGRect(x: s * 0.60, y: s * 0.17, width: s * 0.12, height: s * 0.14))
        c.setLineWidth(s * 0.012)
        c.setStrokeColor(color(0xFFFF3FC8))
        c.strokeLineSegments(between: [CGPoint(x: s * 0.86, y: s * 0.62), CGPoint(x: s * 0.98, y: s * 0.92)])
        c.setStrokeColor(color(0xFFE0E6FF))
        c.strokeLineSegments(between: [CGPoint(x: s * 0.04, y: s * 0.14), CGPoint(x: s * 0.24, y: s * 0.10)])
        return c.makeImage()
    }

    /// A bright graphic cover: a sun disc over coloured bands.
    static func graphic() -> CGImage? {
        let s = CGFloat(side)
        guard let c = context(side, side) else { return nil }
        linear(c, [0xFF3A1C71, 0xFFD76D77, 0xFFFFAF7B], nil, from: .zero, to: CGPoint(x: s, y: s),
               clip: CGRect(x: 0, y: 0, width: s, height: s))
        c.setFillColor(color(0xFFFFE29A))
        c.fillEllipse(in: CGRect(x: s * 0.3, y: s * 0.22, width: s * 0.4, height: s * 0.4))
        let bands: [UInt32] = [0xFF2C1A4D, 0xFF46236E, 0xFF6A2C80, 0xFF8F3A86]
        for (i, band) in bands.enumerated() {
            c.setFillColor(color(band))
            c.fill(CGRect(x: 0, y: s * (0.62 + CGFloat(i) * 0.095), width: s, height: s * 0.095))
        }
        return c.makeImage()
    }
}
