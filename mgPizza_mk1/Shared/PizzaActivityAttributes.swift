//
//  PizzaActivityAttributes.swift
//  mgPizza_mk1
//
//  Wird von App UND Widget-Extension verwendet (Target Membership: beide).
//

import ActivityKit
import Foundation

/// `nonisolated`: ActivityKit nutzt die Konformität außerhalb des MainActors
/// (Projekt-Default ist MainActor-Isolation).
nonisolated struct PizzaActivityAttributes: ActivityAttributes {
    nonisolated public struct ContentState: Codable, Hashable {
        var title: String          // z. B. "Teig raus" oder Knetschritt
        var subtitle: String       // Rezeptname
        var endDate: Date
        var symbol: String         // SF Symbol
        /// Nur beim Ofen: aktuelle Temperatur und Ziel in °C (dann zeigt die Insel die Temperatur statt nur den Countdown)
        var temperature: Int? = nil
        var target: Int? = nil
        /// Ofen: Countdown bis „bereit“ nur, wenn eine Vorhersage da ist
        var hasCountdown: Bool? = nil
        /// Beginn des Countdowns, für den Fortschrittsring in der schmalen Island (iPhone Duo)
        var startDate: Date? = nil
        /// Einstellung „Timer in der Dynamic Island“ aus: dort nur ein kleines Symbol
        var islandHidden: Bool? = nil
        /// Teig-Timer, während der Ofen aufheizt: Ofentemperatur und Ziel zusätzlich zum Countdown
        var ovenTemperature: Int? = nil
        var ovenTarget: Int? = nil
    }

    /// "knead-<Rezept-UUID>", Rezept-UUID oder "oven"
    var id: String
}
