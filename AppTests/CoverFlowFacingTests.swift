import PixlFoundation
import SwiftUI
import UIKit
import XCTest
@testable import PixlAudio

/// Cover Flow's 3D on rendered pixels (Android `CoverFlowFacingTest` + `CoverFlowRenderShotsTest`, PR #78): the app's
/// own transform (`coverFlowTransform`, what every cover of the carousel gets) drawn off screen, so the turn can be
/// checked and looked at without a phone.
///
/// - The facing check: a white cover turned as a stack cover (its sideways offset undone) on black; its two edges are
///   measured and the inner one must be the shorter (it recedes: the cover faces the middle). The owner's complaint of
///   2026-12-04, "the covers are facing the side", is exactly this check failing.
/// - The renders: numbered covers with a white bar on each cover's LEFT edge, the carousel moving from cover 7 to
///   cover 8 at offsets 0, 0.25, 0.5, 0.75 and 1, inline portrait (411 × 320 pt) and full-screen landscape
///   (891 × 300 pt). Attached as `coverflow-<portrait|landscape>-<offset>`; CI exports them to the `renders-<sha>`
///   artifact.
///
/// Rendering: `ImageRenderer` first; if its picture shows no perspective at all (CI's first run: it drew turned covers
/// not at all), the same view is drawn by a window (`drawHierarchy`), which goes through Core Animation as the screen
/// does. The carousel renders always use the window, and check that the turned neighbours are there.
@MainActor
final class CoverFlowFacingTests: XCTestCase {
    // MARK: Facing

    func testARightHandCoverFacesTheMiddleItsInnerLeftEdgeRecedes() throws {
        let (left, right) = try edgeHeights(1)
        XCTAssertLessThan(left, right, "right stack: the left (inner) edge \(left) px should be shorter than the right "
                                       + "edge \(right) px (the cover faces the side)")
        XCTAssertGreaterThan(Double(right - left), Double(right) * 0.08,
                             "perspective too weak to read as a turn: \(left) vs \(right)")
    }

    func testALeftHandCoverFacesTheMiddleItsInnerRightEdgeRecedes() throws {
        let (left, right) = try edgeHeights(-1)
        XCTAssertLessThan(right, left, "left stack: the right (inner) edge \(right) px should be shorter than the left "
                                       + "edge \(left) px (the cover faces the side)")
    }

    func testEveryStackCoverFacesTheMiddleNotOnlyTheFirst() throws {
        let (rightStackLeft, rightStackRight) = try edgeHeights(3.4)
        XCTAssertLessThan(rightStackLeft, rightStackRight, "a deep right-stack cover faces the side")
        let (leftStackLeft, leftStackRight) = try edgeHeights(-2.6)
        XCTAssertLessThan(leftStackRight, leftStackLeft, "a deep left-stack cover faces the side")
    }

    func testTheCentreCoverIsFlat() throws {
        let (left, right) = try edgeHeights(0)
        XCTAssertLessThanOrEqual(abs(left - right), 2, "the middle cover should face the viewer: \(left) vs \(right)")
    }

