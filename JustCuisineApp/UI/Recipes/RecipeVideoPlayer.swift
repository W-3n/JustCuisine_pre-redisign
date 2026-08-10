import SwiftUI
import AVKit
import JustCuisineKit

/// Lecteur vidéo local (AVKit) pour la vidéo liée à une recette.
struct RecipeVideoPlayer: View {
    let ref: MediaRef

    var body: some View {
        if let url = MediaStore.url(for: ref) {
            VideoPlayer(player: AVPlayer(url: url))
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.tertiarySystemFill))
                .frame(height: 160)
                .overlay(
                    VStack(spacing: 6) {
                        Image(systemName: "film").font(.title2)
                        Text("Vidéo indisponible").font(.footnote)
                    }
                    .foregroundStyle(.secondary))
        }
    }
}
