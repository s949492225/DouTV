import CoreImage.CIFilterBuiltins
import CryptoKit
import DouTVCore
import ImageIO
import SwiftUI
import UIKit

enum TVDesign {
    static let safeAreaInset: CGFloat = 60
    static let contentInset = safeAreaInset
    static let topInset = safeAreaInset
    static let pageInset = safeAreaInset
    static let pageTopInset = safeAreaInset
    static let pageBottomInset = safeAreaInset
    static let pageContentInset: CGFloat = 32
    static let pageSectionSpacing: CGFloat = 40
    static let moduleSpacing: CGFloat = 28
    static let inputAdjacentContentSpacing: CGFloat = 44
    static let shelfSpacing: CGFloat = 36
    static let accent = Color(red: 1.0, green: 0.24, blue: 0.57)
    static let live = Color(red: 0.94, green: 0.08, blue: 0.16)
    static let panel = Color(red: 0.08, green: 0.09, blue: 0.11)
    static let secondaryText = Color.white.opacity(0.68)
    static let innerControlCornerRadius: CGFloat = 28
    static let panelCornerRadius: CGFloat = 34
    static let cardCornerRadius: CGFloat = 28
    static let bodySize: CGFloat = 25
    static let secondarySize: CGFloat = 21
    static let titleSize: CGFloat = 36
    static let heroSize: CGFloat = 44
    static let pageMenuTitleSize: CGFloat = 32
    static let pageContentTitleSize: CGFloat = 28
    static let sectionTitleSize: CGFloat = 28
    static let metricSize: CGFloat = 25
    static let itemTitleSize: CGFloat = 28
    static let videoOverlayInset: CGFloat = 60
    static let passiveMenuIndicatorInset: CGFloat = 60
    static let passiveMenuIndicatorSize: CGFloat = 60
    static let passiveMenuTitleSpacing: CGFloat = 36
    static let panelHeaderInset: CGFloat = 24
    static let panelContentInset: CGFloat = 24
    static let panelTopInset: CGFloat = 28
    static let panelBottomInset: CGFloat = 24
    static let panelSectionSpacing: CGFloat = 20
    static let dialogContentInset: CGFloat = 32
    static let controlSpacing: CGFloat = 16
    static let inputHeight: CGFloat = 72
    static let inputCornerRadius: CGFloat = 20
    static let inputHorizontalInset: CGFloat = 20
    static let inputFocusedScale: CGFloat = 1
    static let focusedControlScale: CGFloat = 1.05
    static let focusClearance: CGFloat = 12
    static let focusGlowOpacity: Double = 0.22
    static let focusGlowRadius: CGFloat = 14
    static let floatingPageInset = safeAreaInset
    static let trailingPanelScreenInset: CGFloat = 40
    static let sidebarScreenInset = trailingPanelScreenInset
    static let trailingPanelWidth: CGFloat = 600
    static let authorPageHeight: CGFloat = 1_000
    static let authorPanelContentInset: CGFloat =
        panelContentInset
    static var authorPanelContentWidth: CGFloat {
        trailingPanelWidth - authorPanelContentInset * 2
    }
    // Replicated app profile backdrop: 720 x 240 pt.
    static let authorProfileCoverAspectRatio: CGFloat = 3
    static var authorProfileCoverHeight: CGFloat {
        authorPanelContentWidth / authorProfileCoverAspectRatio
    }
    static let authorProfileAvatarSize: CGFloat = 128
    static let noticesPageWidth: CGFloat = 960
    static let noticesPageHeight: CGFloat = 680
    static let collectionsPageWidth: CGFloat = 1_120
    static let collectionsPageHeight: CGFloat = 720
    static let relationsPageWidth: CGFloat = 1_800
    static let relationsPageHeight: CGFloat = 960
    static let sidebarWidth: CGFloat = 320
    static let sidebarRowHeight: CGFloat = 64
    static let sidebarProfileHeight: CGFloat = 80
    static let sidebarIconSize: CGFloat = 34
    static let actionRailWidth: CGFloat = 160
    static let actionRailTargetHeight: CGFloat = 96
    static let glassBorderOpacity: Double = 0.09
    static let glassHighlightOpacity: Double = 0.055
    static let glassSmokeMinimumOpacity: Double = 0.22
    static let glassSmokeMaximumOpacity: Double = 0.30
    static let modalBackdropOpacity: Double = 0.30
    static let modalSurfaceOpacity: Double = 0.76

