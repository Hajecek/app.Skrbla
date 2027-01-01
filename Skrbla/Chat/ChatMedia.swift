//
//  ChatMedia.swift
//  Skrbla
//
//  Fotky, videa a hlasovky ve zprávách: příprava k odeslání, soubory v telefonu, náhled a prohlížeč.
//

import AVKit
import PhotosUI
import SwiftUI

// MARK: - Příprava

/// Příloha, kterou odesílám. Soubory leží v dočasné složce.
enum ChatOutgoing: Equatable, Sendable {
    /// JPEG.
    case photo(Data)
    /// `frames` je arch se snímky, server podle něj video zkontroluje a neuloží ho.
    case video(URL, durationMs: Int, poster: Data, frames: Data)
    case voice(URL, durationMs: Int, waveform: [Int])

    var kind: ChatKind {
        switch self {
        case .photo: return .photo
        case .video: return .video
        case .voice: return .voice
        }
    }

    /// Obrázek do bubliny, než zprávu potvrdí server.
    var preview: Data? {
        switch self {
        case .photo(let data), .video(_, _, let data, _): return data
        case .voice: return nil
        }
    }

    var file: URL? {
        switch self {
        case .photo: return nil
        case .video(let url, _, _, _), .voice(let url, _, _): return url
        }
    }

    var attachment: ChatAttachment {
        switch self {
        case .photo(let data):
            let size = UIImage(data: data)?.size
            return ChatAttachment(width: size.map { Int($0.width) }, height: size.map { Int($0.height) })
        case .video(_, let duration, let poster, _):
            let size = UIImage(data: poster)?.size
            return ChatAttachment(width: size.map { Int($0.width) }, height: size.map { Int($0.height) }, durationMs: duration)
        case .voice(_, let duration, let waveform):
            return ChatAttachment(durationMs: duration, waveform: waveform)
        }
    }

    var fields: [String: String] {
        switch self {
        case .photo: return [:]
        case .video(_, let duration, _, _): return ["duration_ms": String(duration)]
        case .voice(_, let duration, let waveform):
            return ["duration_ms": String(duration), "waveform": waveform.map(String.init).joined(separator: ",")]
        }
    }

    var uploads: [ServerUpload] {
        switch self {
        case .photo(let data):
            return [ServerUpload(name: "media", filename: "photo.jpg", type: "image/jpeg", source: .data(data))]
        case .video(let url, _, let poster, let frames):
            return [
                ServerUpload(name: "media", filename: "video.mp4", type: "video/mp4", source: .file(url)),
                ServerUpload(name: "poster", filename: "poster.jpg", type: "image/jpeg", source: .data(poster)),
                ServerUpload(name: "frames", filename: "frames.jpg", type: "image/jpeg", source: .data(frames))
            ]
        case .voice(let url, _, _):
            return [ServerUpload(name: "media", filename: "voice.m4a", type: "audio/mp4", source: .file(url))]
        }
    }

    func deleteFile() {
        if let file { try? FileManager.default.removeItem(at: file) }
    }
}

/// Proč příloha nejde poslat a co s tím.
struct ChatMediaProblem: Error, Equatable {
    var title: String
    var detail: String

    static let tooLong = ChatMediaProblem(title: "Video je moc dlouhé", detail: "Poslat jde nejvýš 1 minuta. Zkrať ho ve Fotkách a vyber znovu.")
    static let tooBig = ChatMediaProblem(title: "Video je moc velké", detail: "Ani po zmenšení se nevešlo do 25 MB. Zkus kratší.")
    static let unreadable = ChatMediaProblem(title: "Nepodařilo se načíst", detail: "Soubor je možná jen na iCloudu, nebo má nepodporovaný formát. Zkus jiný.")
}

enum ChatMediaPrep {
    private static let maxVideoSeconds = 60.0
    /// Ve větším souboru SAI neuslyší zvuk.
    private static let maxVideoBytes = 25_000_000

