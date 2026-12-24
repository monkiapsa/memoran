import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var cal: CalendarSync

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            RetroGroup(title: "Kalenteri") {
                if cal.hasAccess {
                    HStack {
                        Text("Vie merkinnät kalenteriin").font(Retro.body(12)).frame(width: 170 * Retro.scale, alignment: .leading)
                        Picker("", selection: Binding(
                            get: { cal.targetCalendar()?.calendarIdentifier ?? "" },
                            set: { id in
                                cal.calendarID = id
                                store.resyncAll(moveToNewCalendar: true)
                            })) {
                            ForEach(cal.writableCalendars, id: \.calendarIdentifier) { c in
                                Text("\(c.title) (\(c.source.title))").tag(c.calendarIdentifier)
                            }
                        }
                        .labelsHidden()
                    }
                } else {
                    HStack {
                        Text("Memoranilla ei ole vielä pääsyä Kalenteriin.").font(Retro.body(12))
                        Button("Salli pääsy…") {
                            Task {
                                if await cal.requestAccess() == false { cal.openPrivacySettings() }
                            }
                        }
                        .buttonStyle(RetroButtonStyle())
                    }
                }
                HStack {
                    Text("Oletuskesto ilman lopetusaikaa").font(Retro.body(12)).frame(width: 170 * Retro.scale, alignment: .leading)
                    Picker("", selection: $cal.defaultDurationMinutes) {
                        ForEach([15, 30, 45, 60, 90, 120], id: \.self) { Text(Fmt.duration(TimeInterval($0 * 60))).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }
                Toggle("Poista valmiit merkinnät kalenterista (muuten otsikon alkuun tulee ✅)", isOn: $cal.removeCompletedFromCalendar)
                    .toggleStyle(RetroCheckStyle())
                Toggle("Lisää hälytykset myös kalenteritapahtumiin (näkyvät iPhonessa)", isOn: $cal.addEventAlarms)
                    .toggleStyle(RetroCheckStyle())
                Button("Synkronoi kaikki uudelleen") { store.resyncAll() }
                    .buttonStyle(RetroButtonStyle())
                    .disabled(!cal.hasAccess)
            }
            Text("Siirrot Kalenterissa päivittyvät takaisin muistutuksiin, kun palaat Memoraniin. Tapahtumat näkyvät kaikilla laitteilla, jos kohdekalenteri on iCloudissa.")
                .font(Retro.body(10))
                .foregroundStyle(Retro.faded)
        }
        .padding(18)
        #if os(macOS)
        .frame(width: 560)
        #endif
        .background(Retro.paper)
        .tint(Retro.ink)
        .onAppear { cal.refreshStatus() }
    }
}
