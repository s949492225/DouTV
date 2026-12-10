import AVFoundation
import DouTVCore
import QuartzCore
import SwiftUI
import UIKit

struct TVPlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .clear
        view.update(player: player, videoGravity: videoGravity)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.update(player: player, videoGravity: videoGravity)
    }
}

final class PlayerLayerView: UIView {
    private(set) var playerLayer = AVPlayerLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureHostLayer()
        install(playerLayer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureHostLayer()
        install(playerLayer)
    }

    private func configureHostLayer() {
        backgroundColor = .clear
        isOpaque = false
        layer.backgroundColor = UIColor.clear.cgColor
        layer.masksToBounds = true
    }

    func update(
        player: AVPlayer,
        videoGravity: AVLayerVideoGravity
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if playerLayer.player !== player {
            replacePlayerLayer(
                player: player,
                videoGravity: videoGravity
            )
            return
        }
        playerLayer.removeAllAnimations()
        playerLayer.player = player
        playerLayer.videoGravity = videoGravity
        playerLayer.frame = bounds
        playerLayer.removeAllAnimations()
    }

    override func layoutSubviews() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        super.layoutSubviews()
        playerLayer.removeAllAnimations()
        playerLayer.contentsScale = window?.screen.nativeScale
            ?? UIScreen.main.nativeScale
        playerLayer.frame = bounds
        playerLayer.removeAllAnimations()
        CATransaction.commit()
    }

    private func replacePlayerLayer(
        player: AVPlayer,
        videoGravity: AVLayerVideoGravity
    ) {
        let outgoing = playerLayer
        let incoming = AVPlayerLayer()
        configure(playerLayer: incoming, videoGravity: videoGravity)
        incoming.player = player

        layer.addSublayer(incoming)
        outgoing.player = nil
        outgoing.removeFromSuperlayer()
        playerLayer = incoming
    }

    private func install(_ playerLayer: AVPlayerLayer) {
        configure(
            playerLayer: playerLayer,
            videoGravity: .resizeAspect
        )
        layer.addSublayer(playerLayer)
    }

    private func configure(
        playerLayer: AVPlayerLayer,
        videoGravity: AVLayerVideoGravity
    ) {
        playerLayer.removeAllAnimations()
        playerLayer.backgroundColor = UIColor.clear.cgColor
        playerLayer.contentsScale = window?.screen.nativeScale
            ?? UIScreen.main.nativeScale
        playerLayer.videoGravity = videoGravity
        playerLayer.frame = bounds
        playerLayer.removeAllAnimations()
    }
}

struct TVAmbientBackdrop: View {
    let coverURL: URL?
    @AppStorage("doutv.ambient_enabled") private var ambientEnabled = true

    init(item: FeedItem?) {
        coverURL = item?.coverURL
    }

    init(coverURL: URL?) {
        self.coverURL = coverURL
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                if ambientEnabled {
                    if let url = coverURL {
                        TVRemoteImage(url: url) {
                            fallbackGradient
                        }
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )
                        .clipped()
                        .blur(radius: 44)
                        .saturation(1.35)
                        .opacity(0.58)
                    } else {
                        fallbackGradient
                    }
                    LinearGradient(
                        colors: [
                            .black.opacity(0.24),
                            .black.opacity(0.14),
                            .black.opacity(0.74)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .ignoresSafeArea()
    }

    private var fallbackGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.08, green: 0.12, blue: 0.18),
                Color(red: 0.20, green: 0.08, blue: 0.12),
                .black
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
