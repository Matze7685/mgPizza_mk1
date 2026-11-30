//
//  PizzaLiveActivity.swift
//  PizzaWidget (Widget Extension)
//
//  Anzeige in Dynamic Island und auf dem Sperrbildschirm.
//

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PizzaWidgetBundle: WidgetBundle {
    var body: some Widget {
        PizzaLiveActivity()
        PizzaStatusWidget()
    }
}

struct PizzaLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PizzaActivityAttributes.self) { context in
            // Sperrbildschirm / Banner
            HStack(spacing: 12) {
                Image(systemName: context.state.symbol)
                    .font(.title)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading) {
                    Text(context.state.title).font(.headline)
                    Text(context.state.subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let temperature = context.state.temperature {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(temperature) °C")
                            .font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
                            .foregroundStyle(ovenColor(context.state))
                        if context.state.hasCountdown == true {
                            Self.countdown(context.state.endDate).font(.caption)
                        }
                    }
                } else {
                    Self.countdown(context.state.endDate)
                        .font(.system(.title, design: .rounded).weight(.semibold))
                }
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.6))
            .activitySystemActionForegroundColor(.orange)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.symbol)
                        .font(.title2)
                        .foregroundStyle(.orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let temperature = context.state.temperature {
                        Text("\(temperature) °C")
                            .font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit()
                            .foregroundStyle(ovenColor(context.state))
                    } else {
                        Self.sizedCountdown(context.state.endDate,
                                       font: .system(.title2, design: .rounded).weight(.semibold))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading) {
                        Text(context.state.title).font(.headline)
                        Text(context.state.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: context.state.symbol)
                    .foregroundStyle(.orange)
            } compactTrailing: {
                if let temperature = context.state.temperature {
                    Text("\(temperature)°")
                        .font(.system(.body, design: .rounded).weight(.semibold)).monospacedDigit()
                        .foregroundStyle(ovenColor(context.state))
                } else {
                    // iOS misst Text(timerInterval:) zu schmal, die letzte Ziffer wird abgeschnitten
                    // („23:5“). Ein unsichtbarer Platzhalter in Maximallänge und gleicher Schrift legt
                    // die Breite fest, passend zu jeder Schriftgröße und jedem Gerät.
                    CompactCountdown(end: context.state.endDate)
                }
            } minimal: {
                Image(systemName: context.state.symbol)
                    .foregroundStyle(.orange)
            }
        }
    }

    /// Ofen: grün, sobald das Ziel erreicht ist
    private func ovenColor(_ state: PizzaActivityAttributes.ContentState) -> Color {
        if let temperature = state.temperature, let target = state.target, temperature >= target { return .green }
        return .orange
    }

    private static func countdown(_ end: Date, scales: Bool = true) -> some View {
        let now = Date()
        return Text(timerInterval: now...max(end, now), countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(scales ? 0.7 : 1)
    }

    /// Kompakter Countdown rechts in der Island.
    /// Auf Geräten mit schmaler (z. B. senkrechter) Island meldet iOS `isDynamicIslandLimitedInWidth`;
    /// dann steht nur ein ca. 28 pt breiter Bereich zur Verfügung. Dort keine feste Breite erzwingen,
    /// sondern kleine Schrift, die sich bei Bedarf weiter verkleinert, damit die ganze Zeit sichtbar bleibt.
    private struct CompactCountdown: View {
        let end: Date
        @Environment(\.isDynamicIslandLimitedInWidth) private var limitedWidth

        var body: some View {
            if limitedWidth {
                let now = Date()
                Text(timerInterval: now...max(end, now), countsDown: true)
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(.orange)
            } else {
                PizzaLiveActivity.sizedCountdown(end, font: .system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(.orange)
            }
        }
    }

    /// Countdown mit fester Breite: Ein unsichtbarer Platzhalter („0:00:00“, ab zehn Stunden
    /// „00:00:00“) in derselben Schrift bestimmt den Platz, der echte Timer liegt rechtsbündig darüber.
    fileprivate static func sizedCountdown(_ end: Date, font: Font) -> some View {
        Text(placeholder(end))
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .opacity(0)
            .overlay(alignment: .trailing) {
                // Kein fixedSize: Text(timerInterval:) möchte sonst so breit wie möglich werden
                // und rutscht aus der Island heraus (dann ist gar keine Zeit mehr zu sehen).
                countdown(end)
                    .font(font)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
    }

    /// Längste mögliche Anzeige für die verbleibende Zeit (Ziffern sind dank monospacedDigit gleich breit)
    private static func placeholder(_ end: Date) -> String {
        let remaining = end.timeIntervalSinceNow
        // iOS zeigt den Timer je nach Version auch unter einer Stunde als „0:17:20“,
        // daher immer Platz für Stunden reservieren.
        return remaining >= 36_000 ? "00:00:00" : "0:00:00"
    }
}
