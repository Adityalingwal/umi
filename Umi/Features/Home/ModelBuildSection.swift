import SwiftUI

// The cards of the 3D models asked for in the chat that is open, above its messages.
struct ModelBuildSection: View {
    @Environment(ModelBuilds.self) private var builds
    @Environment(Conversation.self) private var conversation

    var body: some View {
        let cards = builds.all.filter { $0.chatID == conversation.currentChatID }
        if !cards.isEmpty {
            VStack(spacing: 6) {
                ForEach(cards) { build in
                    ModelBuildCard(build: build) {
                        builds.stop(build.id)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 2)
            .padding(.bottom, 8)
            .animation(.easeOut(duration: 0.2), value: cards)
        }
    }
}
