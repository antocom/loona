import SwiftUI
import AVKit

enum NavigationLayout: String, CaseIterable, Identifiable {
    case sidebar, top, compact
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sidebar: return "Sidebar"
        case .top: return "Barra superiore"
        case .compact: return "Menu compatto"
        }
    }
    var description: String {
        switch self {
        case .sidebar: return "Sezioni sempre visibili sulla sinistra."
        case .top: return "Navigazione in alto, più spazio alla libreria."
        case .compact: return "Una barra di icone e contenuti in primo piano."
        }
    }
}

enum LoonaStyle {
    static let background = Color(red: 7 / 255, green: 8 / 255, blue: 15 / 255)
    static let panel = Color(red: 16 / 255, green: 18 / 255, blue: 31 / 255)
    static let surface = Color(red: 24 / 255, green: 27 / 255, blue: 46 / 255)
    static let surfaceHigh = Color(red: 36 / 255, green: 40 / 255, blue: 67 / 255)
    static let text = Color(red: 245 / 255, green: 243 / 255, blue: 255 / 255)
    static let muted = Color(red: 154 / 255, green: 162 / 255, blue: 184 / 255)
    static let accent = Color(red: 182 / 255, green: 162 / 255, blue: 255 / 255)
    static let mint = Color(red: 111 / 255, green: 227 / 255, blue: 216 / 255)
    static let line = Color.white.opacity(0.14)
    static let accentSoft = Color(red: 230 / 255, green: 221 / 255, blue: 255 / 255)
    static let accentDeep = Color(red: 141 / 255, green: 121 / 255, blue: 255 / 255)
    static let accentGradient = LinearGradient(colors: [accentSoft, accent, accentDeep],
                                               startPoint: .topLeading, endPoint: .bottomTrailing)
    static let wordmarkGradient = LinearGradient(colors: [text, accent, mint],
                                                 startPoint: .leading, endPoint: .trailing)
    static let panelGradient = LinearGradient(colors: [Color(red: 0.075, green: 0.086, blue: 0.17), panel],
                                              startPoint: .top, endPoint: .bottom)
}

private struct LoonaSymbol: Shape {
    var play: Bool = false
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if play {
            p.move(to: CGPoint(x: 146, y: 83))
            p.addQuadCurve(to: CGPoint(x: 143, y: 86), control: CGPoint(x: 143, y: 81))
            p.addLine(to: CGPoint(x: 143, y: 133))
            p.addQuadCurve(to: CGPoint(x: 147, y: 135), control: CGPoint(x: 143, y: 138))
            p.addLine(to: CGPoint(x: 181, y: 113))
            p.addQuadCurve(to: CGPoint(x: 181, y: 107), control: CGPoint(x: 185, y: 110))
        } else {
            p.move(to: CGPoint(x: 162, y: 47))
            p.addCurve(to: CGPoint(x: 50, y: 120), control1: CGPoint(x: 111, y: 28), control2: CGPoint(x: 55, y: 65))
            p.addCurve(to: CGPoint(x: 139, y: 206), control1: CGPoint(x: 45, y: 174), control2: CGPoint(x: 86, y: 209))
            p.addQuadCurve(to: CGPoint(x: 202, y: 169), control: CGPoint(x: 183, y: 204))
            p.addCurve(to: CGPoint(x: 107, y: 124), control1: CGPoint(x: 162, y: 183), control2: CGPoint(x: 118, y: 159))
            p.addCurve(to: CGPoint(x: 162, y: 47), control1: CGPoint(x: 96, y: 89), control2: CGPoint(x: 119, y: 57))
        }
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 256, y: rect.height / 256))
    }
}

