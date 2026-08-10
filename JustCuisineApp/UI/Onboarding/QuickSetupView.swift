import SwiftUI
import JustCuisineKit

/// Configuration rapide proposée en fin d'onboarding : personnalise en
/// quelques écrans les réglages qui dépendent le plus du mode de vie
/// (matériel, repas à l'extérieur, petit-déjeuner, budget, jour de courses),
/// sans que l'utilisateur ait à aller les chercher un par un dans Réglages.
///
/// Chaque étape explique CE QUE fait le réglage, POURQUOI il existe, et un
/// cas d'usage concret : l'utilisateur doit pouvoir juger si l'activer
/// correspond à sa situation, jamais cocher une case sans contexte.
///
/// Les contrôles sont branchés EN DIRECT sur `AppEnvironment` (exactement
/// comme les vues de Réglages) : passer à tout moment via « Passer »,
/// toujours visible en haut, conserve donc tout ce qui a déjà été réglé.
/// Ce qui n'a pas encore été vu garde sa valeur par défaut, modifiable
/// ensuite depuis Réglages — l'utilisateur en est informé explicitement
/// (pied de page de chaque étape).
struct QuickSetupView: View {
    var onFinish: () -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var step = 0

    private let stepCount = 7

    var body: some View {
        VStack(spacing: 0) {
            header

            TabView(selection: $step) {
                equipmentStep.tag(0)
                shoppingDayStep.tag(1)
                cookingDaysStep.tag(2)
                mealLocationStep.tag(3)
                awayStep.tag(4)
                breakfastStep.tag(5)
                budgetStep.tag(6)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            bottomNav
        }
        .background(Theme.groupedBackground)
        .onDisappear {
            env.persistSettings()
            env.refreshDerived()
        }
    }

    // MARK: - Entête & navigation

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Configuration rapide").font(.subheadline).bold()
                Text(String(format: String(localized: "Étape %ld sur %ld"), step + 1, stepCount)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Passer ›") { finish() }
                .foregroundStyle(Theme.accent)
        }
        .padding()
    }

    private var bottomNav: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button("Précédent") { withAnimation { step -= 1 } }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            Button(step < stepCount - 1 ? "Suivant" : "Terminer") {
                if step < stepCount - 1 { withAnimation { step += 1 } } else { finish() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
        }
        .padding()
    }

    private func finish() {
        env.persistSettings()
        env.refreshDerived()
        onFinish()
    }

    // MARK: - Étape 1 : équipement de cuisine (maison)

    private let cookingAppliances: [CookingAppliance] = [.oven, .stovetop, .microwave, .airfryer]

