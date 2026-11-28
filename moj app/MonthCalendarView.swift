import SwiftUI

/// A month grid. The selected day sits on a solid accent circle that slides from
/// day to day; today is marked in the accent color.
struct MonthCalendarView: View {
    let month: Date
    @Binding var selectedDate: Date
    /// Colors of the open tasks on each day (keyed by start of day), drawn as dots.
    let taskColors: [Date: [Color]]

    @Namespace private var selectionNamespace
    private var calendar: Calendar { Loc.calendar }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: Theme.space2) {
            weekdayHeader

            LazyVGrid(columns: columns, spacing: Theme.space1) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .haptic(trigger: selectedDate)
    }

    // MARK: - Pieces

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol.capitalizedFirst)
                    .font(.footnote)
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 20)
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day)
        let dots = taskColors[calendar.startOfDay(for: day)] ?? []

        return Button {
            withAnimation(Theme.animation) { selectedDate = day }
        } label: {
            VStack(spacing: 2) {
                Text(verbatim: "\(calendar.component(.day, from: day))")
                    .font(.figure(16, weight: isSelected || isToday ? .medium : .regular))
                    .foregroundStyle(isSelected ? Theme.onAccent : (isToday ? Theme.accent : Theme.textPrimary))

                HStack(spacing: 2) {
                    ForEach(Array(dots.prefix(3).enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(isSelected ? Theme.onAccent : color)
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(width: 40, height: 44)
            .background {
                if isSelected {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 40, height: 40)
                        .matchedGeometryEffect(id: "selection", in: selectionNamespace)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Calendar math

    /// The month's days, padded with leading `nil`s so day 1 lands under its weekday.
    private var days: [Date?] {
        guard
            let interval = calendar.dateInterval(of: .month, for: month),
            let count = calendar.range(of: .day, in: .month, for: month)?.count
        else { return [] }

        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        let monthDays = (0..<count).compactMap {
            calendar.date(byAdding: .day, value: $0, to: interval.start)
        }
        return Array(repeating: nil, count: leading) + monthDays
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
