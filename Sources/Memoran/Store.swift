import Foundation
import SwiftUI
#if os(iOS)
import WidgetKit
#endif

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

    init() {
        SharedStorage.migrateIfNeeded()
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
        if let d = SharedStorage.load() {
            lists = d.lists
            tasks = d.tasks
        }
    }

    /// Lukee tiedoston uudelleen (esim. widgetissä ruksitut) ja hoitaa muuttuneiden
    /// muistutusten ilmoitukset ja kalenterin. Kutsutaan, kun sovellus palaa etualalle.
    func reloadFromDisk() {
        // Ei ajeta odottavaa tallennusta uudelleen: se voisi kirjoittaa vanhan tilan widgetin muutosten päälle.
        guard let d = SharedStorage.load() else { return }
        let before = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if d.lists != lists { lists = d.lists }
        guard d.tasks != tasks else { return }
        tasks = d.tasks
        for t in d.tasks where before[t.id] != t {
            notifier.schedule(t)
            if t.addToCalendar || t.calendarEventID != nil { scheduleSync(t.id, delay: 0.2) }
        }
    }

    func save() {
        saveWork?.cancel()
        let snapshot = AppData(lists: lists, tasks: tasks)
        let work = DispatchWorkItem {
            try? SharedStorage.write(snapshot)
            #if os(iOS)
            DispatchQueue.main.async { WidgetCenter.shared.reloadAllTimelines() }
            #endif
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

    func items(for item: SidebarItem, includeCompleted: Bool? = nil, applySearch: Bool = true) -> [TaskItem] {
        TaskQuery.items(item, in: tasks, includeCompleted: includeCompleted ?? showCompleted,
                        search: applySearch ? search : "")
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

    /// Etusivun "Uusi muistutus": valittuun omaan listaan tai ensimmäiseen listaan (ilman päivää),
    /// avaa listan ja uuden muistutuksen tiedot muokattavaksi.
    func newTaskFromHome() {
        let target: SidebarItem
        if case .list = selection { target = selection }
        else { target = .list(lists.first?.id ?? addList(name: "Muistutukset").id) }
        select(target)
        newTaskAndEdit()
    }

    /// Listan vaihtuessa suljetaan tiedot, jos avoin muistutus ei kuulu uuteen listaan.
    func closeDetailIfHidden() {
        guard let id = selectedTaskID else { return }
        if !items(for: selection, includeCompleted: true, applySearch: false).contains(where: { $0.id == id }) {
            selectedTaskID = nil
        }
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
        var all = tasks
        TaskOps.toggleComplete(id, in: &all)
        // Toistuvan muistutuksen arkistoitu kopio lisätään loppuun.
        if all.count > tasks.count { tasks.append(contentsOf: all[tasks.count...]) }
        if let t = all.first(where: { $0.id == id }) { update(t, syncDelay: 0.1) }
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