    private var equipmentStep: some View {
        StepScaffold(
            icon: "stove",
            title: String(localized: "Votre matériel à la maison"),
            explanation: String(localized: "Cochez ce que vous avez vraiment. L'app ne proposera jamais une recette qui a besoin d'un appareil que vous n'avez pas coché."),
            useCase: String(localized: "Cas d'usage : en studio sans four, ou avec un micro-ondes en panne, les menus générés s'adaptent automatiquement à ce qui est réellement disponible dans votre cuisine."),
            footer: String(localized: "Modifiable plus tard dans Réglages ▸ Équipement.")
        ) {
            VStack(spacing: 4) {
                ForEach(cookingAppliances, id: \.self) { appliance in
                    Toggle(appliance.displayName, isOn: cookingBinding(appliance))
                }
            }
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
            })
    }

    // MARK: - Étape 2 : jour de courses

    private var shoppingDayStep: some View {
        StepScaffold(
            icon: "cart.fill",
            title: String(localized: "Quel jour faites-vous vos courses ?"),
            explanation: String(localized: "Le planning de la semaine s'organise autour de cette date : les repas sont générés à partir de ce jour-là."),
            useCase: String(localized: "Cas d'usage : si vous faites vos courses le samedi, choisissez samedi — le planning démarrera juste après."),
            footer: String(localized: "Les créneaux détaillés (quels repas cuisiner chaque jour) se règlent dans Réglages ▸ Calendrier & créneaux.")
        ) {
            Picker("Jour de référence", selection: shoppingDayBinding) {
                ForEach(Weekday.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(maxHeight: 140)
        }
    }

    private var shoppingDayBinding: Binding<Weekday> {
        Binding(
            get: { env.template.shoppingDay },
            set: { env.setShoppingDay($0) })
    }

    // MARK: - Étape 3 : jours de cuisine

    private var cookingDaysStep: some View {
        StepScaffold(
            icon: "calendar.badge.minus",
            title: String(localized: "Vos jours de cuisine"),
            explanation: String(localized: "Certains jours, vous ne cuisinez pas chez vous. Décochez-les : l'app ne vous proposera ni menu ni courses ce jour-là, et le reste de la semaine s'adapte automatiquement."),
            useCase: String(localized: "Cas d'usage : étudiant, vous rentrez chez vos parents le week-end → décochez samedi et dimanche. Ou vous n'avez simplement pas le temps de cuisiner le mercredi → décochez ce jour, il disparaît du planning."),
            footer: String(localized: "Réglage plus fin (matin/midi/soir séparément, repas pris à l'extérieur) dans Réglages ▸ Calendrier & créneaux.")
        ) {
            VStack(spacing: 4) {
                ForEach(0...6, id: \.self) { offset in
                    Toggle(weekday(forOffset: offset).displayName, isOn: cookingDayBinding(offset))
                }
            }
        }
    }

    /// Jour de la semaine correspondant à un décalage relatif au jour de
    /// courses (même convention que `CalendarSettingsView`).
    private func weekday(forOffset offset: Int) -> Weekday {
        let raw = (env.template.shoppingDay.rawValue + offset) % 7
        return Weekday(rawValue: raw) ?? .mon
    }

    /// « On cuisine ce jour » = au moins un des repas midi/soir est actif ce
    /// jour-là. Le petit-déjeuner se règle séparément (étape dédiée).
    private func cookingDayBinding(_ offset: Int) -> Binding<Bool> {
        Binding(
            get: {
                env.isSlotActive(SlotKey(dayOffset: offset, meal: .lunch)) ||
                env.isSlotActive(SlotKey(dayOffset: offset, meal: .dinner))
            },
            set: { on in
                env.setSlot(SlotKey(dayOffset: offset, meal: .lunch), active: on)
                env.setSlot(SlotKey(dayOffset: offset, meal: .dinner), active: on)
            })
    }

    // MARK: - Étape 4 : où mangez-vous, à midi et le soir

    /// Simplification volontaire, propre à cette configuration rapide : la
    /// même réponse s'applique à tous les jours actifs (au lieu du réglage
    /// jour par jour de Réglages ▸ Calendrier & créneaux). Pratique pour le
    /// cas courant (« toujours au travail le midi », « toujours chez moi le
    /// soir ») ; le réglage fin par jour reste inchangé et disponible.
    private var mealLocationStep: some View {
        StepScaffold(
            icon: "mappin.and.ellipse",
            title: String(localized: "Où mangez-vous, à midi et le soir ?"),
            explanation: String(localized: "Simplification pour cette configuration rapide : la même réponse s'applique à tous les jours où vous cuisinez. L'app adapte alors les recettes proposées (transportables, sans réfrigération si besoin) et la liste de courses."),
            useCase: String(localized: "Cas d'usage : au travail à midi, chez vous le soir (ou l'inverse) — cochez le ou les repas concernés. Ne cochez rien si vous mangez toujours chez vous."),
            footer: String(localized: "Réglage jour par jour (si ça varie selon les jours) dans Réglages ▸ Calendrier & créneaux ▸ Repas pris à l'extérieur.")
        ) {
            VStack(spacing: 4) {
                Toggle("Le midi, à l'extérieur", isOn: mealAwayBinding(.lunch))
                Toggle("Le soir, à l'extérieur", isOn: mealAwayBinding(.dinner))
            }
        }
    }

    /// « À l'extérieur » = tous les jours actifs de ce repas sont réglés en
    /// extérieur (simplification uniforme, voir note ci-dessus). Ne fait
    /// rien sur un jour inactif (cf. `AppEnvironment.setSlotLocation`).
    private func mealAwayBinding(_ meal: MealType) -> Binding<Bool> {
        Binding(
            get: {
                let keys = env.activeSlotKeys.filter { $0.meal == meal }
                guard !keys.isEmpty else { return false }
                return keys.allSatisfy { env.slotLocation($0) == .away }
            },
            set: { on in
                for key in env.activeSlotKeys where key.meal == meal {
                    env.setSlotLocation(key, on ? .away : .home)
                }
            })
    }

    // MARK: - Étape 5 : repas à l'extérieur (frigo & réchauffage)

    private var awayStep: some View {
        StepScaffold(
            icon: "bag",
            title: String(localized: "Votre équipement à l'extérieur"),
            explanation: String(localized: "Combien de temps votre repas reste-t-il hors du frigo, et pouvez-vous le réchauffer sur place (travail, école…) ?"),
            useCase: String(localized: "Cas d'usage : le plat sort du frigo quand vous partez et se mange le midi, dans une simple boîte — c'est « Une demi-journée ». Réservez « Toute la journée » aux repas qui restent à température ambiante du matin au soir."),
            footer: String(localized: "Aucun moyen de réchauffage coché = repas froid obligatoire à l'extérieur. Modifiable plus tard dans Réglages ▸ Équipement.")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Conservation", selection: storageBinding) {
                    ForEach(StorageOption.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(env.equipment.awayStorage.explanation)
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                ForEach(ReheatOption.allCases, id: \.self) { option in
                    Toggle(option.displayName, isOn: reheatBinding(option))
                }
            }
        }
    }

    private var storageBinding: Binding<StorageOption> {
        Binding(
            get: { env.equipment.awayStorage },
            set: { option in
                env.equipment = EquipmentProfile(homeCooking: env.equipment.homeCooking,
                                                  awayStorage: option,
                                                  awayReheat: env.equipment.awayReheat)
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
            })
    }

    // MARK: - Étape 6 : petit-déjeuner

    private var breakfastStep: some View {
        StepScaffold(
            icon: "sunrise",
            title: String(localized: "Planifier le petit-déjeuner ?"),
            explanation: String(localized: "Certains foyers veulent varier leurs petits-déjeuners comme le reste des repas ; d'autres mangent toujours la même chose et n'ont besoin d'aucun planning pour ça."),
            useCase: String(localized: "Cas d'usage : activez si vous voulez que l'app choisisse automatiquement parmi vos recettes de petit-déjeuner ; laissez désactivé si vous n'avez pas besoin d'un planning pour le matin."),
            footer: String(localized: "Vous choisirez précisément quelles recettes dans Réglages ▸ Petit-déjeuner.")
        ) {
            Toggle("Planifier mes petits-déjeuners", isOn: breakfastEnabledBinding)
        }
    }

    private var breakfastEnabledBinding: Binding<Bool> {
        Binding(
            get: { env.preferences.breakfast.mode != .none },
            set: { on in env.preferences.breakfast.mode = on ? .rotation : .none })
    }

    // MARK: - Étape 7 : budget hebdomadaire

    private var budgetStep: some View {
        StepScaffold(
            icon: "eurosign.circle",
            title: String(localized: "Suivre un budget de courses ?"),
            explanation: String(localized: "Fonction facultative : l'app estime le coût du panier de la semaine et privilégie les recettes moins chères si vous dépassez le plafond choisi."),
            useCase: String(localized: "Cas d'usage : utile pour garder un œil sur vos dépenses sans faire le calcul vous-même. Inutile si le budget n'est pas une contrainte pour vous — laissez désactivé."),
            footer: String(localized: "Modifiable plus tard dans Réglages ▸ Budget & courses.")
        ) {
            VStack(spacing: 4) {
                Toggle("Limiter le budget hebdomadaire", isOn: budgetEnabledBinding)
                if env.preferences.budgetEnabled {
                    Stepper(String(format: String(localized: "Plafond : %ld €"), limitEuros), value: limitBinding, in: 0...500, step: 5)
                }
            }
        }
    }

    private var budgetEnabledBinding: Binding<Bool> {
        Binding(
            get: { env.preferences.budgetEnabled },
            set: { on in
                env.preferences.budgetEnabled = on
                env.preferences.weights.budget = on ? 1 : 0
                if on && env.preferences.budgetLimit == nil {
                    env.preferences.budgetLimit = Money(40)
                }
            })
    }

    private var limitEuros: Int {
        NSDecimalNumber(decimal: env.preferences.budgetLimit?.amount ?? 0).intValue
    }

    private var limitBinding: Binding<Int> {
        Binding(
            get: { limitEuros },
            set: { env.preferences.budgetLimit = Money(Decimal($0)) })
    }
}

/// Gabarit commun à chaque étape : icône, titre, explication, cas d'usage,
/// contrôle(s), et pied de page rappelant que tout reste modifiable plus
/// tard depuis Réglages.
private struct StepScaffold<Content: View>: View {
    let icon: String
    let title: String
    let explanation: String
    let useCase: String
    let footer: String
    let content: Content

    init(icon: String, title: String, explanation: String, useCase: String, footer: String,
         @ViewBuilder content: () -> Content) {
        self.icon = icon
        self.title = title
        self.explanation = explanation
        self.useCase = useCase
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: icon).font(.system(size: 44)).foregroundStyle(Theme.accent)
                Text(title).font(.title3).bold().multilineTextAlignment(.center)
                Text(explanation)
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    .padding(.horizontal, 30)
                Text(useCase)
                    .font(.footnote).multilineTextAlignment(.center).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 30)

                content
                    .padding(16)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
                    .padding(.horizontal, 24)
                    .padding(.top, 6)

                Text(footer)
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .padding(.top, 4)
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }
}
