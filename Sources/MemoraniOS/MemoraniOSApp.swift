#if os(iOS)
import SwiftUI
import UIKit

@main
struct MemoranIOSApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() {
        // Tumma retro-ilme navigointipalkkeihin.
        let ink = UIColor(Retro.ink)
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(Retro.panelDark)
        nav.shadowColor = UIColor(Retro.line)
        nav.titleTextAttributes = [.foregroundColor: ink,
                                   .font: UIFont.systemFont(ofSize: 17, weight: .bold).rounded]
        nav.largeTitleTextAttributes = [.foregroundColor: ink,
                                        .font: UIFont.systemFont(ofSize: 32, weight: .bold).rounded]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
    }

    var body: some Scene {
        WindowGroup {
            IOSRootView()
                .environmentObject(store)
                .environmentObject(store.calendar)
                .preferredColorScheme(.dark)
                .onChange(of: phase) { _, p in
                    if p == .active {
                        store.reloadFromDisk()      // widgetissä ruksitut
                        store.pullFromCalendar()
                    }
                }
                .onOpenURL { url in
                    // Widgetin napautus: memoran://open?list=…
                    if let item = SidebarItem(deepLink: url) {
                        store.selectedTaskID = nil
                        store.select(item)
                    }
                }
        }
        .commands {
            // iPadin näppäimistöoikotiet
            CommandGroup(replacing: .newItem) {
                Button("Uusi muistutus") { store.newTaskAndEdit() }.keyboardShortcut("n")
            }
            CommandMenu("Näytä") {
                Button("Tänään") { store.select(.smart(.today)) }.keyboardShortcut("1")
                Button("Ajoitetut") { store.select(.smart(.scheduled)) }.keyboardShortcut("2")
                Button("Kaikki") { store.select(.smart(.all)) }.keyboardShortcut("3")
                Button("Liputetut") { store.select(.smart(.flagged)) }.keyboardShortcut("4")
                Button("Kalenterissa") { store.select(.smart(.calendar)) }.keyboardShortcut("5")
                Button("Valmiit") { store.select(.smart(.completed)) }.keyboardShortcut("6")
            }
        }
    }
}

private extension UIFont {
    var rounded: UIFont {
        guard let d = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: d, size: pointSize)
    }
}

/// iPhone: sivupalkki → lista → tiedot (alalehti).
/// iPad: sivupalkki ja lista vierekkäin, tiedot oikeassa reunassa.
struct IOSRootView: View {
    @EnvironmentObject var store: Store
    @State private var showSettings = false

    private var detailShown: Binding<Bool> {
        Binding(
            get: { store.selectedTaskID.flatMap { store.task($0) } != nil },
            set: { if !$0 { store.selectedTaskID = nil } }
        )
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $store.compactColumn) {
            SidebarView()
                .background(Retro.panel.ignoresSafeArea())
                .navigationTitle("Memoran")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    }
                }
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 360)
        } detail: {
            TaskListView()
                .background(Retro.paper.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(Fmt.longDay(Date())).font(Retro.mono(10)).foregroundStyle(Retro.faded)
                    }
                }
                .inspector(isPresented: detailShown) {
                    Group {
                        if let id = store.selectedTaskID {
                            DetailView(taskID: id)
                        }
                    }
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 460)
                    .presentationDragIndicator(.visible)
                    .preferredColorScheme(.dark)
                }
        }
        .tint(Retro.ink)
        .onChange(of: store.selection) { _, _ in store.closeDetailIfHidden() }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                ScrollView { SettingsView() }
                    .background(Retro.paper.ignoresSafeArea())
                    .navigationTitle("Asetukset")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Valmis") { showSettings = false }
                        }
                    }
            }
            .preferredColorScheme(.dark)
        }
    }
}
#endif
