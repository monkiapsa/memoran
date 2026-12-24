import Foundation
import EventKit
import UserNotifications
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Vie muistutukset Applen Kalenteriin (EventKit) ja lukee sieltä takaisin siirretyt ajat.
@MainActor
final class CalendarSync: ObservableObject {
    let ek = EKEventStore()
    @Published private(set) var status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @Published var calendarID: String? {
        didSet { UserDefaults.standard.set(calendarID, forKey: "calendarID") }
    }
    @Published var defaultDurationMinutes: Int {
        didSet { UserDefaults.standard.set(defaultDurationMinutes, forKey: "defaultDuration") }
    }
    @Published var removeCompletedFromCalendar: Bool {
        didSet { UserDefaults.standard.set(removeCompletedFromCalendar, forKey: "removeCompleted") }
    }
    @Published var addEventAlarms: Bool {
        didSet { UserDefaults.standard.set(addEventAlarms, forKey: "eventAlarms") }
    }
    @Published var lastError: String?

    static let calendarName = "Memoran"
    /// Sovelluksen vanha nimi; tämän niminen oma kalenteri nimetään uudelleen.
    static let legacyCalendarName = "Muistio"

    init() {
        calendarID = UserDefaults.standard.string(forKey: "calendarID")
        let d = UserDefaults.standard.integer(forKey: "defaultDuration")
        defaultDurationMinutes = d == 0 ? 30 : d
        removeCompletedFromCalendar = UserDefaults.standard.bool(forKey: "removeCompleted")
        addEventAlarms = UserDefaults.standard.bool(forKey: "eventAlarms")
    }

    var hasAccess: Bool { status == .fullAccess }

    @discardableResult
    func requestAccess() async -> Bool {
        do {
            _ = try await ek.requestFullAccessToEvents()
        } catch {
            lastError = error.localizedDescription
        }
        status = EKEventStore.authorizationStatus(for: .event)
        return hasAccess
    }

    func refreshStatus() { status = EKEventStore.authorizationStatus(for: .event) }

