import SwiftUI

struct TVAccountPanel: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: AccountAction?

    private enum AccountAction: Hashable {
        case refresh
        case logout
        case close
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(spacing: 32) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(TVDesign.accent)
                Text("已登录抖音")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                Text("推荐、点赞、收藏和评论会同步到你的账号")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)

                VStack(spacing: 14) {
                    Button {
                        dismiss()
                        Task { await model.refresh() }
                    } label: {
                        Label("刷新个性化推荐", systemImage: "arrow.clockwise")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVAccountActionStyle())
                    .focused($focused, equals: .refresh)

                    Button(role: .destructive) {
                        dismiss()
                        model.logout()
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVAccountActionStyle())
                    .focused($focused, equals: .logout)

                    Button {
                        dismiss()
                    } label: {
                        Label("关闭", systemImage: "xmark")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVAccountActionStyle())
                    .focused($focused, equals: .close)
                }
            }
            .padding(56)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .defaultFocus($focused, .refresh)
    }
}

private struct TVAccountActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVAccountActionBody(configuration: configuration)
    }
}

private struct TVAccountActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 22, weight: .semibold, design: .rounded))
            .frame(height: 62)
            .background(
                isFocused ? Color.white.opacity(0.2) : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}
