import SwiftUI
import JustCuisineKit

/// Réglage de l'équipement (3 axes du CdC). Filtre les recettes proposées.
struct EquipmentSettingsView: View {
    @Environment(AppEnvironment.self) private var env

    private let appliances: [CookingAppliance] = [.oven, .stovetop, .microwave, .airfryer]

    var body: some View {
        Form {
            Section("Cuisine (maison)") {
                ForEach(appliances, id: \.self) { appliance in
                    Toggle(appliance.displayName, isOn: cookingBinding(appliance))
                }
            }

            Section {
                Picker("Conservation", selection: storageBinding) {
                    ForEach(StorageOption.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Temps passé hors du frigo")
            } footer: {
                Text(env.equipment.awayStorage.explanation)
            }

            Section {
                ForEach(ReheatOption.allCases, id: \.self) { option in
                    Toggle(option.displayName, isOn: reheatBinding(option))
                }
            } header: {
                Text("Réchauffage (lieu de repas)")
            } footer: {
                Text("Cochez les moyens disponibles. Aucun coché = repas froid obligatoire à l'extérieur.")
            }

            Section {
                Text("Ces réglages ne s'appliquent qu'aux repas marqués « Extérieur » dans votre calendrier, et n'écartent une recette que si elle porte explicitement la contrainte correspondante (onglet Recettes ▸ Modifier ▸ « Repas à l'extérieur »). Une recette qui ne déclare rien reste toujours proposée.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Équipement")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            env.persistSettings()
            env.refreshDerived()
        }
    }

    private func cookingBinding(_ appliance: CookingAppliance) -> Binding<Bool> {
        Binding(
            get: { env.equipment.homeCooking.contains(appliance) },
            set: { on in
                var set = env.equipment.homeCooking
                if on { set.insert(appliance) } else { set.remove(appliance) }
                env.equipment = EquipmentProfile(homeCooking: set,
                                                 awayStorage: env.equipment.awayStorage,
                                                 awayReheat: env.equipment.awayReheat)
                env.persistSettings()
            })
    }

    private var storageBinding: Binding<StorageOption> {
        Binding(
            get: { env.equipment.awayStorage },
            set: { option in
                env.equipment = EquipmentProfile(homeCooking: env.equipment.homeCooking,
                                                 awayStorage: option,
                                                 awayReheat: env.equipment.awayReheat)
                env.persistSettings()
            })
    }

    private func reheatBinding(_ option: ReheatOption) -> Binding<Bool> {
        Binding(
            get: { env.equipment.awayReheat.contains(option) },
            set: { on in
                var set = env.equipment.awayReheat
                if on { set.insert(option) } else { set.remove(option) }
                env.equipment = EquipmentProfile(homeCooking: env.equipment.homeCooking,
                                                 awayStorage: env.equipment.awayStorage,
                                                 awayReheat: set)
                env.persistSettings()
            })
    }
}
