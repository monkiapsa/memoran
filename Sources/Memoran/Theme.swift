import SwiftUI

/// Retro-ilme, musta versio: musta pohja, vaaleat ääriviivat, kovat varjot, raidalliset otsikkopalkit.
enum Retro {
    static let paper = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let panel = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let panelDark = Color(red: 0.15, green: 0.15, blue: 0.16)
    static let ink = Color(red: 0.93, green: 0.91, blue: 0.85)
    static let faded = Color(red: 0.58, green: 0.56, blue: 0.53)
    static let highlight = Color(white: 0.17)
    static let field = Color(red: 0.13, green: 0.13, blue: 0.14)
    static let line = Color(white: 1, opacity: 0.12)
    static let lineStrong = Color(white: 1, opacity: 0.22)
    static let alarm = Color(red: 0.95, green: 0.33, blue: 0.27)

    /// 80-luvun henkinen paletti
    static let listColors: [Color] = [
        Color(red: 0.25, green: 0.56, blue: 0.92),  // sininen
        Color(red: 0.82, green: 0.27, blue: 0.20),  // tomaatti
        Color(red: 0.22, green: 0.56, blue: 0.36),  // vihreä
        Color(red: 0.93, green: 0.55, blue: 0.10),  // oranssi
        Color(red: 0.62, green: 0.42, blue: 0.78),  // violetti
        Color(red: 0.42, green: 0.42, blue: 0.40),  // harmaa
        Color(red: 0.85, green: 0.70, blue: 0.13),  // sinappi
        Color(red: 0.12, green: 0.58, blue: 0.60),  // petrooli
        Color(red: 0.84, green: 0.38, blue: 0.56),  // pinkki
        Color(red: 0.55, green: 0.35, blue: 0.22),  // ruskea
    ]

    /// Kosketusnäytöillä kaikki on hieman isompaa.
    #if os(iOS)
    static let scale: CGFloat = 1.22
    #else
    static let scale: CGFloat = 1
    #endif

    static func title(_ size: CGFloat) -> Font { .system(size: size * scale, weight: .bold, design: .rounded) }
    static func body(_ size: CGFloat = 13) -> Font { .system(size: size * scale) }
    static func mono(_ size: CGFloat = 11) -> Font { .system(size: size * scale, weight: .medium, design: .monospaced) }
}

/// Vaakasuorat raidat kuten klassisen Macin ikkunan otsikkopalkissa.
struct Pinstripes: View {
    var color: Color = Retro.ink.opacity(0.55)
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(x: 0, y: (size.height / 2).rounded(), width: size.width, height: 1)),
                     with: .color(Retro.line))
        }
    }
}

struct RetroBox: ViewModifier {
    var fill: Color = Retro.paper
    var shadow: CGFloat = 2
    var radius: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius).fill(fill)
            )
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Retro.lineStrong, lineWidth: 1))
    }
}

extension View {
    func retroBox(fill: Color = Retro.paper, shadow: CGFloat = 2, radius: CGFloat = 0) -> some View {
        modifier(RetroBox(fill: fill, shadow: shadow, radius: radius))
    }
}

struct RetroButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(pressed ? Retro.paper : Retro.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, Retro.scale > 1 ? 7 : 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(pressed ? Retro.ink : Retro.panelDark))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Retro.lineStrong, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// Neliönmuotoinen valintaruutu klassiseen tyyliin.
struct RetroCheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3.5).fill(configuration.isOn ? Retro.listColors[0] : Retro.field)
                    RoundedRectangle(cornerRadius: 3.5).stroke(configuration.isOn ? Color.clear : Retro.lineStrong, lineWidth: 1)
                    if configuration.isOn {
                        Image(systemName: "checkmark").font(.system(size: 8.5, weight: .heavy)).foregroundStyle(.white)
                    }
                }
                .frame(width: 13 * Retro.scale, height: 13 * Retro.scale)
                configuration.label
                    .font(Retro.body(12))
                    .foregroundStyle(Retro.ink)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Klassinen "group box": otsikko kehyksen reunalla.
