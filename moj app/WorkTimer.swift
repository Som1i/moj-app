import SwiftData
import SwiftUI

/// Stored settings and the live work timer. The timer keeps only its start time
/// (in `@AppStorage`), so it keeps counting even if the app is closed.
enum WorkTimer {
    static let startKey = "workTimerStart"
    static let rateKey = "hourlyRate"
    static let currencyKey = "currencyCode"

    static let defaultRate: Double = 15
    static let defaultCurrency = "EUR"
    static let currencies = ["EUR", "USD", "GBP", "CHF"]

    /// Ends the running timer and saves it as a work session.
    /// Runs shorter than a minute are treated as accidental taps and not saved.
    static func stop(startedAt start: Double, rate: Double, in context: ModelContext) {
        guard start > 0 else { return }
        let startDate = Date(timeIntervalSince1970: start)
        guard Date.now.timeIntervalSince(startDate) >= 60 else { return }
        context.insert(WorkSession(start: startDate, end: .now, rate: rate))
    }
}

// MARK: - Formatting

enum Money {
    static func format(_ value: Double, code: String) -> String {
        // One format everywhere: always two decimals.
        value.formatted(.currency(code: code).precision(.fractionLength(2)).locale(Loc.locale))
    }

    static func symbol(for code: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Loc.locale
        formatter.currencyCode = code
        return formatter.currencySymbol ?? code
    }
}

enum Duration {
    /// "3 h 25 min", "45 min".
    static func hoursMinutes(_ hours: Double) -> String {
        let totalMinutes = Int((hours * 60).rounded())
        let h = totalMinutes / 60, m = totalMinutes % 60
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// "01:23:45".
    static func clock(_ interval: TimeInterval) -> String {
        let s = max(0, Int(interval))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}

// MARK: - Live counter above the tab bar

struct LiveTimerAccessory: View {
    let onOpen: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @AppStorage(WorkTimer.startKey) private var timerStart: Double = 0
    @AppStorage(WorkTimer.rateKey) private var rate: Double = WorkTimer.defaultRate
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = timerStart > 0 ? context.date.timeIntervalSince1970 - timerStart : 0
            HStack(spacing: Theme.space3) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 8, height: 8)

                if placement != .inline {
                    Text(Duration.clock(elapsed))
                        .font(.stamp(15))
                        .foregroundStyle(Theme.textSecondary)
                }

                Text(Money.format(elapsed / 3600 * rate, code: currency))
                    .font(.stamp(15, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())

                Spacer(minLength: 0)

                Button {
                    withAnimation(Theme.animation) {
                        WorkTimer.stop(startedAt: timerStart, rate: rate, in: modelContext)
                        timerStart = 0
                    }
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 32, height: 32)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Ustavi merjenje", "Stop timer"))
            }
            .padding(.horizontal, Theme.space4)
            .contentShape(.rect)
            .onTapGesture(perform: onOpen)
            .animation(Theme.animation, value: Int(elapsed))
        }
    }
}

// MARK: - Settings sheet

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var loc = Loc.shared
    @AppStorage(AppTab.dockKey) private var dockRaw: String = AppTab.defaultDock
    @AppStorage(WorkTimer.rateKey) private var rate: Double = WorkTimer.defaultRate
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        AppearanceView()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("Videz", "Appearance"))
                                Text(L("Barva, tema, pisava, graf, gibanje", "Color, theme, font, chart, motion"))
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        } icon: {
                            Image(systemName: "paintpalette")
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }

                Section {
                    ForEach(AppTab.sections) { tab in
                        Toggle(isOn: dockBinding(for: tab)) {
                            Label(tab.title, systemImage: tab.icon)
                        }
                        .disabled(AppTab.dock(from: dockRaw) == [tab]
                                  || (!AppTab.dock(from: dockRaw).contains(tab) && AppTab.dock(from: dockRaw).count >= AppTab.maxDock))
                    }
                } header: {
                    Text(L("Zavihki v doku", "Tabs in the dock"))
                } footer: {
                    Text(L("Izberi do 4 zavihke. Skriti so še vedno dosegljivi z gumbom + spodaj desno", "Pick up to 4 tabs. Hidden ones are still one tap away from the + button at the bottom right"))
                }

                Section(L("Jezik", "Language")) {
                    Picker(L("Jezik aplikacije", "App language"), selection: $loc.preference) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.title).tag(language)
                        }
                    }
                }

                Section {
                    HStack {
                        Text(L("Urna postavka", "Hourly rate"))
                        Spacer()
                        TextField("0", value: $rate, format: .number.precision(.fractionLength(0...2)))
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 100)
                        Text("\(Money.symbol(for: currency))/h")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Picker(L("Valuta", "Currency"), selection: $currency) {
                        ForEach(WorkTimer.currencies, id: \.self) { code in
                            Text("\(code) (\(Money.symbol(for: code)))").tag(code)
                        }
                    }
                } header: {
                    Text(L("Zaslužek", "Earnings"))
                } footer: {
                    Text(L("Nova postavka velja za nove vnose. Pretekli vnosi obdržijo postavko, s katero so bili shranjeni.", "A new rate applies to new entries. Past entries keep the rate they were saved with."))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(L("Nastavitve", "Settings"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                        .tint(Theme.accent)
                }
            }
        }
        .themed()
        .presentationDetents([.medium, .large])
    }

    private func dockBinding(for tab: AppTab) -> Binding<Bool> {
        Binding {
            AppTab.dock(from: dockRaw).contains(tab)
        } set: { on in
            var dock = AppTab.dock(from: dockRaw)
            if on {
                dock.append(tab)
            } else if dock.count > 1 {
                dock.removeAll { $0 == tab }
            }
            // Keep the dock in the standard order.
            dockRaw = AppTab.sections.filter(dock.contains).map(\.rawValue).joined(separator: ",")
        }
    }
}
