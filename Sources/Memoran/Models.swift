import Foundation
import SwiftUI
import EventKit

enum Priority: Int, Codable, CaseIterable, Identifiable {
    case none = 0, low = 1, medium = 2, high = 3
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .none: return "Ei mitään"
        case .low: return "Matala"
        case .medium: return "Keskitaso"
        case .high: return "Korkea"
        }
    }
    var marks: String {
        switch self {
        case .none: return ""
        case .low: return "!"
        case .medium: return "!!"
        case .high: return "!!!"
        }
    }
}

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case never, daily, weekdays, weekly, biweekly, monthly, yearly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .never: return "Ei toistoa"
        case .daily: return "Päivittäin"
        case .weekdays: return "Arkipäivisin"
        case .weekly: return "Viikoittain"
        case .biweekly: return "Joka toinen viikko"
        case .monthly: return "Kuukausittain"
        case .yearly: return "Vuosittain"
        }
    }

    func next(after date: Date) -> Date? {
        let cal = Calendar.current
        switch self {
        case .never: return nil
        case .daily: return cal.date(byAdding: .day, value: 1, to: date)
        case .weekdays:
            var d = date
            repeat { d = cal.date(byAdding: .day, value: 1, to: d)! } while cal.isDateInWeekend(d)
            return d
        case .weekly: return cal.date(byAdding: .day, value: 7, to: date)
        case .biweekly: return cal.date(byAdding: .day, value: 14, to: date)
        case .monthly: return cal.date(byAdding: .month, value: 1, to: date)
        case .yearly: return cal.date(byAdding: .year, value: 1, to: date)
        }
    }

    var ekRule: EKRecurrenceRule? {
        switch self {
        case .never: return nil
        case .daily: return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekdays:
            let days = [2, 3, 4, 5, 6].map { EKRecurrenceDayOfWeek(EKWeekday(rawValue: $0)!) }
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: days,
                                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                                    daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekly: return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
        case .biweekly: return EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil)
        case .monthly: return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
        case .yearly: return EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)
        }
    }
}

enum AlertOffset: Int, Codable, CaseIterable, Identifiable {
    case none = -1, atTime = 0, min5 = 5, min15 = 15, min30 = 30, hour1 = 60, hour2 = 120, day1 = 1440
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .none: return "Ei hälytystä"
        case .atTime: return "Alkaessa"
        case .min5: return "5 min ennen"
        case .min15: return "15 min ennen"
        case .min30: return "30 min ennen"
        case .hour1: return "1 h ennen"
        case .hour2: return "2 h ennen"
        case .day1: return "1 päivä ennen"
        }
    }
}

struct Subtask: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var done = false
}

struct TaskItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var notes = ""
    var url = ""
    var listID: UUID
    var isCompleted = false
    var completedAt: Date? = nil
    var createdAt = Date()
    var flagged = false
    var priority: Priority = .none
    /// nil = ei päivämäärää
    var start: Date? = nil
    var hasTime = false
    /// Lopetusaika (kellonaika) tai -päivä. nil = ei lopetusta.
    var end: Date? = nil
    var alert: AlertOffset = .none
    var repeatRule: RepeatRule = .never
    var addToCalendar = false
    var calendarEventID: String? = nil
    var subtasks: [Subtask] = []
    var tags: [String] = []
    var sortKey: Double = 0

    init(title: String, listID: UUID) {
        self.title = title
        self.listID = listID
        self.sortKey = Date().timeIntervalSince1970
    }

    // Sietävä dekoodaus: puuttuvat kentät saavat oletusarvon.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        listID = try c.decode(UUID.self, forKey: .listID)
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        flagged = try c.decodeIfPresent(Bool.self, forKey: .flagged) ?? false
        priority = try c.decodeIfPresent(Priority.self, forKey: .priority) ?? .none
        start = try c.decodeIfPresent(Date.self, forKey: .start)
        hasTime = try c.decodeIfPresent(Bool.self, forKey: .hasTime) ?? false
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        alert = try c.decodeIfPresent(AlertOffset.self, forKey: .alert) ?? .none
        repeatRule = try c.decodeIfPresent(RepeatRule.self, forKey: .repeatRule) ?? .never
        addToCalendar = try c.decodeIfPresent(Bool.self, forKey: .addToCalendar) ?? false
        calendarEventID = try c.decodeIfPresent(String.self, forKey: .calendarEventID)
        subtasks = try c.decodeIfPresent([Subtask].self, forKey: .subtasks) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        sortKey = try c.decodeIfPresent(Double.self, forKey: .sortKey) ?? 0
    }

    /// Käyttäjän kirjoittama osoite avattavana linkkinä. "www.yle.fi" ja "yle.fi" → https://…
    var link: URL? {
        var s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        let hasScheme = s.range(of: "^([a-zA-Z][a-zA-Z0-9+.-]*://|(mailto|tel|sms|facetime|maps):)",
                                options: [.regularExpression, .caseInsensitive]) != nil
        if !hasScheme { s = "https://" + s }
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased() else { return nil }
        if scheme == "http" || scheme == "https" {
            guard let host = u.host, host.contains(".") || host == "localhost" else { return nil }
        }
        return u
    }

    var isOverdue: Bool {
        guard !isCompleted, let s = start else { return false }
        if hasTime { return (end ?? s) < Date() }
        return Calendar.current.startOfDay(for: end ?? s) < Calendar.current.startOfDay(for: Date())
    }
}

struct TaskList: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var colorIndex: Int
    var symbol: String = "list.bullet"
    var color: Color { Retro.listColors[colorIndex % Retro.listColors.count] }
}

struct AppData: Codable {
    var lists: [TaskList]
    var tasks: [TaskItem]
}

enum SmartList: String, CaseIterable, Identifiable, Hashable {
    case today, scheduled, all, flagged, completed, calendar
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: return "Tänään"
        case .scheduled: return "Ajoitetut"
        case .all: return "Kaikki"
        case .flagged: return "Liputetut"
        case .completed: return "Valmiit"
        case .calendar: return "Kalenterissa"
        }
    }
    var symbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .scheduled: return "calendar"
        case .all: return "tray.full.fill"
        case .flagged: return "flag.fill"
        case .completed: return "checkmark"
        case .calendar: return "calendar.badge.clock"
        }
    }
    var color: Color {
        switch self {
        case .today: return Retro.listColors[0]
        case .scheduled: return Retro.listColors[1]
        case .all: return Color(white: 0.5)
        case .flagged: return Retro.listColors[3]
        case .completed: return Retro.listColors[5]
        case .calendar: return Retro.listColors[4]
        }
    }
}

enum SidebarItem: Hashable {
    case smart(SmartList)
    case list(UUID)
    case tag(String)
}