struct RetroGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            content
        }
        .padding(.horizontal, 12)
        .padding(.top, 26)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Retro.panel))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Retro.line, lineWidth: 1))
        .overlay(alignment: .topLeading) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(Retro.faded)
                .offset(x: 12, y: 6)
        }
        .padding(.top, 4)
    }
}

struct RetroField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(Retro.body(12))
            .padding(.horizontal, 6)
            .padding(.vertical, Retro.scale > 1 ? 7 : 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Retro.field))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Retro.line, lineWidth: 1))
    }
}

extension View {
    func retroField() -> some View { modifier(RetroField()) }

    /// Macissa tekstikenttätyylinen, iOS:ssä kompakti päivämäärävalitsin.
    @ViewBuilder
    func retroDatePicker() -> some View {
        #if os(macOS)
        datePickerStyle(.field)
        #else
        datePickerStyle(.compact)
        #endif
    }

    /// Esc-näppäin (vain Mac).
    @ViewBuilder
    func onEscape(_ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        onExitCommand(perform: action)
        #else
        self
        #endif
    }
}

/// Pyöreä valintaympyrä tehtävälle – retroversiona neliö jossa on tehtävälistan väri.
struct TaskCheckbox: View {
    let done: Bool
    let color: Color
    var size: CGFloat = 17
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(done ? color : Color.clear)
                Circle().stroke(done ? color : Retro.faded, lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * Retro.scale * 0.6, weight: .black))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: size * Retro.scale, height: size * Retro.scale)
            .padding(Retro.scale > 1 ? 4 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(done ? "Merkitse keskeneräiseksi" : "Merkitse valmiiksi")
    }
}

enum Fmt {
    static let fi = Locale(identifier: "fi_FI")

    /// Teksti, jonka verkko-osoitteet ovat klikattavia linkkejä.
    static func linked(_ text: String) -> AttributedString {
        var a = AttributedString(text)
        guard let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return a }
        for m in det.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = m.url, let r = Range(m.range, in: text), let ar = Range(r, in: a) else { continue }
            a[ar].link = url
            a[ar].underlineStyle = .single
        }
        return a
    }

    static func time(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = fi; f.dateFormat = "H.mm"; return f.string(from: d)
    }

    static func day(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Tänään" }
        if cal.isDateInTomorrow(d) { return "Huomenna" }
        if cal.isDateInYesterday(d) { return "Eilen" }
        let f = DateFormatter(); f.locale = fi
        let sameYear = cal.component(.year, from: d) == cal.component(.year, from: Date())
        f.dateFormat = sameYear ? "EEEEEE d.M." : "EEEEEE d.M.yyyy"
        return f.string(from: d).capitalized
    }

    static func longDay(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = fi; f.dateFormat = "cccc d. MMMM"
        let s = f.string(from: d)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Tänään – " + s }
        if cal.isDateInTomorrow(d) { return "Huomenna – " + s }
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        if h >= 24 && r == 0 && h % 24 == 0 { return "\(h / 24) vrk" }
        return r == 0 ? "\(h) h" : "\(h) h \(r) min"
    }

    /// "Ma 23.12. 9.00–10.30" tai "Tänään 9.00–Huomenna 1.00"
    static func range(_ t: TaskItem) -> String? {
        guard let s = t.start else { return nil }
        let cal = Calendar.current
        if !t.hasTime {
            if let e = t.end, !cal.isDate(e, inSameDayAs: s) { return "\(day(s)) – \(day(e))" }
            return day(s)
        }
        var out = "\(day(s)) \(time(s))"
        if let e = t.end {
            out += cal.isDate(e, inSameDayAs: s) ? "–\(time(e))" : " – \(day(e)) \(time(e))"
        }
        return out
    }
}
