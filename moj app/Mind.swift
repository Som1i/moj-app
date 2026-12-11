import Foundation
import LinkPresentation
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// A collection in the Mind tab, like "Ideje" or "Recepti".
@Model
final class MindSpace {
    var name: String
    var icon: String
    var createdAt: Date
    @Relationship(deleteRule: .nullify, inverse: \MindItem.space)
    var items: [MindItem]

    init(name: String, icon: String = "square.stack") {
        self.name = name
        self.icon = icon
        self.createdAt = .now
        self.items = []
    }
}

/// Something saved in the Mind tab: a screenshot, a link or a note.
@Model
final class MindItem {
    var kindRaw: String
    @Attribute(.externalStorage) var imageData: Data?
    var url: String
    var title: String
    var notes: String
    var tags: [String]
    var createdAt: Date
    var space: MindSpace?

    init(kind: Kind, imageData: Data? = nil, url: String = "", title: String = "", notes: String = "", tags: [String] = [], space: MindSpace? = nil) {
        self.kindRaw = kind.rawValue
        self.imageData = imageData
        self.url = url
        self.title = title
        self.notes = notes
        self.tags = tags
        self.createdAt = .now
        self.space = space
    }

    enum Kind: String { case image, link, note }

    var kind: Kind { Kind(rawValue: kindRaw) ?? .note }

    var host: String {
        URL(string: url)?.host()?.replacingOccurrences(of: "www.", with: "") ?? url
    }

    /// Whether the item matches a search: every word must appear in the title,
    /// notes, link, space or tags. "#tag" matches tags only.
    func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = [title, notes, url, space?.name ?? ""].joined(separator: " ").lowercased()
        let lowerTags = tags.map { $0.lowercased() }
        return words.allSatisfy { word in
            if word.hasPrefix("#") {
                let tag = String(word.dropFirst())
                return tag.isEmpty || lowerTags.contains { $0.hasPrefix(tag) }
            }
            return haystack.contains(word) || lowerTags.contains { $0.contains(word) }
        }
    }
}

// MARK: - Adding things

enum MindImport {
    /// Saves picked photos as screenshot items, shrunk to a sensible size.
    static func addImages(_ items: [PhotosPickerItem], to space: MindSpace?, in context: ModelContext) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let stored = shrink(data) ?? data
            context.insert(MindItem(kind: .image, imageData: stored, space: space))
        }
    }

    /// Saves a link, then fills in its title and preview image in the background.
    @discardableResult
    static func addLink(_ text: String, title: String = "", notes: String = "", tags: [String] = [], to space: MindSpace?, in context: ModelContext) -> MindItem? {
        guard let url = normalizedURL(text) else { return nil }
        let item = MindItem(kind: .link, url: url.absoluteString, title: title, notes: notes, tags: tags, space: space)
        context.insert(item)
        Task { await fetchPreview(for: item) }
        return item
    }

    static func normalizedURL(_ text: String) -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if !trimmed.contains("://") { trimmed = "https://" + trimmed }
        guard let url = URL(string: trimmed), url.host() != nil else { return nil }
        return url
    }

    /// Fetches the page title and preview image for a link item.
    static func fetchPreview(for item: MindItem) async {
        guard let url = URL(string: item.url) else { return }
        let provider = LPMetadataProvider()
        provider.timeout = 10
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else { return }
        if item.title.isEmpty, let title = metadata.title { item.title = title }
        if item.imageData == nil, let imageProvider = metadata.imageProvider {
            let data: Data? = await withCheckedContinuation { continuation in
                _ = imageProvider.loadDataRepresentation(for: .image) { data, _ in
                    continuation.resume(returning: data)
                }
            }
            if let data { item.imageData = shrink(data) ?? data }
        }
    }

    /// Re-encodes an image as JPEG no larger than 1600 px on its long side.
    static func shrink(_ data: Data) -> Data? {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 1600
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8)
        #else
        return nil
        #endif
    }
}

/// Shows stored image data. Decoded once, off the main thread, as a screen-sized thumbnail,
/// and kept in a cache, so scrolling never decodes a full photo on the main thread.
struct MindImage: View {
    let data: Data?

    #if canImport(UIKit)
    @State private var image: UIImage?
    private static let cache = NSCache<NSData, UIImage>()
    #endif

    var body: some View {
        #if canImport(UIKit)
        Group {
            if let image = image ?? data.flatMap({ Self.cache.object(forKey: $0 as NSData) }) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                placeholder
            }
        }
        .task(id: data?.hashValue) {
            guard let data, image == nil else { return }
            let key = data as NSData
            if let cached = Self.cache.object(forKey: key) { image = cached; return }
            let decoded = await Task.detached(priority: .userInitiated) {
                UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 900, height: 900))
            }.value
            if let decoded {
                Self.cache.setObject(decoded, forKey: key)
                image = decoded
            }
        }
        #else
        placeholder
        #endif
    }

    private var placeholder: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.06))
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                Image(systemName: "photo")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.textMuted)
            }
    }
}
