import SwiftUI
import UIKit

/// Custom art lives in Application Support/art. Games store "local:<file name>", because
/// the app container path can change between installs.
enum ArtStore {
    private static let prefix = "local:"
    private static let cache = NSCache<NSString, UIImage>()

    private static var dir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("art", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func isLocal(_ source: String) -> Bool { source.hasPrefix(prefix) }

    /// Scales the picture down to a sensible poster size and writes it as JPEG.
    static func save(_ image: UIImage) -> String? {
        let longest = max(image.size.width, image.size.height) * image.scale
        guard longest > 0 else { return nil }
        let ratio = min(1, 1800 / longest)
        let size = CGSize(width: image.size.width * image.scale * ratio,
                          height: image.size.height * image.scale * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: dir.appendingPathComponent(name), options: .atomic)
        } catch {
            return nil
        }
        return prefix + name
    }

    static func image(_ source: String) -> UIImage? {
        guard isLocal(source) else { return nil }
        if let hit = cache.object(forKey: source as NSString) { return hit }
        let path = dir.appendingPathComponent(String(source.dropFirst(prefix.count))).path
        guard let img = UIImage(contentsOfFile: path) else { return nil }
        cache.setObject(img, forKey: source as NSString)
        return img
    }

    /// Deletes files no game refers to any more.
    static func prune(keeping games: [Game]) {
        let used = Set(games.compactMap { $0.artURL }.filter { isLocal($0) }.map { String($0.dropFirst(prefix.count)) })
        for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !used.contains(name) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }
}

/// Shows art from either a web address or a saved photo.
struct ArtImage<Fallback: View>: View {
    let source: String?
    @ViewBuilder let fallback: () -> Fallback

    var body: some View {
        if let s = source, ArtStore.isLocal(s) {
            if let img = ArtStore.image(s) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                fallback()
            }
        } else if let s = source, let url = URL(string: s) {
            AsyncImage(url: url) { phase in
                if let img = phase.image { img.resizable().scaledToFill() } else { fallback() }
            }
        } else {
            fallback()
        }
    }
}