private struct LoonaPlayGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x = rect.minX, y = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x + w * 0.16, y: y + h * 0.05))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.50, y: y + h * 0.19), control: CGPoint(x: x + w * 0.30, y: y + h * 0.03))
        p.addLine(to: CGPoint(x: x + w * 0.94, y: y + h * 0.43))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.94, y: y + h * 0.57), control: CGPoint(x: x + w * 1.03, y: y + h * 0.50))
        p.addLine(to: CGPoint(x: x + w * 0.50, y: y + h * 0.82))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.16, y: y + h * 0.95), control: CGPoint(x: x + w * 0.30, y: y + h * 0.97))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.03, y: y + h * 0.76), control: CGPoint(x: x + w * 0.0, y: y + h * 0.90))
        p.addLine(to: CGPoint(x: x + w * 0.03, y: y + h * 0.24))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.16, y: y + h * 0.05), control: CGPoint(x: x + w * 0.0, y: y + h * 0.11))
        p.closeSubpath()
        return p
    }
}

struct LoonaMark: View {
    var size: CGFloat = 34
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.13, blue: 0.29), Color(red: 0.04, green: 0.045, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .strokeBorder(LinearGradient(colors: [LoonaStyle.accent.opacity(0.8), LoonaStyle.accent.opacity(0.18), LoonaStyle.mint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(1, size * 0.032))
            LoonaPlayGlyph()
                .fill(LinearGradient(colors: [Color(red: 0.88, green: 0.82, blue: 1), LoonaStyle.accent, LoonaStyle.mint], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.48, height: size * 0.48)
            Ellipse()
                .stroke(LinearGradient(colors: [LoonaStyle.accent, Color(red: 0.62, green: 0.95, blue: 0.92)], startPoint: .leading, endPoint: .trailing), lineWidth: max(1.2, size * 0.055))
                .frame(width: size * 0.74, height: size * 0.30)
                .rotationEffect(.degrees(-20))
        }
        .frame(width: size, height: size)
        .shadow(color: LoonaStyle.accent.opacity(0.35), radius: size * 0.16)
        .accessibilityHidden(true)
    }
}

struct LoonaActionStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .padding(.horizontal, 18).padding(.vertical, 12)
            .foregroundStyle(primary ? LoonaStyle.background : LoonaStyle.text)
            .background(primary
                        ? AnyShapeStyle(LoonaStyle.accentGradient)
                        : AnyShapeStyle(LinearGradient(colors: [LoonaStyle.surface.opacity(0.92), LoonaStyle.panel.opacity(0.92)], startPoint: .topLeading, endPoint: .bottomTrailing)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(primary ? Color.white.opacity(0.32) : LoonaStyle.line))
            .shadow(color: primary ? LoonaStyle.accent.opacity(0.45) : Color.black.opacity(0.25), radius: primary ? 16 : 8, x: 0, y: primary ? 6 : 3)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

@MainActor
final class ArtworkCache {
    static let shared = ArtworkCache()
    private let images = NSCache<NSString, NSImage>()
    func image(for key: String) -> NSImage? { images.object(forKey: key as NSString) }
    func store(_ image: NSImage, for key: String) { images.setObject(image, forKey: key as NSString) }
}

struct ArtworkView: View {
    @EnvironmentObject var store: AppStore
    let item: MediaItem
    var backdrop = false
    var transparent = false
    @State private var image: NSImage?
    private var cacheKey: String {
        "\(store.emby.base?.absoluteString ?? "local")|\(item.filePath ?? item.id)|\(backdrop)"
    }
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if !transparent {
                    LinearGradient(colors: [Color.indigo.opacity(0.65), LoonaStyle.panel],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center).clipped()
                } else if !transparent {
                    Image(systemName: item.isContainer ? "tv" : "play.rectangle")
                        .font(.system(size: min(38, geo.size.width / 4)))
                        .foregroundStyle(.white.opacity(0.40))
                }
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }
        .task(id: cacheKey) {
            let key = cacheKey
            image = ArtworkCache.shared.image(for: key)
            if image != nil { return }
            var loaded: NSImage?
            if item.isRemote {
                if backdrop, item.hasBackdrop == true,
                   let data = try? await store.emby.backdropData(item) {
                    loaded = NSImage(data: data)
                }
                if loaded == nil, backdrop, let id = item.imdbID,
                   let url = ArtworkURLs.background(imdbID: id),
                   let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(url)),
                   let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) {
                    loaded = NSImage(data: data)
                }
                if loaded == nil, item.imageTag != nil,
                   let data = try? await store.emby.imageData(item) {
                    loaded = NSImage(data: data)
                }
            } else if let path = item.filePath {
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: backdrop ? 1600 : 500, height: backdrop ? 900 : 700)
                if let frame = try? await generator.image(at: CMTime(seconds: 1, preferredTimescale: 600)) {
                    loaded = NSImage(cgImage: frame.image, size: .zero)
                }
            }
            guard !Task.isCancelled, let loaded else { return }
            ArtworkCache.shared.store(loaded, for: key)
            image = loaded
        }
        .accessibilityHidden(true)
    }
}

