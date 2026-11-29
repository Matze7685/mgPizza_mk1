//
//  HomeAssistant.swift
//  mgPizza_mk1
//
//  Raumtemperatur für die Teiggare aus Home Assistant (REST-API, langlebiges Zugriffstoken).
//  Der Fühler steht dort, wo die Teiglinge gehen (bei Mathias im Büro), nicht am Ofen.
//  Einstellungen › Home Assistant: Adresse, Token (im Schlüsselbund) und Sensor (z. B. sensor.buero_temperatur).
//

import Security
import SwiftUI

enum HomeAssistantError: LocalizedError {
    case notConfigured, unauthorized, notFound, noNumber(String), server(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: String(localized: "Enter the Home Assistant address, token and sensor first.")
        case .unauthorized: String(localized: "Home Assistant rejected the token.")
        case .notFound: String(localized: "Sensor not found. Check the entity ID (e.g. sensor.office_temperature).")
        case .noNumber(let state): String(localized: "The sensor reports “\(state)” instead of a temperature.")
        case .server(let code): String(localized: "Home Assistant error \(code).")
        }
    }
}

enum HomeAssistant {
    static let urlKey = "haURL"
    static let entityKey = "haRoomEntity"
    /// Fühler in der Küche (dort wird geknetet) für die Wassertemperatur; leer = Küchentemperatur von Hand
    static let kitchenEntityKey = "haKitchenEntity"
    /// Ab dieser Abweichung zur geplanten Raumtemperatur gibt es einen Hinweis
    static let warnDelta: Double = 2

    static var baseURL: String { (UserDefaults.standard.string(forKey: urlKey) ?? "").trimmingCharacters(in: .whitespaces) }
    static var entity: String { (UserDefaults.standard.string(forKey: entityKey) ?? "").trimmingCharacters(in: .whitespaces) }
    static var kitchenEntity: String { (UserDefaults.standard.string(forKey: kitchenEntityKey) ?? "").trimmingCharacters(in: .whitespaces) }
    private static var hasConnection: Bool { !baseURL.isEmpty && !(Keychain.read(Keychain.haToken) ?? "").isEmpty }
    static var isConfigured: Bool { hasConnection && !entity.isEmpty }
    static var hasKitchenSensor: Bool { hasConnection && !kitchenEntity.isEmpty }

    struct Reading {
        var celsius: Double
        var name: String
        var updated: Date?
    }

    /// Aktueller Wert des Raumfühlers in °C (°F wird umgerechnet)
    static func roomTemperature() async throws -> Reading { try await temperature(of: entity) }

    /// Küchenfühler (für die Wassertemperatur beim Kneten)
    static func kitchenTemperature() async throws -> Reading { try await temperature(of: kitchenEntity) }

    static func temperature(of entity: String) async throws -> Reading {
        let token = Keychain.read(Keychain.haToken) ?? ""
        var base = baseURL
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty, !entity.isEmpty, !token.isEmpty, let url = URL(string: "\(base)/api/states/\(entity)")
        else { throw HomeAssistantError.notConfigured }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: break
        case 401, 403: throw HomeAssistantError.unauthorized
        case 404: throw HomeAssistantError.notFound
        case let code: throw HomeAssistantError.server(code)
        }
        struct State: Decodable {
            struct Attributes: Decodable {
                var unit_of_measurement: String?
                var friendly_name: String?
            }
            var state: String
            var attributes: Attributes?
            var last_updated: String?
        }
        let state = try JSONDecoder().decode(State.self, from: data)
        guard var value = Double(state.state.replacingOccurrences(of: ",", with: ".")) else {
            throw HomeAssistantError.noNumber(state.state)
        }
        if state.attributes?.unit_of_measurement == "°F" { value = (value - 32) * 5 / 9 }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return Reading(celsius: value, name: state.attributes?.friendly_name ?? entity,
                       updated: state.last_updated.flatMap { formatter.date(from: $0) })
    }
}

/// Kleiner Schlüsselbund-Zugriff für Zugangsdaten (nicht in den Einstellungen und damit nicht in der Datensicherung)
enum Keychain {
    static let haToken = "homeAssistantToken"

    static func read(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

/// Einstellungen › Home Assistant
struct HomeAssistantSettingsView: View {
    @AppStorage(HomeAssistant.urlKey) private var address = ""
    @AppStorage(HomeAssistant.entityKey) private var entity = ""
    @AppStorage(HomeAssistant.kitchenEntityKey) private var kitchenEntity = ""
    @State private var token = Keychain.read(Keychain.haToken) ?? ""
    @State private var result: String?
    @State private var isTesting = false

    var body: some View {
        Form {
            Section {
                TextField("Address", text: $address, prompt: Text("https://ha.example.com"))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Access token", text: $token)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Room sensor", text: $entity, prompt: Text("sensor.office_temperature"))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Kitchen sensor (optional)", text: $kitchenEntity, prompt: Text("sensor.kitchen_temperature"))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            } footer: {
                Text("Token: in Home Assistant tap your profile → Security → Long-lived access tokens → Create token. Sensor: Settings → Devices & services → Entities, copy the entity ID of the temperature sensor in the room where the dough proofs. The kitchen sensor (where you knead) is used for the water temperature.")
            }
            Section {
                Button(isTesting ? "Reading …" : "Test", systemImage: "thermometer.medium") { Task { await test() } }
                    .disabled(isTesting)
                if let result { Text(result).font(.callout) }
            } footer: {
                Text("The room temperature is used for the yeast amount (new recipe) and checked while the dough proofs.")
            }
        }
        .navigationTitle("Home Assistant")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: token) { _, new in Keychain.save(new.trimmingCharacters(in: .whitespacesAndNewlines), for: Keychain.haToken) }
    }

