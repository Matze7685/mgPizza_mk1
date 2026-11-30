//
//  LiveActivityManager.swift
//  mgPizza_mk1
//

import ActivityKit
import Foundation

/// Startet/aktualisiert die Timer in Dynamic Island und Sperrbildschirm.
/// iOS beendet Live Activities nach max. 8 Std. – Teig-Timer werden daher erst angezeigt,
/// wenn das nächste Ereignis weniger als 8 Std. entfernt ist (Aktualisierung beim Öffnen der App).
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private let maxLead: TimeInterval = 8 * 3600

    private var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    // MARK: Knet-Timer (pro Rezept)
    func startKnead(_ recipe: RecipeSetupData, title: String, end: Date) {
        show(id: "knead-\(recipe.uid.uuidString)",
             state: .init(title: title, subtitle: "\(String(localized: "Knead Timer")) · \(recipe.displayName)", endDate: end, symbol: "timer"))
    }

    func endKnead(_ recipe: RecipeSetupData) { end(id: "knead-\(recipe.uid.uuidString)") }

    // MARK: Teig-Timer
    /// true, solange der Ofen aufheizt/läuft und die Teig-Timer deshalb ausgeblendet sind (setzt der `OvenMonitor`)
    var doughTimersSuppressed = false
    /// Ofentemperatur, die in den Teig-Timern mit angezeigt wird (setzt der `OvenMonitor`), nil = keine
    private(set) var ovenForDough: (temperature: Int, target: Int)?

    func refreshDough(_ recipes: [RecipeSetupData], now: Date = Date()) {
        for recipe in recipes {
            let id = recipe.uid.uuidString
            guard !doughTimersSuppressed, recipe.isStarted, let next = nextEvent(for: recipe, now: now),
                  next.date.timeIntervalSince(now) < maxLead else {
                end(id: id)
                continue
            }
            show(id: id, state: .init(title: next.title, subtitle: recipe.displayName, endDate: next.date, symbol: next.symbol,
                                      ovenTemperature: ovenForDough?.temperature, ovenTarget: ovenForDough?.target))
        }
    }

    /// Läuft gerade mindestens ein Teig-Timer im Sperrbildschirm?
    var hasDoughTimer: Bool { !doughActivities.isEmpty }

    /// Ofentemperatur in alle laufenden Teig-Timer schreiben (nil: wieder entfernen)
    func setOvenForDough(temperature: Int?, target: Int?) {
        if let temperature, let target {
            ovenForDough = (temperature, target)
        } else {
            guard ovenForDough != nil else { return }
            ovenForDough = nil
        }
        for activity in doughActivities {
            var state = activity.content.state
            state.ovenTemperature = ovenForDough?.temperature
            state.ovenTarget = ovenForDough?.target
            let content = ActivityContent(state: state, staleDate: activity.content.staleDate)
            Task { await activity.update(content) }
        }
    }

    private var doughActivities: [Activity<PizzaActivityAttributes>] {
        Activity<PizzaActivityAttributes>.activities.filter {
            $0.attributes.id != "oven" && !$0.attributes.id.hasPrefix("knead-") && [.active, .stale].contains($0.activityState)
        }
    }

    func endDough(_ recipe: RecipeSetupData) { end(id: recipe.uid.uuidString) }

    /// Alle Teig-Timer beenden (Ofen- und Knet-Anzeigen bleiben)
    func endAllDough() {
        for activity in doughActivities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private func nextEvent(for recipe: RecipeSetupData, now: Date) -> (title: String, date: Date, symbol: String)? {
        if let out = recipe.fridgeOutDate, recipe.coolTime > 0, out > now {
            return (String(localized: "Out of the fridge"), out, "refrigerator")
        }
        if let serving = recipe.servingDate, serving > now {
            return (String(localized: "Serving"), serving, "fork.knife")
        }
        return nil
    }

    // MARK: Ofen (Ooni-Hub)
    /// Darf nur im Vordergrund neu gestartet werden; im Hintergrund wird eine laufende nur aktualisiert
    func showOven(temperature: Double, target: Double, ready: Date?, reached: Bool) {
        let title = reached ? String(localized: "Oven is ready 🔥") : String(localized: "Oven heating up")
        let subtitle: String
        if let ready {
            subtitle = String(localized: "Target \(Int(target)) °C · ready ≈ \(ready.formatted(date: .omitted, time: .shortened))")
        } else {
            subtitle = String(localized: "Target \(Int(target)) °C")
        }
        show(id: "oven", state: .init(title: title, subtitle: subtitle, endDate: ready ?? Date(), symbol: "flame.fill",
                                      temperature: Int(temperature), target: Int(target), hasCountdown: ready != nil),
             staleAfter: 120)
    }

    var isOvenShown: Bool { activity(id: "oven") != nil }

    func endOven() { end(id: "oven") }

    /// Nach Ändern der Einstellung „Timer in der Dynamic Island“ alle laufenden Anzeigen neu zeichnen
    func applyIslandSetting() {
        let hidden = UserDefaults.standard.bool(forKey: AppKeys.hideIsland)
        for activity in Activity<PizzaActivityAttributes>.activities {
            var state = activity.content.state
            state.islandHidden = hidden
            let content = ActivityContent(state: state, staleDate: activity.content.staleDate)
            Task { await activity.update(content) }
        }
    }

    // MARK: Intern
    private func activity(id: String) -> Activity<PizzaActivityAttributes>? {
        Activity<PizzaActivityAttributes>.activities.first { $0.attributes.id == id }
    }

    /// `staleAfter`: Sekunden ab jetzt, nach denen die Anzeige als veraltet gilt (Ofen); sonst kurz nach dem Ende
    private func show(id: String, state: PizzaActivityAttributes.ContentState, staleAfter: TimeInterval? = nil) {
        guard enabled else { return }
        var state = state
        // Startzeit für den Fortschrittsring merken: bleibt gleich, solange das Ziel dasselbe ist
        if let old = activity(id: id)?.content.state, old.endDate == state.endDate, let start = old.startDate {
            state.startDate = start
        } else {
            state.startDate = Date()
        }
        state.islandHidden = UserDefaults.standard.bool(forKey: AppKeys.hideIsland)
        let stale = staleAfter.map { Date().addingTimeInterval($0) } ?? state.endDate.addingTimeInterval(60)
        let content = ActivityContent(state: state, staleDate: stale)
        if let existing = activity(id: id) {
            Task { await existing.update(content) }
        } else {
            do {
                _ = try Activity.request(attributes: PizzaActivityAttributes(id: id), content: content, pushType: nil)
            } catch {
                print("Live Activity error: \(error.localizedDescription)")
            }
        }
    }

    private func end(id: String) {
        guard let existing = activity(id: id) else { return }
        Task { await existing.end(nil, dismissalPolicy: .immediate) }
    }
}