struct MediaCard: View {
    let item: MediaItem
    @State private var hovered = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(item: item)
                .aspectRatio(0.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [.clear, .black.opacity(0.32)], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(hovered ? 0.45 : 0.16), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
                .shadow(color: hovered ? LoonaStyle.accent.opacity(0.55) : .black.opacity(0.38),
                        radius: hovered ? 20 : 12, x: 0, y: hovered ? 8 : 6)
                .scaleEffect(hovered ? 1.035 : 1)
                .animation(.easeOut(duration: 0.16), value: hovered)
                .overlay(alignment: .topTrailing) {
                    if item.watched {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(LoonaStyle.mint)
                            .padding(8)
                    }
                }
                .overlay {
                    if hovered {
                        Image(systemName: item.isContainer ? "chevron.right" : "play.fill")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(LoonaStyle.background)
                            .frame(width: 46, height: 46)
                            .background(LinearGradient(colors: [LoonaStyle.accentSoft, LoonaStyle.accent], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                            .shadow(color: LoonaStyle.accent.opacity(0.6), radius: 16)
                    }
                }
            Text(item.title).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(LoonaStyle.text).lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading)
            Text(item.subtitle).font(.system(size: 12)).foregroundStyle(LoonaStyle.muted).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 16, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}

struct FeatureBanner: View {
    let item: MediaItem
    var open: (() -> Void)? = nil
    let play: () -> Void
    var seriesEpisodes = false
    var canPlay = true
    var immersive = false
    var edgeToEdge = false
    var body: some View {
        ZStack(alignment: .leading) {
            if !immersive { ArtworkView(item: item, backdrop: true) }
            LinearGradient(stops: [
                .init(color: LoonaStyle.background.opacity(0.94), location: 0),
                .init(color: LoonaStyle.background.opacity(0.68), location: 0.42),
                .init(color: LoonaStyle.background.opacity(0.06), location: 1)
            ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: LoonaStyle.background.opacity(0.30), location: 0.55),
                .init(color: LoonaStyle.background.opacity(0.94), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 12) {
                Text(seriesEpisodes ? "SERIE TV" : "IN EVIDENZA").font(.system(size: 10, weight: .bold)).tracking(1.4)
                    .foregroundStyle(LoonaStyle.accent)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(LinearGradient(colors: [LoonaStyle.accent.opacity(0.26), LoonaStyle.accent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
                    .overlay(Capsule().strokeBorder(LoonaStyle.accent.opacity(0.35)))
                MediaLogoTitle(item: item, fontSize: 40)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text.opacity(0.88))
                }
                if let overview = item.overview, !overview.isEmpty {
                    Text(overview).font(.system(size: 14)).foregroundStyle(LoonaStyle.text.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 560, alignment: .leading).textSelection(.enabled)
                }
                HStack(spacing: 10) {
                    Button(action: item.isContainer && !seriesEpisodes ? (open ?? play) : play) {
                        Label(seriesEpisodes ? "Riproduci episodio" : (item.isContainer ? "Esplora" : ((item.position ?? 0) > 0 && !item.watched ? "Riprendi" : "Riproduci")),
                              systemImage: item.isContainer && !seriesEpisodes ? "chevron.right" : "play.fill")
                    }.buttonStyle(LoonaActionStyle(primary: true))
                        .disabled((seriesEpisodes && !canPlay) || (item.isContainer && !seriesEpisodes && open == nil))
                    if !item.isContainer && !seriesEpisodes, let open {
                        Button(action: open) { Label("Dettagli", systemImage: "info.circle") }
                            .buttonStyle(LoonaActionStyle())
                    }
                }.padding(.top, 5)
            }.padding(28)
        }
        .frame(minHeight: 320)
        .clipShape(RoundedRectangle(cornerRadius: immersive || edgeToEdge ? 0 : 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: immersive || edgeToEdge ? 0 : 24, style: .continuous).strokeBorder(.white.opacity(immersive || edgeToEdge ? 0 : 0.10)))
        .shadow(color: .black.opacity(immersive || edgeToEdge ? 0 : 0.45), radius: 22, x: 0, y: 12)
    }
}

struct ResumeRow: View {
    let item: MediaItem
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(item: item, backdrop: true).frame(width: 95, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.14)))
                .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(LoonaStyle.text).lineLimit(1)
                Text(item.subtitle).font(.system(size: 11)).foregroundStyle(LoonaStyle.muted).lineLimit(1)
                if let ticks = item.ticks, ticks > 0, let position = item.position {
                    ProgressView(value: min(1, max(0, Double(position) / Double(ticks))))
                        .tint(LoonaStyle.accent)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [LoonaStyle.surface.opacity(0.95), LoonaStyle.panel.opacity(0.95)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(LoonaStyle.line))
        .contentShape(Rectangle())
    }
}

struct LayoutIllustration: View {
    let layout: NavigationLayout
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(LoonaStyle.background)
                if layout == .top {
                    Rectangle().fill(LoonaStyle.surface).frame(height: h * 0.19)
                    HStack(spacing: 5) {
                        Circle().fill(LoonaStyle.accent).frame(width: 7, height: 7)
                        ForEach(0..<3) { _ in
                            Capsule().fill(LoonaStyle.muted.opacity(0.65)).frame(width: w * 0.10, height: 3)
                        }
                    }.padding(.leading, 9).padding(.top, h * 0.065)
                } else {
                    let rail = layout == .sidebar ? w * 0.25 : w * 0.12
                    Rectangle().fill(LoonaStyle.surface).frame(width: rail)
                    VStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 3).fill(LoonaStyle.accent).frame(width: 12, height: 9)
                        ForEach(0..<4) { i in
                            HStack(spacing: 3) {
                                Circle().fill(i == 0 ? LoonaStyle.accent : LoonaStyle.muted).frame(width: 5, height: 5)
                                if layout == .sidebar {
                                    Capsule().fill(LoonaStyle.muted.opacity(0.6)).frame(width: w * 0.12, height: 3)
                                }
                            }
                        }
                    }.frame(width: rail).padding(.top, 9)
                }
                let left: CGFloat = layout == .sidebar ? w * 0.29 : (layout == .compact ? w * 0.16 : w * 0.05)
                let available = w - left - 8
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [Color.indigo.opacity(0.5), LoonaStyle.mint.opacity(0.65)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: layout == .compact ? available * 0.60 : available, height: h * 0.43)
                    .offset(x: left, y: layout == .top ? h * 0.25 : h * 0.13)
                if layout == .compact {
                    RoundedRectangle(cornerRadius: 5).fill(LoonaStyle.surface)
                        .frame(width: available * 0.34, height: h * 0.43)
                        .offset(x: left + available * 0.64, y: h * 0.13)
                }
                HStack(spacing: 4) {
                    ForEach(0..<5) { i in
                        RoundedRectangle(cornerRadius: 3)
                            .fill([LoonaStyle.accent, LoonaStyle.mint, LoonaStyle.muted][i % 3].opacity(0.58))
                    }
                }
                .frame(width: available, height: h * 0.28)
                .offset(x: left, y: h * 0.68)
            }.clipShape(RoundedRectangle(cornerRadius: 10))
        }.frame(height: 92)
    }
}