    static var floatingPageShape: AnyShape {
        AnyShape(
            RoundedRectangle(
                cornerRadius: panelCornerRadius,
                style: .continuous
            )
        )
    }

    static func trailingPanelHeight(for screenHeight: CGFloat) -> CGFloat {
        max(0, screenHeight - trailingPanelScreenInset * 2)
    }
}

private struct TVTrailingPanelEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let distance: CGFloat
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .offset(x: isVisible || reduceMotion ? 0 : distance)
            .transition(.identity)
            .onAppear {
                guard !isVisible else { return }
                if reduceMotion {
                    isVisible = true
                } else {
                    DispatchQueue.main.async {
                        withAnimation(.easeOut(duration: 0.24)) {
                            isVisible = true
                        }
                    }
                }
            }
    }
}

extension View {
    func tvTrailingPanelEntrance(
        distance: CGFloat = TVDesign.trailingPanelWidth
            + TVDesign.trailingPanelScreenInset
    ) -> some View {
        modifier(TVTrailingPanelEntranceModifier(distance: distance))
    }
}

@MainActor
struct TVRemoteImage<Placeholder: View>: View {
    let url: URL?
    let contentMode: ContentMode
    let maxPixel: Int
    let loadedAccessibilityIdentifier: String?
    let placeholder: () -> Placeholder
    @State private var image: UIImage?
    @State private var loadedRequestKey: String?

    init(
        url: URL?,
        contentMode: ContentMode = .fill,
        maxPixel: Int = 1_600,
        loadedAccessibilityIdentifier: String? = nil,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.contentMode = contentMode
        self.maxPixel = maxPixel
        self.loadedAccessibilityIdentifier = loadedAccessibilityIdentifier
        self.placeholder = placeholder
        let requestKey = Self.requestKey(for: url, maxPixel: maxPixel)
        let cachedImage = url.flatMap {
            TVImageCache.shared.cachedImage(
                for: $0,
                maxPixel: maxPixel
            )
        }
        _image = State(initialValue: cachedImage)
        _loadedRequestKey = State(
            initialValue: cachedImage == nil ? nil : requestKey
        )
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .accessibilityIdentifier(loadedAccessibilityIdentifier ?? "")
            } else {
                placeholder()
            }
        }
        .task(id: requestKey) {
            let requestedKey = requestKey
            guard let url, ["http", "https"].contains(
                url.scheme?.lowercased() ?? ""
            ) else {
                image = nil
                loadedRequestKey = nil
                return
            }
            if let cached = TVImageCache.shared.cachedImage(
                for: url,
                maxPixel: maxPixel
            ) {
                image = cached
                loadedRequestKey = requestedKey
                return
            }
            let loaded = await TVImageCache.shared.load(
                url,
                maxPixel: maxPixel
            )
            guard !Task.isCancelled, requestKey == requestedKey else {
                return
            }
            if let loaded {
                image = loaded
                loadedRequestKey = requestedKey
            }
        }
    }

    private var requestKey: String {
        Self.requestKey(for: url, maxPixel: maxPixel)
    }

    private static func requestKey(
        for url: URL?,
        maxPixel: Int
    ) -> String {
        url.map {
            "\($0.absoluteString)#\(maxPixel)"
        } ?? "none"
    }
}

struct TVShadowTextInput: View {
    @Binding var text: String
    let prompt: String
    let accessibilityIdentifier: String
    let height: CGFloat
    let multiline: Bool
    var focusRequest: Int = 0
    var isExternallyFocused: Bool = true
    var keyboardType: UIKeyboardType = .default
    var emojiImages: [String: UIImage] = [:]
    var emojiTokens: Set<String> = []
    var onSubmit: () -> Void = {}
    @FocusState private var editing: Bool

    private var showsFocus: Bool {
        editing && isExternallyFocused
    }

    private var inputBinding: Binding<String> {
        Binding(
            get: { text },
            set: { proposed in
                if let trimmed = CommentEmojiParser.deletingTrailingEmojiToken(
                    previous: text,
                    proposed: proposed,
                    knownDisplayNames: emojiTokens
                ) {
                    text = trimmed
                } else {
                    text = proposed
                }
            }
        )
    }