    private func test() async {
        isTesting = true
        defer { isTesting = false }
        do {
            let reading = try await HomeAssistant.roomTemperature()
            var text = "✅ \(reading.name): \(reading.celsius.formatted(.number.precision(.fractionLength(1)))) °C"
            if HomeAssistant.hasKitchenSensor {
                let kitchen = try await HomeAssistant.kitchenTemperature()
                text += "\n✅ \(kitchen.name): \(kitchen.celsius.formatted(.number.precision(.fractionLength(1)))) °C"
            }
            result = text
        } catch {
            result = "⚠️ " + error.localizedDescription
        }
    }
}

/// Aktuelle Raumtemperatur aus Home Assistant, mit Vergleich zur geplanten (nur sichtbar, wenn eingerichtet).
/// `onApply`: Knopf „Übernehmen“ (neues Rezept); ohne: nur Anzeige mit Hinweis (während der Gare).
struct RoomTemperatureRow: View {
    var planned: Double
    var onApply: ((Double) -> Void)? = nil
    @State private var reading: HomeAssistant.Reading?
    @State private var error: String?

    var body: some View {
        Group {
            if HomeAssistant.isConfigured {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "house.badge.wifi").foregroundStyle(.secondary)
                        if let reading {
                            Text("Room now: \(reading.celsius.formatted(.number.precision(.fractionLength(1)))) °C")
                        } else if let error {
                            Text(error).foregroundStyle(.secondary).lineLimit(2)
                        } else {
                            Text("Reading room temperature …").foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let reading, let onApply, abs(reading.celsius.rounded() - planned) >= 1 {
                            Button("Apply") { onApply(reading.celsius.rounded()) }
                                .buttonStyle(.bordered).controlSize(.small)
                        }
                    }
                    .font(.callout)
                    if let reading, onApply == nil, let hint = hint(reading.celsius) {
                        Label(hint, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                .task(id: planned) { await load() }
            }
        }
    }

    private func hint(_ measured: Double) -> String? {
        let diff = measured - planned
        guard abs(diff) >= HomeAssistant.warnDelta else { return nil }
        let plannedText = Int(planned)
        return diff > 0
            ? String(localized: "Warmer than planned (\(plannedText) °C): the dough rises faster, check it earlier.")
            : String(localized: "Colder than planned (\(plannedText) °C): the dough needs longer or a warmer spot.")
    }

    private func load() async {
        // Alle 5 Minuten neu lesen, solange die Ansicht sichtbar ist
        while !Task.isCancelled {
            do {
                reading = try await HomeAssistant.roomTemperature()
                error = nil
            } catch {
                if reading == nil { self.error = error.localizedDescription }
            }
            try? await Task.sleep(for: .seconds(300))
        }
    }
}

// MARK: - Wassertemperatur

/// Wie warm das Wasser sein muss, damit der Teig nach dem Kneten die Zieltemperatur hat.
/// Faustregel: Wasser = 3 × Zielteig − Mehl − Küche − Reibungswärme der Knetmaschine; das Mehl hat Küchentemperatur.
enum WaterTemperature {
    static let targetKey = "doughTargetTemp"
    static let frictionKey = "mixerFriction"
    static let kitchenKey = "kitchenTemp"

    static func water(target: Double, kitchen: Double, friction: Double) -> Double {
        3 * target - 2 * kitchen - friction
    }
}

/// Im Rezept unter „Zutaten abwiegen“: empfohlene Wassertemperatur (Küche aus Home Assistant oder von Hand)
struct WaterTemperatureRow: View {
    @AppStorage(WaterTemperature.targetKey) private var target: Double = 24
    @AppStorage(WaterTemperature.frictionKey) private var friction: Double = 10
    @AppStorage(WaterTemperature.kitchenKey) private var manualKitchen: Double = 21
    @State private var measured: Double?

    private var kitchen: Double { measured ?? manualKitchen }

    var body: some View {
        let water = WaterTemperature.water(target: target, kitchen: kitchen, friction: friction)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Water temperature", systemImage: "drop.degreesign")
                Spacer()
                Text("\(Int(min(max(water, 0), 45).rounded())) °C").bold().foregroundStyle(.blue)
            }
            Group {
                if measured != nil {
                    Text("Kitchen \(kitchen.formatted(.number.precision(.fractionLength(1)))) °C (Home Assistant) → dough ≈ \(Int(target)) °C after kneading")
                } else {
                    Stepper("Kitchen \(Int(manualKitchen)) °C → dough ≈ \(Int(target)) °C after kneading", value: $manualKitchen, in: 10...35)
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            if water < 4 {
                Text("Use ice-cold water from the fridge, add a few ice cubes if needed.")
                    .font(.caption).foregroundStyle(.orange)
            } else if water > 40 {
                Text("Not warmer than 40 °C – otherwise the yeast suffers. The dough will then just be a bit cooler.")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .task {
            guard HomeAssistant.hasKitchenSensor else { return }
            measured = try? await HomeAssistant.kitchenTemperature().celsius
        }
    }
}