struct LayoutPicker: View {
    @Binding var selection: NavigationLayout
    var body: some View {
        VStack(spacing: 10) {
            ForEach(NavigationLayout.allCases) { layout in
                Button { selection = layout } label: {
                    HStack(spacing: 16) {
                        LayoutIllustration(layout: layout).frame(width: 150)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(layout.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(LoonaStyle.text)
                            Text(layout.description).font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: selection == layout ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20)).foregroundStyle(selection == layout ? LoonaStyle.accent : LoonaStyle.muted)
                    }
                    .padding(10)
                    .background(LoonaStyle.surface, in: RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(
                        selection == layout ? LoonaStyle.accent : .white.opacity(0.08), lineWidth: selection == layout ? 2 : 1))
                    .contentShape(RoundedRectangle(cornerRadius: 15))
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selection == layout ? [.isSelected] : [])
            }
        }
    }
}

struct WelcomeLayoutView: View {
    @Binding var layout: NavigationLayout
    let finish: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                LoonaMark(size: 42)
                Text("Benvenuto in Loona").font(.system(size: 25, weight: .bold)).foregroundStyle(LoonaStyle.text)
            }
            Text("Scegli come vuoi esplorare la libreria. Puoi cambiare stile in qualsiasi momento nelle Preferenze.")
                .font(.system(size: 14)).foregroundStyle(LoonaStyle.muted)
            LayoutPicker(selection: $layout)
            HStack {
                Spacer()
                Button("Continua", action: finish).buttonStyle(LoonaActionStyle(primary: true))
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 520)
            .background(LoonaStyle.panel).preferredColorScheme(.dark)
    }
}

