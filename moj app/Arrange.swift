import SwiftUI
import UniformTypeIdentifiers

// Edit mode, like rearranging the iPhone home screen: sections wiggle, you drag them into a new
// order or hide them with −, and a glass panel at the bottom tunes motion and looks live.

/// One movable block of a screen.
struct ArrangeSection: Identifiable {
    let id: String
    let title: String
    let content: AnyView

    init(_ id: String, _ title: String, @ViewBuilder content: () -> some View) {
        self.id = id
        self.title = title
        self.content = AnyView(content())
    }
}

extension Appearance {
    /// The user's order for a tab, with any new sections appended in their default place.
    func ordered(_ ids: [String], tab: String) -> [String] {
        let saved = (sectionOrder[tab] ?? []).filter(ids.contains)
        return saved + ids.filter { !saved.contains($0) }
    }

    func isHidden(_ id: String, tab: String) -> Bool { hiddenSections[tab]?.contains(id) ?? false }

    func toggleHidden(_ id: String, tab: String) {
        var hidden = hiddenSections[tab] ?? []
        if let i = hidden.firstIndex(of: id) { hidden.remove(at: i) } else { hidden.append(id) }
        hiddenSections[tab] = hidden
    }

    func move(_ id: String, before target: String, all ids: [String], tab: String) {
        var order = ordered(ids, tab: tab)
        guard id != target, let from = order.firstIndex(of: id) else { return }
        order.remove(at: from)
        let to = order.firstIndex(of: target) ?? order.endIndex
        // Dropping onto the section below you puts you after it, so a short drag down works.
        order.insert(id, at: from <= to ? min(to + 1, order.endIndex) : to)
        sectionOrder[tab] = order
    }

    func resetLayout(tab: String) {
        sectionOrder[tab] = nil
        hiddenSections[tab] = nil
        addedWidgets[tab] = nil
    }

    func widgets(on tab: String) -> [AppWidget] { (addedWidgets[tab] ?? []).compactMap(AppWidget.init(rawValue:)) }

    func toggleWidget(_ widget: AppWidget, on tab: String) {
        var list = addedWidgets[tab] ?? []
        if let i = list.firstIndex(of: widget.rawValue) { list.remove(at: i) } else { list.append(widget.rawValue) }
        addedWidgets[tab] = list
    }
}

/// The built-in sections each tab offers, so the library can list the ones you removed.
/// Filled in as each stack draws; not observed, read when the panel opens.
enum ArrangeRegistry {
    @MainActor static var sections: [String: [(id: String, title: String)]] = [:]
}

/// A screen's sections in the user's order. In edit mode they wiggle, take a drag handle and a −/+.
struct ArrangeableStack: View {
    let tab: AppTab
    var spacing: CGFloat = Theme.space6
    let sections: [ArrangeSection]

    @State private var target: String?
    @State private var moved = 0

