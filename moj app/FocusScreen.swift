import SwiftUI

/// The Focus tab: a pomodoro timer with customizable focus and break lengths.
struct FocusScreen: View {
    @Bindable private var timer = FocusTimer.shared
    @State private var showingFocusSettings = false
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                ArrangeableStack(tab: .focus, spacing: Theme.space4, sections: [
                    ArrangeSection("header", L("Naslov", "Title")) { header.padding(.bottom, Theme.space2) },
                    ArrangeSection("timer", L("Časovnik", "Timer")) { timerCard },
                    ArrangeSection("plan", L("Načrt krogov", "Round plan")) { planCard },
                ])
                .padding(.horizontal, Theme.space4)
                .padding(.top, Theme.space2)
                .padding(.bottom, Theme.space8)
            }
            .scrollIndicators(.hidden)
            .background { ScreenBackground() }
            .arrangeable(.focus)
            .navigationTitle(L("Fokus", "Focus"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .sheet(isPresented: $showingFocusSettings) { FocusSettingsView() }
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
            Button(L("Nastavitve fokusa", "Focus settings"), systemImage: "slider.horizontal.3") { showingFocusSettings = true }
                .tint(Theme.textPrimary)
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.space1) {
            Text(L("Danes \(timer.todayCount) od \(timer.dailyGoal) fokusov", "Today \(timer.todayCount) of \(timer.dailyGoal) sessions"))
                .font(.stamp(13))
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())
            Text(L("Fokus", "Focus"))
                .font(.figure(32))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private var timerCard: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let remaining = timer.remaining(at: now)

            VStack(spacing: Theme.space5) {
                // Phase and round
                HStack {
                    Text(timer.phase.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(timer.phase.isBreak ? Theme.positive : Theme.textPrimary)
                        .contentTransition(.opacity)
                    Spacer()
                    Text(L("Krog \(timer.currentRound) od \(timer.roundsBeforeLongBreak)",
                           "Round \(timer.currentRound) of \(timer.roundsBeforeLongBreak)"))
                        .font(.stamp(13))
                        .foregroundStyle(Theme.textSecondary)
                }

                // The dial
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.10), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: timer.progress(at: now))
                        .stroke(timer.phase.isBreak ? Theme.positive : Theme.accent,
                                style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: timer.progress(at: now))

                    VStack(spacing: Theme.space2) {
                        Text(Self.clock(remaining))
                            .font(.stamp(56, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText(countsDown: true))
                            .animation(Theme.quick, value: Int(remaining))
                        Text(statusLine(now: now))
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: 248, height: 248)
                .frame(maxWidth: .infinity)

                roundDots

                // Controls
                HStack(spacing: Theme.space3) {
                    Button { timer.stop() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 28, height: 28)
                    }
                    .appButton(.secondary, circle: true)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(!timer.sessionActive)
                    .accessibilityLabel(L("Ponastavi", "Reset"))

                    Button {
                        if timer.isRunning {
                            timer.pause()
                        } else {
                            if timer.notificationsOn { Task { await TaskReminders.requestAuthorization() } }
                            timer.start()
                        }
                    } label: {
                        Label(primaryTitle, systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.onButton)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .appButton(.primary)
                    .controlSize(.large)

                    Button { timer.skip() } label: {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 28, height: 28)
                    }
                    .appButton(.secondary, circle: true)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(!timer.sessionActive)
                    .accessibilityLabel(L("Preskoči", "Skip"))
                }
            }
            .card()
            .haptic(.impact(weight: .medium), trigger: timer.isRunning)
            .haptic(.success, trigger: timer.phase)
        }
    }

    private var roundDots: some View {
        HStack(spacing: Theme.space2) {
            ForEach(0..<max(timer.roundsBeforeLongBreak, 1), id: \.self) { index in
                let done = index < roundsDoneInCycle
                let current = index == timer.currentRound - 1 && timer.phase == .focus && timer.sessionActive
                Circle()
                    .fill(done ? Theme.accent : Color.primary.opacity(current ? 0.35 : 0.12))
                    .frame(width: 8, height: 8)
            }
        }
        .animation(Theme.animation, value: roundsDoneInCycle)
        .accessibilityHidden(true)
    }

    private var roundsDoneInCycle: Int {
        switch timer.phase {
        case .focus: timer.currentRound - 1
        case .shortBreak: timer.currentRound
        case .longBreak: timer.roundsBeforeLongBreak
        }
    }

    /// The plan at a glance; tapping it opens the settings.
    private var planCard: some View {
        Button { showingFocusSettings = true } label: {
            VStack(alignment: .leading, spacing: Theme.space3) {
                HStack {
                    Text(L("Načrt", "Plan"))
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.textMuted)
                }
                HStack(spacing: Theme.space4) {
                    planItem(L("Fokus", "Focus"), "\(timer.focusMinutes) min")
                    planItem(L("Odmor", "Break"), "\(timer.shortBreakMinutes) min")
                    planItem(L("Dolg odmor", "Long break"), "\(timer.longBreakMinutes) min")
                }
                Text(L("Dolg odmor po vsakih \(timer.roundsBeforeLongBreak) krogih",
                       "Long break after every \(timer.roundsBeforeLongBreak) rounds"))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .card()
        }
        .buttonStyle(PressableStyle())
    }

    private func planItem(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.stamp(17, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Labels

    private var primaryTitle: String {
        if timer.isRunning { return L("Pavza", "Pause") }
        if !timer.sessionActive { return L("Začni", "Start") }
        let full = timer.remaining() >= timer.duration(of: timer.phase) - 0.5
        if full { return timer.phase.isBreak ? L("Začni odmor", "Start break") : L("Začni fokus", "Start focus") }
        return L("Nadaljuj", "Resume")
    }

    private func statusLine(now: Date) -> String {
        guard timer.sessionActive else {
            return L("Pripravljen", "Ready")
        }
        guard timer.isRunning else {
            let waiting = timer.remaining(at: now) >= timer.duration(of: timer.phase) - 0.5
            return waiting ? L("Pripravljeno", "Ready") : L("Na pavzi", "Paused")
        }
        let end = now.addingTimeInterval(timer.remaining(at: now))
        let time = end.formatted(.dateTime.hour().minute().locale(Loc.locale))
        return timer.phase == .focus
            ? L("\(timer.nextPhase.title) ob \(time)", "\(timer.nextPhase.title) at \(time)")
            : L("Fokus ob \(time)", "Focus at \(time)")
    }

    static func clock(_ interval: TimeInterval) -> String {
        let s = max(0, Int(interval.rounded(.up)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Settings

struct FocusSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var timer = FocusTimer.shared

    private let presets: [(name: String, focus: Int, short: Int, long: Int)] = [
        ("25 / 5", 25, 5, 15),
        ("50 / 10", 50, 10, 20),
        ("90 / 20", 90, 20, 30),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Hitre nastavitve", "Presets")) {
                    HStack(spacing: Theme.space2) {
                        ForEach(presets, id: \.name) { preset in
                            let selected = timer.focusMinutes == preset.focus
                                && timer.shortBreakMinutes == preset.short
                                && timer.longBreakMinutes == preset.long
                            Button {
                                withAnimation(Theme.quick) {
                                    timer.apply(focus: preset.focus, shortBreak: preset.short, longBreak: preset.long)
                                }
                            } label: {
                                Text(preset.name)
                                    .font(.stamp(15, weight: .medium))
                                    .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(selected ? Theme.accent : Color.primary.opacity(0.06),
                                                in: .rect(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, Theme.space1)
                }

                Section {
                    minutesStepper(L("Fokus", "Focus"), value: $timer.focusMinutes, range: 1...180)
                    minutesStepper(L("Kratek odmor", "Short break"), value: $timer.shortBreakMinutes, range: 1...60)
                    minutesStepper(L("Dolg odmor", "Long break"), value: $timer.longBreakMinutes, range: 1...90)
                    Stepper(value: $timer.roundsBeforeLongBreak, in: 1...12) {
                        HStack {
                            Text(L("Krogi do dolgega odmora", "Rounds before long break"))
                            Spacer()
                            Text("\(timer.roundsBeforeLongBreak)").font(.stamp(15)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                } header: {
                    Text(L("Časi", "Durations"))
                } footer: {
                    Text(L("Spremembe veljajo od naslednje faze naprej", "Changes apply from the next phase"))
                }

                Section(L("Potek", "Flow")) {
                    Toggle(L("Samodejno začni odmor", "Start breaks automatically"), isOn: $timer.autoStartBreaks)
                    Toggle(L("Samodejno začni fokus", "Start focus automatically"), isOn: $timer.autoStartFocus)
                    Stepper(value: $timer.dailyGoal, in: 1...24) {
                        HStack {
                            Text(L("Dnevni cilj", "Daily goal"))
                            Spacer()
                            Text("\(timer.dailyGoal)").font(.stamp(15)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }

                Section {
                    Toggle(L("Obvestila ob koncu faze", "Notify at the end of each phase"), isOn: $timer.notificationsOn)
                    Toggle(L("Dynamic Island in zaklenjen zaslon", "Dynamic Island and Lock Screen"), isOn: $timer.liveActivityOn)
                } header: {
                    Text(L("Obvestila", "Alerts"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.base)
            .navigationTitle(L("Nastavitve fokusa", "Focus settings"))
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
        .presentationDetents([.large])
    }

    private func minutesStepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue) min").font(.stamp(15)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
