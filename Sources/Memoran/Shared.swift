import Foundation

// Sovelluksen ja widgetin yhteinen koodi: tallennus, suodatus ja valmiiksi merkitseminen.
// Tämä tiedosto, Models.swift ja Theme.swift käännetään myös widget-laajennukseen.

/// Muistutusten JSON-tiedosto. iOS:ssä App Group -kansiossa, jotta widget näkee saman datan.
enum SharedStorage {
    static let appGroup = "group.fi.retromuistio.app"
    static let fileName = "memoran.json"

    static var fileURL: URL {
        let fm = FileManager.default
        #if os(iOS)
        if let group = groupContainer {
            let dir = group.appendingPathComponent("Library/Application Support/Memoran", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appendingPathComponent(fileName)
        }
        #endif
        return appSupportURL
    }

    private static var groupContainer: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    /// Sovelluksen oma kansio (Mac, ja iOS:ssä vanha paikka ennen widgettiä).
    static var appSupportURL: URL {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Memoran", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    /// Siirtää datan vanhoista paikoista (Muistio-nimi, iOS:n oma kansio) kerran nykyiseen paikkaan.
    static func migrateIfNeeded() {
        let fm = FileManager.default
        let url = fileURL
        guard !fm.fileExists(atPath: url.path) else { return }
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let candidates = [groupContainer?.appendingPathComponent(fileName),   // widgetin ensimmäinen testiversio
                          appSupportURL,
                          support.appendingPathComponent("Muistio/muistio.json")].compactMap { $0 }
        for old in candidates where old != url && fm.fileExists(atPath: old.path) {
            if (try? fm.copyItem(at: old, to: url)) != nil { return }
        }
    }

    static func load() -> AppData? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(AppData.self, from: data)
    }

    static func write(_ appData: AppData) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(appData).write(to: fileURL, options: .atomic)
    }
}

/// Listojen suodatus ja lajittelu (sama sovelluksessa ja widgetissä).
enum TaskQuery {
    static func isToday(_ t: TaskItem, now: Date = Date()) -> Bool {
        guard let s = t.start else { return false }
        let endOfToday = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        return s < endOfToday
    }

    static func items(_ item: SidebarItem, in tasks: [TaskItem], includeCompleted withDone: Bool,
                      search: String = "", now: Date = Date()) -> [TaskItem] {
        var r: [TaskItem]
        switch item {
        case .smart(.today): r = tasks.filter { isToday($0, now: now) && (!$0.isCompleted || (withDone && Calendar.current.isDate($0.completedAt ?? .distantPast, inSameDayAs: now))) }
        case .smart(.scheduled): r = tasks.filter { $0.start != nil && (withDone || !$0.isCompleted) }
        case .smart(.all): r = tasks.filter { withDone || !$0.isCompleted }
        case .smart(.flagged): r = tasks.filter { $0.flagged && (withDone || !$0.isCompleted) }
        case .smart(.completed): r = tasks.filter { $0.isCompleted }
        case .smart(.calendar): r = tasks.filter { $0.addToCalendar && $0.start != nil && (withDone || !$0.isCompleted) }
        case .list(let id): r = tasks.filter { $0.listID == id && (withDone || !$0.isCompleted) }
        case .tag(let tag): r = tasks.filter { $0.tags.contains(tag) && (withDone || !$0.isCompleted) }
        }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            r = r.filter {
                $0.title.localizedCaseInsensitiveContains(q) || $0.notes.localizedCaseInsensitiveContains(q)
                    || $0.tags.contains { $0.localizedCaseInsensitiveContains(q) }
            }
        }
        return sort(r, for: item)
    }

    static func sort(_ r: [TaskItem], for item: SidebarItem) -> [TaskItem] {
        switch item {
        case .smart(.completed):
            return r.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        case .smart(.today), .smart(.scheduled), .smart(.calendar):
            return r.sorted {
                if $0.isCompleted != $1.isCompleted { return !$0.isCompleted }
                let a = $0.start ?? .distantFuture, b = $1.start ?? .distantFuture
                if a != b {
                    // Kokopäivän tehtävät ennen kellonajallisia samana päivänä
                    if Calendar.current.isDate(a, inSameDayAs: b), $0.hasTime != $1.hasTime { return !$0.hasTime }
                    return a < b
                }
                return $0.sortKey < $1.sortKey
            }
        default:
            return r.sorted {
                if $0.isCompleted != $1.isCompleted { return !$0.isCompleted }
                return $0.sortKey < $1.sortKey
            }
        }
    }
}

enum TaskOps {
    /// Merkitsee valmiiksi / keskeneräiseksi. Toistuva muistutus: valmis kopio arkistoidaan
    /// ja alkuperäinen siirtyy seuraavaan kertaan.
    static func toggleComplete(_ id: UUID, in tasks: inout [TaskItem], now: Date = Date()) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        var t = tasks[i]
        if !t.isCompleted, t.repeatRule != .never, let s = t.start, let next = t.repeatRule.next(after: s) {
            var done = t
            done.id = UUID()
            done.isCompleted = true
            done.completedAt = now
            done.repeatRule = .never
            done.addToCalendar = false
            done.calendarEventID = nil
            done.subtasks = done.subtasks.map { var x = $0; x.done = true; return x }
            tasks.append(done)
            let shift = next.timeIntervalSince(s)
            t.start = next
            t.end = t.end?.addingTimeInterval(shift)
            t.subtasks = t.subtasks.map { var x = $0; x.done = false; return x }
            tasks[i] = t
            return
        }
        t.isCompleted.toggle()
        t.completedAt = t.isCompleted ? now : nil
        tasks[i] = t
    }
}

/// Listan tunniste merkkijonona (widgetin asetukset ja memoran://-linkit).
extension SidebarItem {
    var ref: String {
        switch self {
        case .smart(let s): return "smart." + s.rawValue
        case .list(let id): return "list." + id.uuidString
        case .tag(let t): return "tag." + t
        }
    }

    init?(ref: String) {
        let parts = ref.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "smart": guard let s = SmartList(rawValue: parts[1]) else { return nil }; self = .smart(s)
        case "list": guard let id = UUID(uuidString: parts[1]) else { return nil }; self = .list(id)
        case "tag": self = .tag(parts[1])
        default: return nil
        }
    }

    /// Avaa listan Memoranissa: memoran://open?list=<ref>
    var deepLink: URL {
        var c = URLComponents()
        c.scheme = "memoran"
        c.host = "open"
        c.queryItems = [URLQueryItem(name: "list", value: ref)]
        return c.url!
    }

    init?(deepLink url: URL) {
        guard url.scheme == "memoran",
              let ref = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "list" })?.value
        else { return nil }
        self.init(ref: ref)
    }
}
