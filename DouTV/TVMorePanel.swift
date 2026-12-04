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
        case close
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 34) {
                VStack(spacing: 8) {
                    Text("播放设置")
                        .font(.system(size: TVDesign.titleSize, weight: .bold))
                    Text("所有播放设置都可通过 Apple TV 遥控器操作")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }

                HStack(spacing: 16) {
                    ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { rate in
                        Button {
                            model.setPlaybackRate(rate)
                        } label: {
                            VStack(spacing: 6) {
                                Text(rate == 1 ? "正常" : String(format: "%g×", rate))
                                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                                if model.playbackRate == rate {
                                    Circle().fill(TVDesign.accent).frame(width: 7, height: 7)
                                }
                            }
                            .frame(width: 150, height: 100)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(TVFocusedButtonStyle())
                        .focused($focused, equals: .speed(rate))
                        .accessibilityIdentifier("doutv.speed.\(rate)")
                    }
                }

                VStack(spacing: 14) {
                    HStack(spacing: 14) {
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
                    .frame(width: 654)

                    HStack(spacing: 14) {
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
                    .frame(width: 654)

                    HStack(spacing: 14) {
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
                    .frame(width: 654)

                    Button {
                        dismiss()
                        Task { await model.refresh() }
                    } label: {
                        Label("刷新推荐", systemImage: "arrow.clockwise")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVMoreActionButtonStyle())
                    .focused($focused, equals: .refresh)
                    .accessibilityIdentifier("doutv.more.refresh")

                    Button {
                        isPresented = false
                        dismiss()
                    } label: {
                        Label("关闭", systemImage: "xmark")
                            .frame(width: 320)
                    }
                    .buttonStyle(TVMoreActionButtonStyle())
                    .focused($focused, equals: .close)
                    .accessibilityIdentifier("doutv.more.close")
                }
            }
            .padding(54)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
        }
        .defaultFocus($focused, .speed(1))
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
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .frame(minHeight: 72)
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
