# mgPizza – Projektstand (Übergabe)

iOS-App (SwiftUI, SwiftData, iOS 26.4) zum Planen von Pizzateig & Sauce. UI-Sprache Englisch, Deutsch über `Localizable.xcstrings`
(neue Texte immer mit deutscher Übersetzung eintragen). Projekt nutzt klassische Xcode-Gruppen: **neue Dateien müssen in
`project.pbxproj` eingetragen werden** (PBXBuildFile, PBXFileReference, Gruppe, Sources-Phase). Kein Xcode in der Cloud – Code wird
ungetestet gepusht, der Nutzer baut selbst.

## Tabs
Aktiv (Hero-Karte + kompakte Zeilen, Ofen) · Rezepte (Umschalter Teig/Sauce) · Speisekarte (Planen/Bestellungen/Einkaufsliste). Settings per Zahnrad (Sheet), neues Rezept per „+“.
Rezeptdetail: nur Bereich der aktuellen Phase aufgeklappt, Tipps/Feedback/Rezeptwerte unter „Mehr“.

## Wichtige Dateien
- `Model/RecipeSetupData.swift` – Teigrezept (@Model): Berechnung (Mehl/Wasser/Salz/Öl/Zucker/Hefe-Formel + Hefe-Korrektur),
  Stil round/detroit (Pfannenmaße/Teigdicke), Zeitmodi MAN/AUTO/OUT (Datum für „aus dem Kühlschrank“ + „Servieren“),
  Ablauf/Phasen (Zutaten → Kneten → Kühlschrank → Raum → Servieren), Knet-Timer pro Rezept, Durchgänge bei > Knetmaschinen-Kapazität (Settings, Std. 2500 g).
- `Model/KneadStep.swift` – Knetschritte inkl. Zutaten-Anteilen (`adds`), Standard- und Detroit-Plan.
- `RecipeDetailView.swift` – geführter Ablauf im Rezept; `TimerView/KneadTimerView.swift` – Knet-Abschnitt + Alarm.
- `RecipeContainer/*` – Setup-Assistent (3 Schritte + Ergebnis). START → Rezept beginnen & per `Shared/AppRouter.swift` hineinwechseln.
- `Model/SauceRecipe.swift`, `SauceView.swift` – Saucen (Einheiten %, g, ml, Stk., TL) + Zutaten-Tipps.
- `Model/MenuPizza.swift`, `MenuView.swift` – Speisekarte für Gäste (Text/PDF teilen, Bestellungen, Belag → Einkaufsliste).
- Anlass mit **festen Mengen** (`GuestEvening.fixedCounts`, AppStorage `menuFixedMode`): statt Gästeliste/Gästeseite Stückzahl pro Sorte (z. B. 5× Salami, 5× Thunfisch). Zahlen stehen beim aktuellen Anlass in `MenuPizza.orderCount` und werden pro Anlass gespeichert/wiederhergestellt; geteilte Ansicht holt dann keine Gästebestellungen.
- `ShoppingListView.swift` – Einkaufsliste + Auswahl-Sheet.
- `OrdersFoldView.swift` – geteilte Ansicht (Bestellungen › „Geteilte Ansicht“) für faltbares iPhone in Laptop-Stellung: oben aktuelle Pizza groß (Gast, Pizza, Zutaten mit Mengen, Zusatzzutaten grün, abgewählte rot), unten Reihenfolge der Zubereitung (verschiebbar, abhaken, „Pizza fertig“ → nächste). Reihenfolge + geladene Gästebestellungen pro Abend in UserDefaults (`foldQueue_<id>`, `foldOrders_<id>`, `PrepQueueStore`). Teilung exakt in Bildschirmmitte; iOS hat keine Scharnier-API, daher manuell geöffnet. Oben: Zutaten ohne Mengen (nur Extras mit Menge), Spalten 2/3 (`foldColumns`) und „nächste Pizza daneben“ (`foldShowNext`) in Einstellungen › Geteilte Ansicht, Button „Nächste Pizza“.
- `NotificationModel.swift` – Erinnerungen (Teig raus −1 h / raus / Servieren, Knetschritte).
- `Shared/LiveActivityManager.swift`, `Shared/PizzaActivityAttributes.swift`, `PizzaWidget/` – Dynamic Island (Widget-Extension-Target `PizzaWidget` ist im Projekt eingetragen, siehe `PizzaWidget/README.md`).
- `Shared/DoughAnnouncer.swift`, `Bluetooth/OvenSpeaker.swift` – Sprachansagen über AirPlay/HomePod (nur solange App läuft).
- `Shared/VoiceControl.swift` – Sprachsteuerung (Deutsch/Englisch) für den Knetablauf: „nächster Schritt“, „Start“, „zurück“, „wiederholen“, „wie lange“, „Kühlschrank“, „Sprachsteuerung aus“. Mikrofon-Schalter im Knet-Abschnitt.
- `ActivityView.swift` enthält `DoughStatusBar` (oben angeheftete Statusleiste nur während Zutaten/Kneten, Option „Always show dough status“); `MainView` schiebt Timer beim Verlassen der App in die Dynamic Island.
- Knet-Alarm: einzige Tonquelle ist die Benachrichtigung (auch im Vordergrund, AppDelegate); `KneadAlarm.ring()` nur als Ersatz, wenn Benachrichtigungen aus sind. `KneadAlarm.finish` meldet jedes Schrittende einmal (Sprachansage). Timer-Stände werden sofort gespeichert (`RecipeSetupData.persist()`), damit sie ein Beenden im Hintergrund überleben.
- `Shared/GuestOrders.swift` + `docs/` – Gäste-Speisekartenlink (Firebase Firestore REST, Webseite `docs/index.html`, Einrichtung `docs/README.md`); Import setzt Bestellmengen + abgewählte Zutaten (`MenuPizza.removedToppings`). Mehrere Abende: lokale Übersicht `GuestEvenings` (UserDefaults `guestEvenings_v1`), aktueller Abend in `menuEventID`/`menuTitle`/`menuDate`/`guestIntro`/`guestOrdersClosed`.
- `InfoView.swift` – Einstellungen › Info: Version/Build (aus dem Bundle), Pizzazähler (Summe `doughBallsCount` aller Teigrezepte) und Changelog (`Changelog.entries`). **Bei jeder neuen Version oben einen Eintrag ergänzen und `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.pbxproj` (App + Widget, 4 Stellen) anheben.** Build = fortlaufende Zahl der Commits (ohne Merges).
- `Shared/TimerStatusView.swift` – Kontrolle geplanter Erinnerungen/Berechtigungen.
- `Shared/SeedImporter.swift` – einmaliger Import der Rezepte aus „Pizzarezepte.numbers“.
- `Bluetooth/OvenMonitor.swift` – Ooni Digital Temperature Hub (BLE, Name „Ooni_DT_Hub“, Service 69400001-…, Notify 69400002-…,
  Bytes 2–3 = Fühler 1 in °C Int16 LE, 4–5 = Fühler 2), Zielalarm, 45-Min-Abschalt-Erinnerung, State Restoration für Sperrbildschirm.