    var body: some View {
        let appearance = Appearance.shared
        let placed = appearance.widgets(on: tab.rawValue).map { widget in
            ArrangeSection("widget.\(widget.rawValue)", widget.title) { widget.view }
        }
        let all = sections + placed
        let ids = all.map(\.id)
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let order = appearance.ordered(ids, tab: tab.rawValue)
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(order.enumerated()), id: \.element) { index, id in
                // Removed sections wait in the library (edit panel › Widgets) until you bring them back.
                if let section = byID[id], !appearance.isHidden(id, tab: tab.rawValue) {
                    sectionView(section, index: index, ids: ids)
                }
            }
        }
        .animation(Theme.animation, value: order)
        .animation(Theme.animation, value: appearance.hiddenSections[tab.rawValue] ?? [])
        .animation(Theme.animation, value: appearance.arranging)
        .haptic(.impact(weight: .medium), trigger: moved)
        .onAppear { ArrangeRegistry.sections[tab.rawValue] = sections.map { ($0.id, $0.title) } }
    }

    /// One view in and out of edit mode: only the chrome around the content comes and goes, so the
    /// content keeps its state and doesn't replay its entrance when you tap Done.
    private func sectionView(_ section: ArrangeSection, index: Int, ids: [String]) -> some View {
        let appearance = Appearance.shared
        let arranging = appearance.arranging
        return VStack(alignment: .leading, spacing: Theme.space2) {
            if arranging {
                header(section, ids: ids)
                    .transition(.opacity)
            }
            section.content
                .allowsHitTesting(!arranging)
        }
        .padding(arranging ? Theme.space2 : 0)
        .background {
            RoundedRectangle(cornerRadius: Theme.cardRadius + 6, style: .continuous)
                .strokeBorder(target == section.id ? Theme.accent : Theme.textPrimary.opacity(arranging ? 0.18 : 0),
                              style: StrokeStyle(lineWidth: target == section.id ? 2 : 1, dash: [6, 4]))
        }
        .wiggle(index: index, on: arranging)
        .appearEffect(index)
        .dropDestination(for: String.self) { items, _ in
            guard arranging, let id = items.first, ids.contains(id) else { return false }
            withAnimation(Theme.animation) { appearance.move(id, before: section.id, all: ids, tab: tab.rawValue) }
            moved += 1
            return true
        } isTargeted: { over in
            target = over ? section.id : (target == section.id ? nil : target)
        }
    }

    /// −, title and drag handle. The whole bar is what you drag.
    private func header(_ section: ArrangeSection, ids: [String]) -> some View {
        let appearance = Appearance.shared
        return HStack(spacing: Theme.space2) {
            Button {
                withAnimation(Theme.animation) {
                    if section.id.hasPrefix("widget."),
                       let widget = AppWidget(rawValue: String(section.id.dropFirst("widget.".count))) {
                        appearance.toggleWidget(widget, on: tab.rawValue)
                    } else {
                        appearance.toggleHidden(section.id, tab: tab.rawValue)
                    }
                }
                moved += 1
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Theme.negative, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Odstrani \(section.title)", "Remove \(section.title)"))
            Text(section.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 36, height: 28)
        }
        .contentShape(.rect)
        .draggable(section.id) {
            Text(section.title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Theme.space4)
                .padding(.vertical, Theme.space2)
                .glassEffect(.regular, in: .capsule)
        }
        .accessibilityAction(named: L("Premakni gor", "Move up")) {
            let order = appearance.ordered(ids, tab: tab.rawValue)
            if let i = order.firstIndex(of: section.id), i > 0 {
                appearance.move(section.id, before: order[i - 1], all: ids, tab: tab.rawValue)
            }
        }
    }
}

/// Rotation worked out from the clock, not a repeating animation: a repeatForever transaction
/// leaks into layout changes and sends everything bouncing across the screen.
private struct Wiggle: ViewModifier {
    let index: Int
    let on: Bool
    @State private var width: CGFloat = 300