    var body: some View {
        ZStack {
            Group {
                if multiline {
                    TextField("", text: inputBinding, axis: .vertical)
                        .lineLimit(1...3)
                } else {
                    TextField("", text: inputBinding)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: TVDesign.bodySize, weight: .regular))
            .foregroundStyle(.clear)
            .tint(.clear)
            .keyboardType(keyboardType)
            .onSubmit(onSubmit)
            .padding(
                .horizontal,
                TVDesign.inputHorizontalInset
            )
            .padding(.vertical, 14)
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: text.isEmpty ? .leading : .topLeading
            )
            .focused($editing)
            .accessibilityLabel(prompt)
            .accessibilityValue(text)
            .accessibilityHint("按下打开系统键盘")
            .accessibilityIdentifier(accessibilityIdentifier)

            RoundedRectangle(
                cornerRadius: TVDesign.inputCornerRadius,
                style: .continuous
            )
            .fill(
                Color(
                    red: showsFocus ? 0.16 : 0.12,
                    green: showsFocus ? 0.16 : 0.12,
                    blue: showsFocus ? 0.18 : 0.13
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 14) {
                if text.isEmpty {
                    Text(prompt)
                        .font(
                            .system(
                                size: TVDesign.bodySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(TVDesign.secondaryText)
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: .leading
                        )
                } else {
                    TVCommentEmojiStore.shared.inlineText(
                        text,
                        images: emojiImages
                    )
                    .font(
                        .system(
                            size: TVDesign.bodySize,
                            weight: .regular
                        )
                    )
                    .foregroundStyle(Color.white)
                    .lineLimit(multiline ? 2 : 1)
                    .multilineTextAlignment(.leading)
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .topLeading
                    )
                }
                Image(systemName: "keyboard")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .padding(
                .horizontal,
                TVDesign.inputHorizontalInset
            )
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .leading
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(
            RoundedRectangle(
                cornerRadius: TVDesign.inputCornerRadius,
                style: .continuous
            )
        )
        .tvInputFocusSurface(
            isFocused: showsFocus,
            cornerRadius: TVDesign.inputCornerRadius
        )
        .task {
            try? await Task.sleep(for: .milliseconds(100))
            guard !editing else { return }
            editing = true
        }
        .onChange(of: focusRequest) { _, _ in
            editing = true
        }
    }
}

@MainActor
final class TVImageCache {
    static let shared = TVImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private let diskDirectory: URL
    private let io = DispatchQueue(
        label: "app.doutv.image-cache",
        qos: .utility
    )
    private var inflight: [
        TVImageRequest: Task<UIImage?, Never>
    ] = [:]
    private var sourceTasks: [URL: Task<Data?, Never>] = [:]

    private init() {
        memory.countLimit = 300
        memory.totalCostLimit = 128 * 1024 * 1024
        diskDirectory = FileManager.default.urls(
            for: .cachesDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent(
            "doutv-image-cache",
            isDirectory: true
        )
        try? FileManager.default.createDirectory(
            at: diskDirectory,
            withIntermediateDirectories: true
        )
        trimDiskCache()
    }

    func load(
        _ url: URL,
        maxPixel: Int
    ) async -> UIImage? {
        let request = TVImageRequest(
            url: url,
            maxPixel: max(160, maxPixel)
        )
        let key = request.memoryKey
        if let cached = memory.object(forKey: key) {
            return cached
        }
        if let running = inflight[request] {
            return await running.value
        }

        let task = Task { [weak self] () -> UIImage? in
            guard
                let self,
                let data = await self.sourceData(request.url),
                !Task.isCancelled
            else {
                return nil
            }
            return await Task.detached(priority: .utility) {
                Self.decode(data, maxPixel: request.maxPixel)
            }.value
        }
        inflight[request] = task
        let image = await task.value
        inflight[request] = nil
        if let image {
            memory.setObject(
                image,
                forKey: key,
                cost: Self.cost(of: image)
            )
        }
        return image
    }

    func cachedImage(
        for url: URL,
        maxPixel: Int
    ) -> UIImage? {
        let request = TVImageRequest(
            url: url,
            maxPixel: max(160, maxPixel)
        )
        return memory.object(forKey: request.memoryKey)
    }

    func clear() {
        memory.removeAllObjects()
        for task in inflight.values {
            task.cancel()
        }
        inflight.removeAll()
        for task in sourceTasks.values {
            task.cancel()
        }
        sourceTasks.removeAll()
        let directory = diskDirectory
        io.async {
            let fileManager = FileManager.default
            guard let files = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            ) else {
                return
            }
            for file in files {
                try? fileManager.removeItem(at: file)
            }
        }
    }

    private func sourceData(_ url: URL) async -> Data? {
        if let running = sourceTasks[url] {
            return await running.value
        }
        let destination = diskPath(for: url)
        let task = Task {
            var data = await Self.read(destination)
            if data == nil {
                data = await Self.download(url)
                if let data, !Task.isCancelled {
                    let target = destination
                    let queue = io
                    queue.async {
                        try? data.write(to: target, options: .atomic)
                    }
                }
            }
            return data
        }
        sourceTasks[url] = task
        let data = await task.value
        sourceTasks[url] = nil
        return data
    }

    private func diskPath(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map {
            String(format: "%02x", $0)
        }.joined()
        return diskDirectory.appendingPathComponent(name)
    }

    private func trimDiskCache() {
        let directory = diskDirectory
        io.async {
            let fileManager = FileManager.default
            let keys: [URLResourceKey] = [
                .contentModificationDateKey,
                .fileSizeKey
            ]
            guard let files = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: keys,
                options: .skipsHiddenFiles
            ) else {
                return
            }
            var entries: [(URL, Int, Date)] = []
            var total = 0
            for file in files {
                guard
                    let values = try? file.resourceValues(
                        forKeys: Set(keys)
                    ),
                    let size = values.fileSize
                else {
                    continue
                }
                entries.append(
                    (
                        file,
                        size,
                        values.contentModificationDate ?? .distantPast
                    )
                )
                total += size
            }
            let limit = 256 * 1024 * 1024
            guard total > limit else { return }
            let target = limit * 4 / 5
            for (url, size, _) in entries.sorted(by: {
                $0.2 < $1.2
            }) {
                guard total > target else { break }
                try? fileManager.removeItem(at: url)
                total -= size
            }
        }
    }

    nonisolated private static func read(_ url: URL) async -> Data? {
        await Task.detached(priority: .utility) {
            try? Data(contentsOf: url)
        }.value
    }

    nonisolated private static func download(
        _ url: URL
    ) async -> Data? {
        var request = URLRequest(
            url: url,
            cachePolicy: .returnCacheDataElseLoad,
            timeoutInterval: 20
        )
        request.setValue(
            "image/avif,image/webp,image/apng,image/*,*/*;q=0.8",
            forHTTPHeaderField: "Accept"
        )
        guard
            let (data, response) = try? await URLSession.shared.data(
                for: request
            ),
            (response as? HTTPURLResponse)?.statusCode == 200,
            !data.isEmpty
        else {
            return nil
        }
        return data
    }

    nonisolated private static func decode(
        _ data: Data,
        maxPixel: Int
    ) -> UIImage? {
        let sourceOptions = [
            kCGImageSourceShouldCache: false
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(
            data as CFData,
            sourceOptions
        ) else {
            return nil
        }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options
        ) else {
            return nil
        }
        return UIImage(cgImage: image)
    }

    nonisolated private static func cost(of image: UIImage) -> Int {
        image.cgImage.map {
            $0.bytesPerRow * $0.height
        } ?? 0
    }
}

private struct TVImageRequest: Hashable, Sendable {
    let url: URL
    let maxPixel: Int

