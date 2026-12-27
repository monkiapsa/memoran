import SwiftUI

struct TaskListView: View {
    @EnvironmentObject var store: Store
    @State private var newTitle = ""
    @FocusState private var addFocused: Bool

    private struct Section_: Identifiable {
        let id: String
        let title: String
        let tint: Color?
        let items: [TaskItem]
    }

    private var sections: [Section_] {
        let items = store.items(for: store.selection)
        let cal = Calendar.current
        switch store.selection {
        case .smart(.today):
            let overdue = items.filter { !$0.isCompleted && $0.start.map { cal.startOfDay(for: $0) < cal.startOfDay(for: Date()) } == true }
            let allDay = items.filter { !overdue.contains($0) && !$0.hasTime }
            let timed = items.filter { !overdue.contains($0) && $0.hasTime }
            return [
                Section_(id: "o", title: "Myöhässä", tint: Retro.alarm, items: overdue),
                Section_(id: "a", title: "Koko päivän", tint: nil, items: allDay),
                Section_(id: "t", title: "Aikataulutetut", tint: nil, items: timed),
            ].filter { !$0.items.isEmpty }
        case .smart(.scheduled), .smart(.calendar):
            let groups = Dictionary(grouping: items) { cal.startOfDay(for: $0.start ?? .distantFuture) }
            return groups.keys.sorted().map { d in
                let past = d < cal.startOfDay(for: Date())
                return Section_(id: "\(d.timeIntervalSince1970)", title: Fmt.longDay(d), tint: past ? Retro.alarm : nil, items: groups[d]!)
            }
        case .smart(.all):
            return store.lists.compactMap { l in
                let its = items.filter { $0.listID == l.id }
                return its.isEmpty ? nil : Section_(id: l.id.uuidString, title: l.name, tint: l.color, items: its)
            }
        default:
            return [Section_(id: "main", title: "", tint: nil, items: items)]
        }
    }

    private var showListName: Bool {
        if case .list = store.selection { return false }
        if store.selection == .smart(.all) { return false }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            let secs = sections
            if secs.allSatisfy({ $0.items.isEmpty }) {
                emptyState
            } else {
                List {
                    ForEach(secs) { sec in
                        if !sec.title.isEmpty {
                            sectionTitle(sec)
                                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 2, trailing: 16))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                        ForEach(sec.items) { t in
                            TaskRow(task: t, showList: showListName)
                                .listRowInsets(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { store.delete(t.id) } label: { Label("Poista", systemImage: "trash") }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { store.toggleComplete(t.id) } label: {
                                        Label(t.isCompleted ? "Kesken" : "Valmis", systemImage: "checkmark")
                                    }
                                    .tint(Retro.listColors[2])
                                    Button { var x = t; x.flagged.toggle(); store.update(x) } label: {
                                        Label(t.flagged ? "Poista lippu" : "Liputa", systemImage: "flag")
                                    }
                                    .tint(Retro.listColors[3])
                                }
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                        .onMove(perform: store.isManualOrder ? { store.move(in: sec.items, from: $0, to: $1) } : nil)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                #if os(macOS)
                .onDeleteCommand {
                    if let id = store.selectedTaskID { store.delete(id) }
                }
                #endif
            }
            quickAdd
        }
        .background(Retro.paper)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.currentTitle)
                    .font(Retro.title(28))
                    .foregroundStyle(store.currentColor)
                Spacer()
                Text("\(store.items(for: store.selection).filter { !$0.isCompleted }.count)")
                    .font(Retro.title(28))
                    .foregroundStyle(store.currentColor)
            }
            HStack(spacing: 10) {
                if store.selection != .smart(.completed) {
                    Toggle("Näytä valmiit", isOn: $store.showCompleted).toggleStyle(RetroCheckStyle())
                }
                let doneCount = store.items(for: store.selection, includeCompleted: true, applySearch: false).filter(\.isCompleted).count
                if doneCount > 0, store.showCompleted || store.selection == .smart(.completed) {
                    Button("Tyhjennä \(doneCount) valmista") { store.clearCompleted(in: store.selection) }
                        .buttonStyle(.plain)
                        .font(Retro.body(11))
                        .foregroundStyle(Retro.faded)
                        .underline()
                }
                Spacer()
                if store.selection != .smart(.completed) {
                    Button { store.newTaskAndEdit() } label: { Label("Uusi", systemImage: "plus") }
                        .buttonStyle(RetroButtonStyle())
                        .help("Uusi muistutus (⌘N)")
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Retro.line).frame(height: 1) }
    }

    private func sectionTitle(_ sec: Section_) -> some View {
        HStack(spacing: 8) {
            Text(sec.title)
                .font(Retro.title(13))
                .foregroundStyle(sec.tint ?? Retro.ink)
            Pinstripes(color: (sec.tint ?? Retro.ink).opacity(0.4)).frame(height: 7)
            Text("\(sec.items.count)").font(Retro.mono(10)).foregroundStyle(Retro.faded)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: store.search.isEmpty ? "checkmark.seal" : "magnifyingglass")
                .font(.system(size: 34, weight: .light))
            Text(store.search.isEmpty ? "Ei muistutuksia" : "Ei osumia")
                .font(Retro.title(15))
            if store.search.isEmpty && store.selection != .smart(.completed) {
                Text(Retro.scale > 1 ? "Kirjoita alas uusi muistutus" : "Kirjoita alas uusi tai paina ⌘N")
                    .font(Retro.body(11))
                    .foregroundStyle(Retro.faded)
            }
            Spacer()
        }
        .foregroundStyle(Retro.ink.opacity(0.6))
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var quickAdd: some View {
        if store.selection != .smart(.completed) {
            HStack(spacing: 8) {
                Image(systemName: "plus.square.fill")
                    .foregroundStyle(store.currentColor)
                    .font(.system(size: 16))
                TextField("Uusi muistutus", text: $newTitle)
                    .textFieldStyle(.plain)
                    .font(Retro.body(13))
                    .focused($addFocused)
                    .submitLabel(.send)
                    .onSubmit { submitNew() }
                // Lähetysnappi kuten Viesteissä: toimii myös kun näppäimistössä ei ole Enteriä (esim. emojit).
                let canSend = !newTitle.trimmingCharacters(in: .whitespaces).isEmpty
                Button { submitNew() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 22 * Retro.scale))
                        .foregroundStyle(canSend ? store.currentColor : Retro.faded.opacity(0.5))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .help("Lisää muistutus (Enter)")
                .animation(.easeOut(duration: 0.12), value: canSend)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Retro.panel)
            .overlay(alignment: .top) { Rectangle().fill(Retro.line).frame(height: 1) }
        }
    }

    private func submitNew() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        store.addTask(title: t)
        newTitle = ""
        addFocused = true      // näppäimistö jää auki seuraavaa varten
    }
}