    private struct PickedMovie: Transferable {
        let url: URL

        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
                let copy = temporaryFile(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
                try FileManager.default.copyItem(at: received.file, to: copy)
                return Self(url: copy)
            }
        }
    }

    static func isVideo(_ item: PhotosPickerItem) -> Bool {
        item.supportedContentTypes.contains { $0.conforms(to: .movie) }
    }

    static func load(_ item: PhotosPickerItem) async throws -> ChatOutgoing {
        if isVideo(item) {
            guard let movie = try? await item.loadTransferable(type: PickedMovie.self) else { throw ChatMediaProblem.unreadable }
            defer { try? FileManager.default.removeItem(at: movie.url) }
            return try await video(movie.url)
        }
        guard let data = try? await item.loadTransferable(type: Data.self), let jpeg = await photo(data, side: 2048) else {
            throw ChatMediaProblem.unreadable
        }
        return .photo(jpeg)
    }

    /// Zmenšený JPEG bez polohy a dalších údajů z původní fotky.
    static func photo(_ data: Data, side: Int) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side
            ] as [CFString: Any] as CFDictionary
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
            return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
        }.value
    }

    /// MP4 do 720p s náhledem. Detailní video, které by přesáhlo limit, se převede ještě jednou v nižší kvalitě.
    static func video(_ source: URL) async throws -> ChatOutgoing {
        let asset = AVURLAsset(url: source)
        guard let seconds = try? await asset.load(.duration).seconds, seconds.isFinite, seconds > 0 else { throw ChatMediaProblem.unreadable }
        guard seconds <= maxVideoSeconds + 0.5 else { throw ChatMediaProblem.tooLong }
        for preset in [AVAssetExportPreset1280x720, AVAssetExportPresetMediumQuality] {
            try Task.checkCancellation()
            let output = temporaryFile("mp4")
            guard let export = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            export.shouldOptimizeForNetworkUse = true
            // Bez polohy, kde se točilo.
            export.metadataItemFilter = .forSharing()
            do {
                try await export.export(to: output, as: .mp4)
                let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                if size <= maxVideoBytes, let poster = await poster(output), let frames = await frames(output, seconds: seconds) {
                    return .video(output, durationMs: Int(min(seconds, maxVideoSeconds) * 1000), poster: poster, frames: frames)
                }
                try? FileManager.default.removeItem(at: output)
                if size <= maxVideoBytes { throw ChatMediaProblem.unreadable }
            } catch {
                try? FileManager.default.removeItem(at: output)
                try Task.checkCancellation()
                throw ChatMediaProblem.unreadable
            }
        }
        throw ChatMediaProblem.tooBig
    }

    private static func poster(_ url: URL) async -> Data? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1280, height: 1280)
        guard let frame = try? await generator.image(at: CMTime(seconds: 0.1, preferredTimescale: 600)).image else { return nil }
        return UIImage(cgImage: frame).jpegData(compressionQuality: 0.8)
    }

    /// Arch 4 × 3 snímků rovnoměrně z celého videa.
    static func frames(_ url: URL, seconds: Double) async -> Data? {
        let (columns, rows) = (4, 3)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 360, height: 360)
        var images: [CGImage] = []
        for index in 0..<(columns * rows) {
            // Snímek ze středu každého dílu, první a poslední bývá černý.
            let time = CMTime(seconds: seconds * (Double(index) + 0.5) / Double(columns * rows), preferredTimescale: 600)
            if let image = try? await generator.image(at: time).image { images.append(image) }
        }
        guard let first = images.first else { return nil }
        let cell = CGSize(width: first.width, height: first.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.7) { _ in
            for (index, image) in images.enumerated() {
                let origin = CGPoint(x: cell.width * CGFloat(index % columns), y: cell.height * CGFloat(index / columns))
                UIImage(cgImage: image).draw(in: CGRect(origin: origin, size: cell))
            }
        }
    }

    nonisolated static func temporaryFile(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "chat-\(UUID().uuidString).\(ext)")
    }
}

// MARK: - Soubory v telefonu

/// Stažené přílohy. Smažou se při odhlášení a systém je smí uklidit kdykoli.
@MainActor
enum ChatMediaCache {
    private static let folder = URL.cachesDirectory.appending(path: "chat-media")
    private static let images = NSCache<NSString, UIImage>()
    private static var downloads: [String: Task<URL, Error>] = [:]

    private static func name(_ messageID: String, _ kind: ChatKind, isPoster: Bool) -> String {
        switch kind {
        case .video where !isPoster: return messageID + ".mp4"
        case .voice: return messageID + ".m4a"
        default: return messageID + ".jpg"
        }
    }

    static func file(_ messageID: String, _ kind: ChatKind, isPoster: Bool = false) async throws -> URL {
        let name = name(messageID, kind, isPoster: isPoster)
        let url = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        if let running = downloads[name] { return try await running.value }
        let task = Task {
            defer { downloads[name] = nil }
            try await ServerSession.shared.download(
                "chats/messages/\(messageID)/media", query: isPoster ? ["thumb": "1"] : [:], to: url
            )
            return url
        }
        downloads[name] = task
        return try await task.value
    }

    /// Obrázek do bubliny zmenšený na velikost zobrazení.
    static func image(_ messageID: String, _ kind: ChatKind) async throws -> UIImage {
        if let image = cachedImage(messageID) { return image }
        let url = try await file(messageID, kind, isPoster: kind == .video)
        guard let image = await decode(try Data(contentsOf: url)) else {
            try? FileManager.default.removeItem(at: url)
            throw ChatMediaProblem.unreadable
        }
        images.setObject(image, forKey: messageID as NSString)
        return image
    }

    static func cachedImage(_ messageID: String) -> UIImage? { images.object(forKey: messageID as NSString) }