    var memoryKey: NSString {
        "\(url.absoluteString)#\(maxPixel)" as NSString
    }
}

struct TVGlassBackground: View {
    var body: some View {
        TVAdaptiveGlassFill(
            shape: RoundedRectangle(
                cornerRadius: TVDesign.panelCornerRadius,
                style: .continuous
            )
        )
    }
}

struct TVAdaptiveGlassFill<S: Shape>: View {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        shape.fill(
            reduceTransparency
                ? AnyShapeStyle(TVDesign.panel.opacity(0.98))
                : AnyShapeStyle(.ultraThinMaterial)
        )
    }
}

struct TVFrostedPanelModifier: ViewModifier {
    let shape: AnyShape
    let elevated: Bool
    let materialOpacity: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(TVDesign.panel.opacity(0.98))
                } else {
                    ZStack {
                        shape.fill(Color.white.opacity(0.035))
                        shape
                            .fill(.ultraThinMaterial)
                            .opacity(materialOpacity)
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(
                                        TVDesign.glassSmokeMaximumOpacity
                                    ),
                                    Color.black.opacity(
                                        TVDesign.glassSmokeMinimumOpacity
                                    )
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                        .overlay {
                            shape.fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(TVDesign.glassHighlightOpacity),
                                        Color.clear,
                                        Color.black.opacity(0.055)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                }
            }
            .compositingGroup()
            .shadow(color: .clear, radius: 0)
    }
}

