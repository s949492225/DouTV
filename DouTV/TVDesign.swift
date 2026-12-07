import SwiftUI

enum TVDesign {
    static let contentInset: CGFloat = 72
    static let topInset: CGFloat = 52
    static let accent = Color(red: 1.0, green: 0.24, blue: 0.57)
    static let live = Color(red: 0.94, green: 0.08, blue: 0.16)
    static let panel = Color(red: 0.08, green: 0.09, blue: 0.11)
    static let secondaryText = Color.white.opacity(0.68)
    static let cardCornerRadius: CGFloat = 28
    static let bodySize: CGFloat = 29
    static let secondarySize: CGFloat = 25
    static let titleSize: CGFloat = 48
    static let videoOverlayInset: CGFloat = 30
    static let panelHeaderInset: CGFloat = 20
    static let panelContentInset: CGFloat = 16
    static let controlSpacing: CGFloat = 12

    static var sidePanelShape: AnyShape {
        AnyShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 32,
                bottomLeadingRadius: 32,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
        )
    }
}

struct TVGlassBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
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

    var body: some View {
        configuration.label
            .scaleEffect(isFocused ? 1.09 : 1, anchor: scaleAnchor)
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
            .opacity(configuration.isPressed ? 0.82 : 1)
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
            .font(.system(size: TVDesign.secondarySize, weight: isFocused ? .semibold : .medium, design: .rounded))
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
}
