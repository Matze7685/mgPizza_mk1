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
    /// Ab dieser Abweichung zur geplanten Raumtemperatur gibt es einen Hinweis
    static let warnDelta: Double = 2

    static var baseURL: String { (UserDefaults.standard.string(forKey: urlKey) ?? "").trimmingCharacters(in: .whitespaces) }
    static var entity: String { (UserDefaults.standard.string(forKey: entityKey) ?? "").trimmingCharacters(in: .whitespaces) }
    static var isConfigured: Bool { !baseURL.isEmpty && !entity.isEmpty && !(Keychain.read(Keychain.haToken) ?? "").isEmpty }

    struct Reading {
        var celsius: Double
        var name: String
        var updated: Date?
    }

    /// Aktueller Wert des Raumfühlers in °C (°F wird umgerechnet)
    static func roomTemperature() async throws -> Reading {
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
            } footer: {
                Text("Token: in Home Assistant tap your profile → Security → Long-lived access tokens → Create token. Sensor: Settings → Devices & services → Entities, copy the entity ID of the temperature sensor in the room where the dough proofs.")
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
            result = "✅ \(reading.name): \(reading.celsius.formatted(.number.precision(.fractionLength(1)))) °C"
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
