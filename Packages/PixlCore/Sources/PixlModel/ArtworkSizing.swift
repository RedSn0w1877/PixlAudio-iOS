// The crispest cover (owner 2026-12-09, "the crispiest cover"): how many pixels a cover is asked for, and the larger
// variant of a remote cover's URL when the view needs more pixels than the URL holds. Ports of Android's
// `data/image/ArtworkSizing.kt` and `RemoteThumbnailUrls.upgradeFor` (PR #83), the same values; pure, so PixlCore's tests
// cover them on every platform.

import Foundation

public enum ArtworkSizing {
    /// The largest square the app ever decodes a cover at (2048 × 2048 RGBA is 16 MB).
    public static let maxSafePixels = 2048

    /// Used when the screen size is not known yet.
    public static let fallbackPlayerPixels = 1440

    /// Square size for the full-screen player's cover: the side it is drawn at (since 2026-12-09 the screen's shortest
    /// side: a full-width square in portrait; the name is from when the cover filled the whole player), never more than
    /// `maxSafePixels`, and never more than the Album art quality setting's cap when one is picked (`qualityMaxPixels`
    /// nil or ≤ 0 = Original, no cap of its own). `screenLongestPixels` ≤ 0 = unknown.
    public static func playerRequestPixels(qualityMaxPixels: Int?, screenLongestPixels: Int) -> Int {
        let screen = screenLongestPixels > 0 ? screenLongestPixels : fallbackPlayerPixels
        let cap = min(screen, maxSafePixels)
        if let quality = qualityMaxPixels, quality > 0 { return min(quality, cap) }
        return cap
    }
}

/// Larger variants of remote cover URLs (Android `RemoteThumbnailUrls.upgradeFor`): Google's resizer up to the target,
/// YouTube's `maxresdefault`, Spotify's cover as uploaded. Never returns a smaller variant.
public enum ArtworkURLUpgrade {
    /// Google resizer sizes an upgrade may ask for (the largest is the safe decode cap).
    static let googleSizes = [768, 1024, 1440, 2048]

    /// YouTube's fixed thumbnail names and their width; `maxresdefault` is 1280 × 720.
    static let ytimgSmallNames: [String: Int] = [
        "default": 120, "mqdefault": 320, "hqdefault": 480, "sddefault": 640, "hq720": 1280,
    ]
    static let ytimgMaxres = "maxresdefault"
    static let ytimgMaxresPixels = 1280

    /// Spotify album covers: the same hash under a size prefix. 64, 300 and 640 px are what the API lists;
    /// `ab67616d000082c1` is the cover as uploaded (usually 1000–2000 px).
    static let spotifyCoverPrefixes: [String: Int] = [
        "ab67616d00004851": 64, "ab67616d00001e02": 300, "ab67616d0000b273": 640,
    ]
    static let spotifyOriginalPrefix = "ab67616d000082c1"

    /// The URL of a larger variant of `url` when a `targetPixels` image needs more pixels than `url` holds, or nil
    /// (unknown CDN, already large enough, or no larger variant exists).
    public static func upgrade(_ url: String, targetPixels: Int) -> String? {
        guard targetPixels > 0, let host = host(of: url) else { return nil }
        if host.hasSuffix("googleusercontent.com") || host.hasSuffix("ggpht.com") { return google(url, targetPixels) }
        if host.hasSuffix("ytimg.com") { return ytimg(url, targetPixels) }
        if host == "i.scdn.co" { return spotify(url, targetPixels) }
        return nil
    }

    private static func host(of url: String) -> String? {
        guard let components = URLComponents(string: url), let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return components.host?.lowercased()
    }

    private static func digits(_ s: Substring) -> (value: Int, rest: Substring)? {
        let number = s.prefix { $0.isASCII && $0.isNumber }
        guard !number.isEmpty, number.count <= 5, let value = Int(number) else { return nil }
        return (value, s.dropFirst(number.count))
    }

    /// `…=w544-h544-l90-rj` (square only) or `…=s176-c-k`.
    private static func google(_ url: String, _ target: Int) -> String? {
        guard let eq = url.lastIndex(of: "=") else { return nil }
        let head = url[..<eq]
        let spec = url[url.index(after: eq)...]
        let size = googleSizes.first { $0 >= target } ?? googleSizes[googleSizes.count - 1]
        if spec.hasPrefix("w"), let w = digits(spec.dropFirst()), w.rest.hasPrefix("-h"),
           let h = digits(w.rest.dropFirst(2)) {
            guard w.value == h.value, w.value < target, size > w.value else { return nil }
            return "\(head)=w\(size)-h\(size)\(h.rest)"
        }
        if spec.hasPrefix("s"), let side = digits(spec.dropFirst()) {
            guard side.value < target, size > side.value else { return nil }
            return "\(head)=s\(size)\(side.rest)"
        }
        return nil
    }

    /// `https://i.ytimg.com/vi/<id>/hqdefault.jpg?sqp=…` → `https://i.ytimg.com/vi/<id>/maxresdefault.jpg` (the query
    /// signs the small variant only; the plain maxres URL needs none).
    private static func ytimg(_ url: String, _ target: Int) -> String? {
        guard let components = URLComponents(string: url), let scheme = components.scheme,
              let host = components.host?.lowercased(), isYtimgHost(host) else { return nil }
        let parts = components.path.split(separator: "/", omittingEmptySubsequences: false)
        // "", "vi" | "vi_webp", id, "name.ext"
        guard parts.count == 4, parts[0].isEmpty, parts[1] == "vi" || parts[1] == "vi_webp", !parts[2].isEmpty,
              let dot = parts[3].lastIndex(of: ".") else { return nil }
        let name = parts[3][..<dot], ext = parts[3][parts[3].index(after: dot)...]
        guard ext == "jpg" || ext == "webp", let width = ytimgSmallNames[String(name)] else { return nil }
        guard width < target, width < ytimgMaxresPixels else { return nil }
        return "\(scheme)://\(host)/\(parts[1])/\(parts[2])/\(ytimgMaxres).\(ext)"
    }

    /// `i.ytimg.com`, `i9.ytimg.com`: `i` and at most one digit.
    private static func isYtimgHost(_ host: String) -> Bool {
        guard host.hasSuffix(".ytimg.com") else { return false }
        let sub = host.dropLast(".ytimg.com".count)
        guard sub.first == "i" else { return false }
        let rest = sub.dropFirst()
        return rest.isEmpty || (rest.count == 1 && rest.first!.isNumber)
    }

    /// `https://i.scdn.co/image/ab67616d0000b273<hash>` → the uploaded size under `ab67616d000082c1`.
    private static func spotify(_ url: String, _ target: Int) -> String? {
        guard let range = url.range(of: "://i.scdn.co/image/") else { return nil }
        let id = url[range.upperBound...]
        guard id.count >= 16 + 24, id.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        let prefix = String(id.prefix(16))
        guard let size = spotifyCoverPrefixes[prefix], size < target else { return nil }
        return String(url[..<range.upperBound]) + spotifyOriginalPrefix + String(id.dropFirst(16))
    }
}
