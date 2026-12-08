import SwiftUI

struct TVAccountPanel: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: AccountAction?
    @State private var confirmLogout = false

    private enum AccountAction: Hashable {
        case refresh
        case logout
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(spacing: 32) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(TVDesign.accent)
                Text("已登录抖音")
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                Text("推荐、点赞、收藏和评论会同步到你的账号")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)

                VStack(spacing: TVDesign.controlSpacing) {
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
                        confirmLogout = true
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVAccountActionStyle())
                    .focused($focused, equals: .logout)
                }
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 760)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
            .padding(TVDesign.floatingPageInset)
        }
        .defaultFocus($focused, .refresh)
        .onExitCommand {
            dismiss()
        }
        .alert("退出抖音账号？", isPresented: $confirmLogout) {
            Button("退出登录", role: .destructive) {
                dismiss()
                model.logout()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后仍可匿名浏览推荐，但点赞、收藏和评论将停止同步。")
        }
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
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .frame(height: 68)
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
