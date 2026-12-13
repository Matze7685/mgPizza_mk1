//
//  MenuSettingsView.swift
//  mgPizza_mk1
//

import SwiftData
import SwiftUI
import Translation

/// Untermenü „Pizzen & Mengen“: auswählbare Pizzen, Belag, Zusatzmengen und Einstellungen der Gästeseite (ändert sich selten)
struct MenuSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \MenuPizza.sortIndex) private var pizzas: [MenuPizza]
    @AppStorage(AppKeys.fbProject) private var project = GuestFirebaseDefaults.project
    @AppStorage(AppKeys.fbKey) private var apiKey = GuestFirebaseDefaults.apiKey
    @AppStorage(AppKeys.guestPageURL) private var pageURL = GuestFirebaseDefaults.pageURL
    @AppStorage(GuestPush.enabledKey) private var pushEnabled = false
    @AppStorage(GuestPush.statusKey) private var pushStatus = ""
    @State private var editingPizza: MenuPizza?
    @State private var isShowingToppingAmounts = false
    @State private var isShowingNewPizza = false

    private var planPizzas: [MenuPizza] { pizzas.filter { !$0.isGuestCustom } }

    var body: some View {
        List {
            Section {
                ForEach(planPizzas) { pizza in
                    MenuPizzaRow(pizza: pizza, number: nil, showsOrders: false) { editingPizza = pizza }
                }
                .onDelete { offsets in
                    let list = planPizzas
                    offsets.forEach { modelContext.delete(list[$0]) }
                }
                Button("Add pizza", systemImage: "plus") { isShowingNewPizza = true }
            } header: {
                Text("Available pizzas")
            } footer: {
                Text("Toggle the circle to make a pizza available. Tap a pizza to edit its toppings. For each event you can still untick single pizzas.")
            }

            Section {
                Button("Topping amounts for all pizzas", systemImage: "scalemass") { isShowingToppingAmounts = true }
                NavigationLink { ExtraDefaultsEditor() } label: {
                    Label("Extra amounts per pizza", systemImage: "plus.square.on.square")
                }
            } header: {
                Text("Amounts")
            } footer: {
                Text("Change e.g. the tomato sauce once and every pizza gets the new amount. Extra amounts: how much one pizza needs when a guest adds an ingredient.")
            }

            Section {
                NavigationLink { MenuEnglishEditor(pizzas: planPizzas.filter(\.isOnMenu)) } label: {
                    Label("English menu", systemImage: "globe")
                }
                Toggle("Push for guest orders", systemImage: "bell.badge", isOn: $pushEnabled)
                    .onChange(of: pushEnabled) { _, on in Task { on ? await GuestPush.enable() : await GuestPush.disable() } }
                if pushEnabled && !pushStatus.isEmpty {
                    Text(pushStatus).font(.caption).foregroundStyle(.secondary)
                }
                // Alles vorbelegt: normalerweise nichts zu tun. Nur für ein eigenes Firebase-Projekt oder eine andere Adresse.
                DisclosureGroup("Advanced (already set up)") {
                    TextField("Firebase project ID", text: $project).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Firebase API key", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Guest page address (https://…)", text: $pageURL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button("Reset to defaults", systemImage: "arrow.uturn.backward") {
                        project = GuestFirebaseDefaults.project
                        apiKey = GuestFirebaseDefaults.apiKey
                        pageURL = GuestFirebaseDefaults.pageURL
                    }
                }
            } header: {
                Text("Guest page")
            } footer: {
                Text("A notification on this iPhone when a guest orders, changes or deletes an order. Needs Pizza-Push on the Mac mini (hosting/mac-mini/pizza-push).")
            }
        }
        .navigationTitle("Pizzas & amounts")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingToppingAmounts) {
            ToppingAmountsEditor(pizzas: planPizzas)
        }
        .sheet(isPresented: $isShowingNewPizza) {
            NewPizzaSheet(pizzas: planPizzas, nextSortIndex: (pizzas.map(\.sortIndex).max() ?? 0) + 1)
        }
        .onAppear {
            MenuPizza.addGratedCheeseIfNeeded(into: modelContext)
            MenuPizza.mergeDuplicateToppings(into: modelContext)
        }
        .sheet(item: $editingPizza) { pizza in
            MenuPizzaEditor(pizza: pizza)
        }
    }
}

