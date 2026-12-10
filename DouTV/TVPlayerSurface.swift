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
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

    func update(
        player: AVPlayer,
        videoGravity: AVLayerVideoGravity
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        playerLayer.removeAllAnimations()
        if playerLayer.player !== player {
            playerLayer.removeAnimation(forKey: "contents")
            playerLayer.player = player
        }
        playerLayer.removeAnimation(forKey: "videoGravity")
        playerLayer.videoGravity = videoGravity
        playerLayer.frame = bounds
        playerLayer.removeAllAnimations()
    }

    override func layoutSubviews() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        super.layoutSubviews()
        playerLayer.removeAllAnimations()
        playerLayer.frame = bounds
        playerLayer.removeAllAnimations()
        CATransaction.commit()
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