struct TaskRow: View {
    @EnvironmentObject var store: Store
    let task: TaskItem
    let showList: Bool
    @State private var expanded = false
    @State private var title = ""
    @FocusState private var titleFocused: Bool

    private var selected: Bool { store.selectedTaskID == task.id }

    var body: some View {
        let color = store.color(for: task)
        HStack(alignment: .top, spacing: 10) {
            TaskCheckbox(done: task.isCompleted, color: color) {
                withAnimation(.easeOut(duration: 0.15)) { store.toggleComplete(task.id) }
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if task.priority != .none {
                        Text(task.priority.marks)
                            .font(Retro.title(13))
                            .foregroundStyle(Retro.alarm)
                    }
                    #if os(macOS)
                    TextField("Nimetön", text: $title)
                        .textFieldStyle(.plain)
                        .font(Retro.body(13))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? Retro.faded : Retro.ink)
                        .focused($titleFocused)
                        .onSubmit { commitTitle() }
                        .onChange(of: titleFocused) { _, f in
                            if f { store.selectedTaskID = task.id } else { commitTitle() }
                        }
                    #else
                    // iOS: nimi muokataan tiedoissa; rivin napautus avaa ne.
                    Text(task.title.isEmpty ? "Nimetön" : task.title)
                        .font(Retro.body(13))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted || task.title.isEmpty ? Retro.faded : Retro.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    #endif
                }

                if !task.notes.isEmpty {
                    Text(Fmt.linked(task.notes))
                        .font(Retro.body(11))
                        .foregroundStyle(Retro.faded)
                        .lineLimit(2)
                }
                if let u = task.link {
                    Link(task.url.trimmingCharacters(in: .whitespaces), destination: u)
                        .font(Retro.mono(10))
                        .lineLimit(1)
                }

                metaLine(color: color)

                if expanded && !task.subtasks.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(task.subtasks) { s in
                            HStack(spacing: 7) {
                                TaskCheckbox(done: s.done, color: color, size: 12) {
                                    var t = task
                                    if let i = t.subtasks.firstIndex(where: { $0.id == s.id }) { t.subtasks[i].done.toggle() }
                                    store.update(t)
                                }
                                Text(s.title)
                                    .font(Retro.body(12))
                                    .strikethrough(s.done)
                                    .foregroundStyle(s.done ? Retro.faded : Retro.ink)
                            }
                        }
                    }
                    .padding(.top, 3)
                }
            }

            Spacer(minLength: 4)

            if task.flagged {
                Image(systemName: "flag.fill")
                    .foregroundStyle(Retro.listColors[3])
                    .font(.system(size: 12))
                    .padding(.top, 3)
            }
            Button {
                store.selectedTaskID = selected ? nil : task.id
            } label: {
                Image(systemName: "info.square")
                    .font(.system(size: 14))
                    .foregroundStyle(selected ? Retro.ink : Retro.faded)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
            .help("Tiedot")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Retro.highlight : Color.clear))
        .overlay(alignment: .bottom) {
            if !selected { Rectangle().fill(Retro.line).frame(height: 1).padding(.leading, 35) }
        }
        .contentShape(Rectangle())
        .onTapGesture { store.selectedTaskID = task.id }
        .onAppear { title = task.title }
        .onChange(of: task.title) { _, v in if !titleFocused { title = v } }
        #if os(macOS)
        .onChange(of: store.focusNewTaskID) { _, id in
            if id == task.id { titleFocused = true; store.focusNewTaskID = nil }
        }
        .onAppear {
            if store.focusNewTaskID == task.id {
                DispatchQueue.main.async { titleFocused = true; store.focusNewTaskID = nil }
            }
        }
        #endif
        .contextMenu { TaskContextMenu(task: task) }
    }

    private func commitTitle() {
        guard title != task.title else { return }
        var t = task
        t.title = title
        store.update(t)
    }

    @ViewBuilder
    private func metaLine(color: Color) -> some View {
        let range = Fmt.range(task)
        let hasMeta = range != nil || task.repeatRule != .never || task.addToCalendar || !task.subtasks.isEmpty || !task.tags.isEmpty || showList || task.alert != .none
        if hasMeta {
            HStack(spacing: 8) {
                if showList, let l = store.list(task.listID) {
                    Text(l.name)
                        .font(Retro.mono(10))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(l.color.opacity(0.85)))
                }
                if let range {
                    HStack(spacing: 3) {
                        Image(systemName: task.hasTime ? "clock" : "calendar")
                        Text(range)
                        if task.hasTime, let s = task.start, let e = task.end {
                            Text("(\(Fmt.duration(e.timeIntervalSince(s))))").foregroundStyle(Retro.faded)
                        }
                    }
                    .foregroundStyle(task.isOverdue ? Retro.alarm : Retro.ink)
                }
                if task.alert != .none { Image(systemName: "bell.fill").help(task.alert.label) }
                if task.repeatRule != .never { Image(systemName: "repeat").help(task.repeatRule.label) }
                if task.addToCalendar {
                    Image(systemName: task.calendarEventID != nil ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark")
                        .foregroundStyle(task.calendarEventID != nil ? Retro.listColors[2] : Retro.listColors[3])
                        .help(task.calendarEventID != nil ? "Kalenterissa" : "Odottaa kalenterin käyttöoikeutta")
                }
                if !task.subtasks.isEmpty {
                    Button { expanded.toggle() } label: {
                        HStack(spacing: 2) {
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            Text("\(task.subtasks.filter(\.done).count)/\(task.subtasks.count)")
                        }
                    }
                    .buttonStyle(.plain)
                }
                ForEach(task.tags, id: \.self) { tag in
                    Text("#" + tag).foregroundStyle(Retro.listColors[7])
                }
            }
            .font(Retro.mono(10))
            .foregroundStyle(Retro.ink)
        }
    }
}

