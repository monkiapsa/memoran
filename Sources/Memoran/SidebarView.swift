import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var store: Store
    @State private var renaming: UUID?
    @State private var renameText = ""

    private let tiles: [SmartList] = [.today, .scheduled, .all, .flagged, .calendar, .completed]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Haku
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .bold))
                TextField("Hae", text: $store.search)
                    .textFieldStyle(.plain)
                    .font(Retro.body(12))
                if !store.search.isEmpty {
                    Button { store.search = "" } label: { Image(systemName: "xmark.square.fill") }
                        .buttonStyle(.plain)
                }
            }
            .foregroundStyle(Retro.ink)
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Retro.field))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Retro.line, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.top, 10)

            // Älylistat 2×3 -ruudukkona
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(tiles) { s in
                    SmartTile(smart: s, count: store.count(.smart(s)), selected: store.selection == .smart(s))
                        .onTapGesture { store.select(.smart(s)) }
                }
            }
            .padding(12)

            sectionHeader("Omat listat")

            List {
                ForEach(store.lists) { l in
                    listRow(l)
                        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .onMove { store.moveLists(from: $0, to: $1) }

                if !store.allTags.isEmpty {
                    Text("TUNNISTEET")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Retro.faded)
                        .padding(.top, 10)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    FlowTags(tags: store.allTags, selected: { if case .tag(let t) = store.selection { return t } else { return nil } }()) {
                        store.select(.tag($0))
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            HStack(spacing: 8) {
                Button { store.newTaskFromHome() } label: {
                    Label("Uusi muistutus", systemImage: "plus.circle.fill")
                }
                .buttonStyle(RetroButtonStyle())
                .help("Uusi muistutus valittuun tai ensimmäiseen omaan listaan")
                Spacer(minLength: 0)
                Button {
                    let l = store.addList(name: "Uusi lista")
                    store.selection = .list(l.id)
                    renameText = l.name
                    renaming = l.id
                } label: {
                    Label("Lisää lista", systemImage: "plus.square")
                }
                .buttonStyle(RetroButtonStyle())
            }
            .padding(12)
        }
        .background(Retro.panel)
    }

    private func sectionHeader(_ t: String) -> some View {
        HStack(spacing: 6) {
            Text(t.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(Retro.faded)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func listRow(_ l: TaskList) -> some View {
        let selected = store.selection == .list(l.id)
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(l.color)
                Image(systemName: l.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: 22, height: 22)

            if renaming == l.id {
                TextField("Nimi", text: $renameText)
                    .retroField()
                    .onSubmit { commitRename(l) }
                    .onEscape { renaming = nil }
            } else {
                Text(l.name)
                    .font(Retro.body(13))
                    .lineLimit(1)
                Spacer()
                Text("\(store.count(.list(l.id)))")
                    .font(Retro.mono(11))
            }
        }
        .foregroundStyle(Retro.ink)
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Retro.lineStrong : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { if renaming != l.id { store.select(.list(l.id)) } }
        .contextMenu {
            Button("Nimeä uudelleen…") { renameText = l.name; renaming = l.id }
            Menu("Väri") {
                ForEach(Retro.listColors.indices, id: \.self) { i in
                    Button { var x = l; x.colorIndex = i; store.updateList(x) } label: {
                        Text(["Sininen", "Tomaatti", "Vihreä", "Oranssi", "Violetti", "Harmaa", "Sinappi", "Petrooli", "Pinkki", "Ruskea"][i])
                    }
                }
            }
            Menu("Kuvake") {
                ForEach(["list.bullet", "star.fill", "briefcase.fill", "house.fill", "cart.fill", "book.fill", "heart.fill", "leaf.fill", "car.fill", "airplane", "gift.fill", "music.note", "gamecontroller.fill", "graduationcap.fill", "wrench.fill", "pawprint.fill"], id: \.self) { s in
                    Button { var x = l; x.symbol = s; store.updateList(x) } label: { Label(s, systemImage: s) }
                }
            }
            Divider()
            Button("Poista lista ja sen muistutukset", role: .destructive) { store.deleteList(l.id) }
        }
    }

    private func commitRename(_ l: TaskList) {
        var x = l
        let n = renameText.trimmingCharacters(in: .whitespaces)
        if !n.isEmpty { x.name = n; store.updateList(x) }
        renaming = nil
    }
}

struct SmartTile: View {
    let smart: SmartList
    let count: Int
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                ZStack {
                    Circle().fill(selected ? Color.white : smart.color)
                    Image(systemName: smart.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(selected ? smart.color : .white)
                }
                .frame(width: 24, height: 24)
                Spacer()
                Text("\(count)")
                    .font(Retro.title(18))
            }
            Text(smart.title)
                .font(Retro.body(11))
                .lineLimit(1)
        }
        .foregroundStyle(selected ? Color.white : Retro.ink)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? smart.color : Retro.panelDark))
        .contentShape(Rectangle())
    }
}

struct FlowTags: View {
    let tags: [String]
    let selected: String?
    let onTap: (String) -> Void

    var body: some View {
        // Yksinkertainen rivitys: Layout-protokolla
        WrapLayout(spacing: 5) {
            ForEach(tags, id: \.self) { t in
                Text("#" + t)
                    .font(Retro.mono(10))
                    .foregroundStyle(selected == t ? Retro.paper : Retro.ink)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(selected == t ? Retro.ink : Retro.panelDark))
                    .onTapGesture { onTap(t) }
            }
        }
    }
}

struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 200
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}