    var writableCalendars: [EKCalendar] {
        guard hasAccess else { return [] }
        return ek.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    var targetCalendarTitle: String {
        guard hasAccess else { return "–" }
        return targetCalendar()?.title ?? "–"
    }

    func targetCalendar() -> EKCalendar? {
        if let id = calendarID, let c = ek.calendar(withIdentifier: id), c.allowsContentModifications {
            if c.title == Self.legacyCalendarName {
                c.title = Self.calendarName
                try? ek.saveCalendar(c, commit: true)
            }
            return c
        }
        if let c = ek.calendars(for: .event).first(where: { $0.title == Self.calendarName && $0.allowsContentModifications }) {
            calendarID = c.calendarIdentifier
            return c
        }
        if let c = ek.calendars(for: .event).first(where: { $0.title == Self.legacyCalendarName && $0.allowsContentModifications }) {
            c.title = Self.calendarName
            try? ek.saveCalendar(c, commit: true)
            calendarID = c.calendarIdentifier
            return c
        }
        // Luodaan oma "Memoran"-kalenteri samaan lähteeseen (esim. iCloud) kuin oletuskalenteri.
        let c = EKCalendar(for: .event, eventStore: ek)
        c.title = Self.calendarName
        c.cgColor = CGColor(red: 0.93, green: 0.55, blue: 0.10, alpha: 1)
        let sources = [ek.defaultCalendarForNewEvents?.source]
            + ek.sources.filter { $0.sourceType == .calDAV }
            + ek.sources.filter { $0.sourceType == .local }
        for src in sources.compactMap({ $0 }) {
            c.source = src
            do {
                try ek.saveCalendar(c, commit: true)
                calendarID = c.calendarIdentifier
                return c
            } catch { continue }
        }
        return ek.defaultCalendarForNewEvents
    }

    /// Luo, päivittää tai poistaa tehtävää vastaavan kalenteritapahtuman. Palauttaa tapahtuman tunnisteen.
    func sync(_ t: TaskItem) -> String? {
        refreshStatus()
        guard hasAccess else { return t.calendarEventID }

        var existing: EKEvent? = nil
        if let id = t.calendarEventID { existing = ek.event(withIdentifier: id) }

        let wanted = t.addToCalendar && t.start != nil && !(t.isCompleted && removeCompletedFromCalendar)
        if !wanted {
            if let ev = existing {
                do { try ek.remove(ev, span: .futureEvents, commit: true) } catch { lastError = error.localizedDescription }
            }
            return nil
        }
        guard let start = t.start else { return nil }

        let ev = existing ?? EKEvent(eventStore: ek)
        if existing == nil {
            guard let cal = targetCalendar() else { lastError = "Kalenteria ei löytynyt"; return nil }
            ev.calendar = cal
        }
        ev.title = (t.isCompleted ? "✓ " : "") + (t.title.isEmpty ? "Nimetön muistutus" : t.title)
        var notes = t.notes
        if !t.subtasks.isEmpty {
            notes += (notes.isEmpty ? "" : "\n\n") + t.subtasks.map { ($0.done ? "☑ " : "☐ ") + $0.title }.joined(separator: "\n")
        }
        ev.notes = notes.isEmpty ? nil : notes
        ev.url = URL(string: t.url.trimmingCharacters(in: .whitespaces)).flatMap { $0.scheme == nil ? nil : $0 }

        let cal = Calendar.current
        if t.hasTime {
            ev.isAllDay = false
            ev.startDate = start
            ev.endDate = t.end ?? start.addingTimeInterval(TimeInterval(defaultDurationMinutes * 60))
        } else {
            ev.isAllDay = true
            ev.startDate = cal.startOfDay(for: start)
            ev.endDate = cal.startOfDay(for: t.end ?? start)
        }

        ev.recurrenceRules = t.repeatRule.ekRule.map { [$0] }
        if addEventAlarms, t.alert != .none {
            let offset: TimeInterval = t.hasTime ? -Double(t.alert.rawValue * 60) : 9 * 3600 - Double(t.alert.rawValue * 60)
            ev.alarms = [EKAlarm(relativeOffset: offset)]
        } else {
            ev.alarms = nil
        }

        do {
            try ek.save(ev, span: .futureEvents, commit: true)
            lastError = nil
            return ev.eventIdentifier
        } catch {
            lastError = error.localizedDescription
            return t.calendarEventID
        }
    }

    func remove(eventID: String?) {
        guard hasAccess, let id = eventID, let ev = ek.event(withIdentifier: id) else { return }
        try? ek.remove(ev, span: .futureEvents, commit: true)
    }

    /// Jos tapahtumaa on siirretty Kalenterissa, päivitetään muistutus vastaamaan sitä.
    /// Palauttaa päivitetyn tehtävän tai nil jos muutoksia ei ole.
    func pull(_ t: TaskItem) -> TaskItem? {
        guard hasAccess, t.addToCalendar, let id = t.calendarEventID, t.repeatRule == .never, !t.isCompleted else { return nil }
        ek.reset()
        guard let ev = ek.event(withIdentifier: id) else {
            // Tapahtuma poistettu kalenterista → irrotetaan muistutus kalenterista.
            var c = t
            c.addToCalendar = false
            c.calendarEventID = nil
            return c
        }
        var c = t
        let cal = Calendar.current
        if ev.isAllDay {
            c.hasTime = false
            let s = cal.startOfDay(for: ev.startDate)
            let last = cal.startOfDay(for: ev.endDate.addingTimeInterval(-1))
            c.start = s
            c.end = last > s ? last : nil
        } else {
            c.hasTime = true
            c.start = ev.startDate
            let defaultEnd = ev.startDate.addingTimeInterval(TimeInterval(defaultDurationMinutes * 60))
            c.end = (t.end == nil && ev.endDate == defaultEnd) ? nil : ev.endDate
        }
        return c == t ? nil : c
    }

    func openCalendarApp(at date: Date?) {
        #if os(iOS)
        let ts = (date ?? Date()).timeIntervalSinceReferenceDate
        if let url = URL(string: "calshow:\(ts)") { UIApplication.shared.open(url) }
        #else
        if let date {
            let ts = date.timeIntervalSinceReferenceDate
            if let url = URL(string: "ical://ekevent/?date=\(ts)") , NSWorkspace.shared.open(url) { return }
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        #endif
    }

    /// Avaa järjestelmän asetukset, jos kalenterin käyttöoikeus on aiemmin evätty.
    func openPrivacySettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #else
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        #endif
    }
}

/// Paikalliset ilmoitukset hälytyksille.
@MainActor
final class Notifier {
    private var available: Bool { Bundle.main.bundleIdentifier != nil }

    func requestAuth() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func cancel(_ id: UUID) {
        guard available else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    func schedule(_ t: TaskItem) {
        guard available else { return }
        cancel(t.id)
        guard !t.isCompleted, t.alert != .none, let s = t.start else { return }
        let cal = Calendar.current
        let base = t.hasTime ? s : cal.date(bySettingHour: 9, minute: 0, second: 0, of: s)!
        let fire = base.addingTimeInterval(-Double(t.alert.rawValue * 60))
        guard fire > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = t.title.isEmpty ? "Muistutus" : t.title
        var body = Fmt.range(t) ?? ""
        if !t.notes.isEmpty { body += (body.isEmpty ? "" : "\n") + t.notes }
        content.body = body
        content.sound = .default
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let req = UNNotificationRequest(identifier: t.id.uuidString, content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        UNUserNotificationCenter.current().add(req)
    }
}
