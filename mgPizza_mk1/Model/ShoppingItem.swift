//
//  ShoppingItem.swift
//  mgPizza_mk1
//

import Foundation
import SwiftData

@Model
class ShoppingItem {
    var name: String = ""
    var amount: String = ""
    var source: String = ""
    var isDone: Bool = false
    var createdAt: Date = Date()
    /// Von Hand gewählter Supermarkt-Bereich (`ShoppingAisle.rawValue`); −1 = automatisch über die Stichwortliste
    var aisleRaw: Int = -1

    init(name: String, amount: String = "", source: String = "", aisle: ShoppingAisle? = nil) {
        self.name = name
        self.amount = amount
        self.source = source
        self.aisleRaw = aisle?.rawValue ?? -1
    }

    /// Von Hand gewählter Bereich, sonst nil
    var manualAisle: ShoppingAisle? {
        get { ShoppingAisle(rawValue: aisleRaw) }
        set { aisleRaw = newValue?.rawValue ?? -1 }
    }

    /// Bereich im Supermarkt: von Hand gewählt oder aus dem Namen erkannt
    var aisle: ShoppingAisle { manualAisle ?? ShoppingAisle.of(name) }

    static func add(_ items: [(String, String)], source: String, to context: ModelContext) {
        for (name, amount) in items {
            context.insert(ShoppingItem(name: name, amount: amount, source: source))
        }
    }

    /// Zutaten eines Abends eintragen; frühere, noch nicht abgehakte Einträge desselben Abends werden ersetzt (keine Doppelten)
    static func replace(_ items: [(String, String)], source: String, in context: ModelContext) {
        let old = (try? context.fetch(FetchDescriptor<ShoppingItem>())) ?? []
        old.filter { $0.source == source && !$0.isDone }.forEach { context.delete($0) }
        add(items, source: source, to: context)
    }

    /// Anlass erledigt: seine Einträge entfernen, abgehakt oder nicht – Belag/Sauce (Quelle = Titel) und der dafür
    /// geplante Teig (Quelle = Titel bzw. „Titel · Detroit“)
    static func removeEvent(title: String, in context: ModelContext) {
        guard !title.isEmpty else { return }
        let all = (try? context.fetch(FetchDescriptor<ShoppingItem>())) ?? []
        all.filter { $0.source == title || $0.source.hasPrefix(title + " · ") }.forEach { context.delete($0) }
    }
}