    /// Edge heights (px) of a white `cover` turned as a cover `d` from the middle, measured a tenth inside each edge
    /// (anti-aliasing at the very edge).
    private func edgeHeights(_ d: Double) throws -> (Int, Int) {
        let cover: CGFloat = 240
        var pose = CoverFlowPose(d: d, flat: false)
        // Undo the sideways offset so the turned cover sits in the middle of the picture.
        pose.offsetX = 0
        let view = ZStack {
            Color.black
            Color.white
                .frame(width: cover, height: cover)
                .coverFlowTransform(pose, size: cover, cardHeight: cover)
        }
        .frame(width: 600, height: 400)
        .environment(\.colorScheme, .dark)

        var image = Self.renderWithImageRenderer(view, scale: 1)
        var heights = try XCTUnwrap(Bitmap(image)).edgeHeights()
        var path = "ImageRenderer"
        if d != 0 && heights.0 == heights.1 {
            // No perspective at all: draw it the way the screen does.
            image = Self.renderInWindow(view, size: CGSize(width: 600, height: 400), scale: 1)
            heights = try XCTUnwrap(Bitmap(image)).edgeHeights()
            path = "window"
        }
        if let image {
            let attachment = XCTAttachment(image: UIImage(cgImage: image))
            attachment.name = "coverflow-facing-d\(d)-\(path)-\(heights.0)x\(heights.1)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        return heights
    }

    // MARK: Renders at offsets 0 … 1 (moving from cover 7 to cover 8)

    func testRendersTheCarouselBetweenTwoCovers() throws {
        let offsets: [(String, Double)] = [("0.00", 0), ("0.25", 0.25), ("0.50", 0.5), ("0.75", 0.75), ("1.00", 1)]
        let stages: [(String, CGSize, Bool)] = [("portrait", CGSize(width: 411, height: 320), false),
                                                 ("landscape", CGSize(width: 891, height: 300), true)]
        for (stageName, size, landscape) in stages {
            for (offsetName, offset) in offsets {
                let stage = CoverFlowRenderStage(position: 7 + offset, size: size, landscape: landscape)
                let rendered = try XCTUnwrap(Self.renderInWindow(stage, size: size, scale: 2),
                                             "\(stageName) \(offsetName) did not render")
                if offset == 0 {
                    // The turned neighbours are drawn: the middle of each side cover is not background.
                    let s = CoverFlowGeometry(area: size, landscape: landscape).size
                    let bitmap = try XCTUnwrap(Bitmap(rendered))
                    let y = Int(size.height * 0.46 * 2)
                    for side in [-1.0, 1.0] {
                        let x = Int((size.width / 2 + CGFloat(CoverFlowMath.offsetX(side)) * s) * 2)
                        XCTAssertTrue(bitmap.isCover(x: x, y: y), "\(stageName): the cover at d \(side) was not drawn")
                    }
                }
                let attachment = XCTAttachment(image: UIImage(cgImage: rendered, scale: 2, orientation: .up))
                attachment.name = "coverflow-\(stageName)-\(offsetName)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    // MARK: Rendering

    private static func renderWithImageRenderer(_ view: some View, scale: CGFloat) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.cgImage
    }

    private static func renderInWindow(_ view: some View, size: CGSize, scale: CGFloat) -> CGImage? {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return nil
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: view.frame(width: size.width, height: size.height))
        host.view.frame = window.bounds
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        return image.cgImage
    }
}

/// An RGBA copy of a rendered picture.
private struct Bitmap {
    let width: Int
    let height: Int
    private let pixels: [UInt8]

    init?(_ image: CGImage?) {
        guard let image else { return nil }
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

    /// Not the stage's background (20, 18, 24) at (`x`, `y`), counted from the top.
    func isCover(x: Int, y: Int) -> Bool {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return false }
        // The buffer's first row is the picture's top.
        let i = (y * width + x) * 4
        let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
        return abs(r - 20) + abs(g - 18) + abs(b - 24) > 40
    }

    /// Bright pixels in column `x`.
    func opaque(_ x: Int) -> Int {
        var n = 0
        for y in 0..<height where pixels[(y * width + x) * 4] > 128 { n += 1 }
        return n
    }

    /// The heights of the white shape's left and right edges, a tenth of its width inside each.
    func edgeHeights() -> (Int, Int) {
        let columns = (0..<width).filter { opaque($0) > 0 }
        guard let first = columns.first, let last = columns.last else { return (0, 0) }
        let span = last - first
        return (opaque(first + span / 10), opaque(last - span / 10))
    }
}

/// The carousel as Cover Flow lays it out, with plain numbered covers (Android's render `Stage`): cover S from the area,
/// its centre at 46 % of the height, each cover through `coverFlowTransform`, drawn in `CoverFlowMath.zIndex` order.
private struct CoverFlowRenderStage: View {
    let position: Double
    let size: CGSize
    let landscape: Bool

    private static let palette: [Color] = [
        0xE53935, 0x8E24AA, 0x3949AB, 0x039BE5, 0x00897B, 0x7CB342, 0xFDD835, 0xFB8C00, 0x6D4C41, 0x546E7A,
        0xD81B60, 0x5E35B1, 0x1E88E5, 0x00ACC1, 0x43A047, 0xC0CA33,
    ].map { Color(red: Double(($0 >> 16) & 0xFF) / 255, green: Double(($0 >> 8) & 0xFF) / 255,
                  blue: Double($0 & 0xFF) / 255) }

    var body: some View {
        let s = CoverFlowGeometry(area: size, landscape: landscape).size
        let shift = size.height * 0.46 - size.height / 2
        ZStack {
            Color(red: 20.0 / 255, green: 18.0 / 255, blue: 24.0 / 255)
            ForEach(Self.palette.indices, id: \.self) { i in
                let d = Double(i) - position
                if abs(d) <= Double(CoverFlowMath.window) + 0.5 {
                    cover(i, size: s)
                        .coverFlowTransform(CoverFlowPose(d: d, flat: false), size: s, cardHeight: s)
                        .offset(y: shift)
                        .opacity(CoverFlowMath.alpha(d))
                        .zIndex(CoverFlowMath.zIndex(d))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private func cover(_ i: Int, size s: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Self.palette[i]
            Color.white.frame(width: s * 0.10)
            Text("\(i)")
                .font(.system(size: 56, weight: .regular))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: s, height: s)
        .clipShape(RoundedRectangle(cornerRadius: s * CGFloat(CoverFlowMath.corner), style: .continuous))
    }
}
