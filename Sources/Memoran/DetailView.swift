import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: Store
    let taskID: UUID
    @State private var newSubtask = ""
    @State private var tagText = ""
    @FocusState private var titleFocused: Bool
    /// iOS: olemassa oleva muistutus avautuu ensin luettavana; Muokkaa-nappi vaihtaa muokkaustilaan.
    /// Mac: aina muokattavana (kuten ennenkin).
    @State private var editing = Self.editsInline
    /// Uusi muistutus avattiin suoraan muokattavaksi → Valmis sulkee tiedot.
    @State private var isNewTask = false

    #if os(iOS)
    private static let editsInline = false
    #else
    private static let editsInline = true
    #endif

    private var task: Binding<TaskItem> {
        Binding(
            get: { store.task(taskID) ?? TaskItem(title: "", listID: UUID()) },
            set: { store.update($0) }
        )
    }

    var body: some View {
        if store.task(taskID) == nil {
            Color.clear
        } else {
            content
        }
    }

    private var content: some View {
        let t = task.wrappedValue
        return VStack(spacing: 0) {
            // Otsikkopalkki raidoilla
            HStack(spacing: 8) {
                Pinstripes().frame(height: 11)
                Text("Tiedot").font(Retro.title(12)).foregroundStyle(Retro.ink)
                Pinstripes().frame(height: 11)
                if !editing {
                    Button("Muokkaa") { withAnimation(.easeOut(duration: 0.15)) { editing = true } }
                        .buttonStyle(RetroButtonStyle())
                }
                // Muutokset tallentuvat heti, joten "Valmis" (ei ✕, joka voisi tarkoittaa "hylkää").
                Button("Valmis") { done() }
                    .buttonStyle(RetroButtonStyle())
                    .help("Valmis – muutokset on jo tallennettu")
            }
            .padding(.horizontal, 10)
            .frame(height: 30 * Retro.scale)
            .background(Retro.panel)
            .overlay(alignment: .bottom) { Rectangle().fill(Retro.line).frame(height: 1) }

            ScrollView {
                if editing { editor(t) } else { summary(t) }
            }
        }
        .background(Retro.paper)
        .tint(Retro.ink)
        .onDisappear { commitTags() }   // esim. iPhonen alalehti suljettu pyyhkäisemällä
        .onAppear {
            tagText = t.tags.joined(separator: ", ")
            #if os(iOS)
            // Uusi muistutus (Uusi-nappi) tai nimetön: suoraan muokattavaksi, kursori nimeen.
            if store.focusNewTaskID == taskID || t.title.isEmpty {
                let focus = store.focusNewTaskID == taskID
                store.focusNewTaskID = nil
                editing = true
                isNewTask = true
                if focus { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { titleFocused = true } }
            }
            #endif
        }
        .onChange(of: taskID) { _, _ in
            tagText = (store.task(taskID)?.tags ?? []).joined(separator: ", ")
            newSubtask = ""
            editing = Self.editsInline
            isNewTask = false
        }
    }

    private func done() {
        commitTags()
        if editing && !Self.editsInline && !isNewTask {
            withAnimation(.easeOut(duration: 0.15)) { editing = false }   // takaisin yhteenvetoon
        } else {
            store.selectedTaskID = nil
        }
    }

    // MARK: - Yhteenveto (luku-tila)

    private func summary(_ t: TaskItem) -> some View {
        let color = store.color(for: t)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                TaskCheckbox(done: t.isCompleted, color: color, size: 20) { store.toggleComplete(taskID) }
                    .padding(.top, 3)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if t.priority != .none {
                            Text(t.priority.marks).font(Retro.title(17)).foregroundStyle(Retro.alarm)
                        }
                        Text(t.title.isEmpty ? "Nimetön" : t.title)
                            .font(Retro.title(17))
                            .strikethrough(t.isCompleted)
                            .foregroundStyle(t.isCompleted ? Retro.faded : Retro.ink)
                            .textSelection(.enabled)
                    }
                    if let l = store.list(t.listID) {
                        Text(l.name)
                            .font(Retro.mono(10))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(l.color.opacity(0.85)))
                    }
                }
                Spacer(minLength: 0)
                if t.flagged {
                    Image(systemName: "flag.fill").foregroundStyle(Retro.listColors[3]).padding(.top, 4)
                }
            }

            if let range = Fmt.range(t) {
                VStack(alignment: .leading, spacing: 7) {
                    infoLine(t.hasTime ? "clock" : "calendar", range
                             + ((t.hasTime && t.end != nil) ? "  (\(Fmt.duration(t.end!.timeIntervalSince(t.start!))))" : ""),
                             color: t.isOverdue ? Retro.alarm : Retro.ink)
                    if t.alert != .none { infoLine("bell.fill", t.alert.label) }
                    if t.repeatRule != .never { infoLine("repeat", t.repeatRule.label) }
                    if t.addToCalendar {
                        HStack {
                            infoLine(t.calendarEventID != nil ? "calendar.badge.checkmark" : "calendar.badge.exclamationmark",
                                     t.calendarEventID != nil ? "Kalenterissa \"\(store.calendar.targetCalendarTitle)\"" : "Odottaa kalenterin käyttöoikeutta",
                                     color: t.calendarEventID != nil ? Retro.listColors[2] : Retro.listColors[3])
                            Spacer()
                            if t.calendarEventID != nil {
                                Button("Avaa") { store.calendar.openCalendarApp(at: t.start) }
                                    .buttonStyle(RetroButtonStyle())
                            }
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Retro.panel))
            }

            if !t.notes.isEmpty {
                Text(Fmt.linked(t.notes))
                    .font(Retro.body(13))
                    .foregroundStyle(Retro.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let u = t.link {
                Link(destination: u) {
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                        Text(t.url.trimmingCharacters(in: .whitespaces)).lineLimit(1).truncationMode(.middle)
                    }
                    .font(Retro.mono(11))
                }
                .foregroundStyle(Retro.listColors[0])
            }
            if !t.tags.isEmpty {
                Text(t.tags.map { "#" + $0 }.joined(separator: "  "))
                    .font(Retro.mono(11))
                    .foregroundStyle(Retro.listColors[7])
            }

            if !t.subtasks.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("ALATEHTÄVÄT \(t.subtasks.filter(\.done).count)/\(t.subtasks.count)")
                        .font(.system(size: 10 * Retro.scale, weight: .semibold))
                        .foregroundStyle(Retro.faded)
                    ForEach(t.subtasks) { sub in
                        HStack(spacing: 8) {
                            TaskCheckbox(done: sub.done, color: color, size: 13) {
                                var x = t
                                if let i = x.subtasks.firstIndex(where: { $0.id == sub.id }) { x.subtasks[i].done.toggle() }
                                store.update(x)
                            }
                            Text(sub.title)
                                .font(Retro.body(12))
                                .strikethrough(sub.done)
                                .foregroundStyle(sub.done ? Retro.faded : Retro.ink)
                        }
                    }
                }
            }

            if Fmt.range(t) == nil && t.notes.isEmpty && t.link == nil && t.tags.isEmpty && t.subtasks.isEmpty {
                Text("Ei aikaa tai lisätietoja. Lisää ne Muokkaa-napista.")
                    .font(Retro.body(11))
                    .foregroundStyle(Retro.faded)
            }

            Text(t.isCompleted && t.completedAt != nil
                 ? "Valmis \(Fmt.day(t.completedAt!)) \(Fmt.time(t.completedAt!)) · luotu \(Fmt.day(t.createdAt))"
                 : "Luotu \(Fmt.day(t.createdAt)) \(Fmt.time(t.createdAt))")
                .font(Retro.mono(9))
                .foregroundStyle(Retro.faded)
                .padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoLine(_ symbol: String, _ text: String, color: Color = Retro.ink) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).frame(width: 18 * Retro.scale)
            Text(text)
        }
        .font(Retro.body(12))
        .foregroundStyle(color)
    }

    // MARK: - Muokkaus

    private func editor(_ t: TaskItem) -> some View {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        TaskCheckbox(done: t.isCompleted, color: store.color(for: t), size: 20) { store.toggleComplete(taskID) }
                            .padding(.top, 3)
                        TextField("Nimi", text: task.title, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(Retro.title(17))
                            .foregroundStyle(Retro.ink)
                            .focused($titleFocused)
                    }
                    TextField("Muistiinpanot", text: task.notes, axis: .vertical)
                        .lineLimit(2...10)
                        .retroField()
                    HStack(spacing: 6) {
                        TextField("URL, esim. www.yle.fi", text: task.url)
                            .retroField()
                            #if os(iOS)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            #endif
                        if let u = t.link {
                            Link(destination: u) {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 16 * Retro.scale))
                                    .foregroundStyle(Retro.listColors[0])
                            }
                            .help("Avaa linkki")
                        }
                    }

                    timeGroup(t)
                    calendarGroup(t)
                    organizeGroup(t)
                    subtaskGroup(t)

                    HStack {
                        Text("Luotu \(Fmt.day(t.createdAt)) \(Fmt.time(t.createdAt))")
                            .font(Retro.mono(9))
                            .foregroundStyle(Retro.faded)
                        Spacer()
                        Button("Poista") { store.delete(taskID) }
                            .buttonStyle(RetroButtonStyle())
                    }
                    .padding(.top, 6)
                }
                .padding(14)
    }

    // MARK: - Ajankohta

    private func timeGroup(_ t: TaskItem) -> some View {
        RetroGroup(title: "Ajankohta") {
            Toggle("Päivämäärä", isOn: Binding(
                get: { t.start != nil },
                set: { on in
                    var x = t
                    if on {
                        x.start = Calendar.current.startOfDay(for: Date())
                    } else {
                        x.start = nil; x.end = nil; x.hasTime = false; x.addToCalendar = false
                    }
                    store.update(x, syncDelay: 0.1)
                })
            ).toggleStyle(RetroCheckStyle())

            if t.start != nil {
                Toggle("Kellonaika", isOn: Binding(
                    get: { t.hasTime },
                    set: { on in
                        var x = t
                        let cal = Calendar.current
                        let day = cal.startOfDay(for: x.start ?? Date())
                        if on {
                            var hour = 9
                            if cal.isDateInToday(day) { hour = min(23, cal.component(.hour, from: Date()) + 1) }
                            let s = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
                            x.start = s
                            if let e = x.end {
                                // Monipäiväinen → säilytä loppupäivä, aseta kellonaika
                                let ne = cal.date(bySettingHour: min(23, hour + 1), minute: 0, second: 0, of: e)!
                                x.end = ne > s ? ne : s.addingTimeInterval(3600)
                            }
                        } else {
                            x.start = day
                            if let e = x.end {
                                let ed = cal.startOfDay(for: e)
                                x.end = ed > day ? ed : nil
                            }
                        }
                        x.hasTime = on
                        store.update(x, syncDelay: 0.1)
                    })
                ).toggleStyle(RetroCheckStyle())

                labeled(t.hasTime ? "Alkaa" : "Päivä") {
                    DatePicker("", selection: startBinding(t), displayedComponents: t.hasTime ? [.date, .hourAndMinute] : [.date])
                        .labelsHidden()
                        .retroDatePicker()
                }

                Toggle(t.hasTime ? "Lopetusaika" : "Päättymispäivä", isOn: Binding(
                    get: { t.end != nil },
                    set: { on in
                        var x = t
                        if on, let s = x.start {
                            x.end = t.hasTime
                                ? s.addingTimeInterval(TimeInterval(store.calendar.defaultDurationMinutes * 60))
                                : Calendar.current.date(byAdding: .day, value: 1, to: s)
                        } else {
                            x.end = nil
                        }
                        store.update(x, syncDelay: 0.1)
                    })
                ).toggleStyle(RetroCheckStyle())

                if let s = t.start, let e = t.end {
                    labeled(t.hasTime ? "Päättyy" : "Viim. päivä") {
                        DatePicker("", selection: endBinding(t), in: s..., displayedComponents: t.hasTime ? [.date, .hourAndMinute] : [.date])
                            .labelsHidden()
                            .retroDatePicker()
                    }
                    if t.hasTime {
                        HStack(spacing: 5) {
                            Text("Kesto").font(Retro.body(11)).frame(width: 74 * Retro.scale, alignment: .leading)
                            ForEach([15, 30, 60, 90, 120], id: \.self) { m in
                                let active = Int(e.timeIntervalSince(s) / 60) == m
                                Button(m < 60 ? "\(m)m" : (m % 60 == 0 ? "\(m / 60)h" : "1½h")) {
                                    var x = t; x.end = s.addingTimeInterval(TimeInterval(m * 60)); store.update(x)
                                }
                                .buttonStyle(.plain)
                                .font(Retro.mono(10))
                                .foregroundStyle(active ? Retro.paper : Retro.ink)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(active ? Retro.ink : Retro.panelDark))
                            }
                        }
                        Text("= \(Fmt.duration(e.timeIntervalSince(s)))  ·  \(Fmt.range(t) ?? "")")
                            .font(Retro.mono(10))
                            .foregroundStyle(Retro.faded)
                    }
                }

                labeled("Hälytys") {
                    Picker("", selection: task.alert) {
                        ForEach(AlertOffset.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                }
                labeled("Toisto") {
                    Picker("", selection: task.repeatRule) {
                        ForEach(RepeatRule.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                }
            }
        }
    }

    /// Alun siirto siirtää myös loppua niin, että kesto säilyy.
    private func startBinding(_ t: TaskItem) -> Binding<Date> {
        Binding(
            get: { t.start ?? Date() },
            set: { newStart in
                var x = t
                let ns = t.hasTime ? newStart : Calendar.current.startOfDay(for: newStart)
                if let s = t.start, let e = t.end { x.end = e.addingTimeInterval(ns.timeIntervalSince(s)) }
                x.start = ns
                store.update(x)
            })
    }

    private func endBinding(_ t: TaskItem) -> Binding<Date> {
        Binding(
            get: { t.end ?? t.start ?? Date() },
            set: { newEnd in
                var x = t
                let ne = t.hasTime ? newEnd : Calendar.current.startOfDay(for: newEnd)
                x.end = max(ne, t.start ?? ne)
                store.update(x)
            })
    }

    // MARK: - Kalenteri

    private func calendarGroup(_ t: TaskItem) -> some View {
        RetroGroup(title: "Kalenteri") {
            Toggle("Näytä kalenterissa", isOn: Binding(
                get: { t.addToCalendar },
                set: { on in
                    var x = t; x.addToCalendar = on; store.update(x, syncDelay: 0.05)
                })
            )
            .toggleStyle(RetroCheckStyle())
            .disabled(t.start == nil)
            .opacity(t.start == nil ? 0.45 : 1)

            Group {
                if t.start == nil {
                    Text("Aseta ensin päivämäärä.")
                } else if t.addToCalendar {
                    if !store.calendar.hasAccess {
                        HStack {
                            Text("Ei pääsyä kalenteriin.")
                            Button("Salli…") {
                                Task {
                                    if await store.calendar.requestAccess() { store.scheduleSync(t.id, delay: 0) }
                                }
                            }
                            .buttonStyle(RetroButtonStyle())
                        }
                    } else if t.calendarEventID != nil {
                        HStack {
                            Text("✓ Kalenterissa \"\(store.calendar.targetCalendarTitle)\"")
                            Spacer()
                            Button("Avaa") { store.calendar.openCalendarApp(at: t.start) }
                                .buttonStyle(RetroButtonStyle())
                        }
                    } else {
                        Text("Lisätään…")
                    }
                    if let err = store.calendar.lastError {
                        Text(err).foregroundStyle(Retro.alarm)
                    }
                }
            }
            .font(Retro.body(11))
            .foregroundStyle(Retro.faded)
        }
    }

    // MARK: - Järjestely

    private func organizeGroup(_ t: TaskItem) -> some View {
        RetroGroup(title: "Järjestely") {
            labeled("Lista") {
                Picker("", selection: task.listID) {
                    ForEach(store.lists) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
            }
            labeled("Prioriteetti") {
                Picker("", selection: task.priority) {
                    ForEach(Priority.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }
            Toggle("Liputettu", isOn: task.flagged).toggleStyle(RetroCheckStyle())
            labeled("Tunnisteet") {
                TextField("esim. kauppa, tärkeä", text: $tagText)
                    .retroField()
                    .onSubmit { commitTags() }
                    .onChange(of: tagText) { _, v in if v.hasSuffix(",") || v.hasSuffix(" ,") { commitTags() } }
            }
        }
    }

    private func commitTags() {
        guard var x = store.task(taskID) else { return }
        let tags = tagText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "") }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        x.tags = tags.filter { seen.insert($0).inserted }
        store.update(x)
    }

    // MARK: - Alatehtävät

    private func subtaskGroup(_ t: TaskItem) -> some View {
        RetroGroup(title: "Alatehtävät") {
            ForEach(t.subtasks) { s in
                HStack(spacing: 8) {
                    TaskCheckbox(done: s.done, color: store.color(for: t), size: 13) {
                        var x = t
                        if let i = x.subtasks.firstIndex(where: { $0.id == s.id }) { x.subtasks[i].done.toggle() }
                        store.update(x)
                    }
                    TextField("", text: Binding(
                        get: { s.title },
                        set: { v in
                            guard var x = store.task(taskID), let i = x.subtasks.firstIndex(where: { $0.id == s.id }) else { return }
                            x.subtasks[i].title = v
                            store.update(x)
                        })
                    )
                    .textFieldStyle(.plain)
                    .font(Retro.body(12))
                    .strikethrough(s.done)
                    Button {
                        var x = t; x.subtasks.removeAll { $0.id == s.id }; store.update(x)
                    } label: { Image(systemName: "minus.square") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Retro.faded)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 10, weight: .bold)).frame(width: 13)
                TextField("Lisää alatehtävä", text: $newSubtask)
                    .textFieldStyle(.plain)
                    .font(Retro.body(12))
                    .onSubmit {
                        let v = newSubtask.trimmingCharacters(in: .whitespaces)
                        guard !v.isEmpty, var x = store.task(taskID) else { return }
                        x.subtasks.append(Subtask(title: v))
                        store.update(x)
                        newSubtask = ""
                    }
            }
            .foregroundStyle(Retro.faded)
        }
    }

    private func labeled<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 6) {
            Text(label).font(Retro.body(11)).foregroundStyle(Retro.ink).frame(width: 74 * Retro.scale, alignment: .leading)
            c()
            Spacer(minLength: 0)
        }
    }
}
