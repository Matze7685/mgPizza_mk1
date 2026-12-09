//
//  SettingsView.swift
//  mgPizza_mk1
//
//  Created by Guderjahn Mathias on 29.07.26.
//

import SwiftUI
import WidgetKit

struct SettingsView: View {
    @AppStorage(AppKeys.doughSpeak) private var doughSpeak = false
    @AppStorage(AppKeys.showDoughStatus) private var showDoughStatus = true
    @AppStorage(AppKeys.mixerCapacity) private var mixerCapacity: Double = 2500
    @AppStorage(WaterTemperature.targetKey) private var doughTarget: Double = 24
    @AppStorage(WaterTemperature.frictionKey) private var mixerFriction: Double = 10
    @AppStorage(AppKeys.foldColumns) private var foldColumns = 2
    @AppStorage(AppKeys.foldShowNext) private var foldShowNext = false
    @AppStorage(AppKeys.showIntro) private var showIntro = true
    @AppStorage(AppKeys.hideIsland) private var hideIsland = false
    @AppStorage(WidgetColorTheme.storageKey, store: UserDefaults(suiteName: WidgetSnapshot.appGroup))
    private var widgetColor: WidgetColorTheme = .automatic
    @State private var playingIntro = false

    var body: some View {
        List {
            Section {
                NavigationLink {
                    TimerStatusView()
                } label: {
                    Label("Timer Status", systemImage: "checklist")
                }
            }
            Section {
                NavigationLink {
                    MenuSettingsView()
                } label: {
                    Label("Pizzas & amounts", systemImage: "slider.horizontal.3")
                }
            } header: {
                Text("Events")
            } footer: {
                Text("Which pizzas can be chosen, toppings per pizza, extra amounts and settings of the guest page.")
            }
            Section {
                Toggle("Always show dough status", isOn: $showDoughStatus)
            } footer: {
                Text("Pins the current step and countdown to the top of the other tabs while you prepare the dough (weighing, kneading) – not during proofing and not on the Timer page, which shows it large. Running timers move to the Dynamic Island when you leave the app.")
            }
            Section {
                Stepper("Max. dough per batch: \(Int(mixerCapacity)) g", value: $mixerCapacity, in: 500...10000, step: 100)
                Stepper("Dough after kneading: \(Int(doughTarget)) °C", value: $doughTarget, in: 18...30)
                Stepper("Mixer friction heat: \(Int(mixerFriction)) °C", value: $mixerFriction, in: 0...25)
            } header: {
                Text("Mixer")
            } footer: {
                Text("Larger recipes are split into several batches (ingredients and knead timer). Water temperature = 3 × dough temperature − 2 × kitchen − friction heat. If the dough comes out warmer than planned, raise the friction heat.")
            }
            Section {
                Toggle("Timers in the Dynamic Island", isOn: Binding(get: { !hideIsland }, set: { hideIsland = !$0 }))
                    .onChange(of: hideIsland) { LiveActivityManager.shared.applyIslandSetting() }
            } header: {
                Text("Live Activities")
            } footer: {
                Text("When off, timers are only shown on the Lock Screen. iOS always keeps a small symbol in the Dynamic Island.")
            }
            Section {
                Picker("Widget color", selection: $widgetColor) {
                    ForEach(WidgetColorTheme.allCases) { theme in
                        Label {
                            Text(theme.title)
                        } icon: {
                            WidgetColorSwatch(theme: theme)
                        }
                        .tag(theme)
                    }
                }
                .pickerStyle(.navigationLink)
                .onChange(of: widgetColor) { WidgetCenter.shared.reloadAllTimelines() }
                WidgetColorPreview(theme: widgetColor)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } header: {
                Text("Widget")
            } footer: {
                Text("Background of the Home Screen widget. Text colors are adjusted to each color so everything stays easy to read. Automatic follows light and dark mode.")
            }
            Section {
                Toggle("Announce dough timers on speaker", isOn: $doughSpeak)
                if doughSpeak {
                    HStack {
                        Text("Output")
                        Spacer()
                        AirPlayPicker()
                            .frame(width: 44, height: 44)
                    }
                    Button("Test announcement", systemImage: "speaker.wave.2") {
                        OvenSpeaker.shared.announce(String(localized: "Test: the dough timer announcement works."), repeats: 1)
                    }
                }
            } header: {
                Text("Dough")
            } footer: {
                Text("Announces “dough out in 1 hour”, “take the dough out” and “serving” on the selected speaker (e.g. HomePod). Only works while the app is running – keep it open or in the background (e.g. with the oven probe connected). The normal notification always comes.")
            }
            Section {
                Picker("Ingredient columns", selection: $foldColumns) {
                    Text("2").tag(2)
                    Text("3").tag(3)
                }
                Toggle("Show next pizza with ingredients", isOn: $foldShowNext)
            } header: {
                Text("Split view")
            } footer: {
                Text("For the split view of the orders (foldable iPhone in laptop posture): how many columns the ingredients use on the upper screen, and whether the next pizza is shown next to it.")
            }
            Section("Oven") {
                NavigationLink {
                    OvenView()
                } label: {
                    Label("Oven Temperature", systemImage: "thermometer.high")
                }
                NavigationLink {
                    BLEDebugView()
                } label: {
                    Label("Bluetooth Test (Ooni Hub)", systemImage: "antenna.radiowaves.left.and.right")
                }
            }
            Section {
                NavigationLink {
                    IconStudioView()
                } label: {
                    Label("Icon studio", systemImage: "face.smiling")
                }
            } footer: {
                Text("Turn a selfie into a comic-style app icon with an Italian mustache.")
            }
            Section {
                Toggle("Intro animation at start", isOn: $showIntro)
                Button("Play intro", systemImage: "play.circle") { playingIntro = true }
            } footer: {
                Text("When the app starts, the oven heats up and bakes a pizza (about 5 seconds, tap to skip). Not shown with Reduce Motion or when you open the app from a quick action or notification.")
            }
            Section {
                NavigationLink {
                    BackupView()
                } label: {
                    Label("Backup", systemImage: "externaldrive")
                }
                NavigationLink {
                    HomeAssistantSettingsView()
                } label: {
                    Label("Home Assistant", systemImage: "house.badge.wifi")
                }
            } footer: {
                Text("Back up recipes, events and settings. Home Assistant provides the room temperature for proofing.")
            }
            Section {
                NavigationLink {
                    InfoView()
                } label: {
                    Label("Info", systemImage: "info.circle")
                }
            } footer: {
                Text("Version, changelog and pizza counter")
            }
        }
        .fullScreenCover(isPresented: $playingIntro) {
            IntroAnimationView { playingIntro = false }
        }
    }
}

