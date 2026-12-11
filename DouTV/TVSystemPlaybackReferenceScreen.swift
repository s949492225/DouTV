#if DEBUG
import AVKit
import SwiftUI

/// Debug-only visual and remote-interaction baseline for the production custom
/// transport. This screen is never compiled into a Release build.
struct TVSystemPlaybackReferenceScreen: View {
    let url: URL
    @State private var player = AVPlayer()

    var body: some View {
        TVSystemPlayerController(player: player)
            .ignoresSafeArea()
            .task(id: url) {
                player.replaceCurrentItem(
                    with: AVPlayerItem(url: url)
                )
                player.play()
            }
            .accessibilityIdentifier(
                "doutv.system-playback-reference"
            )
    }
}

private struct TVSystemPlayerController:
    UIViewControllerRepresentable
{
    let player: AVPlayer

    func makeUIViewController(
        context: Context
    ) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        controller.playbackControlsIncludeTransportBar = true
        controller.playbackControlsIncludeInfoViews = true
        controller.videoGravity = .resizeAspect
        return controller
    }

    func updateUIViewController(
        _ controller: AVPlayerViewController,
        context: Context
    ) {
        if controller.player !== player {
            controller.player = player
        }
    }
}
#endif
