import WidgetKit
import SwiftUI
import AppIntents

@main
struct MemoranWidgetBundle: WidgetBundle {
    var body: some Widget { MemoranListWidget() }
}

struct MemoranListWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "MemoranList", intent: SelectListIntent.self, provider: Provider()) { entry in
            MemoranWidgetView(entry: entry)
                .containerBackground(for: .widget) { Retro.paper }
        }
        .configurationDisplayName("Memoran")
        .description("Valitun listan muistutukset – keskikokoisessa ja isossa myös Tänään. Ruksi valmiiksi suoraan widgetistä.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Data

struct WidgetSection {
    let item: SidebarItem
    let title: String
    let symbol: String
    let color: Color
    let count: Int
    let tasks: [TaskItem]
}

struct MemoranEntry: TimelineEntry {
    let date: Date
    let primary: WidgetSection?
    let secondary: WidgetSection?
    let listColors: [UUID: Color]
    let hasData: Bool
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MemoranEntry { .sample }

    func snapshot(for configuration: SelectListIntent, in context: Context) async -> MemoranEntry {
        let e = entry(for: configuration, family: context.family, now: Date())
        return e.hasData ? e : .sample
    }

    func timeline(for configuration: SelectListIntent, in context: Context) async -> Timeline<MemoranEntry> {
        let now = Date()
        let cal = Calendar.current
        // Päivitys keskiyöllä (Tänään vaihtuu) ja tunnin välein (myöhässä-väri).
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        let next = min(midnight, now.addingTimeInterval(3600))
        return Timeline(entries: [entry(for: configuration, family: context.family, now: now)], policy: .after(next))
    }

    private func entry(for config: SelectListIntent, family: WidgetFamily, now: Date) -> MemoranEntry {
        guard let data = SharedStorage.load() else {
            return MemoranEntry(date: now, primary: nil, secondary: nil, listColors: [:], hasData: false)
        }
        // Oletus: pienessä Tänään, isommissa ensimmäinen oma lista + Tänään.
        var primaryItem = config.list?.item
            ?? (family == .systemSmall ? .smart(.today) : data.lists.first.map { .list($0.id) } ?? .smart(.all))
        var primary = Self.section(primaryItem, data: data, now: now)
        if primary == nil {   // valittu lista on poistettu
            primaryItem = .smart(.today)
            primary = Self.section(primaryItem, data: data, now: now)
        }
        var secondary: WidgetSection? = nil
        if family != .systemSmall {
            secondary = Self.section(primaryItem == .smart(.today) ? .smart(.scheduled) : .smart(.today), data: data, now: now)
        }
        let colors = Dictionary(data.lists.map { ($0.id, $0.color) }, uniquingKeysWith: { a, _ in a })
        return MemoranEntry(date: now, primary: primary, secondary: secondary, listColors: colors, hasData: true)
    }

    static func section(_ item: SidebarItem, data: AppData, now: Date) -> WidgetSection? {
        let title: String, symbol: String, color: Color
        switch item {
        case .smart(let s): title = s.title; symbol = s.symbol; color = s.color
        case .list(let id):
            guard let l = data.lists.first(where: { $0.id == id }) else { return nil }
            title = l.name; symbol = l.symbol; color = l.color
        case .tag(let t): title = "#" + t; symbol = "number"; color = Retro.listColors[7]
        }
        let items = TaskQuery.items(item, in: data.tasks, includeCompleted: false, now: now)
        return WidgetSection(item: item, title: title, symbol: symbol, color: color,
                             count: items.count, tasks: Array(items.prefix(8)))
    }
}

extension MemoranEntry {
    static var sample: MemoranEntry {
        let listID = UUID()
        let cal = Calendar.current
        func t(_ title: String, hour: Int?) -> TaskItem {
            var x = TaskItem(title: title, listID: listID)
            if let hour { x.start = cal.date(bySettingHour: hour, minute: 0, second: 0, of: Date()); x.hasTime = true }
            return x
        }
        let list = WidgetSection(item: .list(listID), title: "Koti", symbol: "house.fill", color: Retro.listColors[2],
                                 count: 3, tasks: [t("Osta maitoa", hour: nil), t("Vie roskat", hour: nil), t("Soita äidille", hour: 18)])
        let today = WidgetSection(item: .smart(.today), title: "Tänään", symbol: SmartList.today.symbol, color: SmartList.today.color,
                                  count: 2, tasks: [t("Palaveri", hour: 10), t("Soita äidille", hour: 18)])
        return MemoranEntry(date: Date(), primary: list, secondary: today, listColors: [listID: Retro.listColors[2]], hasData: true)
    }
}

// MARK: - Näkymät

struct MemoranWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MemoranEntry

    var body: some View {
        if !entry.hasData {
            VStack(spacing: 6) {
                Image(systemName: "checklist").font(.system(size: 24))
                Text("Avaa Memoran kerran, niin muistutukset näkyvät tässä.")
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Retro.faded)
        } else {
            switch family {
            case .systemSmall:
                if let p = entry.primary {
                    SectionView(section: p, rows: 4, colors: entry.listColors)
                        .widgetURL(p.item.deepLink)
                }
            case .systemLarge:
                VStack(alignment: .leading, spacing: 10) {
                    linked(entry.primary, rows: 6)
                    Rectangle().fill(Retro.line).frame(height: 1)
                    linked(entry.secondary, rows: 6)
                }
            default:
                HStack(alignment: .top, spacing: 12) {
                    linked(entry.primary, rows: 4)
                    Rectangle().fill(Retro.line).frame(width: 1)
                    linked(entry.secondary, rows: 4)
                }
            }
        }
    }

    @ViewBuilder
    private func linked(_ section: WidgetSection?, rows: Int) -> some View {
        if let section {
            Link(destination: section.item.deepLink) {
                SectionView(section: section, rows: rows, colors: entry.listColors)
            }
        }
    }
}

