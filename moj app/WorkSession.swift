import Foundation
import SwiftData

/// One stretch of paid work. The hourly rate is saved with the session, so
/// changing your default rate later never rewrites past earnings.
@Model
final class WorkSession {
    var start: Date
    var end: Date
    /// Hourly rate in effect for this session.
    var rate: Double
    var note: String
    var createdAt: Date

    init(start: Date, end: Date, rate: Double, note: String = "") {
        self.start = start
        self.end = max(end, start)
        self.rate = rate
        self.note = note
        self.createdAt = .now
    }

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
    var hours: Double { duration / 3600 }
    var earnings: Double { hours * rate }

    /// Hours of this session that fall inside `interval`.
    func hours(in interval: DateInterval) -> Double {
        let overlapStart = max(start, interval.start)
        let overlapEnd = min(end, interval.end)
        return max(0, overlapEnd.timeIntervalSince(overlapStart)) / 3600
    }

    func earnings(in interval: DateInterval) -> Double {
        hours(in: interval) * rate
    }
}

// MARK: - Analytics

/// The analytics period the user is looking at.
enum EarningsPeriod: String, CaseIterable, Hashable {
    case day, week, month, year

    var title: String {
        switch self {
        case .day: L("Dan", "Day")
        case .week: L("Teden", "Week")
        case .month: L("Mesec", "Month")
        case .year: L("Leto", "Year")
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// The size of one chart column: hours in a day, days in a week or month, months in a year.
    var bucketComponent: Calendar.Component {
        switch self {
        case .day: .hour
        case .week, .month: .day
        case .year: .month
        }
    }
}

/// Totals and chart columns for one period.
struct EarningsSummary {
    let interval: DateInterval
    let buckets: [DateInterval]
    let bucketEarnings: [Double]
    let total: Double
    let hours: Double
    let sessions: [WorkSession]

    init(sessions all: [WorkSession], period: EarningsPeriod, anchor: Date, calendar: Calendar = Loc.calendar) {
        let interval = calendar.dateInterval(of: period.component, for: anchor)
            ?? DateInterval(start: anchor, duration: 86_400)
        self.interval = interval

        // Split the period into equal calendar buckets.
        var buckets: [DateInterval] = []
        var cursor = interval.start
        while cursor < interval.end,
              let next = calendar.date(byAdding: period.bucketComponent, value: 1, to: cursor) {
            buckets.append(DateInterval(start: cursor, end: min(next, interval.end)))
            cursor = next
        }
        self.buckets = buckets

        let relevant = all.filter { $0.end > interval.start && $0.start < interval.end }
        self.sessions = relevant.sorted { $0.start > $1.start }
        // A session counts toward each bucket by how many of its hours fall in it,
        // so a shift past midnight is split across both days.
        self.bucketEarnings = buckets.map { bucket in
            relevant.reduce(0) { $0 + $1.earnings(in: bucket) }
        }
        self.total = relevant.reduce(0) { $0 + $1.earnings(in: interval) }
        self.hours = relevant.reduce(0) { $0 + $1.hours(in: interval) }
    }

    /// Average earnings per hour worked in this period.
    var averageRate: Double? { hours > 0 ? total / hours : nil }

    /// Fractional change against another period's total, or `nil` when there's nothing to compare.
    func change(from previous: EarningsSummary) -> Double? {
        guard previous.total > 0 else { return nil }
        return (total - previous.total) / previous.total
    }
}
