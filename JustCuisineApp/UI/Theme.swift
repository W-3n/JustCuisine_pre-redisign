import SwiftUI
import JustCuisineKit

/// Palette et styles épurés (CdC : « interface épurée et moderne »).
enum Theme {
    // Palette alignée sur le wireframe UX (--accent #3b6ef0).
    static let accent = Color(red: 0.231, green: 0.431, blue: 0.941)
    static let accentSoft = Color(red: 0.231, green: 0.431, blue: 0.941).opacity(0.12)
    static let warning = Color(red: 0.788, green: 0.525, blue: 0.169)   // --warn
    static let ok = Color(red: 0.184, green: 0.627, blue: 0.416)         // --ok
    static let danger = Color(red: 0.816, green: 0.271, blue: 0.247)     // --danger

    static let groupedBackground = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)

    static let cardCorner: CGFloat = 14
    static let cardShadow = Color.black.opacity(0.05)
}

extension View {
    /// Style de carte réutilisable.
    func cardStyle() -> some View {
        self
            .padding(14)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .shadow(color: Theme.cardShadow, radius: 4, y: 2)
    }
}

extension MealType {
    var systemImage: String {
        switch self {
        case .breakfast: return "sunrise"
        case .lunch: return "sun.max"
        case .dinner: return "moon.stars"
        }
    }
}

extension Location {
    var systemImage: String { self == .home ? "house" : "bag" }
}

extension IngredientCategory {
    var systemImage: String {
        switch self {
        case .produce: return "carrot"
        case .meatFish: return "fish"
        case .dairy: return "drop"
        case .grocery: return "bag"
        case .spiceCondiment: return "leaf"
        case .frozen: return "snowflake"
        case .bakery: return "birthday.cake"
        case .other: return "shippingbox"
        }
    }
}

enum DateText {
    private static let weekdayFull: DateFormatter = {
        let f = DateFormatter()
        // Suit la langue active de l'app (fr ou en) au lieu d'un « fr_FR » figé,
        // pour que les noms de jours restent cohérents avec le reste de l'UI.
        f.locale = Locale.autoupdatingCurrent
        f.calendar = CalendarUtil.calendar
        f.setLocalizedDateFormatFromTemplate("EEEE d MMM")
        return f
    }()

    static func longWeekday(_ date: Date) -> String {
        weekdayFull.string(from: date).capitalized
    }
}
