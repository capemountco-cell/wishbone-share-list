import Foundation

/// When to remind someone about a gift. Turned into a local notification by `ItemReminders`.
struct ReminderPlan: Equatable {
    enum Repeat: String, CaseIterable, Identifiable {
        case once, daily, weekly, monthly
        var id: String { rawValue }
        var label: String {
            switch self {
            case .once: return "Once"
            case .daily: return "Daily"
            case .weekly: return "Weekly"
            case .monthly: return "Monthly"
            }
        }
    }

    /// The day (time of day ignored).
    var day: Date
    var hour: Int
    var minute: Int
    var repeats: Repeat = .once

    /// The quick times offered as buttons.
    static let quickTimes: [(hour: Int, minute: Int)] = [(9, 0), (12, 0), (15, 0), (18, 0), (20, 0)]

    /// The first moment it goes off.
    func fireDate(calendar: Calendar = .current) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    /// A one-off reminder must be in the future; a repeating one always has a next time.
    func isValid(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard repeats == .once else { return true }
        guard let fire = fireDate(calendar: calendar) else { return false }
        return fire > now
    }

    /// The fields a calendar trigger matches on: everything for once, less as it repeats more often.
    func triggerComponents(calendar: Calendar = .current) -> DateComponents {
        let d = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
        var c = DateComponents()
        c.hour = hour
        c.minute = minute
        switch repeats {
        case .once:
            c.year = d.year
            c.month = d.month
            c.day = d.day
        case .daily:
            break
        case .weekly:
            c.weekday = d.weekday
        case .monthly:
            c.day = d.day
        }
        return c
    }

    /// "Today 8:00 PM", "Tomorrow 9:00 AM", "Fri 3:00 PM", "Every day at 8:00 PM"…
    func summary(now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> String {
        let time = Self.timeText(hour: hour, minute: minute, calendar: calendar, locale: locale)
        switch repeats {
        case .daily:
            return "Every day at \(time)"
        case .weekly:
            return "Every \(Self.format("EEEE", day, calendar, locale)) at \(time)"
        case .monthly:
            let n = calendar.component(.day, from: day)
            return "Monthly on the \(Self.ordinal(n)) at \(time)"
        case .once:
            if calendar.isDate(day, inSameDayAs: now) { return "Today \(time)" }
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(day, inSameDayAs: tomorrow) {
                return "Tomorrow \(time)"
            }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0
            let dayText = (0..<7).contains(days) ? Self.format("EEE", day, calendar, locale) : Self.format("MMM d", day, calendar, locale)
            return "\(dayText) \(time)"
        }
    }

    /// A short form for the Remind button: "Fri 8 PM", "Daily 9 AM".
    func shortSummary(now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> String {
        let time = Self.timeText(hour: hour, minute: minute, calendar: calendar, locale: locale, short: true)
        switch repeats {
        case .daily: return "Daily \(time)"
        case .weekly: return "\(Self.format("EEE", day, calendar, locale))s \(time)"
        case .monthly: return "\(Self.ordinal(calendar.component(.day, from: day))) \(time)"
        case .once:
            if calendar.isDate(day, inSameDayAs: now) { return "Today \(time)" }
            return "\(Self.format("EEE", day, calendar, locale)) \(time)"
        }
    }

    static func timeText(hour: Int, minute: Int, calendar: Calendar = .current, locale: Locale = .current, short: Bool = false) -> String {
        var c = DateComponents()
        c.year = 2001; c.month = 1; c.day = 1; c.hour = hour; c.minute = minute
        let date = calendar.date(from: c) ?? Date()
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(short && minute == 0 ? "j" : "jmm")
        return f.string(from: date)
    }

    private static func format(_ template: String, _ date: Date, _ calendar: Calendar, _ locale: Locale) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    private static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 100, n % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}

/// Which gift a notification is about, carried in its userInfo.
struct ReminderTarget: Equatable, Hashable {
    let listID: UUID
    let itemID: String

    static let prefix = "wb.remind."

    var identifier: String { Self.prefix + itemID }

    var userInfo: [String: String] { ["listID": listID.uuidString, "itemID": itemID] }

    init(listID: UUID, itemID: String) {
        self.listID = listID
        self.itemID = itemID
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let list = (userInfo["listID"] as? String).flatMap(UUID.init(uuidString:)),
              let item = userInfo["itemID"] as? String else { return nil }
        self.init(listID: list, itemID: item)
    }
}
