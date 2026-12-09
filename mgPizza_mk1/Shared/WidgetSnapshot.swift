//
//  WidgetSnapshot.swift
//  mgPizza_mk1
//
//  Wird von App UND Widget-Extension verwendet (Target Membership: beide).
//  Die App legt beim Verlassen eine kleine Zusammenfassung in die gemeinsame App Group,
//  das Homescreen-Widget liest sie. Alle Texte sind schon übersetzt.
//

import Foundation
import SwiftUI

nonisolated struct WidgetSnapshot: Codable, Hashable {
    struct Step: Codable, Hashable {
        var title: String       // z. B. „Aus dem Kühlschrank“
        var date: Date
        var symbol: String      // SF Symbol
    }

    struct Dough: Codable, Hashable {
        var name: String
        var status: String      // z. B. „Kneten“, leer wenn der Timer läuft
        var steps: [Step]
    }

    struct Event: Codable, Hashable {
        var title: String
        var date: Date
        var detail: String      // z. B. „8 von 12 Gästen haben bestellt“
    }

    var doughs: [Dough] = []
    var event: Event?
    var updated = Date()

    static let appGroup = "group.com.einfachschwimmen.mgPizza-mk1"
    private static let key = "widgetSnapshot_v1"

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.appGroup)?.set(data, forKey: Self.key)
    }

    /// Nächster Zeitpunkt nach `now` (für den Zeitplan des Widgets)
    func nextStep(after now: Date) -> Step? {
        doughs.flatMap(\.steps).filter { $0.date > now }.min { $0.date < $1.date }
    }
}

// MARK: - Widget-Farbe

/// Farbschema des Homescreen-Widgets (Einstellungen › Widget). Liegt in der App Group, damit das Widget es lesen kann.
/// Jede Farbe hat eigene Textfarben mit mindestens 4,5 : 1 Kontrast (WCAG AA) zum Hintergrund.
nonisolated enum WidgetColorTheme: String, CaseIterable, Identifiable {
    /// hell bei hellem, dunkel bei dunklem Erscheinungsbild
    case automatic
    case cream
    case charcoal
    case tomato
    case basil
    case blue

    var id: String { rawValue }

    static let storageKey = "widgetColorTheme"

    static var current: WidgetColorTheme {
        get {
            UserDefaults(suiteName: WidgetSnapshot.appGroup)?.string(forKey: storageKey).flatMap(WidgetColorTheme.init(rawValue:)) ?? .automatic
        }
        set {
            UserDefaults(suiteName: WidgetSnapshot.appGroup)?.set(newValue.rawValue, forKey: storageKey)
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .automatic: "Automatic (light/dark)"
        case .cream: "Cream"
        case .charcoal: "Charcoal"
        case .tomato: "Tomato red"
        case .basil: "Basil green"
        case .blue: "Night blue"
        }
    }

    /// „Automatisch“ in eine feste Farbe auflösen
    func resolved(for scheme: ColorScheme) -> WidgetColorTheme {
        self == .automatic ? (scheme == .dark ? .charcoal : .cream) : self
    }

    var colorScheme: ColorScheme { self == .cream ? .light : .dark }

    var background: [Color] {
        switch self {
        case .automatic, .cream: [Color(red: 0.99, green: 0.95, blue: 0.88), Color(red: 0.98, green: 0.88, blue: 0.78)]
        case .charcoal: [Color(red: 0.20, green: 0.18, blue: 0.17), Color(red: 0.11, green: 0.10, blue: 0.10)]
        case .tomato: [Color(red: 0.66, green: 0.15, blue: 0.11), Color(red: 0.50, green: 0.09, blue: 0.07)]
        case .basil: [Color(red: 0.16, green: 0.38, blue: 0.21), Color(red: 0.09, green: 0.25, blue: 0.13)]
        case .blue: [Color(red: 0.13, green: 0.30, blue: 0.52), Color(red: 0.07, green: 0.18, blue: 0.35)]
        }
    }

    var primary: Color {
        switch self {
        case .automatic, .cream: Color(red: 0.17, green: 0.12, blue: 0.09)
        default: .white
        }
    }

    var secondary: Color {
        switch self {
        case .automatic, .cream: Color(red: 0.38, green: 0.30, blue: 0.25)
        case .charcoal: Color(red: 0.80, green: 0.78, blue: 0.76)
        case .tomato: Color(red: 1.0, green: 0.88, blue: 0.84)
        case .basil: Color(red: 0.86, green: 0.94, blue: 0.87)
        case .blue: Color(red: 0.84, green: 0.89, blue: 0.96)
        }
    }

    /// Überschrift „Teig“
    var doughAccent: Color {
        switch self {
        case .automatic, .cream: Color(red: 0.60, green: 0.27, blue: 0.0)
        case .charcoal: Color(red: 1.0, green: 0.62, blue: 0.20)
        case .tomato: Color(red: 1.0, green: 0.86, blue: 0.45)
        case .basil: Color(red: 1.0, green: 0.88, blue: 0.55)
        case .blue: Color(red: 1.0, green: 0.74, blue: 0.40)
        }
    }

    /// Überschrift „Anlass“
    var eventAccent: Color {
        switch self {
        case .automatic, .cream: Color(red: 0.70, green: 0.12, blue: 0.10)
        case .charcoal: Color(red: 1.0, green: 0.50, blue: 0.45)
        default: doughAccent
        }
    }
}
