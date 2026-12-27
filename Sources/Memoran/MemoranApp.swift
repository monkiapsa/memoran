#if os(macOS)
import SwiftUI
import AppKit

@main
struct MemoranApp: App {
    @StateObject private var store = Store()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Memoran", id: "main") {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 820, minHeight: 540)
                .preferredColorScheme(.dark)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    store.pullFromCalendar()
                }
                .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Uusi muistutus") { store.newTaskAndEdit() }
                    .keyboardShortcut("n")
                Button("Uusi lista") {
                    let l = store.addList(name: "Uusi lista")
                    store.selection = .list(l.id)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("Näytä") {
                Button("Tänään") { store.selection = .smart(.today) }.keyboardShortcut("1")
                Button("Ajoitetut") { store.selection = .smart(.scheduled) }.keyboardShortcut("2")
                Button("Kaikki") { store.selection = .smart(.all) }.keyboardShortcut("3")
                Button("Liputetut") { store.selection = .smart(.flagged) }.keyboardShortcut("4")
                Button("Kalenterissa") { store.selection = .smart(.calendar) }.keyboardShortcut("5")
                Button("Valmiit") { store.selection = .smart(.completed) }.keyboardShortcut("6")
                Divider()
                Button(store.showCompleted ? "Piilota valmiit" : "Näytä valmiit") { store.showCompleted.toggle() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(store.calendar)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 28)
            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 250)
                Rectangle().fill(Retro.line).frame(width: 1)
                TaskListView()
                    .frame(minWidth: 360)
                if let id = store.selectedTaskID, store.task(id) != nil {
                    Rectangle().fill(Retro.line).frame(width: 1)
                    DetailView(taskID: id)
                        .frame(width: 350)
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .overlay(alignment: .top) { titleBar }
        .background(Retro.paper)
        .background(WindowConfigurator())
        .ignoresSafeArea(.container, edges: .top)
        .modifier(HideSystemTitlebar())
        .animation(.easeOut(duration: 0.15), value: store.selectedTaskID)
        .onChange(of: store.selection) { _, _ in store.closeDetailIfHidden() }
        .onAppear {
            if CommandLine.arguments.contains("-selectFirst") { store.selectedTaskID = store.tasks.first?.id }
        }
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 64)
            Pinstripes().frame(height: 13)
            Text("Memoran")
                .font(Retro.title(13))
                .foregroundStyle(Retro.ink)
                .padding(.horizontal, 6)
            Pinstripes().frame(height: 13)
            Text(Fmt.longDay(Date()))
                .font(Retro.mono(10))
                .foregroundStyle(Retro.ink)
                .padding(.horizontal, 4)
        }
        .padding(.trailing, 10)
        .frame(height: 28)
        .background(Retro.panelDark)
        .overlay(alignment: .bottom) { Rectangle().fill(Retro.line).frame(height: 1) }
    }
}

/// Tekee ikkunan otsikkopalkista läpinäkyvän, jotta oma raidallinen palkki näkyy.
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.styleMask.insert(.fullSizeContentView)
            w.isMovableByWindowBackground = false
            w.backgroundColor = NSColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct HideSystemTitlebar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .toolbar(removing: .title)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content
        }
    }
}
#endif
