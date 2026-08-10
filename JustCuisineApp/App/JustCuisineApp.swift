import SwiftUI
import SwiftData
import JustCuisineKit

@main
struct JustCuisineApp: App {
    let container: ModelContainer
    @State private var env: AppEnvironment

    init() {
        do {
            let container = try ModelContainer(
                for: StoredIngredient.self, StoredRecipe.self, StoredPlan.self, StoredSettings.self)
            self.container = container
            // ModelContext(container) est non-isolé : évite tout accroc d'isolation
            // à la construction, contrairement à container.mainContext (@MainActor).
            _env = State(initialValue: AppEnvironment(modelContext: ModelContext(container)))
        } catch {
            fatalError("\(String(localized: "Initialisation SwiftData impossible")) : \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(env)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}