struct LoonaPreferences: View {
    let chooseIMDbFolder: () -> Void
    @State private var tab = 0
    @AppStorage("navigationLayout") private var layoutRaw = NavigationLayout.top.rawValue
    @AppStorage("hasChosenNavigationLayout") private var hasChosen = false
    @AppStorage("seriesThemeEnabled") private var themeEnabled = true
    @AppStorage("seriesThemeVolume") private var themeVolume = 0.6
    private var selection: Binding<NavigationLayout> {
        Binding(get: { NavigationLayout(rawValue: layoutRaw) ?? .top },
                set: { layoutRaw = $0.rawValue; hasChosen = true; SharedSettings.shared.publish() })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Picker("Sezione preferenze", selection: $tab) {
                Text("Navigazione").tag(0)
                Text("Riproduzione").tag(1)
                Text("Dati").tag(2)
                Text("Aggiornamenti").tag(3)
            }.pickerStyle(.segmented).frame(maxWidth: 560)
            if tab == 0 {
            VStack(alignment: .leading, spacing: 16) {
                Text("Navigazione").font(.system(size: 24, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Text("Scegli lo stile dell’interfaccia di Loona.").foregroundStyle(LoonaStyle.muted)
                LayoutPicker(selection: selection)
            }
            } else if tab == 1 {
            VStack(alignment: .leading, spacing: 16) {
                Text("Aspetto sottotitoli").font(.system(size: 24, weight: .bold)).foregroundStyle(LoonaStyle.text)
                SubtitleAppearanceControls()
                Divider()
                Text("Temi delle serie").font(.system(size: 24, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Toggle("Riproduci il tema nel dettaglio della serie", isOn: $themeEnabled)
                    .onChange(of: themeEnabled) { _ in SharedSettings.shared.publish() }
                Text("Il tema viene riprodotto quando è disponibile sul server Emby.")
                    .foregroundStyle(LoonaStyle.muted)
                HStack {
                    Image(systemName: "speaker.wave.1")
                    Slider(value: $themeVolume, in: 0...1) { Text("Volume tema") }
                        .onChange(of: themeVolume) { _ in SharedSettings.shared.publish() }
                    Image(systemName: "speaker.wave.3")
                    Text("\(Int(themeVolume * 100))%").monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                }.disabled(!themeEnabled)
            }
            } else if tab == 2 {
                DataSourcesPreferences(chooseFolder: chooseIMDbFolder)
            } else {
                ReleaseUpdatePreferences()
            }
        }
        .frame(maxWidth: 800, alignment: .leading)
    }
}

@MainActor
func openLoonaPreferences() {
    NotificationCenter.default.post(name: .openLoonaPreferences, object: nil)
}

struct EpisodeRow: View {
    let item: MediaItem
    var body: some View {
        HStack(spacing: 16) {
            ArtworkView(item: item, backdrop: true)
                .frame(width: 128, height: 74).clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 5) {
                Text(item.index.map { "\($0). \(item.title)" } ?? item.title)
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(LoonaStyle.text)
                let meta = [item.subtitle, DetailFormat.duration(item.ticks)].compactMap { $0 }.filter { !$0.isEmpty }
                    .joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.system(size: 12)).foregroundStyle(LoonaStyle.muted).lineLimit(1)
                }
                if let overview = item.overview, !overview.isEmpty {
                    Text(overview).font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if item.watched { Image(systemName: "checkmark.circle.fill").foregroundStyle(LoonaStyle.mint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct ReleaseUpdatePreferences: View {
    @ObservedObject private var updates = ReleaseUpdates.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Aggiornamenti").font(.title2.bold()).foregroundStyle(LoonaStyle.text)
            Text("Loona verifica automaticamente le nuove versioni quando viene aperto.")
                .foregroundStyle(LoonaStyle.muted)
            Button("Controlla aggiornamenti") { Task { await updates.check(manual: true) } }
                .buttonStyle(LoonaActionStyle(primary: true)).disabled(updates.checking)
            if !updates.status.isEmpty { Text(updates.status).foregroundStyle(LoonaStyle.muted) }
            if let release = updates.available {
                Button("Aggiorna a Loona \(release.version)") {
                    Task { await updates.installAvailableUpdate() }
                }.buttonStyle(LoonaActionStyle(primary: true)).disabled(updates.updating)
                Button("Apri versione \(release.version)") {
                    NotificationCenter.default.post(name: .openLoonaWeb, object: release.page)
                }.buttonStyle(LoonaActionStyle())
            }
        }
    }
}

struct UpdateProgressOverlay: View {
    @ObservedObject private var updates = ReleaseUpdates.shared
    @State private var glow = false
    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(LoonaStyle.accent)
                    .scaleEffect(glow ? 1.08 : 0.94)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: glow)
                Text("Aggiornamento a Loona \(updates.available?.version ?? "")")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(LoonaStyle.text)
                if let error = updates.updateError {
                    Text(error).font(.system(size: 13)).foregroundStyle(.orange)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Button("Chiudi") { updates.clearUpdateError() }
                        .buttonStyle(LoonaActionStyle(primary: true))
                } else {
                    ProgressView(value: updates.progress ?? 0)
                        .progressViewStyle(.linear).tint(LoonaStyle.accent)
                        .animation(.easeInOut(duration: 0.25), value: updates.progress)
                    Text(updates.updateMessage).font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                }
            }
            .padding(26).frame(width: 360)
            .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.08)))
            .shadow(color: LoonaStyle.accent.opacity(0.35), radius: 34)
        }
        .onAppear { glow = true }
    }
}
