import SwiftUI

struct TVSettingsSection<Content: View>: View {
    let title: String
    let subtitle: String
    let content: () -> Content

    init(
        title: String,
        subtitle: String,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(
                        .system(
                            size: TVDesign.pageContentTitleSize,
                            weight: .bold
                        )
                    )
                Text(subtitle)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tvModuleSurface()
        .focusSection()
    }
}

struct TVSettingsChoiceStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVSettingsChoiceBody(
            configuration: configuration,
            isSelected: isSelected
        )
    }
}

private struct TVSettingsChoiceBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .background(
                isFocused
                    ? Color.white.opacity(0.94)
                    : Color.white.opacity(isSelected ? 0.12 : 0.055),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused
                            ? Color.white
                            : Color.white.opacity(isSelected ? 0.18 : 0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.035 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct TVSettingsActionStyle: ButtonStyle {
    var shapeRadius: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        TVSettingsActionBody(
            configuration: configuration,
            shapeRadius: shapeRadius
        )
    }
}

private struct TVSettingsActionBody: View {
    let configuration: ButtonStyleConfiguration
    let shapeRadius: CGFloat
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .padding(.horizontal, 18)
            .foregroundStyle(.white)
            .background(
                isFocused
                    ? Color.white.opacity(0.18)
                    : Color.white.opacity(0.055),
                in: RoundedRectangle(
                    cornerRadius: shapeRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: shapeRadius,
                    style: .continuous
                )
                .tvStrokeInside(
                    isFocused
                        ? Color.white
                        : Color.white.opacity(0.065),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.02 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.16) : .clear,
                radius: 12
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.82 : 1)
                    : 0.42
            )
    }
}
