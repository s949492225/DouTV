import SwiftUI

struct TVMorePanel: View {
    @ObservedObject var model: FeedViewModel
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: MoreFocus?

    private enum MoreFocus: Hashable {
        case speed(Float)
        case previous
        case next
        case seekBackward
        case seekForward
        case mute
        case autoplay
        case refresh
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()
            VStack(spacing: 28) {
                Text("播放设置")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))

                HStack(spacing: 16) {
                    ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { rate in
                        Button {
                            model.setPlaybackRate(rate)
                        } label: {
                            VStack(spacing: 6) {
                                Text(rate == 1 ? "正常" : String(format: "%g×", rate))
                                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                                if model.playbackRate == rate {
                                    Circle().fill(TVDesign.accent).frame(width: 7, height: 7)
                                }
                            }
                            .frame(width: 132, height: 84)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(TVFocusedButtonStyle())
                        .focused($focused, equals: .speed(rate))
                        .accessibilityIdentifier("doutv.speed.\(rate)")
                    }
                }

                VStack(spacing: TVDesign.controlSpacing) {
                    HStack(spacing: TVDesign.controlSpacing) {
                        Button {
                            model.seek(by: -10)
                        } label: {
                            Label("快退 10 秒", systemImage: "gobackward.10")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .seekBackward)
                        .accessibilityIdentifier("doutv.seek.back")

                        Button {
                            model.seek(by: 10)
                        } label: {
                            Label("快进 10 秒", systemImage: "goforward.10")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .seekForward)
                        .accessibilityIdentifier("doutv.seek.forward")
                    }
                    .frame(width: 600)

                    HStack(spacing: TVDesign.controlSpacing) {
                        Button {
                            model.advance(.previous)
                            isPresented = false
                            dismiss()
                        } label: {
                            Label("上一条", systemImage: "backward.end.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .previous)
                        .accessibilityIdentifier("doutv.short.previous")

                        Button {
                            model.advance(.next)
                            isPresented = false
                            dismiss()
                        } label: {
                            Label("下一条", systemImage: "forward.end.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .next)
                        .accessibilityIdentifier("doutv.short.next")
                    }
                    .frame(width: 600)

                    HStack(spacing: TVDesign.controlSpacing) {
                        Button {
                            model.toggleMuted()
                        } label: {
                            Label(
                                model.isMuted ? "恢复声音" : "静音",
                                systemImage: model.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .mute)
                        .accessibilityIdentifier("doutv.mute")

                        Button {
                            model.toggleAutoNext()
                        } label: {
                            Label(
                                model.autoNext ? "播完下一条" : "单条循环",
                                systemImage: "play.square.stack"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TVMoreActionButtonStyle())
                        .focused($focused, equals: .autoplay)
                        .accessibilityIdentifier("doutv.autoplay")
                    }
                    .frame(width: 600)

                    Button {
                        dismiss()
                        Task { await model.refresh() }
                    } label: {
                        Label("刷新推荐", systemImage: "arrow.clockwise")
                            .frame(width: 280)
                    }
                    .buttonStyle(TVMoreActionButtonStyle())
                    .focused($focused, equals: .refresh)
                    .accessibilityIdentifier("doutv.more.refresh")
                }
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 920)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
            .padding(TVDesign.floatingPageInset)
        }
        .defaultFocus($focused, .speed(1))
        .onExitCommand {
            isPresented = false
            dismiss()
        }
        .overlay {
            Color.clear
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放设置")
                .accessibilityIdentifier("doutv.more.panel")
        }
    }
}

struct TVAboutPanel: View {
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 24) {
                    Image(systemName: "play.rectangle.on.rectangle.fill")
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 112, height: 112)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.56, blue: 0.70),
                                    Color(red: 0.92, green: 0.18, blue: 0.48)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 8) {
                        Text("DouTV")
                            .font(.system(size: TVDesign.heroSize, weight: .bold))
                        Text("版本 \(appVersion)")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                }

                Text("DouDuo 默认体验的独立 tvOS 客户端")
                    .font(.system(size: TVDesign.itemTitleSize, weight: .semibold))

                Text("关注 · 推荐 · 直播 · 我的")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)

                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 12) {
                    Text("非官方客户端，仅供 Apple TV 侧载。内容与接口归原服务方所有。")
                    Text("作者页爬取运行时：AppleTVWebViewKit（MIT License）。")
                }
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 960, alignment: .leading)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
            .padding(TVDesign.floatingPageInset)
        }
        .onExitCommand {
            isPresented = false
            dismiss()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.about.panel")
    }

    private var appVersion: String {
        Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.2.12"
    }
}

private struct TVMoreActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVMoreActionButtonBody(configuration: configuration)
    }
}

private struct TVMoreActionButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .frame(minHeight: 64)
            .background(
                isFocused ? Color.white.opacity(0.2) : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(isFocused ? Color.white : Color.white.opacity(0.08), lineWidth: isFocused ? 2 : 1)
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}
