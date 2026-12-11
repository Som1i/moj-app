import SwiftData
import SwiftUI

/// The earnings tab: the period's total and chart, a live work timer, and the entries.
struct EarningsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkSession.start, order: .reverse) private var allSessions: [WorkSession]

    @AppStorage(WorkTimer.startKey) private var timerStart: Double = 0
    @AppStorage(WorkTimer.rateKey) private var rate: Double = WorkTimer.defaultRate
    @AppStorage(WorkTimer.currencyKey) private var currency: String = WorkTimer.defaultCurrency

    @State private var period: EarningsPeriod = .month
    @State private var anchor = Date.now
    @State private var selectedBucket: Int?
    @State private var editor: SessionRoute?
    @State private var showingSettings = false

    private var calendar: Calendar { Loc.calendar }

    var body: some View {
        let summary = EarningsSummary(sessions: allSessions, period: period, anchor: anchor)
        let previous = EarningsSummary(sessions: allSessions, period: period, anchor: shifted(anchor, by: -1))

        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .earnings, spacing: Theme.space4, sections: [
                    ArrangeSection("header", L("Naslov in obdobje", "Title and period")) {
                        VStack(alignment: .leading, spacing: Theme.space4) {
                            header
                            Picker(L("Obdobje", "Period"), selection: $period.animation(Theme.animation)) {
                                ForEach(EarningsPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .haptic(trigger: period)
                        }
                    },
                    ArrangeSection("total", L("Skupaj in graf", "Total and chart")) {
                        VStack(alignment: .leading, spacing: Theme.space4) {
                            totalCard(summary, change: summary.change(from: previous))
                            statsRow(summary)
                        }
                    },
                    ArrangeSection("timer", L("Merilec dela", "Work timer")) { timerCard },
                    ArrangeSection("sessions", L("Vnosi", "Entries")) {
                        sessionsSection(summary).padding(.top, Theme.space4)
                    },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .arrangeable(.earnings)
            .navigationTitle(L("Zaslužek", "Earnings"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .onChange(of: period) { selectedBucket = nil }
            .onChange(of: anchor) { selectedBucket = nil }
            .sheet(item: $editor) { route in
                switch route {
                case .new(let day): SessionEditorView(defaultDay: day)
                case .edit(let session): SessionEditorView(session: session)
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(L("Nastavitve", "Settings"), systemImage: "gearshape") { showingSettings = true }
                .tint(Theme.textPrimary)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { editor = .new(defaultDayForNewEntry) } label: {
                Image(systemName: "plus").foregroundStyle(Theme.onButton)
            }
            .accessibilityLabel(L("Dodaj vnos", "Add entry"))
                .appButton(.primary)
                .foregroundStyle(Theme.onButton)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.space1) {
                Text(L("Postavka \(Money.format(rate, code: currency))/h", "Rate \(Money.format(rate, code: currency))/h"))
                    .font(.stamp(13))
                    .foregroundStyle(Theme.textSecondary)
                Text(periodTitle(summaryInterval))
                    .font(.figure(32))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .onTapGesture { withAnimation(Theme.animation) { anchor = .now } }
            }
            Spacer()
            GlassEffectContainer(spacing: Theme.space2) {
                HStack(spacing: Theme.space2) {
                    stepButton(L("Prejšnje obdobje", "Previous period"), icon: "chevron.left", by: -1)
                    stepButton(L("Naslednje obdobje", "Next period"), icon: "chevron.right", by: 1)
                }
            }
        }
        .padding(.bottom, Theme.space2)
        .haptic(trigger: anchor)
    }

    private func stepButton(_ title: String, icon: String, by value: Int) -> some View {
        Button { step(value) } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 24, height: 24)
        }
        .appButton(.secondary, circle: true)
        .buttonBorderShape(.circle)
        .accessibilityLabel(title)
    }

    // MARK: - Cards

    /// The one rich moment: the period's total over its chart.
    private func totalCard(_ summary: EarningsSummary, change: Double?) -> some View {
        let selected = selectedBucket.flatMap { summary.buckets.indices.contains($0) ? $0 : nil }
        let shownValue = selected.map { summary.bucketEarnings[$0] } ?? summary.total

        return VStack(alignment: .leading, spacing: Theme.space4) {
            VStack(alignment: .leading, spacing: Theme.space2) {
                MetaLabel(selected.map { bucketTitle(summary.buckets[$0]) } ?? L("Zasluženo", "Earned"))
                Text(Money.format(shownValue, code: currency))
                    .font(.figure(44))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                ChangeText(change: change, comparedTo: comparisonLabel)
            }

            EarningsChart(
                values: summary.bucketEarnings,
                selectedIndex: $selectedBucket,
                labels: bucketLabels(summary.buckets)
            )
            .frame(height: 160)
        }
        .card()
        .animation(Theme.animation, value: shownValue)
    }

    private func statsRow(_ summary: EarningsSummary) -> some View {
        HStack(spacing: Theme.space3) {
            stat(L("Ure", "Hours"), value: Duration.hoursMinutes(summary.hours))
            stat(L("Na uro", "Per hour"), value: Money.format(summary.averageRate ?? rate, code: currency))
            stat(L("Vnosi", "Entries"), value: "\(summary.sessions.count)")
        }
    }

    private func stat(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.space1) {
            MetaLabel(label)
            Text(value)
                .font(.figure(17))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .card(padding: Theme.space4)
    }

    /// The second moment: a punch-clock readout while the timer runs.
    private var timerCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let running = timerStart > 0
            let elapsed = running ? context.date.timeIntervalSince1970 - timerStart : 0

            HStack(alignment: .center, spacing: Theme.space4) {
                VStack(alignment: .leading, spacing: Theme.space1) {
                    HStack(spacing: Theme.space2) {
                        if running {
                            Circle().fill(Theme.accent).frame(width: 8, height: 8)
                        }
                        MetaLabel(running ? L("Delo teče", "Working") : L("Merilnik dela", "Work timer"))
                    }
                    if running {
                        Text(Duration.clock(elapsed))
                            .font(.stamp(28))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText())
                        Text(Money.format(elapsed / 3600 * rate, code: currency))
                            .font(.stamp(15))
                            .foregroundStyle(Theme.accent)
                            .contentTransition(.numericText())
                    } else {
                        Text(L("Zaženi, ko začneš delati", "Start it when you start working"))
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                        Text(L("Šteje po \(Money.format(rate, code: currency))/h", "Counts at \(Money.format(rate, code: currency))/h"))
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)

                Group {
                    if running {
                        Button {
                            withAnimation(Theme.animation) {
                                WorkTimer.stop(startedAt: timerStart, rate: rate, in: modelContext)
                                timerStart = 0
                            }
                        } label: {
                            Label(L("Ustavi", "Stop"), systemImage: "stop.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .appButton(.secondary)
                    } else {
                        Button {
                            withAnimation(Theme.animation) { timerStart = Date.now.timeIntervalSince1970 }
                        } label: {
                            Label(L("Začni", "Start"), systemImage: "play.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.onButton)
                        }
                        .appButton(.primary)
                    }
                }
                .controlSize(.large)
            }
            .card()
            .haptic(.impact(weight: .medium), trigger: running)
        }
    }

    private func sessionsSection(_ summary: EarningsSummary) -> some View {
        VStack(alignment: .leading, spacing: Theme.space2) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Vnosi", "Entries"))
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if !summary.sessions.isEmpty {
                    Text("\(summary.sessions.count)")
                        .font(.stamp(13))
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.horizontal, Theme.space1)
            .padding(.bottom, Theme.space1)

            if summary.sessions.isEmpty {
                VStack(alignment: .leading, spacing: Theme.space1) {
                    Text(L("V tem obdobju ni vnosov", "No entries in this period"))
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L("Zaženi merilnik ali dodaj delo s tipko +", "Start the timer or add work with +"))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .card()
            } else {
                ForEach(summary.sessions) { session in
                    Button { editor = .edit(session) } label: {
                        SessionRow(session: session, currency: currency)
                    }
                    .buttonStyle(PressableStyle())
                    .contextMenu {
                        Button(L("Uredi", "Edit"), systemImage: "pencil") { editor = .edit(session) }
                        Button(L("Izbriši", "Delete"), systemImage: "trash", role: .destructive) {
                            withAnimation(Theme.animation) { modelContext.delete(session) }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Labels

    private var summaryInterval: DateInterval {
        calendar.dateInterval(of: period.component, for: anchor) ?? DateInterval(start: anchor, duration: 86_400)
    }

    private var comparisonLabel: String {
        switch period {
        case .day: L("glede na prejšnji dan", "vs previous day")
        case .week: L("glede na prejšnji teden", "vs last week")
        case .month: L("glede na prejšnji mesec", "vs last month")
        case .year: L("glede na prejšnje leto", "vs last year")
        }
    }

    private func periodTitle(_ interval: DateInterval) -> String {
        let locale = Loc.locale
        switch period {
        case .day:
            return interval.start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)).capitalizedFirst
        case .week:
            let last = interval.end.addingTimeInterval(-1)
            return "\(interval.start.formatted(.dateTime.day().month(.abbreviated).locale(locale))) – \(last.formatted(.dateTime.day().month(.abbreviated).locale(locale)))"
        case .month:
            return interval.start.formatted(.dateTime.month(.wide).year().locale(locale)).capitalizedFirst
        case .year:
            return interval.start.formatted(.dateTime.year().locale(locale))
        }
    }

    private func bucketTitle(_ bucket: DateInterval) -> String {
        let locale = Loc.locale
        switch period {
        case .day:
            return "\(bucket.start.formatted(.dateTime.hour().minute().locale(locale))) – \(bucket.end.formatted(.dateTime.hour().minute().locale(locale)))"
        case .week, .month:
            return bucket.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale)).capitalizedFirst
        case .year:
            return bucket.start.formatted(.dateTime.month(.wide).locale(locale)).capitalizedFirst
        }
    }

    private func bucketLabels(_ buckets: [DateInterval]) -> [Int: String] {
        let locale = Loc.locale
        var labels: [Int: String] = [:]
        for (index, bucket) in buckets.enumerated() {
            switch period {
            case .day where index % 6 == 0:
                labels[index] = bucket.start.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(locale))
            case .week:
                labels[index] = bucket.start.formatted(.dateTime.weekday(.narrow).locale(locale))
            case .month where index % 7 == 0:
                labels[index] = "\(calendar.component(.day, from: bucket.start))"
            case .year where index % 3 == 0:
                labels[index] = bucket.start.formatted(.dateTime.month(.abbreviated).locale(locale))
            default:
                break
            }
        }
        return labels
    }

    // MARK: - Navigation

    private func shifted(_ date: Date, by value: Int) -> Date {
        calendar.date(byAdding: period.component, value: value, to: date) ?? date
    }

    private func step(_ value: Int) {
        withAnimation(Theme.animation) { anchor = shifted(anchor, by: value) }
    }

    /// A new manual entry lands on today if it's in view, otherwise on the period's first day.
    private var defaultDayForNewEntry: Date {
        let interval = calendar.dateInterval(of: period.component, for: anchor)
        if let interval, interval.contains(.now) { return .now }
        return interval?.start ?? .now
    }
}

// MARK: - Supporting views

private enum SessionRoute: Identifiable {
    case new(Date)
    case edit(WorkSession)

    var id: String {
        switch self {
        case .new(let date): "new-\(date.timeIntervalSince1970)"
        case .edit(let session): "edit-\(session.persistentModelID.hashValue)"
        }
    }
}

/// One entry, like a timesheet line: date, note, clock range, and the amount.
private struct SessionRow: View {
    let session: WorkSession
    let currency: String

    var body: some View {
        let locale = Loc.locale
        HStack(spacing: Theme.space3) {
            VStack(spacing: 0) {
                Text(verbatim: "\(Loc.calendar.component(.day, from: session.start))")
                    .font(.figure(17))
                    .foregroundStyle(Theme.textPrimary)
                Text(session.start.formatted(.dateTime.month(.abbreviated).locale(locale)))
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
            }
            .frame(width: 44, height: 44)
            .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(session.note.isEmpty ? L("Delo", "Work") : session.note)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(session.start.formatted(.dateTime.hour().minute().locale(locale)))–\(session.end.formatted(.dateTime.hour().minute().locale(locale))) · \(Duration.hoursMinutes(session.hours))")
                    .font(.stamp(13))
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 0)

            Text(Money.format(session.earnings, code: currency))
                .font(.stamp(15))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, Theme.space3)
        .frame(minHeight: 64)
        .surface(cornerRadius: Theme.rowRadius)
        .contentShape(.rect(cornerRadius: Theme.rowRadius))
    }
}

#Preview {
    let container = try! ModelContainer(
        for: TaskItem.self, WorkSession.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let calendar = Calendar.current
    for dayOffset in 0..<40 where dayOffset % 7 < 5 {
        let day = calendar.date(byAdding: .day, value: -dayOffset, to: .now)!
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        container.mainContext.insert(
            WorkSession(start: start, end: start.addingTimeInterval(Double(4 + dayOffset % 5) * 3600), rate: 18)
        )
    }
    return EarningsScreen().modelContainer(container)
}