struct MenuPizzaRow: View {
    @Bindable var pizza: MenuPizza
    var number: Int?
    var showsOrders = true
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if !showsOrders {
                Button {
                    pizza.isOnMenu.toggle()
                } label: {
                    Image(systemName: pizza.isOnMenu ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(pizza.isOnMenu ? .green : .gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(pizza.name))
                .accessibilityValue(pizza.isOnMenu ? Text("Available") : Text("Not available"))
            }

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    Text((number.map { "\($0). " } ?? "") + pizza.name).font(.headline)
                    if !pizza.toppingsText.isEmpty {
                        Text(pizza.toppingsText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            if showsOrders {
                Stepper("\(pizza.orderCount)", value: $pizza.orderCount, in: 0...99)
                    .fixedSize()
                    .monospacedDigit()
            }
        }
        .opacity(pizza.isOnMenu || showsOrders ? 1 : 0.5)
    }
}

/// Belagmengen für alle Pizzen auf einmal: Jede Zutat steht einmal da, eine Änderung gilt für jede Pizza mit dieser Zutat.
struct ToppingAmountsEditor: View {
    @Environment(\.dismiss) private var dismiss
    var pizzas: [MenuPizza]

    private struct ToppingGroup: Identifiable {
        var id: String { key }
        var key: String
        var name: String
        var unit: String
        var count: Int
    }

    private static func key(_ topping: Topping) -> String {
        "\(MenuPizza.ingredientKey(topping.name))|\(topping.unit)"
    }

    private var groups: [ToppingGroup] {
        var result: [ToppingGroup] = []
        for topping in pizzas.flatMap(\.toppings) where !topping.name.trimmingCharacters(in: .whitespaces).isEmpty {
            let key = Self.key(topping)
            if let index = result.firstIndex(where: { $0.key == key }) {
                result[index].count += 1
            } else {
                result.append(ToppingGroup(key: key, name: topping.name, unit: topping.unit, count: 1))
            }
        }
        return result
    }

    private func amounts(of key: String) -> [Double] {
        pizzas.flatMap(\.toppings).filter { Self.key($0) == key }.map(\.amount)
    }

    /// Häufigste Menge anzeigen; beim Ändern bekommen alle Pizzen mit dieser Zutat die neue Menge
    private func binding(for key: String) -> Binding<Double> {
        Binding {
            let values = amounts(of: key)
            let counts = Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
            return counts.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }?.key ?? 0
        } set: { newValue in
            for pizza in pizzas {
                var toppings = pizza.toppings
                var changed = false
                for index in toppings.indices where Self.key(toppings[index]) == key && toppings[index].amount != newValue {
                    toppings[index].amount = newValue
                    changed = true
                }
                if changed { pizza.toppings = toppings }
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(groups) { group in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(group.name)
                                if Set(amounts(of: group.key)).count > 1 {
                                    Text("On \(group.count) pizzas, amounts differ")
                                        .font(.caption).foregroundStyle(.orange)
                                } else {
                                    Text("On \(group.count) pizzas")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            AmountField(value: binding(for: group.key))
                            Text(LocalizedStringKey(group.unit)).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Amount per pizza. A change applies to every pizza with this topping; you can still change single pizzas afterwards.")
                }
            }
            .navigationTitle("Topping amounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Neue Pizza: alle bisherigen Zutaten zum Ankreuzen mit Menge, optional eine andere Pizza als Vorlage
struct NewPizzaSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    var pizzas: [MenuPizza]
    var nextSortIndex: Int

    private struct Choice: Identifiable {
        var id = UUID()
        var key: String
        var name: String
        var unit: String
        var amount: Double
        var selected = false
        /// Selbst hinzugefügte Zutat (Name und Einheit frei wählbar)
        var isCustom: Bool { key.hasPrefix("custom-") }
    }

    @State private var name = ""
    @State private var template: PersistentIdentifier?
    @State private var choices: [Choice] = []
    @State private var didLoad = false

    /// Gleiche Zutat in anderer Schreibweise („Mozzarella“ ↔ „Mozzarella (fior di latte)“) nur einmal anbieten
    private static func key(_ name: String, _ unit: String) -> String {
        "\(MenuPizza.ingredientKey(name))|\(unit)"
    }

    /// Jede bisher verwendete Zutat einmal, mit der häufigsten Menge
    private func loadChoices() {
        var amounts: [String: [Double]] = [:]
        var result: [Choice] = []
        for topping in pizzas.flatMap(\.toppings) where !topping.name.trimmingCharacters(in: .whitespaces).isEmpty {
            let key = Self.key(topping.name, topping.unit)
            if amounts[key] == nil {
                result.append(Choice(key: key, name: topping.name, unit: topping.unit, amount: topping.amount))
            }
            amounts[key, default: []].append(topping.amount)
        }
        for index in result.indices {
            let counts = Dictionary((amounts[result[index].key] ?? []).map { ($0, 1) }, uniquingKeysWith: +)
            if let common = counts.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value })?.key {
                result[index].amount = common
            }
        }
        // Reibekäse gehört auf jede Pizza: vorhandenen Eintrag (egal wie er heißt) vorauswählen, nur wenn keiner da ist neu anbieten
        if let index = result.firstIndex(where: { MenuPizza.isGratedCheese($0.name) }) {
            result[index].selected = true
        } else {
            let cheese = MenuPizza.gratedCheese
            result.append(Choice(key: Self.key(cheese.name, cheese.unit), name: cheese.name, unit: cheese.unit,
                                 amount: cheese.amount, selected: true))
        }
        // Reibekäse und Mozzarella ganz oben, der Rest alphabetisch
        choices = result.sorted { a, b in
            let rankA = Self.rank(a.name), rankB = Self.rank(b.name)
            if rankA != rankB { return rankA < rankB }
            return Self.displayName(a.name).localizedStandardCompare(Self.displayName(b.name)) == .orderedAscending
        }
    }

    private static func rank(_ name: String) -> Int {
        if MenuPizza.isGratedCheese(name) { return 0 }
        if displayName(name).lowercased().contains("mozzarella") { return 1 }
        return 2
    }

    /// Angezeigter Name (Belag-Namen sind teils englische Schlüssel, z. B. „Cooked ham“ → „Schinken“)
    private static func displayName(_ name: String) -> String {
        Bundle.main.localizedString(forKey: name, value: nil, table: nil)
    }

    /// Belag der Vorlage übernehmen: genau diese Zutaten mit ihren Mengen anhaken (Liste bleibt alphabetisch)
    private func apply(template id: PersistentIdentifier?) {
        guard let pizza = pizzas.first(where: { $0.persistentModelID == id }) else { return }
        for index in choices.indices { choices[index].selected = false }
        for topping in pizza.toppings where !topping.name.trimmingCharacters(in: .whitespaces).isEmpty {
            let key = Self.key(topping.name, topping.unit)
            if let index = choices.firstIndex(where: { $0.key == key }) {
                choices[index].amount = topping.amount
                choices[index].selected = true
            }
        }
    }

    private var selectedCount: Int { choices.filter(\.selected).count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Picker("Template", selection: $template) {
                        Text("None").tag(PersistentIdentifier?.none)
                        ForEach(pizzas) { pizza in
                            Text(pizza.name).tag(Optional(pizza.persistentModelID))
                        }
                    }
                } footer: {
                    Text("With a template, its toppings and amounts are ticked. You can change everything.")
                }

                Section {
                    ForEach($choices) { $choice in
                        HStack {
                            Button {
                                choice.selected.toggle()
                            } label: {
                                Image(systemName: choice.selected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(choice.selected ? .green : .gray)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(choice.name))
                            .accessibilityAddTraits(choice.selected ? .isSelected : [])
                            if choice.isCustom {
                                TextField("Topping", text: $choice.name)
                            } else {
                                Text(LocalizedStringKey(choice.name))
                                    .foregroundStyle(choice.selected ? .primary : .secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                    .onTapGesture { choice.selected.toggle() }
                            }
                            AmountField(value: $choice.amount)
                            if choice.isCustom {
                                Picker("Unit", selection: $choice.unit) {
                                    ForEach(["g", "ml", "pcs", "tsp"], id: \.self) { unit in
                                        Text(LocalizedStringKey(unit)).tag(unit)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                            } else {
                                Text(LocalizedStringKey(choice.unit)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button("Other topping", systemImage: "plus") {
                        choices.append(Choice(key: "custom-\(UUID().uuidString)", name: "", unit: "g", amount: 50, selected: true))
                    }
                } header: {
                    Text("Toppings per pizza")
                } footer: {
                    Text("All toppings of your pizzas. Tick what goes on this pizza and adjust the amount.")
                }
            }
            .navigationTitle("New pizza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !didLoad else { return }
                didLoad = true
                loadChoices()
            }
            .onChange(of: template) { _, id in apply(template: id) }
        }
    }

    private func create() {
        let toppings = choices
            .filter { $0.selected && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { Topping(name: $0.name.trimmingCharacters(in: .whitespaces), amount: $0.amount, unit: $0.unit) }
        let source = pizzas.first { $0.persistentModelID == template }
        let pizza = MenuPizza(name: name.trimmingCharacters(in: .whitespaces), toppings: toppings,
                              sortIndex: nextSortIndex, isDetroit: source?.isDetroit ?? false)
        modelContext.insert(pizza)
        try? modelContext.save()
        dismiss()
    }
}

struct MenuPizzaEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var pizza: MenuPizza

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $pizza.name)
                    TextField("Short description (optional)", text: $pizza.info)
                    Toggle("Detroit (pan)", isOn: $pizza.isDetroit)
                }
                Section {
                    ForEach($pizza.toppings) { $topping in
                        HStack {
                            TextField("Topping", text: $topping.name)
                            AmountField(value: $topping.amount)
                            Picker("Unit", selection: $topping.unit) {
                                ForEach(["g", "ml", "pcs", "tsp"], id: \.self) { unit in
                                    Text(LocalizedStringKey(unit)).tag(unit)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                    .onDelete { pizza.toppings.remove(atOffsets: $0) }
                    .onMove { pizza.toppings.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add topping", systemImage: "plus") {
                        pizza.toppings.append(Topping(name: "", amount: 50))
                    }
                } header: {
                    Text("Toppings per pizza")
                }
            }
            .navigationTitle(pizza.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Speisekarte auf Englisch

/// Englische Texte für die Speisekarte (Gästeseite, Text und PDF). Gespeichert wird nur, was Mathias selbst
/// eingetragen hat; alles andere kommt aus der eingebauten Zutatenliste, den App-Übersetzungen oder – falls die
/// Sprachen auf dem iPhone geladen sind – aus Apples Übersetzung auf dem Gerät. Bestellungen bleiben deutsch.
enum MenuEnglish {
    private static let key = "menuEnglish_v1"

    /// Von Hand eingetragene Übersetzungen: deutscher Text (klein geschrieben) -> Englisch
    static var overrides: [String: String] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
            return dict
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    /// Zuletzt mit dem Anlass veröffentlichte englische Texte (um sie bei Änderungen nachzureichen)
    static func published(for eventID: String) -> [String: String]? {
        guard let data = UserDefaults.standard.data(forKey: "menuEnglishPublished_" + eventID) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    static func setPublished(_ english: [String: String], for eventID: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(english), forKey: "menuEnglishPublished_" + eventID)
    }

    static func setOverride(_ english: String, for german: String) {
        var dict = overrides
        let value = english.trimmingCharacters(in: .whitespacesAndNewlines)
        dict[normalized(german)] = value.isEmpty ? nil : value
        overrides = dict
    }

    private static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Häufige Zutaten und Beschreibungen (die Zusatzzutaten der App sind deutsch eingetragen).
    /// Dieselbe Liste steht auch in der Gästeseite (docs/index.html, GLOSSARY) – bei Änderungen beide pflegen.
    private static let glossary: [String: String] = [
        "tomatensauce": "Tomato sauce", "tomatensoße": "Tomato sauce", "tomatensosse": "Tomato sauce",
        "pizzasauce": "Pizza sauce", "pizzasoße": "Pizza sauce", "sauce": "Sauce", "soße": "Sauce",
        "mozzarella": "Mozzarella", "büffelmozzarella": "Buffalo mozzarella", "fior di latte": "Fior di latte",
        "reibekäse": "Grated cheese", "pizza-reibekäse": "Grated pizza cheese", "pizzakäse": "Pizza cheese",
        "käse": "Cheese", "bergkäse": "Mountain cheese", "ziegenkäse": "Goat cheese", "schafskäse": "Sheep's cheese",
        "frischkäse": "Cream cheese", "emmentaler": "Emmental", "gouda": "Gouda", "cheddar": "Cheddar",
        "pecorino": "Pecorino", "scamorza": "Scamorza", "provolone": "Provolone", "stracciatella": "Stracciatella",
        "ananas": "Pineapple", "champignons": "Mushrooms", "pilze": "Mushrooms", "steinpilze": "Porcini",
        "oliven": "Olives", "schwarze oliven": "Black olives", "grüne oliven": "Green olives", "mais": "Sweetcorn",
        "paprika": "Bell pepper", "speck": "Bacon", "bauchspeck": "Pork belly", "zwiebel": "Onion",
        "zwiebeln": "Onions", "rote zwiebel": "Red onion", "rote zwiebeln": "Red onions",
        "röstzwiebeln": "Crispy onions", "frühlingszwiebeln": "Spring onions", "rucola": "Rocket", "salami": "Salami",
        "scharfe salami": "Spicy salami", "schinken": "Ham", "kochschinken": "Cooked ham", "rohschinken": "Cured ham",
        "parmaschinken": "Parma ham", "prosciutto": "Prosciutto", "prosciutto cotto": "Prosciutto cotto",
        "prosciutto crudo": "Prosciutto crudo", "thunfisch": "Tuna", "knoblauch": "Garlic",
        "knoblauchöl": "Garlic oil", "parmesan": "Parmesan", "gorgonzola": "Gorgonzola", "basilikum": "Basil",
        "frisches basilikum": "Fresh basil", "artischocken": "Artichokes", "artischockenherzen": "Artichoke hearts",
        "peperoni": "Chilli peppers", "pfefferoni": "Chilli peppers", "peperoncini": "Peperoncini",
        "dönerfleisch": "Doner meat", "tomaten": "Tomatoes", "tomate": "Tomato", "kirschtomaten": "Cherry tomatoes",
        "cocktailtomaten": "Cherry tomatoes", "getrocknete tomaten": "Sun-dried tomatoes", "ei": "Egg",
        "eier": "Eggs", "spiegelei": "Fried egg", "chili": "Chilli", "chiliflocken": "Chilli flakes",
        "chiliöl": "Chilli oil", "olivenöl": "Olive oil", "öl": "Oil", "oregano": "Oregano", "thymian": "Thyme",
        "rosmarin": "Rosemary", "petersilie": "Parsley", "pfeffer": "Pepper", "salz": "Salt", "meersalz": "Sea salt",
        "spinat": "Spinach", "babyspinat": "Baby spinach", "sardellen": "Anchovies", "kapern": "Capers",
        "zucchini": "Courgette", "aubergine": "Aubergine", "auberginen": "Aubergines", "brokkoli": "Broccoli",
        "hähnchen": "Chicken", "hühnchen": "Chicken", "hähnchenbrust": "Chicken breast", "jalapeños": "Jalapeños",
        "jalapenos": "Jalapeños", "feta": "Feta", "ricotta": "Ricotta", "burrata": "Burrata", "honig": "Honey",
        "trüffel": "Truffle", "trüffelöl": "Truffle oil", "trüffelcreme": "Truffle cream", "pesto": "Pesto",
        "basilikumpesto": "Basil pesto", "walnüsse": "Walnuts", "pinienkerne": "Pine nuts", "birne": "Pear",
        "birnen": "Pears", "feigen": "Figs", "rinderhack": "Minced beef", "hackfleisch": "Minced meat",
        "wurst": "Sausage", "salsiccia": "Salsiccia", "nduja": "Nduja", "'nduja": "'Nduja",
        "mortadella": "Mortadella", "pistazien": "Pistachios", "pistaziencreme": "Pistachio cream",
        "kartoffeln": "Potatoes", "kartoffel": "Potato", "lauch": "Leek", "garnelen": "Prawns", "shrimps": "Shrimps",
        "meeresfrüchte": "Seafood", "lachs": "Salmon", "räucherlachs": "Smoked salmon", "muscheln": "Mussels",
        "crème fraîche": "Crème fraîche", "creme fraiche": "Crème fraîche", "sauerrahm": "Sour cream",
        "schmand": "Sour cream", "zitrone": "Lemon", "zitronenschale": "Lemon zest", "balsamico": "Balsamic",
        "balsamicocreme": "Balsamic glaze", "bbq-sauce": "BBQ sauce", "barbecuesauce": "BBQ sauce",
        "pfirsich": "Peach", "eigene pizza": "Your own pizza", "scharf": "Spicy", "ohne käse": "Without cheese",
        "ohne tomate": "Without tomato", "der klassiker": "The classic", "klassiker": "Classic",
        "vegetarisch": "Vegetarian", "vegan": "Vegan", "pizzaabend": "Pizza night", "speisekarte": "Menu",
    ]

    /// Einzelwörter für zusammengesetzte Zutaten („frischer Basilikum“, „Rote Zwiebeln und Speck“), wie WORDS in docs/index.html
    private static let words: [String: String] = [
        "frisch": "fresh", "frische": "fresh", "frischer": "fresh", "frisches": "fresh", "frischen": "fresh",
        "rot": "red", "rote": "red", "roter": "red", "rotes": "red", "roten": "red", "grün": "green",
        "grüne": "green", "grüner": "green", "grünes": "green", "grünen": "green", "gelbe": "yellow",
        "gelber": "yellow", "schwarze": "black", "schwarzer": "black", "scharf": "spicy", "scharfe": "spicy",
        "scharfer": "spicy", "scharfes": "spicy", "scharfen": "spicy", "mild": "mild", "milde": "mild",
        "milder": "mild", "würzig": "spicy", "würzige": "spicy", "getrocknet": "dried", "getrocknete": "dried",
        "getrockneter": "dried", "geräuchert": "smoked", "geräucherte": "smoked", "geräucherter": "smoked",
        "gegrillt": "grilled", "gegrillte": "grilled", "gegrillter": "grilled", "geröstet": "roasted",
        "geröstete": "roasted", "gerösteter": "roasted", "gebraten": "fried", "gebratene": "fried",
        "karamellisiert": "caramelised", "karamellisierte": "caramelised", "eingelegt": "pickled",
        "eingelegte": "pickled", "gehobelt": "shaved", "gehobelter": "shaved", "gerieben": "grated",
        "geriebener": "grated", "italienisch": "Italian", "italienische": "Italian", "italienischer": "Italian",
        "hausgemacht": "homemade", "hausgemachte": "homemade", "hausgemachter": "homemade", "weiß": "white",
        "weiße": "white", "weißer": "white", "dünn": "thin", "dünne": "thin", "klein": "small", "kleine": "small",
        "halbe": "half", "extra": "extra", "viel": "lots of", "wenig": "a little", "und": "and", "mit": "with",
        "ohne": "without", "oder": "or", "auf": "on", "vom": "from the", "aus": "from", "nach": "after", "dem": "the",
        "der": "the", "die": "the", "das": "the", "art": "style",
    ]

    /// Deutsche Übersetzungen der App rückwärts: „Kochschinken“ -> „Cooked ham“ (Belag der Startpizzen)
    private static let fromCatalog: [String: String] = {
        guard let url = Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "de"),
              let table = NSDictionary(contentsOf: url) as? [String: String] else { return [:] }
        var out: [String: String] = [:]
        for (english, german) in table where !english.contains("%") && english.count < 60 {
            out[normalized(german)] = english
        }
        return out
    }()

    /// Englisch ohne Netz und ohne Übersetzungsdienst; nil = unbekannt
    static func known(_ german: String) -> String? {
        let key = normalized(german)
        guard !key.isEmpty else { return nil }
        if let own = overrides[key] { return own }
        if let word = glossary[key] { return word }
        if let app = fromCatalog[key] { return app }
        // Klammerzusatz („Mozzarella (Fior di Latte)“): Wort davor übersetzen, Zusatz behalten
        if let open = german.firstIndex(of: "("), open > german.startIndex {
            let head = String(german[..<open])
            if let word = glossary[normalized(head)] ?? fromCatalog[normalized(head)] ?? wordByWord(head) {
                return word + " " + german[open...]
            }
        }
        return wordByWord(german)
    }

    /// Wort für Wort übersetzen, nur wenn jedes Wort bekannt ist; sonst nil
    private static func wordByWord(_ german: String) -> String? {
        let parts = normalized(german).split(whereSeparator: \.isWhitespace).map(String.init)
        guard parts.count >= 2 else { return nil }
        var out: [String] = []
        for part in parts {
            var bare = part
            var tail = ""
            while let last = bare.last, last == "," || last == ";" { tail = String(last) + tail; bare.removeLast() }
            guard let word = glossary[bare].map({ $0.lowercased() }) ?? words[bare] else { return nil }
            out.append(word + tail)
        }
        let english = out.joined(separator: " ")
        let trimmed = german.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first, first.isUppercase else { return english }
        return english.prefix(1).uppercased() + english.dropFirst()
    }

    /// Übersetzung auf dem Gerät (Apple Translation), nur wenn Deutsch und Englisch schon geladen sind.
    /// Ohne geladene Sprachen bleibt der Text deutsch – die Gästeseite zeigt ihn dann einfach so.
    static func machineTranslate(_ texts: [String]) async -> [String: String] {
        guard !texts.isEmpty else { return [:] }
        let session = TranslationSession(installedSource: Locale.Language(identifier: "de"),
                                         target: Locale.Language(identifier: "en"))
        let requests = texts.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: "\($0)") }
        guard let responses = try? await session.translations(from: requests) else { return [:] }
        var out: [String: String] = [:]
        for response in responses {
            guard let id = response.clientIdentifier, let index = Int(id), texts.indices.contains(index) else { continue }
            let english = response.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !english.isEmpty { out[texts[index]] = english }
        }
        return out
    }

    /// Alle Texte der Karte, die eine englische Fassung brauchen (Pizza, Beschreibung, Belag, Zusatzzutaten)
    static func menuTexts(of pizzas: [MenuPizza]) -> [String] {
        var seen = Set<String>(), out: [String] = []
        func add(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, seen.insert(normalized(trimmed)).inserted { out.append(trimmed) }
        }
        for pizza in pizzas {
            add(pizza.name); add(pizza.info); pizza.toppings.forEach { add($0.name) }
        }
        ExtraDefaults.all.forEach { add($0.name) }
        MenuPizza.alwaysOfferedExtras.forEach(add)
        add("Eigene Pizza")
        return out
    }

    /// Wörterbuch Deutsch -> Englisch für die Gästeseite (nur Einträge, die sich wirklich unterscheiden).
    /// Pizzanamen ohne eigene Übersetzung bleiben, wie sie sind (meist italienisch).
    static func dictionary(for pizzas: [MenuPizza], extra: [String] = []) async -> [String: String] {
        let names = Set(pizzas.map { normalized($0.name) })
        var out: [String: String] = [:]
        var unknown: [String] = []
        // Jede Schreibweise einzeln (die Gästeseite sucht den Text so, wie er auf der Karte steht)
        var texts: [String] = []
        var seen = Set<String>()
        func add(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, seen.insert(trimmed).inserted { texts.append(trimmed) }
        }
        for pizza in pizzas { add(pizza.name); add(pizza.info); pizza.toppings.forEach { add($0.name) } }
        (menuTexts(of: pizzas) + extra).forEach(add)
        for text in texts {
            if let word = known(text) { out[text] = word }
            else if !names.contains(normalized(text)) { unknown.append(text) }
        }
        let translated = await machineTranslate(unknown)
        for (text, english) in translated { out[text] = english }
        return out.filter { $0.key != $0.value }
    }
}

/// Einstellungen › Pizzen & Mengen › „Speisekarte auf Englisch“: alle Texte der Karte mit englischer Fassung
struct MenuEnglishEditor: View {
    var pizzas: [MenuPizza]
    @State private var texts: [String] = []
    @State private var own: [String: String] = [:]
    @State private var suggested: [String: String] = [:]

    var body: some View {
        List {
            Section {
                ForEach(texts, id: \.self) { german in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(german).font(.caption).foregroundStyle(.secondary)
                        TextField(suggested[german] ?? german, text: Binding {
                            own[german] ?? ""
                        } set: { value in
                            own[german] = value
                            MenuEnglish.setOverride(value, for: german)
                        })
                        .autocorrectionDisabled()
                    }
                }
            } footer: {
                Text("Grey suggestions are used automatically. Type only where you want a different English text. Guests switch between Deutsch and English at the top of the guest page; orders always arrive in German.")
            }
        }
        .navigationTitle("English menu")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            texts = MenuEnglish.menuTexts(of: pizzas)
            let stored = MenuEnglish.overrides
            own = Dictionary(uniqueKeysWithValues: texts.compactMap { text in
                stored[text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()].map { (text, $0) }
            })
            // Grau: was ohne eigenen Eintrag auf der Gästeseite steht
            suggested = await MenuEnglish.dictionary(for: pizzas)
        }
    }
}
