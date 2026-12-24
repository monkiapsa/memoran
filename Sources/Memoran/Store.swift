import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var lists: [TaskList] = []
    @Published var tasks: [TaskItem] = []
    @Published var selection: SidebarItem = .smart(.today)
    @Published var selectedTaskID: UUID?
    @Published var showCompleted = false
    @Published var search = ""
    @Published var focusNewTaskID: UUID?
    #if os(iOS)
    /// iPhonella näkyvä sarake (sivupalkki ↔ lista).
    @Published var compactColumn: NavigationSplitViewColumn = .sidebar
    #endif

    let calendar = CalendarSync()
    let notifier = Notifier()

    private var saveWork: DispatchWorkItem?
    private var syncWork: [UUID: DispatchWorkItem] = [:]

    private let fileURL: URL = {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("Memoran", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("memoran.json")
        // Siirto vanhasta nimestä (Muistio) – tehdään kerran.
        let legacy = support.appendingPathComponent("Muistio/muistio.json")
        if !fm.fileExists(atPath: url.path), fm.fileExists(atPath: legacy.path) {
            try? fm.copyItem(at: legacy, to: url)
        }
        return url
    }()

    init() {
        load()
        if lists.isEmpty {
            let main = TaskList(name: "Muistutukset", colorIndex: 0, symbol: "list.bullet")
            let work = TaskList(name: "Työ", colorIndex: 4, symbol: "briefcase.fill")
            let home = TaskList(name: "Koti", colorIndex: 2, symbol: "house.fill")
            lists = [main, work, home]
            var demo = TaskItem(title: "Kokeile alku- ja lopetusaikaa", listID: main.id)
            let cal = Calendar.current
            demo.start = cal.date(bySettingHour: 14, minute: 0, second: 0, of: Date())
            demo.end = cal.date(bySettingHour: 15, minute: 30, second: 0, of: Date())
            demo.hasTime = true
            demo.notes = "Avaa tiedot oikealta ja laita \"Näytä kalenterissa\" päälle."
            tasks = [demo]
            save()
        }
        notifier.requestAuth()
        upgradeCalendarEventsIfNeeded()
    }

    /// Kalenterimerkintöjen muoto muuttui (URL ilman https://, ✅ valmiisiin):
    /// päivitetään olemassa olevat tapahtumat kerran.
    private static let calendarFormatVersion = 2
    private func upgradeCalendarEventsIfNeeded() {
        let key = "calendarFormatVersion"
        guard UserDefaults.standard.integer(forKey: key) < Self.calendarFormatVersion else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.calendar.refreshStatus()
            guard self.calendar.hasAccess else { return }   // yritetään uudelleen seuraavalla käynnistyksellä
            self.resyncAll()
            UserDefaults.standard.set(Self.calendarFormatVersion, forKey: key)
        }
    }

    // MARK: - Tallennus

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let d = try? dec.decode(AppData.self, from: data) {
            lists = d.lists
            tasks = d.tasks
        }
    }

    func save() {
        saveWork?.cancel()
        let snapshot = AppData(lists: lists, tasks: tasks)
        let url = fileURL
        let work = DispatchWorkItem {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? enc.encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    // MARK: - Haku

    func task(_ id: UUID) -> TaskItem? { tasks.first { $0.id == id } }
    func list(_ id: UUID) -> TaskList? { lists.first { $0.id == id } }
    func color(for t: TaskItem) -> Color { list(t.listID)?.color ?? Retro.ink }

    var allTags: [String] {
        Array(Set(tasks.filter { !$0.isCompleted }.flatMap(\.tags))).sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    var currentTitle: String {
        switch selection {
        case .smart(let s): return s.title
        case .list(let id): return list(id)?.name ?? ""
        case .tag(let t): return "#" + t
        }
    }

    var currentColor: Color {
        switch selection {
        case .smart(let s): return s.color
        case .list(let id): return list(id)?.color ?? Retro.ink
        case .tag: return Retro.listColors[7]
        }
    }

    private func isToday(_ t: TaskItem) -> Bool {
        guard let s = t.start else { return false }
        let endOfToday = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        return s < endOfToday
    }

    func items(for item: SidebarItem, includeCompleted: Bool? = nil, applySearch: Bool = true) -> [TaskItem] {
        let withDone = includeCompleted ?? showCompleted
        var r: [TaskItem]
        switch item {
        case .smart(.today): r = tasks.filter { isToday($0) && (!$0.isCompleted || (withDone && Calendar.current.isDateInToday($0.completedAt ?? .distantPast))) }
        case .smart(.scheduled): r = tasks.filter { $0.start != nil && (withDone || !$0.isCompleted) }
        case .smart(.all): r = tasks.filter { withDone || !$0.isCompleted }
        case .smart(.flagged): r = tasks.filter { $0.flagged && (withDone || !$0.isCompleted) }
        case .smart(.completed): r = tasks.filter { $0.isCompleted }
        case .smart(.calendar): r = tasks.filter { $0.addToCalendar && $0.start != nil && (withDone || !$0.isCompleted) }
        case .list(let id): r = tasks.filter { $0.listID == id && (withDone || !$0.isCompleted) }
        case .tag(let tag): r = tasks.filter { $0.tags.contains(tag) && (withDone || !$0.isCompleted) }
        }
        let q = search.trimmingCharacters(in: .whitespaces)
        if applySearch, !q.isEmpty {
            r = r.filter {
                $0.title.localizedCaseInsensitiveContains(q) || $0.notes.localizedCaseInsensitiveContains(q)
                    || $0.tags.contains { $0.localizedCaseInsensitiveContains(q) }
            }
        }
        return sort(r, for: item)
    }

    private func sort(_ r: [TaskItem], for item: SidebarItem) -> [TaskItem] {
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

    func count(_ item: SidebarItem) -> Int { items(for: item, includeCompleted: item == .smart(.completed), applySearch: false).count }

    var isManualOrder: Bool {
        switch selection {
        case .list, .smart(.all), .smart(.flagged), .tag: return search.isEmpty
        default: return false
        }
    }

    // MARK: - Muokkaus

    @discardableResult
    func addTask(title: String = "") -> TaskItem {
        let listID: UUID
        if case .list(let id) = selection { listID = id } else { listID = lists.first?.id ?? addList(name: "Muistutukset").id }
        var t = TaskItem(title: title, listID: listID)
        switch selection {
        case .smart(.today), .smart(.scheduled):
            t.start = Calendar.current.startOfDay(for: Date())
        case .smart(.calendar):
            t.start = Calendar.current.startOfDay(for: Date())
            t.addToCalendar = true
        case .smart(.flagged): t.flagged = true
        case .tag(let tag): t.tags = [tag]
        default: break
        }
        tasks.append(t)
        save()
        if t.addToCalendar { scheduleSync(t.id, delay: 0.1) }
        return t
    }

    func newTaskAndEdit() {
        let t = addTask()
        selectedTaskID = t.id
        focusNewTaskID = t.id
    }

    /// Valitsee listan sivupalkista; iPhonella siirrytään samalla listanäkymään.
    func select(_ item: SidebarItem) {
        selection = item
        #if os(iOS)
        compactColumn = .detail
        #endif
    }

    func update(_ t: TaskItem, syncDelay: Double = 0.8) {
        guard let i = tasks.firstIndex(where: { $0.id == t.id }) else { return }
        let old = tasks[i]
        guard old != t else { return }
        tasks[i] = t
        save()
        notifier.schedule(t)
        if t.addToCalendar || old.addToCalendar || t.calendarEventID != nil {
            scheduleSync(t.id, delay: syncDelay)
        }
    }

    func scheduleSync(_ id: UUID, delay: Double) {
        syncWork[id]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.syncNow(id) }
        }
        syncWork[id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func syncNow(_ id: UUID) {
        syncWork[id] = nil
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        if tasks[i].addToCalendar && !calendar.hasAccess {
            Task {
                if await calendar.requestAccess() { syncNow(id) }
            }
            return
        }
        let newID = calendar.sync(tasks[i])
        if let j = tasks.firstIndex(where: { $0.id == id }), tasks[j].calendarEventID != newID {
            tasks[j].calendarEventID = newID
            save()
        }
    }

    func toggleComplete(_ id: UUID) {
        guard var t = task(id) else { return }
        if !t.isCompleted, t.repeatRule != .never, let s = t.start, let next = t.repeatRule.next(after: s) {
            // Toistuva: arkistoidaan valmis kopio ja siirretään alkuperäinen seuraavaan kertaan.
            var done = t
            done.id = UUID()
            done.isCompleted = true
            done.completedAt = Date()
            done.repeatRule = .never
            done.addToCalendar = false
            done.calendarEventID = nil
            done.subtasks = done.subtasks.map { var x = $0; x.done = true; return x }
            tasks.append(done)
            let shift = next.timeIntervalSince(s)
            t.start = next
            t.end = t.end?.addingTimeInterval(shift)
            t.subtasks = t.subtasks.map { var x = $0; x.done = false; return x }
            update(t, syncDelay: 0.1)
            return
        }
        t.isCompleted.toggle()
        t.completedAt = t.isCompleted ? Date() : nil
        update(t, syncDelay: 0.1)
    }

    func delete(_ id: UUID) {
        guard let t = task(id) else { return }
        calendar.remove(eventID: t.calendarEventID)
        notifier.cancel(id)
        tasks.removeAll { $0.id == id }
        if selectedTaskID == id { selectedTaskID = nil }
        save()
    }

    func clearCompleted(in item: SidebarItem) {
        for t in items(for: item, includeCompleted: true, applySearch: false) where t.isCompleted { delete(t.id) }
    }

    func move(in visible: [TaskItem], from source: IndexSet, to destination: Int) {
        var ids = visible.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        for (n, id) in ids.enumerated() {
            if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].sortKey = Double(n) }
        }
        save()
    }

    @discardableResult
    func addList(name: String) -> TaskList {
        let symbols = ["list.bullet", "star.fill", "cart.fill", "book.fill", "gamecontroller.fill", "leaf.fill", "car.fill", "music.note"]
        let l = TaskList(name: name, colorIndex: lists.count % Retro.listColors.count, symbol: symbols[lists.count % symbols.count])
        lists.append(l)
        save()
        return l
    }

    func updateList(_ l: TaskList) {
        guard let i = lists.firstIndex(where: { $0.id == l.id }) else { return }
        lists[i] = l
        save()
    }

    func deleteList(_ id: UUID) {
        for t in tasks where t.listID == id { delete(t.id) }
        lists.removeAll { $0.id == id }
        if selection == .list(id) { selection = .smart(.today) }
        save()
    }

    func moveLists(from source: IndexSet, to destination: Int) {
        lists.move(fromOffsets: source, toOffset: destination)
        save()
    }

    // MARK: - Kalenteri

    /// Hakee Kalenterissa tehdyt siirrot takaisin muistutuksiin.
    func pullFromCalendar() {
        calendar.refreshStatus()
        guard calendar.hasAccess else { return }
        var changed = false
        for i in tasks.indices {
            if let updated = calendar.pull(tasks[i]) {
                tasks[i] = updated
                notifier.schedule(updated)
                changed = true
            }
        }
        if changed { save() }
    }

    /// Synkronoi kaikki kalenteriin merkityt (esim. kun kalenteri vaihdetaan asetuksista).
    func resyncAll(moveToNewCalendar: Bool = false) {
        for i in tasks.indices where tasks[i].addToCalendar || tasks[i].calendarEventID != nil {
            if moveToNewCalendar {
                calendar.remove(eventID: tasks[i].calendarEventID)
                tasks[i].calendarEventID = nil
            }
            tasks[i].calendarEventID = calendar.sync(tasks[i])
        }
        save()
    }
}
