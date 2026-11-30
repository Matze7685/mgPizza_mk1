//
//  OvenView.swift
//  mgPizza_mk1
//

import Charts
import SwiftUI

/// Live-Temperatur des Ooni-Hubs mit Zieltemperatur-Alarm.
struct OvenView: View {
    @EnvironmentObject var monitor: OvenMonitor

    var body: some View {
        List {
            Section {
                HStack {
                    Circle()
                        .fill(monitor.lastUpdate.map { Date().timeIntervalSince($0) < 10 } == true ? Color.green : Color.gray)
                        .frame(width: 10, height: 10)
                    Text(monitor.status.isEmpty ? String(localized: "Not connected") : monitor.status)
                    Spacer()
                    Button(monitor.isActive ? LocalizedStringKey("Stop") : "Connect") {
                        monitor.isActive ? monitor.stop() : monitor.start()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(monitor.isActive ? .red : .green)
                }
            } footer: {
                Text("Close the Ooni app first – the hub accepts only one connection. Keep this app running in the background to get the alarm.")
            }

            // Fühler 1 immer, weitere nur wenn eingesteckt
            ForEach(0..<OoniHub.probeCount, id: \.self) { probe in
                if probe == 0 || monitor.temperatures[probe] != nil {
                    probeSection(probe)
                }
            }

            if !monitor.history.isEmpty { curveSection }
            hubTimerSection
            Section {
                Toggle("Temperature in Dynamic Island", isOn: $monitor.showLiveActivity)
            } footer: {
                Text("Shows probe 1 and the expected ready time on the Lock Screen and in the Dynamic Island while the hub is connected.")
            }
            Section {
                Picker("When the oven heats up", selection: $monitor.doughTimerMode) {
                    Text("Show temperature in the dough timer").tag(OvenDoughTimerMode.combine)
                    Text("Hide dough timers").tag(OvenDoughTimerMode.hide)
                    Text("Change nothing").tag(OvenDoughTimerMode.off)
                }
                if monitor.doughTimersHidden {
                    Button("Show dough timers again", systemImage: "timer") {
                        monitor.showDoughTimersAgain()
                    }
                }
            } header: {
                Text("Dough timers on the Lock Screen")
            } footer: {
                if monitor.doughTimersHidden {
                    Text("The oven is heating up, so the dough timers (out of the fridge, serving) were removed from the Lock Screen. Knead timers stay.")
                } else {
                    Text("As soon as the hub is connected and the oven heats up (over 100 °C or climbing quickly): either the oven temperature is shown in the dough timer (out of the fridge, serving) instead of a separate oven display, or the dough timers are removed from the Lock Screen. Knead timers stay.")
                }
            }
            speakerSection
        }
        .navigationTitle("Oven Temperature")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Temperaturkurve der letzten Zeit mit Ziellinie
    var curveSection: some View {
        Section {
            Chart {
                ForEach(monitor.history) { sample in
                    LineMark(x: .value("Time", sample.date), y: .value("°C", sample.celsius))
                        .foregroundStyle(by: .value("Probe", String(localized: "Probe \(sample.probe + 1)")))
                        .interpolationMethod(.monotone)
                }
                RuleMark(y: .value("Target", monitor.target0))
                    .foregroundStyle(.green.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Target \(Int(monitor.target0)) °C").font(.caption2).foregroundStyle(.green)
                    }
            }
            .chartLegend(monitor.history.contains { $0.probe > 0 } ? .visible : .hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .frame(height: 180)
            .padding(.vertical, 4)
        } header: {
            Text("Heating curve")
        } footer: {
            Text("Last 2 hours. The ready time is estimated from the last 4 minutes.")
        }
    }

    var hubTimerSection: some View {
        Section {
            Toggle("Remind 5 min before auto-off", isOn: $monitor.hubReminder)
            if let off = monitor.hubOffDate {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, off.timeIntervalSince(context.date))
                    LabeledContent("Hub turns off in") {
                        Text(Duration.seconds(remaining.rounded(.up)), format: .time(pattern: .minuteSecond))
                            .monospacedDigit()
                            .foregroundStyle(remaining < OvenMonitor.hubWarningLead ? .red : .primary)
                    }
                }
                Button("I pressed the hub button", systemImage: "arrow.counterclockwise") {
                    monitor.resetHubTimer()
                }
            }
        } header: {
            Text("Hub auto-off (45 min)")
        } footer: {
            Text("Counted from the first connection. If you switched the hub on earlier, the real time may be shorter.")
        }
    }

    var speakerSection: some View {
        Section {
            Toggle("Announce alarm on speaker", isOn: $monitor.speakAlarm)
            if monitor.speakAlarm {
                HStack {
                    Text("Output")
                    Spacer()
                    AirPlayPicker()
                        .frame(width: 44, height: 44)
                }
                Button("Test announcement", systemImage: "speaker.wave.2") {
                    OvenSpeaker.shared.announce(String(localized: "Test: the pizza oven alarm works."), repeats: 1)
                }
            }
        } header: {
            Text("HomePod")
        } footer: {
            Text("Tap the AirPlay icon and choose your HomePod. The app must stay connected to the hub (running in the background) for the announcement.")
        }
    }

    /// „Bereit um 20:41 (in 12 Min.) · +18 °C/Min.“
    @ViewBuilder
    func forecast(_ probe: Int) -> some View {
        if let temp = monitor.temperatures[probe], temp < monitor.target(probe) {
            if let ready = monitor.readyDate(probe), let rate = monitor.heatingRate(probe) {
                let minutes = max(1, Int(ready.timeIntervalSinceNow / 60))
                Text("Ready ≈ \(ready.formatted(date: .omitted, time: .shortened)) (in \(minutes) min) · +\(Int(rate.rounded())) °C/min")
                    .font(.callout.weight(.semibold)).foregroundStyle(.orange)
            } else if let rate = monitor.heatingRate(probe), rate < 1 {
                Text("Temperature is not rising – check the flame.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Estimating ready time …").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    func probeSection(_ probe: Int) -> some View {
        let temp = monitor.temperatures[probe]
        let target = monitor.target(probe)
        Section("Probe \(probe + 1)") {
            VStack(spacing: 8) {
                if let temp {
                    Text("\(Int(temp)) °C")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(temp >= target ? .green : .orange)
                    ProgressView(value: min(max(temp / target, 0), 1))
                        .tint(temp >= target ? .green : .orange)
                    forecast(probe)
                } else {
                    Text("– – –")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(monitor.isActive ? LocalizedStringKey("No probe plugged in") : "Not connected")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)

            Toggle("Alarm", isOn: probe == 0 ? $monitor.alarm0 : $monitor.alarm1)
            Stepper("Target: \(Int(target)) °C",
                    value: probe == 0 ? $monitor.target0 : $monitor.target1,
                    in: 50...550, step: 10) { editing in
                if !editing { monitor.rearm(probe) }
            }
        }
    }
}

#Preview {
    NavigationStack { OvenView() }
        .environmentObject(OvenMonitor())
}