    func body(content: Content) -> some View {
        let active = on && Appearance.shared.motion != .off
        // After the iPhone home screen jiggle, toned down for big cards: about three swings a second,
        // neighbours swinging opposite ways, edges moving ~0.6 pt whatever the card's width.
        let angle = Double(atan(0.6 / max(width / 2, 1))) * 180 / .pi
        let direction: Double = index.isMultiple(of: 2) ? 1 : -1
        TimelineView(.animation(paused: !active)) { context in
            let t = context.date.timeIntervalSinceReferenceDate * 2 * .pi * 3 + Double(index) * 0.7
            content
                .rotationEffect(.degrees(active ? sin(t) * angle * direction : 0))
                .offset(y: active ? cos(t * 0.5) * 0.25 : 0)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

extension View {
    fileprivate func wiggle(index: Int, on: Bool) -> some View { modifier(Wiggle(index: index, on: on)) }

    /// Adds the edit button to a tab's toolbar and the live tuner panel while editing.
    /// `widgets: false` for screens without movable sections (Calendar): motion and looks only.
    func arrangeable(_ tab: AppTab, widgets: Bool = true) -> some View { modifier(Arrangeable(tab: tab, widgets: widgets)) }
}

private struct Arrangeable: ViewModifier {
    let tab: AppTab
    let widgets: Bool

    func body(content: Content) -> some View {
        let arranging = Appearance.shared.arranging
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(Theme.animation) { Appearance.shared.arranging.toggle() }
                    } label: {
                        Label(arranging ? L("Končaj", "Done") : L("Prilagodi", "Customize"),
                              systemImage: arranging ? "checkmark" : "slider.horizontal.below.square.and.square.filled")
                    }
                    .tint(arranging ? Theme.accent : Theme.textPrimary)
                }
            }
            .overlay(alignment: .bottom) {
                if arranging {
                    TunerPanel(tab: tab, widgets: widgets)
                        .padding(.horizontal, Theme.space3)
                        .padding(.bottom, Theme.space2)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .haptic(.impact(weight: .medium), trigger: arranging)
    }
}

/// The live tuner: everything here changes the app as you drag.
private struct TunerPanel: View {
    let tab: AppTab
    let widgets: Bool
    @Bindable private var appearance = Appearance.shared
    @State private var page: Page = .widgets
    @State private var tabOnly = false
    @State private var expanded = true

    private enum Page: CaseIterable { case widgets, motion, look }

    var body: some View {
        VStack(spacing: Theme.space3) {
            // Grabber: swipe down to tuck the panel into a small pill, up to open it again.
            Capsule()
                .fill(Theme.textMuted.opacity(0.5))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity, minHeight: 14)
                .contentShape(.rect)
            if expanded {
                HStack(spacing: Theme.space2) {
                    Picker("", selection: $page) {
                        if widgets { Text(L("Widgeti", "Widgets")).tag(Page.widgets) }
                        Text(L("Gibanje", "Motion")).tag(Page.motion)
                        Text(L("Videz", "Look")).tag(Page.look)
                    }
                    .pickerStyle(.segmented)
                    doneButton
                }
                ScrollView {
                    VStack(spacing: Theme.space3) {
                        switch page {
                        case .widgets: library
                        case .motion: motion
                        case .look: look
                        }
                    }
                    .padding(.bottom, Theme.space1)
                }
                .frame(maxHeight: 300)
                .scrollIndicators(.hidden)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                HStack(spacing: Theme.space2) {
                    Label(widgets ? L("Povleci sekcije po zaslonu", "Drag sections around")
                                  : L("Prilagajanje", "Customizing"),
                          systemImage: "hand.draw")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    doneButton
                }
            }
        }
        .padding(.horizontal, Theme.space4)
        .padding(.top, Theme.space1)
        .padding(.bottom, Theme.space3)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    let dy = value.translation.height
                    if dy > 30, expanded { withAnimation(Theme.animation) { expanded = false } }
                    if dy < -30, !expanded { withAnimation(Theme.animation) { expanded = true } }
                }
        )
        .onAppear { if !widgets && page == .widgets { page = .motion } }
        .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.rim, lineWidth: 1).allowsHitTesting(false))
        .haptic(trigger: expanded)
    }

    private var doneButton: some View {
        Button(L("Končaj", "Done")) {
            withAnimation(Theme.animation) { appearance.arranging = false }
        }
        .appButton(.primary)
    }

    /// What can go on this tab: the sections you removed from it, then every widget in the app.
    @ViewBuilder private var library: some View {
        let removed = (ArrangeRegistry.sections[tab.rawValue] ?? []).filter { appearance.isHidden($0.id, tab: tab.rawValue) }
        if !removed.isEmpty {
            libraryHeader(L("Odstranjeno s tega taba", "Removed from this tab"))
            ForEach(removed, id: \.id) { section in
                libraryRow(title: section.title, icon: "rectangle.stack", added: false) {
                    appearance.toggleHidden(section.id, tab: tab.rawValue)
                }
            }
        }
        libraryHeader(L("Widgeti", "Widgets"))
        ForEach(AppWidget.allCases) { widget in
            let added = appearance.widgets(on: tab.rawValue).contains(widget)
            libraryRow(title: widget.title, icon: widget.icon, added: added) {
                appearance.toggleWidget(widget, on: tab.rawValue)
            }
        }
    }

    private func libraryHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Theme.space1)
    }

    private func libraryRow(title: String, icon: String, added: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Theme.animation) { action() }
        } label: {
            HStack(spacing: Theme.space3) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Theme.textPrimary.opacity(0.07), in: .rect(cornerRadius: 9, style: .continuous))
                Text(title).font(.subheadline).foregroundStyle(Theme.textPrimary)
                Spacer()
                Image(systemName: added ? "minus.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(added ? Theme.negative : Theme.positive)
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var motion: some View {
        slider(L("Hitrost", "Speed"), value: $appearance.motionSpeed, range: 0.4...2.5, text: String(format: "%.1f×", appearance.motionSpeed))
        slider(L("Odboj", "Bounce"), value: $appearance.motionBounce, range: 0...0.45, text: "\(Int(appearance.motionBounce * 100)) %")
        slider(L("Zamik vstopa", "Entrance stagger"), value: $appearance.entranceStagger, range: 0...0.15, text: "\(Int(appearance.entranceStagger * 1000)) ms")
        slider(L("Stisk ob dotiku", "Press depth"), value: $appearance.pressDepth, range: 0...0.1, text: "\(Int(appearance.pressDepth * 100)) %")
        segmented(L("Vstop", "Entrance"), selection: $appearance.entrance, EntranceStyle.allCases) { $0.title }
        segmented(L("Odkljukanje", "Tick"), selection: $appearance.checkStyle, CheckStyle.allCases) { $0.title }
        toggle(L("Številke štejejo", "Counting numbers"), isOn: $appearance.countingNumbers)
        toggle(L("Animacije", "Animations"), isOn: Binding(get: { appearance.motion == .smooth },
                                                            set: { appearance.motion = $0 ? .smooth : .off }))
        toggle(L("Haptika", "Haptics"), isOn: $appearance.haptics)
        HStack {
            Button(L("Ponastavi gibanje", "Reset motion")) { withAnimation(Theme.animation) { appearance.resetMotion() } }
            Spacer()
            Button(L("Ponastavi sekcije", "Reset sections")) { withAnimation(Theme.animation) { appearance.resetLayout(tab: tab.rawValue) } }
        }
        .font(.footnote.weight(.medium))
        .tint(Theme.negative)
    }

    /// Everything about the look. "Ta tab" writes overrides for the tab you're on; "Skupno" leaves
    /// the option following the shared look.
    @ViewBuilder private var look: some View {
        segmented(L("Velja za", "Applies to"), selection: $tabOnly, [false, true]) {
            $0 ? L("Samo \(tab.title)", "Only \(tab.title)") : L("Vse tabe", "All tabs")
        }
        accentRow
        if resolved(\.accentPreset, \.accentPreset) == .custom {
            ColorPicker(L("Barva poudarka", "Accent colour"), selection: colorBinding(\.customAccent, \.customAccent), supportsOpacity: false)
                .font(.footnote)
        }
        scoped(L("Kartice", "Cards"), option(\.surface, \.surface), SurfaceStyle.allCases) { $0.title }
        scoped(L("Ozadje", "Background"), option(\.background, \.background), BackgroundStyle.allCases) { $0.title }
        if !tabOnly {
            slider(L("Moč sija", "Glow strength"), value: $appearance.glowIntensity, range: 0...2, text: "\(Int(appearance.glowIntensity * 100)) %")
            segmented(L("Sij", "Glow"), selection: $appearance.twoGlows, [false, true]) { $0 ? L("Dve barvi", "Two colours") : L("Ena barva", "One colour") }
            HStack {
                ColorPicker(appearance.twoGlows ? L("Barva 1", "Colour 1") : L("Barva sija", "Glow colour"),
                            selection: Binding(get: { Theme.glow }, set: { appearance.glowColor = $0 }),
                            supportsOpacity: false)
                if appearance.twoGlows {
                    ColorPicker(L("Barva 2", "Colour 2"),
                                selection: Binding(get: { Theme.glow2 }, set: { appearance.glowColor2 = $0 }),
                                supportsOpacity: false)
                        .padding(.leading, Theme.space3)
                }
            }
            .font(.footnote)
            if appearance.glowColor != nil || appearance.glowColor2 != nil {
                Button(L("Privzete barve sija", "Default glow colours")) {
                    appearance.glowColor = nil
                    appearance.glowColor2 = nil
                }
                .font(.footnote)
            }
        }
        scoped(L("Gumbi", "Buttons"), option(\.buttonLook, \.buttonLook), ButtonLook.allCases) { $0.title }
        menu(L("Barva gumbov", "Button colour"), option(\.buttonTint, \.buttonTint), ButtonTint.allCases) { $0.title }
        if resolved(\.buttonTint, \.buttonTint) == .custom {
            ColorPicker(L("Barva gumbov po meri", "Custom button colour"), selection: colorBinding(\.buttonCustom, \.buttonCustom), supportsOpacity: false)
                .font(.footnote)
        }
        scoped(L("Pisava", "Font"), option(\.font, \.font), FontChoice.allCases) { $0.title }
        scoped(L("Besedilo", "Text"), option(\.textSize, \.textSize), TextSize.allCases) { $0.title }
        slider(L("Zaobljenost", "Roundness"),
               value: Binding(get: { resolved(\.cornerRadius, \.cornerRadius) }, set: { option(\.cornerRadius, \.cornerRadius).wrappedValue = $0 }),
               range: 8...32, text: "\(Int(resolved(\.cornerRadius, \.cornerRadius)))")
        if !tabOnly {
            segmented(L("Tema", "Theme"), selection: $appearance.themeMode, ThemeMode.allCases) { $0.title }
            segmented(L("Grafi", "Charts"), selection: $appearance.chart, ChartStyle.allCases) { $0.title }
        }
        Button(tabOnly ? L("Ponastavi \(tab.title)", "Reset \(tab.title)") : L("Ponastavi ves videz", "Reset all appearance")) {
            withAnimation(Theme.animation) {
                if tabOnly { appearance.tabStyles[tab.rawValue] = nil } else { appearance.reset() }
                appearance.activeTab = nil
            }
        }
        .font(.footnote.weight(.medium))
        .tint(Theme.negative)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accentRow: some View {
        let selection = option(\.accentPreset, \.accentPreset)
        return HStack(spacing: Theme.space2) {
            if tabOnly {
                swatch(selected: selection.wrappedValue == nil, fill: AnyShapeStyle(Color.clear), dashed: true) { selection.wrappedValue = nil }
            }
            ForEach(AccentPreset.allCases) { preset in
                swatch(selected: selection.wrappedValue == preset,
                       fill: preset.color.map { AnyShapeStyle($0) }
                           ?? AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center))) {
                    selection.wrappedValue = preset
                }
            }
        }
        .padding(.vertical, Theme.space1)
    }

    private func swatch(selected: Bool, fill: AnyShapeStyle, dashed: Bool = false, action: @escaping () -> Void) -> some View {
        Button { withAnimation(Theme.animation) { action() } } label: {
            Circle()
                .fill(fill)
                .overlay { if dashed { Circle().strokeBorder(Theme.textMuted, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])) } }
                .frame(width: 24, height: 24)
                .overlay(Circle().strokeBorder(Theme.textPrimary.opacity(selected ? 1 : 0), lineWidth: 2).padding(-3))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    // MARK: Scoped bindings: the shared value, or this tab's override (nil = follows the shared one).

    private var tabKey: String? { tabOnly ? tab.rawValue : nil }

    private func option<T>(_ shared: ReferenceWritableKeyPath<Appearance, T>, _ local: WritableKeyPath<TabStyle, T?>) -> Binding<T?> {
        Binding {
            if let tabKey { return appearance.tabStyles[tabKey]?[keyPath: local] }
            return appearance[keyPath: shared]
        } set: { value in
            withAnimation(Theme.animation) {
                if let tabKey {
                    var style = appearance.tabStyles[tabKey] ?? TabStyle()
                    style[keyPath: local] = value
                    appearance.tabStyles[tabKey] = style.isEmpty ? nil : style
                    // The tab on screen only resolves its own look while it has one (see ContentView).
                    appearance.activeTab = style.isEmpty ? nil : tabKey
                } else if let value {
                    appearance[keyPath: shared] = value
                }
            }
        }
    }

    private func resolved<T>(_ shared: KeyPath<Appearance, T>, _ local: KeyPath<TabStyle, T?>) -> T {
        tabKey.flatMap { appearance.tabStyles[$0]?[keyPath: local] } ?? appearance[keyPath: shared]
    }

    private func colorBinding(_ shared: ReferenceWritableKeyPath<Appearance, Color>, _ local: WritableKeyPath<TabStyle, [Double]?>) -> Binding<Color> {
        Binding {
            tabKey.flatMap { appearance.tabStyles[$0]?[keyPath: local] }.flatMap { Appearance.color(rgba: $0) } ?? appearance[keyPath: shared]
        } set: { color in
            if let tabKey {
                var style = appearance.tabStyles[tabKey] ?? TabStyle()
                style[keyPath: local] = Appearance.rgba(color)
                appearance.tabStyles[tabKey] = style
                appearance.activeTab = tabKey
            } else {
                appearance[keyPath: shared] = color
            }
        }
    }

    private func scoped<T: Hashable>(_ title: String, _ selection: Binding<T?>, _ all: [T], label: @escaping (T) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote)
            Picker(title, selection: selection) {
                if tabOnly { Text(L("Skupno", "Shared")).tag(T?.none) }
                ForEach(all, id: \.self) { Text(label($0)).tag(T?.some($0)) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func menu<T: Hashable>(_ title: String, _ selection: Binding<T?>, _ all: [T], label: @escaping (T) -> String) -> some View {
        Picker(title, selection: selection) {
            if tabOnly { Text(L("Skupno", "Shared")).tag(T?.none) }
            ForEach(all, id: \.self) { Text(label($0)).tag(T?.some($0)) }
        }
        .font(.footnote)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, text: String) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title).font(.footnote)
                Spacer()
                Text(text).font(.stamp(12)).foregroundStyle(Theme.textSecondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func segmented<T: Hashable>(_ title: String, selection: Binding<T>, _ all: [T], label: @escaping (T) -> String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote)
            Picker(title, selection: selection) {
                ForEach(all, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn).font(.footnote)
    }
}
