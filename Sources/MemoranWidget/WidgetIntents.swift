import AppIntents
import WidgetKit
import UserNotifications

/// Widgetin asetuksissa valittava lista (älylistat + omat listat).
struct ListEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Lista"
    static var defaultQuery = ListEntityQuery()

    var id: String          // SidebarItem.ref, esim. "smart.today" tai "list.<uuid>"
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
    var item: SidebarItem? { SidebarItem(ref: id) }
}

struct ListEntityQuery: EntityQuery {
    func entities(for identifiers: [ListEntity.ID]) async throws -> [ListEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [ListEntity] { all() }

    private func all() -> [ListEntity] {
        let smart: [SmartList] = [.today, .scheduled, .all, .flagged, .calendar]
        let lists = SharedStorage.load()?.lists ?? []
        return smart.map { ListEntity(id: SidebarItem.smart($0).ref, name: $0.title) }
            + lists.map { ListEntity(id: SidebarItem.list($0.id).ref, name: $0.name) }
    }
}

struct SelectListIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Lista"
    static var description = IntentDescription("Valitse lista, jonka muistutukset widget näyttää.")

    @Parameter(title: "Lista")
    var list: ListEntity?

    init() {}
}

/// Widgetin ympyrän napautus: merkitsee muistutuksen valmiiksi.
/// Ajetaan widget-laajennuksessa; Memoran hoitaa kalenterin, kun se seuraavan kerran avataan.
struct ToggleTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Merkitse valmiiksi"
    static var isDiscoverable = false

    @Parameter(title: "Muistutus")
    var taskID: String

    init() {}
    init(taskID: String) { self.taskID = taskID }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID), var data = SharedStorage.load() else { return .result() }
        TaskOps.toggleComplete(id, in: &data.tasks)
        try SharedStorage.write(data)
        // Valmiin (ei-toistuvan) muistutuksen hälytystä ei enää tarvita.
        if let t = data.tasks.first(where: { $0.id == id }), t.isCompleted {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [taskID])
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
