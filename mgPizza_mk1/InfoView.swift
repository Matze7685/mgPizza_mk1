//
//  InfoView.swift
//  mgPizza_mk1
//
//  Info: Version/Build, Pizzazähler aus Teigrezepten und Anlässen und Changelog.
//

import SwiftData
import SwiftUI

struct InfoView: View {
    @Query(sort: \RecipeSetupData.createdAt) private var recipes: [RecipeSetupData]

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    private var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
    }

    var body: some View {
        List {
            Section {
                PizzaCounterCard(stats: PizzaStats(recipes: recipes, events: GuestEvenings.all))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                Text("Counts the dough balls (or Detroit pans) of all saved dough recipes, plus the pizzas of past events that no dough recipe covers.")
            }

            Section("App") {
                LabeledContent("Version", value: appVersion)
                LabeledContent("Build", value: appBuild)
            }

            Section("Changelog") {
                ForEach(Changelog.entries) { entry in
                    ChangelogEntryView(entry: entry, isCurrent: entry.version == appVersion)
                }
            }
        }
        .navigationTitle("Info")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Pizzazähler

struct PizzaStats {
    let total: Int
    let round: Int
    let detroit: Int
    let doughs: Int
    let thisYear: Int
    let doughKg: Double
    let flourKg: Double
    let biggest: RecipeSetupData?
    let perYear: [(year: Int, pizzas: Int)]
    /// Vergangene Anlässe mit Pizzen
    let events: Int
    /// Pizzen aus Anlässen, die kein Teigrezept abdeckt (zusätzlich zu den Teiglingen gezählt)
    let fromEvents: Int

    /// Pizzen eines Anlasses: feste Mengen oder die zuletzt abgeholten Gästebestellungen
    static func pizzas(of event: GuestEvening) -> Int {
        if let fixed = event.fixedCounts { return fixed.values.reduce(0) { $0 + max(0, $1) } }
        return max(0, event.pizzaCount ?? 0)
    }

    init(recipes: [RecipeSetupData], events allEvents: [GuestEvening] = [], now: Date = Date()) {
        let calendar = Calendar.current
        let pizzas: (RecipeSetupData) -> Int = { max(0, Int($0.doughBallsCount.rounded())) }
        let year = calendar.component(.year, from: now)

        // Anlässe: nur vergangene mit Pizzen. Hat jemand dafür einen Teig gemacht (gleicher Tag wie der Anlass
        // oder Rezeptname beginnt mit dem Anlassnamen, z. B. über „Teig planen“), zählen nur die Pizzen,
        // die über diesen Teig hinausgehen – so wird nichts doppelt gezählt.
        let past = allEvents.filter { $0.isPast && Self.pizzas(of: $0) > 0 }.sorted { $0.date < $1.date }
        var usedRecipes = Set<UUID>()
        var extraByYear: [Int: Int] = [:]
        for event in past {
            let title = event.title.trimmingCharacters(in: .whitespaces)
            let matching = recipes.filter { recipe in
                !usedRecipes.contains(recipe.uid) &&
                (calendar.isDate(recipe.dateSelection, inSameDayAs: event.date) ||
                 (!title.isEmpty && recipe.name.lowercased().hasPrefix(title.lowercased())))
            }
            matching.forEach { usedRecipes.insert($0.uid) }
            let extra = max(0, Self.pizzas(of: event) - matching.reduce(0) { $0 + pizzas($1) })
            if extra > 0 { extraByYear[calendar.component(.year, from: event.date), default: 0] += extra }
        }
        events = past.count
        fromEvents = extraByYear.values.reduce(0, +)

        detroit = recipes.filter(\.isDetroit).reduce(0) { $0 + pizzas($1) }
        total = recipes.reduce(0) { $0 + pizzas($1) } + fromEvents
        round = total - detroit
        doughs = recipes.count
        thisYear = recipes.filter { calendar.component(.year, from: $0.createdAt) == year }.reduce(0) { $0 + pizzas($1) }
            + (extraByYear[year] ?? 0)
        doughKg = recipes.reduce(0) { $0 + $1.totalDoughWeight } / 1000
        flourKg = recipes.reduce(0) { $0 + $1.flour } / 1000
        biggest = recipes.max { pizzas($0) < pizzas($1) }

        var byYear: [Int: Int] = extraByYear
        for recipe in recipes { byYear[calendar.component(.year, from: recipe.createdAt), default: 0] += pizzas(recipe) }
        perYear = byYear.map { (year: $0.key, pizzas: $0.value) }.sorted { $0.year > $1.year }
    }
}

private struct PizzaCounterCard: View {
    let stats: PizzaStats

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("🍕").font(.system(size: 44))
                Text("\(stats.total)")
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("Pizzas baked")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    tile("\(stats.doughs)", "Doughs", "scalemass")
                    tile("\(stats.thisYear)", "This year", "calendar")
                }
                GridRow {
                    tile("\(stats.round)", "Round", "circle")
                    tile("\(stats.detroit)", "Detroit", "square")
                }
                GridRow {
                    tile("\(stats.events)", "Past events", "party.popper")
                    tile("\(stats.fromEvents)", "From events without dough", "plus.circle")
                }
                GridRow {
                    tile(stats.doughKg.formatted(.number.precision(.fractionLength(1))) + " kg", "Dough total", "shippingbox")
                    tile(stats.flourKg.formatted(.number.precision(.fractionLength(1))) + " kg", "Flour total", "leaf")
                }
            }

            if let biggest = stats.biggest, stats.total > 0 {
                HStack {
                    Label("Biggest dough", systemImage: "trophy")
                    Spacer()
                    Text("\(Int(biggest.doughBallsCount.rounded()))× · \(biggest.displayName)")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .font(.subheadline)
            }

            if stats.perYear.count > 1 {
                VStack(spacing: 6) {
                    ForEach(stats.perYear, id: \.year) { entry in
                        HStack {
                            Text(verbatim: "\(entry.year)")
                            Spacer()
                            Text("\(entry.pizzas)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.orange.gradient.opacity(0.15), in: RoundedRectangle(cornerRadius: 20))
    }

    private func tile(_ value: String, _ title: LocalizedStringKey, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(.orange)
            Text(value).font(.title3.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Changelog

private struct ChangelogEntryView: View {
    let entry: Changelog.Entry
    let isCurrent: Bool
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(entry.changes, id: \.self) { change in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "•").foregroundStyle(.orange)
                        Text(verbatim: change)
                    }
                    .font(.subheadline)
                }
            }
            .padding(.vertical, 4)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(verbatim: "Version \(entry.version)").font(.headline)
                    if isCurrent {
                        Text("Current")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.orange, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                Text(verbatim: "Build \(entry.builds) · \(entry.date) · \(entry.title)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { if isCurrent { isExpanded = true } }
    }
}

/// Änderungen pro Version. Neueste oben.
/// Build-Nummer = fortlaufende Zahl der Änderungen (Commits) im Projekt.
/// Bei jeder neuen Version: oben einen Eintrag ergänzen und in Xcode
/// MARKETING_VERSION / CURRENT_PROJECT_VERSION (App + Widget) anpassen.
enum Changelog {
    struct Entry: Identifiable {
        var id: String { version }
        let version: String
        let builds: String
        let date: String
        let title: String
        let changes: [String]
    }

    static let entries: [Entry] = [
        Entry(version: "1.19", builds: "102", date: "13.12.26", title: "Zutaten auf Englisch", changes: [
            "Gästeseite auf Englisch: Zutaten und Extras werden jetzt übersetzt – auch ohne Apples Übersetzung auf dem iPhone und auch bei Karten, die vor dem Englisch-Update veröffentlicht wurden",
            "Viel größere eingebaute Zutatenliste; zusammengesetzte Zutaten wie „frischer Basilikum“ oder „Rote Zwiebeln und Speck“ werden Wort für Wort übersetzt, Groß-/Kleinschreibung und andere Schreibweisen spielen keine Rolle mehr",
            "Ändern sich die englischen Texte, schickt die App sie beim Öffnen des Anlasses von selbst an die Gästeseite",
        ]),
        Entry(version: "1.18", builds: "101", date: "11.12.26", title: "Pizzazähler mit Anlässen", changes: [
            "Pizzazähler zählt jetzt auch die Pizzen vergangener Anlässe (Gästebestellungen oder feste Mengen) – aber nur, soweit kein Teigrezept für den Anlass sie schon abdeckt, damit nichts doppelt zählt",
            "Neue Kacheln „Anlässe“ und „Aus Anlässen ohne Teig“; „Dieses Jahr“ und die Jahresübersicht enthalten die Anlass-Pizzen mit",
        ]),
        Entry(version: "1.17", builds: "100", date: "11.12.26", title: "Speisekarte auf Englisch", changes: [
            "Gästeseite auf Englisch: oben „Deutsch | English“ zum Umschalten; Handys mit englischer Sprache sehen sie gleich auf Englisch. Bestellungen kommen trotzdem auf Deutsch an",
            "Einstellungen › Pizzen & Mengen › „Speisekarte auf Englisch“: alle Pizzen, Beschreibungen und Zutaten mit englischem Vorschlag, eigene Übersetzung eintragbar",
            "Übersetzung: eingebaute Zutatenliste, sonst Apples Übersetzung auf dem iPhone (wenn Deutsch und Englisch geladen sind); Pizzanamen bleiben, wenn nichts eingetragen ist",
            "„Speisekarte ohne Gästeseite senden“: auch als englischer Text und englisches PDF",
        ]),
        Entry(version: "1.16", builds: "98–99", date: "11.12.26", title: "Widget-Farbe", changes: [
            "Zutaten nicht mehr doppelt: „Mozzarella“ und „Mozzarella (Fior di Latte)“ (und andere Schreibweisen derselben Zutat) gelten als eine Zutat – in „Neue Pizza“, „Belagmengen“ und auf der Gästeseite; gespeicherte Pizzen werden auf eine Schreibweise vereinheitlicht",
            "Einstellungen › Widget: Farbe des Homescreen-Widgets wählbar (Automatisch, Creme, Anthrazit, Tomatenrot, Basilikumgrün, Nachtblau) mit Vorschau",
            "Widget gut lesbar: Schrift- und Akzentfarben passen zu jeder Farbe (Kontrast mindestens 4,5 : 1); im Dunkelmodus keine weiße Schrift mehr auf hellem Beige",
        ]),
        Entry(version: "1.15", builds: "97", date: "06.12.26", title: "Eine Pizza pro Gast", changes: [
            "Gästeseite: keine Mengenauswahl mehr – jeder Gast wählt genau eine Pizza („Auswählen“, nochmal tippen wählt ab); weitere Personen bekommen einen eigenen Namen",
            "Gästeseite: „Bestellung abschicken“ sitzt in einer festen Leiste unten mit Name und gewählter Pizza; ausgegraut, solange keine Pizza gewählt ist",
        ]),
        Entry(version: "1.14", builds: "96", date: "03.12.26", title: "Anlässe aufräumen", changes: [
            "Anlass erledigt: seine Einkaufsliste (Belag, Sauce, geplanter Teig) wird abgeschlossen und geleert – auch wenn der Anlass um Mitternacht von selbst endet",
            "Archiv für Anlässe: vergangene Anlässe wandern 7 Tage nach ihrem Datum von selbst ins Archiv; nach links wischen › „Archivieren“ geht sofort. Im Archiv öffnen, zurückholen oder löschen",
            "„Pizzen & Mengen“ ist vom Anlass-Tab in die Einstellungen umgezogen",
            "Teig vorab: solange noch nicht alle Gäste bestellt haben, Teig nach Gästeanzahl planen (bestellte Pizzen + eine pro fehlendem Gast, Zahl änderbar)",
            "Gästeseite: „Allergien & Vorlieben“ entfernt, Zutaten zum Ankreuzen in 2 Spalten, Tomatensauce, Reibekäse und Mozzarella zuerst, danach alphabetisch",
        ]),
        Entry(version: "1.13", builds: "90–95", date: "30.11.26", title: "Einkaufsliste sortieren", changes: [
            "Ofen: sobald der Ooni-Hub verbunden ist und der Ofen aufheizt, zeigt der Teig-Timer im Sperrbildschirm die Ofentemperatur mit an (statt einer zweiten Ofenanzeige); unter Ofentemperatur › „Wenn der Ofen aufheizt“ stattdessen Teig-Timer ausblenden oder nichts ändern",
            "Anlass mit festen Mengen: nach dem Einspielen einer Sicherung zeigt der Anlass wieder alle Pizzen (Übersicht und Detail stimmen überein)",
            "Dynamic Island: Timer wird wieder vollständig angezeigt (23:50 statt 23:5, auch mit Stunden); in der schmalen, senkrechten Island des iPhone Duo stattdessen Stunden-Balken (einer pro verbleibende Stunde) und ein Ring für die letzte Stunde",
            "Einstellungen: Timer in der Dynamic Island ausschaltbar, Sperrbildschirm bleibt",
            "Einkaufsliste: beim Hinzufügen eines Artikels Kategorie wählen (Gemüse, Kühlregal, Fleisch, Dosen, Trockenware, Sonstiges) oder automatisch erkennen lassen",
            "Supermarkt-Ansicht: falsch einsortierte Artikel lange drücken › „Kategorie ändern“",
        ]),
        Entry(version: "1.12", builds: "87–89", date: "29.11.26", title: "Feinschliff", changes: [
            "Xcode-Warnung beim Anlass-Tab behoben (Navigation zum Anlass hängt jetzt am Navigationsstapel)",
            "Einkaufsliste nach Supermarkt: gleiche Zutaten aus Teig, Sauce und Belag in einer Zeile zusammengezählt, sortiert nach Gemüse, Kühlregal, Fleisch, Dosen, Trockenware (Umschalter „Nach Rezept“ bleibt)",
            "Rezept löschen nur noch mit Rückfrage, alternativ archivieren",
            "Rezeptliste: Filter Rund/Detroit, Suche und Archiv für alte Rezepte",
            "Wassertemperatur beim Abwiegen: aus Küchentemperatur (Home Assistant oder von Hand), Zielteig und Reibungswärme (Einstellungen › Knetmaschine)",
            "Sauce: Pizzaanzahl mit einem Tipp vom aktuellen Anlass übernehmen (nur Pizzen mit Tomatensauce)",
            "Anlass öffnen: zuletzt abgeholte Gästebestellungen kommen sofort zurück, auch offline; Übersicht zeigt die Pizzaanzahl",
        ]),
        Entry(version: "1.11", builds: "86", date: "29.11.26", title: "Sicher und warm", changes: [
            "Datensicherung (Einstellungen): Rezepte, Pizzen, Anlässe und Einstellungen in einer Datei, täglich automatisch (die letzten 7 in der Dateien-App) und von Hand nach iCloud Drive; Wiederherstellen beim nächsten Start",
            "Gästeseite: Allergien und Vorlieben ankreuzen (vegetarisch, laktosefrei, Nussallergie …), wird pro Gast auf dem Handy gemerkt",
            "Allergien und Anmerkungen der Gäste als roter Hinweis in der geteilten Ansicht und bei den Bestellungen",
            "Ofen: Aufheizkurve, Vorhersage „bereit um …“ und Ofentemperatur in der Dynamic Island und auf dem Sperrbildschirm",
            "Home Assistant: Raumtemperatur vom Fühler im Gare-Raum, „Übernehmen“ beim neuen Rezept und Hinweis während der Gare, wenn es wärmer oder kälter als geplant ist",
        ]),
        Entry(version: "1.10", builds: "85", date: "27.11.26", title: "Ofen-Intro", changes: [
            "Intro beim App-Start: Der Pizzaofen heizt mit Flammen ein, die rohe Pizza kommt rein, bäckt kurz und kommt fertig wieder raus",
            "Antippen überspringt, abschaltbar und zum Ansehen in den Einstellungen",
            "Entfällt bei „Bewegung reduzieren“ und beim Öffnen über Schnellaktion oder Mitteilung",
        ]),
        Entry(version: "1.9", builds: "84", date: "27.11.26", title: "Icon zeichnen", changes: [
            "Neues App-Symbol: Mathias als Comic-Pizzakoch mit Schnurrbart und Kochmütze",
            "Icon-Studio zeichnet mit Apple Intelligence (Image Playground) eine echte Illustration aus dem Selfie: Pizzakoch mit Schnurrbart, Kochmütze, Pizza und Italien-Hintergrund",
            "Stile Animation, Illustration und Skizze, eigener Extrawunsch",
            "Foto-Filter bleibt als Alternative, jetzt mit schärferem Ausschnitt",
        ]),
        Entry(version: "1.8", builds: "83", date: "27.11.26", title: "Rundum besser", changes: [
            "Icon-Studio (Einstellungen): Selfie → Comic-Gesicht mit italienischem Schnurrbart und Kochmütze als App-Symbol-Bild",
            "Pizzaabend-Assistent: im Anlass „Teig planen“ – bestes Rezept als Vorlage, Anzahl aus den Bestellungen, Servieren zum Anlass",
            "Bestellungen kommen automatisch (jede Minute, solange der Anlass offen ist) oder per Herunterziehen",
            "Schnellaktionen am App-Symbol: Bestellungen, Geteilte Ansicht, Neuer Teig, Einkaufsliste",
            "Homescreen- und Sperrbildschirm-Widget: nächster Teigschritt und nächster Anlass",
            "Einkaufsliste teilen (Erinnerungen, Nachrichten, WhatsApp)",
            "Teiglinge formen: Anzahl und Gewicht beim Herausnehmen und in der Erinnerung",
            "Akzentfarbe Tomatenrot passend zur Gästeseite, leere Seiten mit Knopf zum Loslegen, VoiceOver-Beschriftungen",
            "Technik: Speisekarte in mehrere Dateien aufgeteilt, Einstellungsnamen gebündelt, kein Absturz bei Datenbankfehler, erste automatische Tests",
        ]),
        Entry(version: "1.7", builds: "80–82", date: "26.11.26", title: "Geteilte Ansicht", changes: [
            "⋯-Menü: Spalten und Knick-Abstand als beschriftete Untermenüs, „Nächste Pizza daneben“ zeigt die Hälfte immer an",
            "Tomatensauce, Reibekäse und Mozzarella stehen oben immer untereinander (🍅 🧀 ⚪️)",
            "Oben nur noch Zutatennamen, auch bei Zusatzzutaten ohne Mengen",
            "Zutaten größer in 2 oder 3 Spalten (Einstellungen), optional die nächste Pizza mit Zutaten daneben",
            "Button „Nächste Pizza“ in der oberen Hälfte",
        ]),
        Entry(version: "1.6", builds: "79", date: "26.11.26", title: "Info", changes: [
            "Info-Seite in den Einstellungen mit Version, Build und Changelog",
            "Pizzazähler aus allen Teigrezepten: gesamt, dieses Jahr, rund/Detroit, Teig und Mehl in kg, größter Teig",
        ]),
        Entry(version: "1.5", builds: "61–78", date: "26.11.26", title: "Anlass & Einkauf", changes: [
            "Tab „Anlass“ statt Speisekarte, eigener Einkauf-Tab, Tomatensauce aufgeteilt",
            "Anlass als erledigt markieren (wandert zu Vergangene, Bestellung geschlossen)",
            "Reibekäse (30 g) auf jeder Pizza, Parmesan immer als Extra",
            "Neue Pizza mit Zutatenauswahl und Vorlage",
            "Belagmengen für alle Pizzen auf einmal ändern, Mengen werden beim Tippen gespeichert",
            "Geteilte Ansicht: oben Gast mit Pizza und Zutaten, unten änderbare Reihenfolge",
            "Anlässe: schönere Übersicht, einfache Neuanlage, feste Seitenadresse",
            "Gästelink: Einrichtung vorbelegt, nichts mehr einzugeben",
            "Gästeseite: ein Gast pro Handy, nach dem Bestellen nur noch der eigene Name",
            "Push bei Gästebestellungen (Pizza-Push über den Mac mini)",
        ]),
        Entry(version: "1.4", builds: "53–60", date: "25.11.26", title: "Teig-Einstellung & Dynamic Island", changes: [
            "Teig-Einstellung als eine Seite im Stil der Zubereitung",
            "Rezeptansicht: Status angeheftet, nur aktueller Knetschritt, Gewichte",
            "Knet-Timer klingelt nur noch einmal und überlebt den Hintergrund",
            "Widget für die Dynamic Island, Countdown wird nicht mehr abgeschnitten",
            "Gäste: anonyme Anmeldung, fremde Bestellungen nicht mehr sichtbar",
        ]),
        Entry(version: "1.3", builds: "51–52", date: "16.–19.11.26", title: "Faltbares iPhone", changes: [
            "Geteilte Ansicht für das faltbare iPhone (oben Übersicht, unten Bedienung)",
            "Gästeseite: Bestellungen pro Gerät geschützt, Gastgeber kann freigeben/löschen",
        ]),
        Entry(version: "1.2", builds: "26–50", date: "15.11.26", title: "Gästeseite", changes: [
            "Gäste-Speisekartenlink mit eigener Webseite im Trattoria-Design",
            "Gäste wählen ihren Namen, Pizzen, Zusatzzutaten (Checkboxen) und abgewählte Zutaten",
            "Mehrere Abende/Anlässe mit Übersicht in der App",
            "Gästeliste: Gäste umbenennen und entfernen",
            "Sicherheitsfrage vor dem Löschen einer Bestellung",
            "Bestellungen abholen füllt direkt die Einkaufsliste, Ordner pro Anlass",
            "Einkaufsliste rechnet gleiche Zutaten zusammen (auch g ↔ Stück)",
            "Aufgeräumte Oberfläche: 3 Tabs, Hero-Karte, einklappbare Rezeptbereiche",
        ]),
        Entry(version: "1.1", builds: "22–25", date: "14.11.26", title: "Speisekarte & Sprachsteuerung", changes: [
            "Speisekarte für Gäste (als Text/PDF teilen, Bestellungen, Belag → Einkaufsliste)",
            "Statusleiste oben während der Zubereitung",
            "Sprachsteuerung für den Knetablauf",
            "Timer in der Dynamic Island beim Verlassen der App",
            "Ooni-Hub bleibt auch im Sperrbildschirm verbunden",
        ]),
        Entry(version: "1.0", builds: "13–21", date: "01.11.26", title: "Geführter Ablauf", changes: [
            "App heißt jetzt „Pizza“",
            "Geführter Ablauf: Zutaten → Kneten (mit Mengen und Alarm) → Kühlschrank-Timer",
            "Datum/Uhrzeit für „aus dem Kühlschrank“ und „Servieren“, Zeiten werden berechnet",
            "Mehl-Tipp: Caputo Rot für > 24 h, Caputo Blau für < 24 h Gare",
            "Teig in Durchgänge teilen, wenn er größer als die Knetmaschine ist",
            "Zutaten-Tipps für Saucen",
        ]),
        Entry(version: "0.2", builds: "4–12", date: "07.–10.08.26", title: "Rezepte & Timer", changes: [
            "Rezept-Assistent und gespeicherte Rezepte (SwiftData)",
            "Hefesorten, deutsche Übersetzung",
            "Timer mit Erinnerungen (1 h vorher, Teig raus, Servieren)",
            "Saucenrechner und Einkaufsliste",
        ]),
        Entry(version: "0.1", builds: "1–3", date: "29.07.26", title: "Start", changes: [
            "Erster Teigrechner",
        ]),
    ]
}

#Preview {
    NavigationStack { InfoView() }
        .modelContainer(for: RecipeSetupData.self, inMemory: true)
}