struct TaskContextMenu: View {
    @EnvironmentObject var store: Store
    let task: TaskItem

    var body: some View {
        Button(task.isCompleted ? "Merkitse keskeneräiseksi" : "Merkitse valmiiksi") { store.toggleComplete(task.id) }
        Button(task.flagged ? "Poista liputus" : "Liputa") { var t = task; t.flagged.toggle(); store.update(t) }
        Menu("Prioriteetti") {
            ForEach(Priority.allCases) { p in
                Button { var t = task; t.priority = p; store.update(t) } label: {
                    Text((p == task.priority ? "✓ " : "") + p.label)
                }
            }
        }
        Menu("Päivä") {
            Button("Tänään") { setDay(0) }
            Button("Huomenna") { setDay(1) }
            Button("Ensi viikolla") { setDay(7) }
            if task.start != nil {
                Divider()
                Button("Poista päivä") {
                    var t = task; t.start = nil; t.end = nil; t.hasTime = false; t.addToCalendar = false; store.update(t)
                }
            }
        }
        Menu("Siirrä listaan") {
            ForEach(store.lists) { l in
                Button((l.id == task.listID ? "✓ " : "") + l.name) { var t = task; t.listID = l.id; store.update(t) }
            }
        }
        if task.start != nil {
            Button(task.addToCalendar ? "Poista kalenterista" : "Näytä kalenterissa") {
                var t = task; t.addToCalendar.toggle(); store.update(t, syncDelay: 0.1)
            }
            if task.calendarEventID != nil {
                Button("Avaa Kalenterissa") { store.calendar.openCalendarApp(at: task.start) }
            }
        }
        Divider()
        Button("Poista", role: .destructive) { store.delete(task.id) }
    }

    private func setDay(_ offset: Int) {
        var t = task
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))!
        if t.hasTime, let s = t.start {
            let comps = cal.dateComponents([.hour, .minute], from: s)
            let ns = cal.date(bySettingHour: comps.hour ?? 9, minute: comps.minute ?? 0, second: 0, of: day)!
            if let e = t.end { t.end = e.addingTimeInterval(ns.timeIntervalSince(s)) }
            t.start = ns
        } else {
            if let s = t.start, let e = t.end { t.end = e.addingTimeInterval(day.timeIntervalSince(cal.startOfDay(for: s))) }
            t.start = day
        }
        store.update(t)
    }
}