enum TVPageScaffoldStyle: Equatable {
    case glass
    case plain
}

struct TVPageGlassScaffold<Content: View>: View {
    let accessibilityIdentifier: String
    let style: TVPageScaffoldStyle
    let content: () -> Content

    init(
        accessibilityIdentifier: String,
        style: TVPageScaffoldStyle = .glass,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.accessibilityIdentifier = accessibilityIdentifier
        self.style = style
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let pageInset = TVDesign.safeAreaInset
            let surfaceWidth = max(0, proxy.size.width - pageInset * 2)
            let surfaceHeight = max(0, proxy.size.height - pageInset * 2)

            let page = content()
                .padding(
                    style == .glass ? TVDesign.pageContentInset : 0
                )
                .frame(
                    width: surfaceWidth,
                    height: surfaceHeight,
                    alignment: .topLeading
                )

            Group {
                if style == .glass {
                    page.tvFrostedPanel(
                        shape: TVDesign.floatingPageShape,
                        elevated: true
                    )
                } else {
                    page
                }
            }
                .overlay {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("磨砂玻璃页面")
                        .accessibilityIdentifier(accessibilityIdentifier)
                }
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height,
                    alignment: .center
                )
        }
        .ignoresSafeArea()
        .tvPageMenuOverlay()
    }
}

struct TVPageMenuIndicator: View {
    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .foregroundStyle(.white)
            .frame(
                width: TVDesign.passiveMenuIndicatorSize,
                height: TVDesign.passiveMenuIndicatorSize
            )
            .background {
                TVAdaptiveGlassFill(shape: Circle())
            }
            .overlay {
                Circle().stroke(
                    Color.white.opacity(TVDesign.glassBorderOpacity),
                    lineWidth: 1
                )
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("导航菜单")
            .accessibilityHint("使用菜单键打开导航")
            .accessibilityIdentifier("doutv.page.menu.indicator")
    }
}

struct TVPageMenuTitleRow<Trailing: View>: View {
    let title: String
    let accessibilityIdentifier: String
    let trailing: () -> Trailing

    init(
        title: String,
        accessibilityIdentifier: String,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.accessibilityIdentifier = accessibilityIdentifier
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: TVDesign.controlSpacing) {
            Text(title)
                .font(
                    .system(
                        size: TVDesign.pageMenuTitleSize,
                        weight: .bold
                    )
                )
                .padding(
                    .leading,
                    TVDesign.passiveMenuIndicatorSize
                        + TVDesign.passiveMenuTitleSpacing
                )
                .accessibilityIdentifier(accessibilityIdentifier)
            Spacer(minLength: 0)
            trailing()
        }
        .frame(
            height: TVDesign.passiveMenuIndicatorSize,
            alignment: .center
        )
    }
}

extension TVPageMenuTitleRow where Trailing == EmptyView {
    init(title: String, accessibilityIdentifier: String) {
        self.init(
            title: title,
            accessibilityIdentifier: accessibilityIdentifier
        ) {
            EmptyView()
        }
    }
}

private struct TVPageMenuOverlayModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { _ in
                TVPageMenuIndicator()
                    .position(
                        x: TVDesign.passiveMenuIndicatorInset
                            + TVDesign.passiveMenuIndicatorSize / 2,
                        y: TVDesign.passiveMenuIndicatorInset
                            + TVDesign.passiveMenuIndicatorSize / 2
                    )
            }
            .ignoresSafeArea()
        }
    }
}