    nonisolated static func decode(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data) else { return nil }
            let scale = min(1, 1000 / max(image.size.width, image.size.height, 1))
            return image.preparingThumbnail(of: CGSize(width: image.size.width * scale, height: image.size.height * scale))
        }.value
    }

    /// Odeslaná příloha se už nestahuje zpátky.
    static func keep(_ outgoing: ChatOutgoing, as messageID: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let preview = outgoing.preview {
            try? preview.write(to: folder.appending(path: messageID + ".jpg"))
            if let image = UIImage(data: preview) { images.setObject(image, forKey: messageID as NSString) }
        }
        if let file = outgoing.file {
            try? FileManager.default.moveItem(at: file, to: folder.appending(path: name(messageID, outgoing.kind, isPoster: false)))
        }
    }

    static func remove(_ messageID: String) {
        images.removeObject(forKey: messageID as NSString)
        for ext in ["jpg", "mp4", "m4a"] {
            try? FileManager.default.removeItem(at: folder.appending(path: "\(messageID).\(ext)"))
        }
    }

    static func clear() {
        images.removeAllObjects()
        downloads.values.forEach { $0.cancel() }
        downloads = [:]
        try? FileManager.default.removeItem(at: folder)
    }
}

// MARK: - Bublina

/// Obrázek zprávy, dokud se načítá, je místo něj plocha.
struct ChatPicture: View {
    let message: ChatMessage
    var local: Data?
    var showsRetry = false

    @State private var image: UIImage?
    @State private var hasFailed = false
    @State private var attempt = 0

    var body: some View {
        Color.primary.opacity(0.08)
            .overlay {
                if let image = image ?? ChatMediaCache.cachedImage(message.id) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if showsRetry, hasFailed {
                    Button("Zkusit znovu", systemImage: "arrow.clockwise") { attempt += 1 }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                } else if showsRetry {
                    ProgressView()
                }
            }
            .clipped()
            .task(id: "\(message.id)#\(attempt)") {
                guard image == nil else { return }
                hasFailed = false
                if let local {
                    image = await ChatMediaCache.decode(local)
                } else {
                    image = try? await ChatMediaCache.image(message.id, message.kind)
                }
                hasFailed = image == nil && !Task.isCancelled
            }
    }
}

/// Fotka nebo video v chatu.
struct ChatMediaTile: View {
    static let width: CGFloat = 240

    let message: ChatMessage
    var local: Data?
    /// Průběh nahrávání, jen u odesílané zprávy.
    var progress: Double?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ChatPicture(message: message, local: local, showsRetry: true)
            .frame(width: Self.width, height: Self.width / ratio)
            .overlay {
                if let progress {
                    ProgressView(value: min(1, progress))
                        .progressViewStyle(.circular)
                        .tint(.white)
                        .padding(14)
                        .background(.black.opacity(0.5), in: Circle())
                } else if message.kind == .video {
                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(.black.opacity(0.5), in: Circle())
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if message.kind == .video, let duration = message.media?.durationMs {
                    Text(ChatDate.duration(duration))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(8)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
    }

    /// Hodně vysoké a široké obrázky se oříznou, ať bublina nezabere celou obrazovku.
    private var ratio: CGFloat {
        guard let width = message.media?.width, let height = message.media?.height, width > 0, height > 0 else { return 4 / 3 }
        return min(max(CGFloat(width) / CGFloat(height), 0.75), 2)
    }
}

// MARK: - Prohlížeč

/// Fotka nebo video přes celou obrazovku.
struct ChatMediaViewer: View {
    let item: ChatModel.Item

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var hasFailed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Group {
                if let image {
                    ZoomableImage(image: image).ignoresSafeArea()
                } else if let player {
                    // Horní ovládání přehrávače nesmí být pod křížkem.
                    VideoPlayer(player: player).padding(.top, 56)
                } else if hasFailed {
                    Text("Přílohu se nepodařilo načíst.").foregroundStyle(.white.opacity(0.7))
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button("Zavřít", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)
                .padding(.horizontal, 16)
        }
        .environment(\.colorScheme, .dark)
        .task { await load() }
        .onDisappear { player?.pause() }
    }

    private func load() async {
        do {
            if item.message.kind == .video {
                let url: URL
                if let local = item.outgoing?.file { url = local } else { url = try await ChatMediaCache.file(item.message.id, .video) }
                // Zvuk i při ztlumeném telefonu, jako v jiných přehrávačích.
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                let player = AVPlayer(url: url)
                self.player = player
                player.play()
            } else {
                let data: Data
                if let local = item.outgoing?.preview {
                    data = local
                } else {
                    data = try Data(contentsOf: try await ChatMediaCache.file(item.message.id, .photo))
                }
                image = await UIImage(data: data)?.byPreparingForDisplay()
                hasFailed = image == nil
            }
        } catch {
            hasFailed = true
        }
    }
}

private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.maximumZoomScale = 4
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.delegate = context.coordinator
        let view = context.coordinator.view
        view.image = image
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Fotka"
        view.frame = scroll.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(view)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.toggle(_:)))
        tap.numberOfTapsRequired = 2
        view.addGestureRecognizer(tap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        let view = UIImageView()

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }

        @objc func toggle(_ tap: UITapGestureRecognizer) {
            guard let scroll = view.superview as? UIScrollView else { return }
            if scroll.zoomScale > 1 { return scroll.setZoomScale(1, animated: true) }
            let point = tap.location(in: view)
            let size = CGSize(width: scroll.bounds.width / 2.5, height: scroll.bounds.height / 2.5)
            scroll.zoom(to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size), animated: true)
        }
    }
}