struct SectionView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let section: WidgetSection
    let rows: Int
    let colors: [UUID: Color]

    /// Listan kuvake. Täysväritilassa kuten sovelluksessa (valkoinen kuvake värillisessä pallossa);
    /// sävytetyssä / läpinäkyvässä kotinäytössä pelkkä kuvake, ettei se sulaudu yksiväriseen palloon.
    @ViewBuilder
    private var listIcon: some View {
        if renderingMode == .fullColor {
            ZStack {
                Circle().fill(section.color)
                Image(systemName: section.symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 21, height: 21)
        } else {
            Image(systemName: section.symbol)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 21, height: 21)
                .widgetAccentable()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                listIcon
                Text(section.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(section.color)
                    .lineLimit(1)
                    .widgetAccentable()
                Spacer(minLength: 2)
                Text("\(section.count)")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Retro.ink)
            }
            if section.tasks.isEmpty {
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal")
                    Text("Ei muistutuksia")
                }
                .font(.system(size: 11))
                .foregroundStyle(Retro.faded)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            } else {
                ForEach(section.tasks.prefix(rows)) { t in
                    WidgetTaskRow(task: t, color: colors[t.listID] ?? section.color)
                }
                if section.count > rows {
                    Text("+\(section.count - rows) muuta")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Retro.faded)
                        .padding(.leading, 23)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct WidgetTaskRow: View {
    let task: TaskItem
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            // Napautus merkitsee valmiiksi (interaktiivinen widget, iOS 17).
            Button(intent: ToggleTaskIntent(taskID: task.id.uuidString)) {
                Circle()
                    .stroke(color, lineWidth: 1.6)
                    .frame(width: 16, height: 16)
                    .padding(1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if task.priority != .none {
                Text(task.priority.marks)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Retro.alarm)
            }
            Text(task.title.isEmpty ? "Nimetön" : task.title)
                .font(.system(size: 12.5))
                .foregroundStyle(Retro.ink)
                .lineLimit(1)
            Spacer(minLength: 2)
            if let when = Self.shortWhen(task) {
                Text(when)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(task.isOverdue ? Retro.alarm : Retro.faded)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            if task.flagged {
                Image(systemName: "flag.fill").font(.system(size: 9)).foregroundStyle(Retro.listColors[3])
            }
        }
    }

    /// Lyhyt ajankohta: tänään kellonaika, muuten päivä ("29.12.").
    static func shortWhen(_ t: TaskItem) -> String? {
        guard let s = t.start else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(s) { return t.hasTime ? Fmt.time(s) : nil }
        if cal.isDateInTomorrow(s) { return t.hasTime ? "huom. " + Fmt.time(s) : "huom." }
        let f = DateFormatter()
        f.locale = Fmt.fi
        f.dateFormat = "d.M."
        return f.string(from: s)
    }
}
