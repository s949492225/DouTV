import SwiftUI
import UIKit

struct TVLoginView: View {
    @ObservedObject var login: DouyinLoginCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var mfaCode = ""
    @FocusState private var focused: LoginFocus?

    private enum LoginFocus: Hashable {
        case finish
        case retry
        case refresh
        case mfa
        case submitMFA
        case resendMFA
        case close
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 28) {
                header
                content
            }
            .padding(54)
        }
        .task {
            if login.phase == .idle {
                await login.start()
            }
        }
        .onChange(of: login.phase) { _, phase in
            switch phase {
            case .done:
                focused = .finish
            case .failed:
                focused = .retry
            case .requiresMFA:
                focused = .mfa
            case .waiting, .scanned:
                focused = .refresh
            default:
                break
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("登录抖音")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text("使用手机抖音扫码，账号权限与互动会同步到 Apple TV")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button {
                login.cancel()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Circle())))
            .focused($focused, equals: .close)
            .accessibilityLabel("关闭登录")
            .accessibilityIdentifier("doutv.login.close")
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
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func qrContent(status: String) -> some View {
        HStack(spacing: 48) {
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
                        .frame(width: 380, height: 380)
                }
            }
            .frame(width: 420, height: 420)

            VStack(alignment: .leading, spacing: 22) {
                Label(status, systemImage: "iphone.gen3")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("二维码约 55 秒刷新一次。若提示安全验证，请保持此页面打开。")
                    .font(.system(size: 20, weight: .regular, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
                    .frame(maxWidth: 520, alignment: .leading)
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
        VStack(spacing: 24) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(TVDesign.accent)
            Text(login.mfaHint.isEmpty ? "抖音要求短信验证" : login.mfaHint)
                .font(.system(size: 28, weight: .semibold, design: .rounded))
            TextField("短信验证码", text: $mfaCode)
                .textFieldStyle(.plain)
                .keyboardType(.numberPad)
                .font(.system(size: 34, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .frame(width: 460, height: 76)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
                .focused($focused, equals: .mfa)
                .accessibilityIdentifier("doutv.login.mfa.code")
            if !login.mfaError.isEmpty {
                Text(login.mfaError)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var successContent: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 68, weight: .regular))
                .foregroundStyle(.green)
            Text("登录成功")
                .font(.system(size: 38, weight: .bold, design: .rounded))
            Text("正在恢复个性化推荐与互动权限")
                .font(.system(size: 21, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
            Button("完成") {
                dismiss()
            }
            .buttonStyle(TVLoginCapsuleStyle())
            .focused($focused, equals: .finish)
            .accessibilityIdentifier("doutv.login.finish")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failureContent(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 24, weight: .medium, design: .rounded))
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
            .font(.system(size: 22, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .frame(height: 58)
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.14),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.06 : 1)
            .shadow(color: isFocused ? .white.opacity(0.28) : .clear, radius: 14)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
