import SwiftUI

struct TVAppRootView: View {
    @ObservedObject var model: FeedViewModel
    @State private var focusResetToken = 0

    var body: some View {
        TVRootView(
            model: model,
            focusResetToken: focusResetToken
        )
        .fullScreenCover(isPresented: authorPlaybackPresented) {
            TVAuthorPlaybackScreen(
                model: model,
                onClose: {
                    model.endAuthorPlayback()
                }
            )
        }
        .onChange(of: model.authorPlaybackContext) { previous, current in
            guard previous != nil, current == nil else { return }
            focusResetToken &+= 1
        }
    }

    private var authorPlaybackPresented: Binding<Bool> {
        Binding(
            get: { model.authorPlaybackContext != nil },
            set: { isPresented in
                if !isPresented, model.authorPlaybackContext != nil {
                    model.endAuthorPlayback()
                }
            }
        )
    }
}
