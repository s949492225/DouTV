import AVFoundation
import DouTVCore
import SwiftUI
import UIKit

struct TVPlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .clear
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
    }
}

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

struct TVAmbientBackdrop: View {
    let coverURL: URL?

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
                if let url = coverURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .clipped()
                                .blur(radius: 44)
                                .saturation(1.35)
                                .opacity(0.58)
                        } else {
                            fallbackGradient
                        }
                    }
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
