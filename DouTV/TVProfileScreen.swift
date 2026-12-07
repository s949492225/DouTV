import DouTVCore
import SwiftUI

struct TVProfileScreen: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    @State private var showLogin = false
    @State private var showPlaybackSettings = false
    @State private var confirmLogout = false
    @FocusState private var focused: ProfileFocus?

    private enum ProfileFocus: Hashable {
        case login
        case continueWatching
        case settings
        case logout
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TVDesign.panel, .black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 38) {
                    profileHeader
                    continueShelf
                    libraryShelves
                    management
                }
                .padding(.horizontal, 72)
                .padding(.vertical, 60)
                .frame(maxWidth: 1_600, alignment: .leading)
            }
        }
        .preferredColorScheme(.dark)
        .defaultFocus($focused, model.current == nil ? .settings : .continueWatching)
        .sheet(isPresented: $showLogin) {
            TVLoginView(login: model.login)
        }
        .sheet(isPresented: $showPlaybackSettings) {
            TVMorePanel(model: model, isPresented: $showPlaybackSettings)
        }
        .alert("退出抖音账号？", isPresented: $confirmLogout) {
            Button("退出登录", role: .destructive) {
                model.logout()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后仍可匿名浏览推荐。")
        }
        .onExitCommand(perform: onShowNavigation)
    }

    private var profileHeader: some View {
        HStack(spacing: 24) {
            Image(systemName: model.isLoggedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle")
                .font(.system(size: 64, weight: .medium))
                .foregroundStyle(TVDesign.accent)
            VStack(alignment: .leading, spacing: 8) {
                Text(model.isLoggedIn ? "我的抖音" : "尚未登录")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                Text(model.isLoggedIn ? "推荐和互动会同步到当前账号" : "登录后可点赞、收藏和发表评论")
                    .font(.system(size: 29, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            if !model.isLoggedIn {
                Button("登录抖音") {
                    showLogin = true
                }
                .buttonStyle(TVProfileActionStyle())
                .focused($focused, equals: .login)
                .accessibilityIdentifier("profile.login")
            }
        }
        .padding(30)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 28))
    }

    private var continueShelf: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("继续观看")
                .font(.system(size: 48, weight: .bold, design: .rounded))
            if let item = model.current {
                Button {
                    model.primaryPlaybackAction()
                } label: {
                    HStack(spacing: 22) {
                        AsyncImage(url: item.coverURL) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.white.opacity(0.08)
                            }
                        }
                        .frame(width: 320, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 20))

                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.desc.isEmpty ? item.author.name : item.desc)
                                .font(.system(size: 31, weight: .semibold, design: .rounded))
                                .lineLimit(2)
                            Text("@\(item.author.name)")
                                .font(.system(size: 25, weight: .medium, design: .rounded))
                                .foregroundStyle(TVDesign.secondaryText)
                        }
                        Spacer()
                    }
                    .padding(20)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 26))
                }
                .buttonStyle(TVProfileCardStyle())
                .focused($focused, equals: .continueWatching)
            } else {
                Text("还没有观看记录")
                    .font(.system(size: 29, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
            }
        }
    }

    private var libraryShelves: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("我的内容")
                .font(.system(size: 48, weight: .bold, design: .rounded))
            HStack(spacing: 20) {
                libraryCard("收藏", symbol: "bookmark.fill", detail: "\(model.collected.count) 条")
                libraryCard("稍后看", symbol: "clock.fill", detail: "自动同步")
                libraryCard("观看历史", symbol: "clock.arrow.circlepath", detail: "账号同步")
            }
        }
    }

    private func libraryCard(_ title: String, symbol: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(TVDesign.accent)
            Text(title)
                .font(.system(size: 31, weight: .semibold, design: .rounded))
            Text(detail)
                .font(.system(size: 25, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 180, alignment: .leading)
        .padding(24)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 26))
    }

    private var management: some View {
        HStack(spacing: 18) {
            Button("设置") {
                showPlaybackSettings = true
            }
            .buttonStyle(TVProfileActionStyle())
            .focused($focused, equals: .settings)
            .accessibilityIdentifier("profile.settings")
            if model.isLoggedIn {
                Button("退出登录", role: .destructive) {
                    confirmLogout = true
                }
                .buttonStyle(TVProfileActionStyle())
                .focused($focused, equals: .logout)
            }
        }
    }
}

private struct TVProfileActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileActionBody(configuration: configuration)
    }
}

private struct TVProfileActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 25, weight: .semibold, design: .rounded))
            .padding(.horizontal, 28)
            .frame(minWidth: 250, minHeight: 72)
            .background(
                isFocused ? Color.white.opacity(0.22) : Color.white.opacity(0.08),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.1),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.06 : 1)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}

private struct TVProfileCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileCardBody(configuration: configuration)
    }
}

private struct TVProfileCardBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 26)
                    .stroke(isFocused ? Color.white : Color.white.opacity(0.08), lineWidth: isFocused ? 3 : 1)
            }
            .scaleEffect(isFocused ? 1.03 : 1)
            .shadow(color: isFocused ? .white.opacity(0.25) : .clear, radius: 18)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
