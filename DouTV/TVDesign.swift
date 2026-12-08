import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

enum TVDesign {
    static let safeAreaInset: CGFloat = 60
    static let contentInset = safeAreaInset
    static let topInset = safeAreaInset
    static let pageInset = safeAreaInset
    static let pageTopInset = safeAreaInset
    static let pageBottomInset = safeAreaInset
    static let pageSectionSpacing: CGFloat = 32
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
    static let sectionTitleSize: CGFloat = 36
    static let metricSize: CGFloat = 25
    static let itemTitleSize: CGFloat = 28
    static let videoOverlayInset: CGFloat = 60
    static let panelHeaderInset: CGFloat = 24
    static let panelContentInset: CGFloat = 24
    static let panelTopInset: CGFloat = 28
    static let panelBottomInset: CGFloat = 24
    static let panelSectionSpacing: CGFloat = 20
    static let dialogContentInset: CGFloat = 32
    static let controlSpacing: CGFloat = 16
    static let focusedControlScale: CGFloat = 1.05
    static let focusClearance: CGFloat = 12
    static let floatingPageInset = safeAreaInset
    static let trailingPanelScreenInset: CGFloat = 40
    static let sidebarScreenInset = trailingPanelScreenInset
    static let trailingPanelWidth: CGFloat = 560
    static let authorPageWidth = trailingPanelWidth
    static let authorPageHeight: CGFloat = 1_000
    static let noticesPageWidth: CGFloat = 960
    static let noticesPageHeight: CGFloat = 680
    static let collectionsPageWidth: CGFloat = 1_120
    static let collectionsPageHeight: CGFloat = 720
    static let relationsPageWidth: CGFloat = 1_000
    static let relationsPageHeight: CGFloat = 760
    static let sidePanelWidth = trailingPanelWidth
    static let liveChatPanelWidth = trailingPanelWidth
    static let sidebarWidth: CGFloat = 320
    static let sidebarRowHeight: CGFloat = 64
    static let sidebarProfileHeight: CGFloat = 80
    static let sidebarIconSize: CGFloat = 34
    static let actionRailWidth: CGFloat = 160
    static let actionRailTargetHeight: CGFloat = 96
    static let glassBorderOpacity: Double = 0.13
    static let glassHighlightOpacity: Double = 0.055
    static let modalBackdropOpacity: Double = 0.52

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

struct TVRemoteImage<Placeholder: View>: View {
    let url: URL?
    let contentMode: ContentMode
    let loadedAccessibilityIdentifier: String?
    let placeholder: () -> Placeholder

    init(
        url: URL?,
        contentMode: ContentMode = .fill,
        loadedAccessibilityIdentifier: String? = nil,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.contentMode = contentMode
        self.loadedAccessibilityIdentifier = loadedAccessibilityIdentifier
        self.placeholder = placeholder
    }

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .accessibilityIdentifier(loadedAccessibilityIdentifier ?? "")
            } else {
                placeholder()
            }
        }
    }
}

struct TVGlassBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: TVDesign.panelCornerRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: TVDesign.panelCornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(TVDesign.glassBorderOpacity), lineWidth: 1)
            }
    }
}

struct TVFrostedPanelModifier: ViewModifier {
    let shape: AnyShape
    let elevated: Bool
    let materialOpacity: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(TVDesign.panel.opacity(0.98))
                } else {
                    shape
                        .fill(.ultraThinMaterial)
                        .opacity(materialOpacity)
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
            .clipShape(shape)
            .overlay {
                shape.stroke(
                    Color.white.opacity(
                        contrast == .increased
                            ? TVDesign.glassBorderOpacity * 1.8
                            : TVDesign.glassBorderOpacity
                    ),
                    lineWidth: contrast == .increased ? 2 : 1
                )
            }
            .shadow(
                color: elevated ? .black.opacity(0.58) : .black.opacity(0.3),
                radius: elevated ? 32 : 18,
                y: elevated ? 16 : 8
            )
    }
}

struct TVModalScaffold<Content: View>: View {
    let width: CGFloat
    let content: () -> Content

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

            content()
                .frame(width: width)
                .tvFrostedPanel(
                    shape: TVDesign.floatingPageShape,
                    elevated: true
                )
                .padding(TVDesign.floatingPageInset)
        }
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
    @Environment(\.dismiss) private var dismiss
    @State private var qrImage: UIImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.94)
                .ignoresSafeArea()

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

                Text("用手机抖音扫一扫，打开当前内容后继续互动")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .multilineTextAlignment(.center)

                Text(url.absoluteString)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                    .accessibilityLabel("手机打开地址，\(url.absoluteString)")
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 920)
            .tvFrostedPanel(
                shape: TVDesign.floatingPageShape,
                elevated: true
            )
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
                    .stroke(isFocused ? Color.white : Color.white.opacity(0.08), lineWidth: isFocused ? 3 : 1)
            }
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
