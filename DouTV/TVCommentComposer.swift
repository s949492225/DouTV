import SwiftUI

struct TVCommentComposer: View {
    @ObservedObject var model: FeedViewModel
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showLogin = false
    @FocusState private var focused: ComposerFocus?

    private enum ComposerFocus: Hashable {
        case draft
        case send
        case login
        case close
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("发表评论")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                        if let current = model.current {
                            Text(current.desc)
                                .font(.system(size: 18, weight: .medium, design: .rounded))
                                .foregroundStyle(TVDesign.secondaryText)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 54, height: 54)
                            .background(.white.opacity(0.1), in: Circle())
                    }
                    .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Circle())))
                    .focused($focused, equals: .close)
                    .accessibilityLabel("关闭评论输入")
                }

                TextField("写点什么…", text: $draft, axis: .vertical)
                    .lineLimit(2...6)
                    .textFieldStyle(.plain)
                    .font(.system(size: 28, weight: .regular, design: .rounded))
                    .padding(22)
                    .frame(minHeight: 120, alignment: .topLeading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    .focused($focused, equals: .draft)
                    .accessibilityIdentifier("doutv.comment.input")

                if let error = model.commentError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundStyle(TVDesign.accent)
                }

                HStack {
                    if model.isLoggedIn {
                        Text("将以已登录的抖音账号发表")
                            .font(.system(size: 17, weight: .medium, design: .rounded))
                            .foregroundStyle(TVDesign.secondaryText)
                    } else {
                        Button {
                            showLogin = true
                        } label: {
                            Label("登录后发表", systemImage: "person.crop.circle")
                        }
                        .buttonStyle(TVComposerCapsuleStyle())
                        .focused($focused, equals: .login)
                        .accessibilityIdentifier("doutv.comment.login")
                    }
                    Spacer()
                    Button {
                        Task {
                            if await model.publishComment(draft) {
                                isPresented = false
                                dismiss()
                            }
                        }
                    } label: {
                        if model.commentsPosting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("发表", systemImage: "paperplane.fill")
                        }
                    }
                    .buttonStyle(TVComposerPrimaryStyle())
                    .focused($focused, equals: .send)
                    .disabled(
                        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || model.commentsPosting
                            || !model.isLoggedIn
                    )
                    .accessibilityIdentifier("doutv.comment.send")
                }
            }
            .padding(48)
            .frame(maxWidth: 1_080)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .defaultFocus($focused, .draft)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            focused = .draft
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            Task { await model.reloadAfterLoginIfNeeded() }
        }) {
            TVLoginView(login: model.login)
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            } else {
                model.endCover()
            }
        }
    }
}

private struct TVComposerCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVComposerCapsuleBody(configuration: configuration)
    }
}

private struct TVComposerCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 19, weight: .semibold, design: .rounded))
            .padding(.horizontal, 24)
            .frame(height: 54)
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
    }
}

private struct TVComposerPrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVComposerPrimaryBody(configuration: configuration)
    }
}

private struct TVComposerPrimaryBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .frame(height: 56)
            .background(
                isFocused ? TVDesign.accent : Color.white.opacity(0.12),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
    }
}
