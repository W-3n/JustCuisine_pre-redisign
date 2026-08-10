import Foundation

// MARK: - Utilitaires transverses (calendrier & décimal)

/// Calendrier unique du moteur : la logique « semaine glissante » raisonne en
/// jours locaux. Fixer un seul calendrier évite les incohérences (Étape 6 §7).
public enum CalendarUtil {
    public static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2 // lundi
        return c
    }()

    public static func addDays(_ n: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: n, to: date) ?? date
    }

    public static func startOfDay(_ d: Date) -> Date {
        calendar.startOfDay(for: d)
    }

    private static let df: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "fr_FR")
        f.calendar = calendar
        return f
    }()

    public static func dateStr(_ d: Date) -> String { df.string(from: d) }
}

enum DecimalMath {
    /// Division arrondie au supérieur (arrondi conditionnement au pack).
    static func ceilDiv(_ a: Decimal, _ b: Decimal) -> Int {
        var result = a / b
        var rounded = Decimal()
        NSDecimalRound(&rounded, &result, 0, .up)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    static func double(_ d: Decimal) -> Double {
        NSDecimalNumber(decimal: d).doubleValue
    }
}
