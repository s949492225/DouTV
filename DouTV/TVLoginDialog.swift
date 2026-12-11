import SwiftUI
import UIKit

struct TVLoginDialog: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var login: DouyinLoginCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var mfaCode = ""
    @State private var completionTask: Task<Void, Never>?
    @FocusState private var focused: LoginFocus?

    private enum LoginFocus: Hashable {
        case retry
        case refresh
        case submitMFA
        case resendMFA
    }

    var body: some View {
        TVDialogScaffold(width: 980) {
            VStack(spacing: 28) {
                header
                content
            }
        }
        .defaultFocus($focused, .refresh)
        .task {
            if login.phase == .idle {
                await login.start()
            }
            if login.phase == .done {
                scheduleAutomaticCompletion()
            }
        }
        .onChange(of: login.phase) { _, phase in
            switch phase {
            case .done:
                focused = nil
                scheduleAutomaticCompletion()
            case .failed:
                focused = .retry
            case .requiresMFA:
                focused = nil
            case .waiting, .scanned:
                focused = .refresh
            default:
                break
            }
        }
        .onExitCommand {
            completionTask?.cancel()
            login.cancel()
            dismiss()
        }
        .onDisappear {
            completionTask?.cancel()
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("登录抖音")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("使用手机抖音扫码，账号权限与互动会同步到 Apple TV")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch login.phase {
        case .idle, .loading:
            loading
        case .waiting:
            qrContent(status: "打开手机抖音，扫一扫后确认登录")
        case .scanned:
            qrContent(status: "已扫码，请在手机上确认")
        case .requiresMFA:
            mfaContent
        case .done:
            successContent
        case .failed(let message):
            failureContent(message)
        }
    }

    private var loading: some View {
        VStack(spacing: 22) {
            ProgressView()
                .controlSize(.large)
            Text("正在生成安全登录二维码…")
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func qrContent(status: String) -> some View {
        HStack(spacing: 40) {
            Group {
                if let data = login.qrImageData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(18)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityIdentifier("doutv.login.qr")
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .frame(width: 320, height: 320)
                }
            }
            .frame(width: 360, height: 360)

            VStack(alignment: .leading, spacing: 22) {
                Label(status, systemImage: "iphone.gen3")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .foregroundStyle(.white)
                Text("二维码约 55 秒刷新一次。若提示安全验证，请保持此页面打开。")
                    .font(.system(size: TVDesign.bodySize, weight: .regular))
                    .foregroundStyle(TVDesign.secondaryText)
                    .frame(maxWidth: 480, alignment: .leading)
                Button {
                    Task { await login.refreshQRCode() }
                } label: {
                    Label("刷新二维码", systemImage: "arrow.clockwise")
                }
                .buttonStyle(TVLoginCapsuleStyle())
                .focused($focused, equals: .refresh)
                .accessibilityIdentifier("doutv.login.refresh")
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mfaContent: some View {
        VStack(spacing: 0) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(TVDesign.accent)
            Text(login.mfaHint.isEmpty ? "抖音要求短信验证" : login.mfaHint)
                .font(.system(size: TVDesign.itemTitleSize, weight: .semibold))
                .padding(.top, TVDesign.moduleSpacing)
            TVShadowTextInput(
                text: $mfaCode,
                prompt: "短信验证码",
                accessibilityIdentifier: "doutv.login.mfa.code",
                height: TVDesign.inputHeight,
                multiline: false,
                isExternallyFocused: focused == nil,
                keyboardType: .numberPad
            )
            .frame(width: 460)
            .padding(.top, TVDesign.moduleSpacing)
            VStack(spacing: TVDesign.moduleSpacing) {
                if !login.mfaError.isEmpty {
                    Text(login.mfaError)
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(TVDesign.accent)
                }

                HStack(spacing: 16) {
                    Button("提交验证码") {
                        Task { await login.submitMFACode(mfaCode) }
                    }
                    .buttonStyle(TVLoginCapsuleStyle())
                    .focused($focused, equals: .submitMFA)
                    .disabled(login.busy)
                    .accessibilityIdentifier("doutv.login.mfa.submit")

                    Button("重新发送") {
                        Task { await login.resendMFACode() }
                    }
                    .buttonStyle(TVLoginCapsuleStyle())
                    .focused($focused, equals: .resendMFA)
                    .disabled(login.busy)
                    .accessibilityIdentifier("doutv.login.mfa.resend")
                }
            }
            .padding(.top, TVDesign.inputAdjacentContentSpacing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var successContent: some View {
        VStack(spacing: 24) {
            if let profile = model.accountProfile {
                HStack(spacing: 22) {
                    TVRemoteImage(
                        url: accountAvatarURL,
                        loadedAccessibilityIdentifier: "doutv.login.account.avatar"
                    ) {
                        Circle()
                            .fill(.white.opacity(0.12))
                            .overlay {
                                Text(accountInitial)
                                    .font(.system(size: 36, weight: .bold))
                                    .accessibilityIdentifier("doutv.login.account.initial")
                            }
                    }
                    .frame(width: 92, height: 92)
                    .clipShape(Circle())
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.2), lineWidth: 1)
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text(profile.name.isEmpty ? "抖音账号" : profile.name)
                            .font(.system(size: TVDesign.titleSize, weight: .bold))
                            .lineLimit(1)
                            .accessibilityIdentifier("doutv.login.account.name")
                        Text("登录成功")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }

                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(.green)
                }
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 68, weight: .regular))
                    .foregroundStyle(.green)
                Text("登录成功")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text("正在读取账号头像和昵称")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .accessibilityIdentifier("doutv.login.account.loading")
            }
            Text("登录完成，正在同步账号内容…")
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .accessibilityIdentifier("doutv.login.complete")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scheduleAutomaticCompletion() {
        guard completionTask == nil else { return }
        completionTask = Task { @MainActor in
            await model.loadAccountProfile()
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, login.phase == .done else { return }
            dismiss()
        }
    }

    private var accountInitial: String {
        guard let first = model.accountProfile?.name.first else { return "我" }
        return String(first)
    }

    private var accountAvatarURL: URL? {
        guard
            let raw = model.accountProfile?.avatar,
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return url
    }

    private func failureContent(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(TVDesign.secondaryText)
                .frame(maxWidth: 720)
            Button("重新登录") {
                Task { await login.start() }
            }
            .buttonStyle(TVLoginCapsuleStyle())
            .focused($focused, equals: .retry)
            .accessibilityIdentifier("doutv.login.retry")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TVLoginCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLoginCapsuleBody(configuration: configuration)
    }
}

private struct TVLoginCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .frame(minHeight: 72)
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.14),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.06 : 1)
            .shadow(color: isFocused ? .white.opacity(0.28) : .clear, radius: 14)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
