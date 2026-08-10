import Foundation
import EventKit

/// Exporte la liste de courses vers l'app Rappels (EventKit).
enum RemindersExporter {
    enum ExportError: LocalizedError {
        case accessDenied
        case noDefaultList

        var errorDescription: String? {
            switch self {
            case .accessDenied: return String(localized: "Accès aux Rappels refusé. Autorise-le dans Réglages.")
            case .noDefaultList: return String(localized: "Aucune liste de rappels disponible.")
            }
        }
    }

    /// Ajoute une entrée par ligne de courses dans une liste dédiée « Courses ».
    /// Retourne le nombre de rappels créés.
    @discardableResult
    static func export(lines: [IntentSnapshot.ShoppingLine], listName: String = String(localized: "Courses JustCuisine")) async throws -> Int {
        let store = EKEventStore()
        let granted = try await store.requestFullAccessToReminders()
        guard granted else { throw ExportError.accessDenied }

        // Réutilise (ou crée) une liste dédiée.
        let calendar = try reminderList(named: listName, in: store)

        for line in lines {
            let reminder = EKReminder(eventStore: store)
            // EventKit n'expose AUCUNE API pour attacher une image/photo à un
            // rappel (EKReminder/EKCalendarItem : titre, notes, url, alarmes…).
            // Meilleure alternative native : préfixer le titre avec l'emoji de
            // l'ingrédient — repère visuel immédiat dans l'app Rappels.
            let prefix = line.iconEmoji.map { "\($0) " } ?? ""
            reminder.title = "\(prefix)\(line.name) — \(line.quantity)"
            reminder.notes = line.category
            reminder.calendar = calendar
            try store.save(reminder, commit: false)
        }
        try store.commit()
        return lines.count
    }

    private static func reminderList(named name: String, in store: EKEventStore) throws -> EKCalendar {
        if let existing = store.calendars(for: .reminder).first(where: { $0.title == name }) {
            return existing
        }
        guard let source = store.defaultCalendarForNewReminders()?.source
            ?? store.sources.first(where: { $0.sourceType == .local })
            ?? store.sources.first else {
            throw ExportError.noDefaultList
        }
        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = name
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        return calendar
    }
}