extension View {
    func tvPageMenuOverlay() -> some View {
        modifier(TVPageMenuOverlayModifier())
    }
}

struct TVModuleSurfaceModifier: ViewModifier {
    let shape: AnyShape

    func body(content: Content) -> some View {
        content
            .padding(TVDesign.panelContentInset)
            .background {
                shape.fill(Color.white.opacity(0.045))
            }
            .overlay {
                shape
                    .stroke(
                        Color.white.opacity(0.055),
                        lineWidth: 1
                    )
                    .clipShape(shape)
                    .allowsHitTesting(false)
            }
    }
}

struct TVModalScaffold<Content: View>: View {
    let width: CGFloat
    let content: () -> Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        width: CGFloat,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.width = width
        self.content = content
    }

    var body: some View {
        ZStack {
            Color.black
                .opacity(TVDesign.modalBackdropOpacity)
                .ignoresSafeArea()

            Rectangle()
                .fill(
                    reduceTransparency
                        ? AnyShapeStyle(TVDesign.panel.opacity(0.98))
                        : AnyShapeStyle(.regularMaterial)
                )
                .ignoresSafeArea()

            if !reduceTransparency {
                Rectangle()
                    .fill(
                        TVDesign.panel.opacity(
                            TVDesign.modalSurfaceOpacity
                        )
                    )
                    .ignoresSafeArea()
            }

            content()
                .padding(TVDesign.dialogContentInset)
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .padding(TVDesign.floatingPageInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct TVInputFocusSurfaceModifier: ViewModifier {
    let isFocused: Bool
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(
            cornerRadius: cornerRadius,
            style: .continuous
        )
        content
            .background(
                Color.white.opacity(isFocused ? 0.12 : 0.08),
                in: shape
            )
            .overlay {
                shape.strokeBorder(
                    isFocused
                        ? Color.white
                        : Color.white.opacity(0.1),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .shadow(
                color: isFocused
                    ? Color.white.opacity(0.26)
                    : .clear,
                radius: 14
            )
            .brightness(isFocused ? 0.06 : 0)
            .scaleEffect(
                isFocused ? TVDesign.inputFocusedScale : 1
            )
            .animation(
                .easeOut(duration: 0.14),
                value: isFocused
            )
    }
}

extension View {
    func tvFrostedPanel(
        shape: AnyShape = TVDesign.floatingPageShape,
        elevated: Bool = true,
        materialOpacity: Double = 1
    ) -> some View {
        modifier(
            TVFrostedPanelModifier(
                shape: shape,
                elevated: elevated,
                materialOpacity: materialOpacity
            )
        )
    }

    func tvModuleSurface(
        shape: AnyShape = AnyShape(
            RoundedRectangle(
                cornerRadius: TVDesign.innerControlCornerRadius,
                style: .continuous
            )
        )
    ) -> some View {
        modifier(TVModuleSurfaceModifier(shape: shape))
    }

    func tvInputFocusSurface(
        isFocused: Bool,
        cornerRadius: CGFloat = 20
    ) -> some View {
        modifier(
            TVInputFocusSurfaceModifier(
                isFocused: isFocused,
                cornerRadius: cornerRadius
            )
        )
    }

    func tvFocusGlow(
        isFocused: Bool,
        opacity: Double = TVDesign.focusGlowOpacity,
        radius: CGFloat = TVDesign.focusGlowRadius
    ) -> some View {
        shadow(
            color: isFocused ? .white.opacity(opacity) : .clear,
            radius: radius
        )
    }
}

extension Shape {
    func tvStrokeInside(_ color: Color, lineWidth: CGFloat) -> some View {
        stroke(color, lineWidth: lineWidth)
            .clipShape(self)
            .allowsHitTesting(false)
    }
}

enum TVPhoneContinuationDestination {
    static func video(id: String) -> URL? {
        let id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return nil }
        return URL(string: "https://www.douyin.com/video/\(id)")
    }

    static func live(webRID: String) -> URL? {
        let webRID = webRID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !webRID.isEmpty else { return nil }
        return URL(string: "https://live.douyin.com/\(webRID)")
    }
}

enum TVQRCodeRenderer {
    static func image(for value: String) -> UIImage? {
        guard !value.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(
            by: CGAffineTransform(scaleX: 12, y: 12)
        )
        let context = CIContext()
        guard let cgImage = context.createCGImage(
            transformed,
            from: transformed.extent
        ) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }
}

struct TVPhoneContinuationSheet: View {
    let title: String
    let url: URL
    let accessibilityPrefix: String
    let instruction: String
    @Environment(\.dismiss) private var dismiss
    @State private var qrImage: UIImage?

    init(
        title: String,
        url: URL,
        accessibilityPrefix: String,
        instruction: String = "用手机抖音扫一扫，打开当前内容后继续互动"
    ) {
        self.title = title
        self.url = url
        self.accessibilityPrefix = accessibilityPrefix
        self.instruction = instruction
    }

    var body: some View {
        TVModalScaffold(width: 920) {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Label("在手机上继续", systemImage: "qrcode")
                        .font(.system(size: TVDesign.titleSize, weight: .bold))
                    Text(title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                Group {
                    if let qrImage {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .accessibilityLabel("手机继续二维码")
                            .accessibilityIdentifier(
                                "\(accessibilityPrefix).qr"
                            )
                    } else {
                        ProgressView()
                            .controlSize(.large)
                            .frame(width: 360, height: 360)
                            .accessibilityLabel("正在生成二维码")
                    }
                }
                .frame(width: 360, height: 360)
                .padding(26)
                .background(.white, in: RoundedRectangle(cornerRadius: 28))

                Text(instruction)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .multilineTextAlignment(.center)

                Text(url.absoluteString)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                    .accessibilityLabel("手机打开地址，\(url.absoluteString)")

            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(accessibilityPrefix).sheet")
        }
        .task(id: url.absoluteString) {
            qrImage = TVQRCodeRenderer.image(for: url.absoluteString)
        }
        .onExitCommand {
            dismiss()
        }
    }
}

struct TVFocusedButtonStyle: ButtonStyle {
    var shape: AnyShape = AnyShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    var scaleAnchor: UnitPoint = .center

    func makeBody(configuration: Configuration) -> some View {
        TVFocusedButtonBody(
            configuration: configuration,
            shape: shape,
            scaleAnchor: scaleAnchor
        )
    }
}

private struct TVFocusedButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let shape: AnyShape
    let scaleAnchor: UnitPoint
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .scaleEffect(
                isFocused ? TVDesign.focusedControlScale : 1,
                anchor: scaleAnchor
            )
            .shadow(
                color: isFocused ? .white.opacity(0.42) : .black.opacity(0.42),
                radius: isFocused ? 18 : 10,
                y: isFocused ? 0 : 5
            )
            .overlay {
                shape
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.82 : 1)
                    : 0.42
            )
    }
}

struct TVChannelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVChannelButtonBody(configuration: configuration)
    }
}