- `Bluetooth/BLEDebugView.swift` – Bluetooth-Testansicht.

- `Shared/AppKeys.swift` – Namen aller geteilten Einstellungen (`AppKeys.menuEventID` …) und `CurrentEvent.clear()`. Neue Einstellungen dort eintragen, keine Text-Schlüssel mehr in Ansichten.
- `Events/` – aus `MenuView.swift` ausgelagert: `EventSheets.swift` (Gäste übernehmen, neuer Anlass, Extras, Planungsart), `MenuSettingsView.swift` (Pizzen & Mengen, Pizza-Editoren), `MenuPDF.swift`. `Model/MenuPizza+Toppings.swift`: Belag zusammenrechnen.
- Pizzaabend-Assistent: im Anlass unter „Benötigter Belag“ „Teig planen“ → bestbewertetes Rezept des Stils als Vorlage, Anzahl aus den Bestellungen, Zeitplan nach Uhrzeit mit Servieren = Anlass.
- Anlass-Ansicht holt Bestellungen jede Minute selbst (solange offen) und per Herunterziehen.
- Schnellaktionen am App-Symbol: `AppRouter.updateShortcuts()` / `SceneDelegate` (in `AppRouter.swift`), AppDelegate liefert die Scene-Konfiguration.
- Homescreen-Widget `PizzaWidget/PizzaStatusWidget.swift`: liest `WidgetSnapshot` (Shared, beide Targets) aus der App Group `group.com.einfachschwimmen.mgPizza-mk1`; die App schreibt ihn beim Verlassen (`WidgetSnapshot+App.swift`).
- `IconStudio/` – Icon-Studio (Einstellungen): Foto → Vision-Gesicht → Comic-Filter → Schnurrbart/Kochmütze → 1024er PNG zum Teilen. iOS kann das App-Symbol nicht zur Laufzeit durch ein eigenes Bild ersetzen; das Bild kommt in `Assets.xcassets/AppIcon`.
- `Shared/Backup.swift` – Datensicherung (Einstellungen › Datensicherung): Datenbankdateien (`default.store` + wal/shm) und UserDefaults-Domain in einer binären Plist (`.mgpizza`). Automatisch max. 1×/Tag beim Verlassen der App, die letzten 7 in Documents/Sicherungen (Dateien-App, `UIFileSharingEnabled`). Wiederherstellen: Datei wird vorgemerkt und in `mgPizza_mk1App.sharedModelContainer` vor dem Öffnen der Datenbank eingespielt (alte Datenbank nach Application Support/BeforeRestore).
- `Shared/HomeAssistant.swift` – Raumtemperatur aus Home Assistant (REST `/api/states/<sensor>`, Token im Schlüsselbund): „Übernehmen“ bei der Raumtemperatur im neuen Rezept, Hinweis bei ≥ 2 °C Abweichung während Kühlschrank/Raumgare (`RoomTemperatureRow`). Der Fühler steht im Gare-Raum (Büro), nicht am Ofen.
- Gästeseite: Allergien/Vorlieben seit v1.14 wieder entfernt (Mathias' Wunsch). Die App zeigt `GuestOrder.diet` älterer Bestellungen weiterhin rot an. Zutaten-Ankreuzfelder in 2 Spalten, Reihenfolge Tomatensauce, Reibekäse, Mozzarella, dann alphabetisch (`byIngredient` in docs/index.html).
- Anlass-Archiv (v1.14): `GuestEvening.archived` (nil = automatisch 7 Tage nach Datum, `autoArchiveDays`; true/false von Hand per Wischen), Ansicht `ArchivedEventsView` in MenuView.swift. Vorbei/erledigt → Einkaufsliste des Anlasses gelöscht (`ShoppingItem.removeEvent`, Quelle = Titel bzw. „Titel · …“; `GuestEvenings.clearShoppingOfPastEvents` beim Öffnen des Tabs, Merker `shoppingCleared`).
- „Pizzen & Mengen“ (`MenuSettingsView`) liegt seit v1.14 in den Einstellungen, nicht mehr im Anlass-Tab.
- Teig vorab (v1.14): im Anlass, solange Gäste fehlen, Abschnitt „Teig vorab“ (bestellte runde Pizzen + 1 pro fehlendem Gast, Stepper) → `planDough(detroit:count:)`.
- Ofen: `OvenMonitor.history` (alle 5 s, 2 h) → Aufheizkurve (Swift Charts) und `readyDate` (Ausgleichsgerade der letzten 4 Min.); Live Activity „oven“ über `PizzaActivityAttributes` mit optionalen Feldern `temperature`/`target`.
- Einkaufsliste: Ansicht „Nach Supermarkt“ (`ShoppingMerge`, `ShoppingAisle` in ShoppingListView.swift, Stichwortliste) fasst gleiche Namen quellenübergreifend zusammen und summiert Mengen; „Nach Rezept“ wie früher (AppStorage `shoppingByAisle`). Kategorie von Hand: `ShoppingItem.aisleRaw` (−1 = automatisch), Auswahl beim Hinzufügen und per Kontextmenü „Kategorie ändern“.
- Rezeptliste: Stil-Filter (`recipeStyleFilter`), Suche, Archiv = UIDs in AppStorage `recipeArchive` (nicht in der Datenbank); Löschen nur mit Rückfrage.
- Wassertemperatur (`WaterTemperature` in HomeAssistant.swift): 3 × Zielteig − 2 × Küche − Reibung (Einstellungen › Knetmaschine); Küche aus HA-Sensor `haKitchenEntity` oder von Hand. Teig wird in der Küche geknetet, im Büro gegart.
- `Styles/Theme.swift` – gemeinsame Farben; Akzentfarbe (Assets › AccentColor) Tomatenrot wie die Gästeseite.
- Tests: Target `mgPizza_mk1Tests` (Swift Testing, ⌘U) mit Teigberechnung, Durchgängen, Belag und Anlass-Status.
- Datenbankfehler beim Start: kein Absturz mehr, die App läuft dann im Speicher und zeigt oben einen roten Hinweis (`StoreProblem`).

## Offene Ideen / Wünsche des Nutzers
- Home-Assistant-Anbindung für zuverlässige HomePod-Ansagen (Nutzer: „später“).
- Optional: Schritt „Teiglinge formen“ nach dem Kneten.
- Optional: Bestellseite (Link) für Gäste statt Antwort per Nachricht.
- ESP32-Eigenbau-Hub mit vorhandenem Ooni-Fühler (Thermistor, Klinke) – wartet auf Widerstands-Messwerte.
- Bluetooth im Sperrbildschirm: Fix (State Restoration) noch vom Nutzer zu testen.
