//
//  ShoppingListView.swift
//  mgPizza_mk1
//

import SwiftData
import SwiftUI

struct ShoppingListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ShoppingItem.createdAt) private var items: [ShoppingItem]
    @State private var newName = ""
    @State private var newAmount = ""
    /// Kategorie für den nächsten Artikel; nil = automatisch erkennen
    @State private var newAisle: ShoppingAisle?
    /// Ansicht: nach Supermarkt-Bereich (gleiche Zutaten zusammengefasst) oder nach Rezept/Anlass
    @AppStorage("shoppingByAisle") private var byAisle = true

    /// Gleiche Zutaten aus allen Quellen in einer Zeile, nach Bereich im Supermarkt sortiert
    private var aisles: [(aisle: ShoppingAisle, rows: [ShoppingMerge.Row])] {
        let rows = ShoppingMerge.rows(items)
        return ShoppingAisle.allCases.compactMap { aisle in
            let list = rows.filter { $0.aisle == aisle }
            return list.isEmpty ? nil : (aisle, list)
        }
    }

    private var groups: [(source: String, items: [ShoppingItem])] {
        var order: [String] = []
        var map: [String: [ShoppingItem]] = [:]
        for item in items {
            if map[item.source] == nil { order.append(item.source) }
            map[item.source, default: []].append(item)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Item", text: $newName)
                    TextField("Amount", text: $newAmount)
                        .frame(width: 90)
                    Button("Add", systemImage: "plus.circle.fill") {
                        addItem()
                    }
                    .labelStyle(.iconOnly)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Picker("Category", selection: $newAisle) {
                    Label(autoAisleTitle, systemImage: "wand.and.stars").tag(ShoppingAisle?.none)
                    ForEach(ShoppingAisle.allCases, id: \.self) { aisle in
                        Label(aisle.title, systemImage: aisle.symbol).tag(Optional(aisle))
                    }
                }
                .pickerStyle(.menu)
            }
            if items.isEmpty {
                ContentUnavailableView("Nothing to buy", systemImage: "cart",
                                       description: Text("Add items here or from a dough / sauce recipe."))
            } else {
                Picker("View", selection: $byAisle) {
                    Text("By aisle").tag(true)
                    Text("By recipe").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            }
            if byAisle {
                aisleSections
            } else {
                sourceSections
            }
            if items.contains(where: { !$0.isDone }) {
                // Für Erinnerungen, Nachrichten oder WhatsApp: offene Einträge als Text
                ShareLink(item: byAisle ? aisleShareText : shareText, subject: Text("Shopping list")) {
                    Label("Share list", systemImage: "square.and.arrow.up")
                }
            }
            if items.contains(where: \.isDone) {
                Button("Remove checked items", systemImage: "trash", role: .destructive) {
                    items.filter(\.isDone).forEach { modelContext.delete($0) }
                }
            }
        }
    }

    /// Supermarkt-Ansicht: eine Zeile pro Zutat, Menge zusammengezählt, darunter woher sie kommt
    @ViewBuilder
    private var aisleSections: some View {
        ForEach(aisles, id: \.aisle) { group in
            Section {
                ForEach(group.rows) { row in
                    Button {
                        let done = !row.isDone
                        row.items.forEach { $0.isDone = done }
                    } label: {
                        HStack {
                            Image(systemName: row.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(row.isDone ? .green : .gray)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(LocalizedStringKey(row.name)).strikethrough(row.isDone)
                                if row.sources.count > 1 || row.items.count > 1 {
                                    Text(row.sources.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(row.amount).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .contextMenu {
                        // falsch einsortiert? Bereich von Hand ändern (gilt für alle zusammengefassten Einträge)
                        Menu("Change category", systemImage: "arrow.left.arrow.right") {
                            ForEach(ShoppingAisle.allCases, id: \.self) { aisle in
                                Button(aisle.title, systemImage: aisle.symbol) {
                                    row.items.forEach { $0.manualAisle = aisle }
                                }
                                .disabled(aisle == row.aisle)
                            }
                            Divider()
                            Button("Automatic", systemImage: "wand.and.stars") {
                                row.items.forEach { $0.manualAisle = nil }
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    offsets.forEach { group.rows[$0].items.forEach { modelContext.delete($0) } }
                }
            } header: {
                Label(group.aisle.title, systemImage: group.aisle.symbol)
            }
        }
    }

    /// Nach Quelle: ein Ordner pro Abend/Event bzw. Rezept, in der Reihenfolge des Eintragens
    @ViewBuilder
    private var sourceSections: some View {
            ForEach(groups, id: \.source) { group in
                Section {
                    ForEach(group.items) { item in
                        Button {
                            item.isDone.toggle()
                        } label: {
                            HStack {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isDone ? .green : .gray)
                                Text(LocalizedStringKey(item.name))
                                    .strikethrough(item.isDone)
                                Spacer()
                                Text(item.amount).foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    .onDelete { offsets in
                        offsets.forEach { modelContext.delete(group.items[$0]) }
                    }
                } header: {
                    HStack {
                        Label(group.source.isEmpty ? String(localized: "Other") : group.source, systemImage: "folder")
                        Spacer()
                        Text("\(group.items.filter(\.isDone).count)/\(group.items.count)")
                    }
                }
            }
    }

    /// Offene Einträge nach Bereich, z. B. „Kühlregal:\n• Mozzarella – 750 g“
    private var aisleShareText: String {
        aisles.compactMap { group -> String? in
            let open = group.rows.filter { !$0.isDone }
            guard !open.isEmpty else { return nil }
            let lines = open.map { row in
                let name = NSLocalizedString(row.name, comment: "")
                return row.amount.isEmpty ? "• \(name)" : "• \(name) – \(row.amount)"
            }
            return ([group.aisle.title + ":"] + lines).joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    /// Noch nicht abgehakte Einträge als Text, z. B. „Salami-Abend:\n• Mozzarella – 500 g“
    private var shareText: String {
        groups.compactMap { group -> String? in
            let open = group.items.filter { !$0.isDone }
            guard !open.isEmpty else { return nil }
            let header = group.source.isEmpty ? String(localized: "Other") : group.source
            let lines = open.map { item in
                let name = NSLocalizedString(item.name, comment: "")   // z. B. „Flour“ → „Mehl“
                return item.amount.isEmpty ? "• \(name)" : "• \(name) – \(item.amount)"
            }
            return ([header + ":"] + lines).joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    /// „Automatisch (Kühlregal & Käse)“ – zeigt beim Tippen, wohin der Artikel ohne Auswahl käme
    private var autoAisleTitle: String {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return String(localized: "Automatic") }
        return String(localized: "Automatic (\(ShoppingAisle.of(name).title))")
    }

    private func addItem() {
        modelContext.insert(ShoppingItem(name: newName.trimmingCharacters(in: .whitespaces), amount: newAmount, aisle: newAisle))
        newName = ""
        newAmount = ""
        newAisle = nil
    }
}

/// Auswahl, welche Zutaten (und welche Mengen) auf die Einkaufsliste kommen.
struct ShoppingPickerSheet: View {
    struct Entry: Identifiable {
        let id = UUID()
        var name: String
        var amount: String
        var isSelected = false
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [Entry]
    let source: String

    init(items: [(String, String)], source: String) {
        _entries = State(initialValue: items.map { Entry(name: $0.0, amount: $0.1) })
        self.source = source
    }

    var body: some View {
        NavigationStack {
            List {
                Section(footer: Text("Select what you need to buy. You can change the amount, e.g. to a package size.")) {
                    ForEach($entries) { $entry in
                        HStack {
                            Button {
                                entry.isSelected.toggle()
                            } label: {
                                Image(systemName: entry.isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(entry.isSelected ? .green : .gray)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(LocalizedStringKey(entry.name)))
                            .accessibilityAddTraits(entry.isSelected ? .isSelected : [])
                            Text(LocalizedStringKey(entry.name))
                            Spacer()
                            TextField("Amount", text: $entry.amount)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Add to shopping list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") {
                        let selected = entries.filter(\.isSelected).map { ($0.name, $0.amount) }
                        ShoppingItem.add(selected, source: source, to: modelContext)
                        dismiss()
                    }
                    .disabled(!entries.contains(where: \.isSelected))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    ShoppingListView()
}

// MARK: - Zusammenfassen und Supermarkt-Bereiche

/// Bereiche im Supermarkt, in der Reihenfolge eines typischen Einkaufs
enum ShoppingAisle: Int, CaseIterable {
    case produce, fridge, meat, cans, dry, other

    var title: String {
        switch self {
        case .produce: String(localized: "Fruit & vegetables")
        case .fridge: String(localized: "Dairy & cheese")
        case .meat: String(localized: "Meat, sausage & fish")
        case .cans: String(localized: "Cans & jars")
        case .dry: String(localized: "Baking & dry goods")
        case .other: String(localized: "Other")
        }
    }

    var symbol: String {
        switch self {
        case .produce: "carrot"
        case .fridge: "refrigerator"
        case .meat: "fish"
        case .cans: "takeoutbag.and.cup.and.straw"
        case .dry: "bag"
        case .other: "cart"
        }
    }

    /// Stichwörter (deutsch und englisch, klein geschrieben); das erste passende gewinnt
    private static let keywords: [(ShoppingAisle, [String])] = [
        (.dry, ["olivenöl", "olive oil", "sonnenblumenöl"]),
        (.cans, ["dose", "passata", "pelati", "san marzano", "tomatensauce", "tomato sauce", "tomatenmark", "oliven", "olive ", "artischock",
                 "kapern", "mais", "corn", "thunfisch", "tuna", "sardell", "anchov", "peperoni", "jalape", "glas"]),
        (.fridge, ["mozzarella", "käse", "kaese", "cheese", "parmesan", "gorgonzola", "ricotta", "burrata", "feta", "mascarpone",
                   "butter", "sahne", "cream", "milch", "milk", "frischhefe", "frische hefe", "fresh yeast", "ei", "egg"]),
        (.meat, ["salami", "schinken", "ham", "speck", "bacon", "prosciutto", "wurst", "sausage", "nduja", "döner", "doener",
                 "hähnchen", "chicken", "hack", "fleisch", "meat", "fisch", "fish", "garnele", "shrimp"]),
        (.produce, ["zwiebel", "onion", "knoblauch", "garlic", "paprika", "pepper", "pilz", "champignon", "mushroom", "rucola", "rocket",
                    "basilikum", "basil", "tomate", "tomato", "spinat", "spinach", "zucchini", "aubergine", "ananas", "pineapple",
                    "chili", "oregano frisch", "petersilie", "parsley", "zitrone", "lemon", "kartoffel", "potato"]),
        (.dry, ["mehl", "flour", "salz", "salt", "hefe", "yeast", "zucker", "sugar", "öl", "oel", "oil", "oregano", "grieß", "semolina",
                "gewürz", "pfeffer"]),
    ]

    static func of(_ name: String) -> ShoppingAisle {
        let text = " " + NSLocalizedString(name, comment: "").lowercased() + " "
        let words = Set(text.split(whereSeparator: { !$0.isLetter }).map(String.init))
        for (aisle, keys) in keywords {
            for key in keys {
                let trimmed = key.trimmingCharacters(in: .whitespaces)
                // kurze Wörter („ei“, „öl“) nur als ganzes Wort, sonst passt „Ei“ in „Weizen“
                if trimmed.count <= 3 ? words.contains(trimmed) : text.contains(key) { return aisle }
            }
        }
        return .other
    }
}

/// Fasst gleiche Zutaten aus verschiedenen Rezepten/Anlässen zusammen und zählt die Mengen zusammen
enum ShoppingMerge {
    struct Row: Identifiable {
        var id: String { key }
        var key: String
        var name: String
        var items: [ShoppingItem]
        var aisle: ShoppingAisle
        var amount: String
        var sources: [String]
        var isDone: Bool { items.allSatisfy(\.isDone) }
    }

    static func rows(_ items: [ShoppingItem]) -> [Row] {
        var order: [String] = []
        var map: [String: [ShoppingItem]] = [:]
        for item in items {
            let key = NSLocalizedString(item.name, comment: "").trimmingCharacters(in: .whitespaces).lowercased()
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let list = map[key], let first = list.first else { return nil }
            var sources: [String] = []
            for item in list where !sources.contains(item.source) { sources.append(item.source) }
            return Row(key: key, name: first.name, items: list, aisle: list.lazy.compactMap(\.manualAisle).first ?? ShoppingAisle.of(first.name),
                       amount: total(list.map(\.amount)), sources: sources.map { $0.isEmpty ? String(localized: "Other") : $0 })
        }
        .sorted { NSLocalizedString($0.name, comment: "").localizedCaseInsensitiveCompare(NSLocalizedString($1.name, comment: "")) == .orderedAscending }
    }

    /// „540 g“ + „30 g“ → „570 g“; kg und g werden zusammengezählt; Unpassendes bleibt mit „+“ daneben stehen
    static func total(_ amounts: [String]) -> String {
        var sums: [String: Double] = [:]
        var unitOrder: [String] = []
        var rest: [String] = []
        for raw in amounts {
            let text = raw.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            guard let parsed = parse(text) else {
                if !rest.contains(text) { rest.append(text) }
                continue
            }
            if sums[parsed.unit] == nil { unitOrder.append(parsed.unit) }
            sums[parsed.unit, default: 0] += parsed.value
        }
        let parts = unitOrder.map { unit -> String in
            let value = sums[unit] ?? 0
            let number = value.formatted(.number.precision(.fractionLength(0...(value < 10 ? 2 : 0))).grouping(.never))
            return unit.isEmpty ? number : "\(number) \(unit)"
        }
        return (parts + rest).joined(separator: " + ")
    }

    /// Zahl (Komma oder Punkt) und Einheit; kg → g, l → ml
    private static func parse(_ text: String) -> (value: Double, unit: String)? {
        let scanner = Scanner(string: text.replacingOccurrences(of: ",", with: "."))
        scanner.locale = Locale(identifier: "en_US_POSIX")
        guard let value = scanner.scanDouble() else { return nil }
        let unit = String(scanner.string[scanner.currentIndex...]).trimmingCharacters(in: .whitespaces)
        switch unit.lowercased() {
        case "kg": return (value * 1000, "g")
        case "l": return (value * 1000, "ml")
        default: return (value, unit)
        }
    }
}
