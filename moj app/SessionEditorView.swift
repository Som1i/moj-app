import SwiftData
import SwiftUI

/// Sheet for adding work by hand or editing a saved session.
struct SessionEditorView: View {
    let session: WorkSession?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WorkTimer.rateKey) private var defaultRate: Double = WorkTimer.defaultRate
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    @State private var start: Date
    @State private var end: Date
    @State private var rate: Double?
    @State private var note: String

    init(session: WorkSession? = nil, defaultDay: Date = .now) {
        self.session = session
        let calendar = Calendar.current
        // New entries default to a 9:00–17:00 workday on the chosen day.
        let suggestedStart = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDay) ?? defaultDay
        _start = State(initialValue: session?.start ?? suggestedStart)
        _end = State(initialValue: session?.end ?? suggestedStart.addingTimeInterval(8 * 3600))
        _rate = State(initialValue: session?.rate)
        _note = State(initialValue: session?.note ?? "")
    }

    private var effectiveRate: Double { rate ?? defaultRate }
    private var hours: Double { max(0, end.timeIntervalSince(start)) / 3600 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Theme.space2) {
                        MetaLabel(L("Zaslužek", "Earnings"))
                        Text(Money.format(hours * effectiveRate, code: currency))
                            .font(.figure(32))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText())
                        Text("\(Duration.hoursMinutes(hours)) × \(Money.format(effectiveRate, code: currency))/h")
                            .font(.stamp(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .card()
                    .animation(Theme.animation, value: hours)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section(L("Čas", "Time")) {
                    DatePicker(L("Začetek", "Start"), selection: $start)
                    DatePicker(L("Konec", "End"), selection: $end, in: start...)
                }

                Section(L("Plačilo", "Pay")) {
                    HStack {
                        Text(L("Urna postavka", "Hourly rate"))
                        Spacer()
                        TextField(defaultRate.formatted(.number.precision(.fractionLength(0...2)).locale(Loc.locale)),
                                  value: $rate, format: .number.precision(.fractionLength(0...2)))
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(maxWidth: 100)
                        Text("\(Money.symbol(for: currency))/h")
                            .foregroundStyle(.secondary)
                    }
                    TextField(L("Opomba (npr. projekt ali stranka)", "Note (e.g. project or client)"), text: $note)
                }

                if let session {
                    Section {
                        Button(L("Izbriši vnos", "Delete entry"), role: .destructive) {
                            modelContext.delete(session)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(session == nil ? L("Nov vnos", "New entry") : L("Uredi vnos", "Edit entry"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .onChange(of: start) { old, new in
                // Moving the start keeps the same length of work.
                end = end.addingTimeInterval(new.timeIntervalSince(old))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(hours <= 0)
                }
            }
        }
        .themed()
        .presentationDetents([.large])
    }

    private func save() {
        if let session {
            session.start = start
            session.end = end
            session.rate = effectiveRate
            session.note = note
        } else {
            modelContext.insert(WorkSession(start: start, end: end, rate: effectiveRate, note: note))
        }
        dismiss()
    }
}
