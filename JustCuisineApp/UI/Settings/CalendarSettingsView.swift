import SwiftUI
import JustCuisineKit

/// Réglage du calendrier : jour des courses, créneaux actifs, lieu, restes, règles.
struct CalendarSettingsView: View {
    @Environment(AppEnvironment.self) private var env

    private let meals: [MealType] = [.breakfast, .lunch, .dinner]

    var body: some View {
        @Bindable var env = env
        return Form {
            Section("Jour des courses") {
                Picker("Jour de référence", selection: Binding(
                    get: { env.template.shoppingDay },
                    set: { env.setShoppingDay($0) })) {
                    ForEach(Weekday.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }

            Section {
                ForEach(0...6, id: \.self) { offset in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(weekday(forOffset: offset).displayName).font(.subheadline).bold()
                        HStack {
                            ForEach(meals, id: \.self) { meal in
                                mealToggle(offset: offset, meal: meal)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Créneaux actifs")
            } footer: {
                Text("Cochez matin / midi / soir par jour, relativement au jour de courses.")
            }

            if !env.activeSlotKeys.isEmpty {
                Section("Repas pris à l'extérieur") {
                    ForEach(env.activeSlotKeys, id: \.self) { key in
                        Toggle(slotLabel(key), isOn: Binding(
                            get: { env.slotLocation(key) == .away },
                            set: { env.setSlotLocation(key, $0 ? .away : .home) }))
                    }
                }
            }

            Section("Jour des restes") {
                Picker("Créneau", selection: leftoverBinding) {
                    Text("Aucun").tag(SlotKey?.none)
                    ForEach(env.activeSlotKeys, id: \.self) { Text(slotLabel($0)).tag(SlotKey?.some($0)) }
                }
            }

            Section("Règles") {
                Toggle("Un plat unique par jour", isOn: granularityBinding)
                Toggle("Éviter la redondance", isOn: $env.preferences.antiRedundancy)
                Stepper(String(format: String(localized: "Convives par défaut : %ld"), env.preferences.defaultPersons),
                        value: $env.preferences.defaultPersons, in: 1...20)
                Stepper(String(format: String(localized: "Conservation par défaut : %ld j"), env.preferences.defaultShelfLifeDays),
                        value: $env.preferences.defaultShelfLifeDays, in: 1...14)
            }
        }
        .navigationTitle("Calendrier")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            env.persistSettings()
            env.refreshDerived()
        }
    }

    // MARK: - Sous-vues & bindings

    private func mealToggle(offset: Int, meal: MealType) -> some View {
        let key = SlotKey(dayOffset: offset, meal: meal)
        let active = env.isSlotActive(key)
        return Button {
            env.setSlot(key, active: !active)
        } label: {
            Text(meal.displayName)
                .font(.caption).bold()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(active ? Theme.accent : Theme.accentSoft)
                .foregroundStyle(active ? .white : Theme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func weekday(forOffset offset: Int) -> Weekday {
        let raw = (env.template.shoppingDay.rawValue + offset) % 7
        return Weekday(rawValue: raw) ?? .mon
    }

    private func slotLabel(_ key: SlotKey) -> String {
        "\(weekday(forOffset: key.dayOffset).displayName) \(key.meal.displayName.lowercased())"
    }

    private var leftoverBinding: Binding<SlotKey?> {
        Binding(get: { env.template.leftoverSlot }, set: { env.setLeftoverSlot($0) })
    }

    private var granularityBinding: Binding<Bool> {
        Binding(
            get: { env.template.granularity == .perDay },
            set: { env.setGranularity($0 ? .perDay : .perMeal) })
    }
}