private struct TVChannelButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.secondarySize, weight: isFocused ? .semibold : .medium))
            .foregroundStyle(isFocused ? Color.white : Color.white.opacity(0.62))
            .padding(.horizontal, 24)
            .frame(height: 58)
            .background {
                Capsule()
                    .fill(isFocused ? Color.white.opacity(0.18) : Color.clear)
            }
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(isFocused ? Color.white : Color.clear)
                    .frame(width: isFocused ? 34 : 0, height: 3)
                    .padding(.bottom, 5)
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(color: isFocused ? .white.opacity(0.26) : .clear, radius: 14)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct TVRemoteLikeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVRemoteLikeButtonBody(configuration: configuration)
    }
}

private struct TVRemoteLikeButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .scaleEffect(isFocused ? 1.12 : 1, anchor: .trailing)
            .shadow(color: isFocused ? .white.opacity(0.45) : .black.opacity(0.55), radius: isFocused ? 20 : 8)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

extension View {
    func tvScreenPadding() -> some View {
        padding(.horizontal, TVDesign.contentInset)
    }

    func tvPagePadding() -> some View {
        padding(.horizontal, TVDesign.pageInset)
            .padding(.top, TVDesign.pageTopInset)
            .padding(.bottom, TVDesign.pageBottomInset)
    }
}