/// Kleiner Farbkreis für die Auswahl der Widget-Farbe (bei „Automatisch“ halb hell, halb dunkel)
private struct WidgetColorSwatch: View {
    let theme: WidgetColorTheme

    var body: some View {
        Group {
            if theme == .automatic {
                HStack(spacing: 0) {
                    WidgetColorTheme.cream.background[0]
                    WidgetColorTheme.charcoal.background[0]
                }
            } else {
                LinearGradient(colors: theme.background, startPoint: .top, endPoint: .bottom)
            }
        }
        .frame(width: 22, height: 22)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.secondary.opacity(0.4), lineWidth: 0.5))
    }
}

/// Vorschau des Widgets in der gewählten Farbe
private struct WidgetColorPreview: View {
    let theme: WidgetColorTheme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = theme.resolved(for: scheme)
        VStack(alignment: .leading, spacing: 4) {
            Label("Dough", systemImage: "timer").font(.caption.bold()).foregroundStyle(colors.doughAccent)
            Text(verbatim: "8× 250 g").font(.headline).foregroundStyle(colors.primary)
            Label("Out of the fridge", systemImage: "refrigerator").font(.caption).foregroundStyle(colors.secondary)
            Text(verbatim: "2:45:10").font(.title3.monospacedDigit().bold()).foregroundStyle(colors.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(LinearGradient(colors: colors.background, startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(maxWidth: 170)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Widget preview"))
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
