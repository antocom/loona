import SwiftUI

enum SubtitleColor: String, CaseIterable {
    case white, yellow, cyan, green
    var color: Color {
        switch self {
        case .white: return .white
        case .yellow: return .yellow
        case .cyan: return .cyan
        case .green: return .green
        }
    }
    var name: String {
        switch self {
        case .white: return "Bianco"
        case .yellow: return "Giallo"
        case .cyan: return "Ciano"
        case .green: return "Verde"
        }
    }
}

enum SubtitleFont: String, CaseIterable, Identifiable {
    case system, rounded, serif, monospace
    var id: String { rawValue }
    var name: String {
        switch self {
        case .system: return "Predefinito"
        case .rounded: return "Arrotondato"
        case .serif: return "Serif"
        case .monospace: return "Monospazio"
        }
    }
    var design: Font.Design {
        switch self {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospace: return .monospaced
        }
    }
}

struct SubtitleAppearanceControls: View {
    @AppStorage("subtitleSize") private var size = 24.0
    @AppStorage("subtitleColor") private var color = SubtitleColor.white.rawValue
    @AppStorage("subtitleFont") private var font = SubtitleFont.system.rawValue
    @AppStorage("subtitleBackground") private var background = 0.75
    @AppStorage("subtitleOutline") private var outline = true
    @AppStorage("subtitlePosition") private var position = 0.08

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Dimensione")
                Slider(value: $size, in: 14...48, step: 1)
                Text("\(Int(size))").monospacedDigit()
            }
            Picker("Colore", selection: $color) {
                ForEach(SubtitleColor.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
            }
            Picker("Carattere", selection: $font) {
                ForEach(SubtitleFont.allCases) { Text($0.name).tag($0.rawValue) }
            }
            HStack {
                Text("Sfondo")
                Slider(value: $background, in: 0...1, step: 0.05)
                Text("\(Int(background * 100))%").monospacedDigit()
            }
            Toggle("Contorno", isOn: $outline)
            Picker("Posizione", selection: $position) {
                Text("Bassa").tag(0.08)
                Text("Media").tag(0.18)
                Text("Alta").tag(0.30)
            }
            Button("Ripristina stile predefinito") {
                size = 24; color = SubtitleColor.white.rawValue; font = SubtitleFont.system.rawValue
                background = 0.75; outline = true; position = 0.08
            }
        }
        .onChange(of: size) { _ in SharedSettings.shared.publish() }
        .onChange(of: color) { _ in SharedSettings.shared.publish() }
        .onChange(of: font) { _ in SharedSettings.shared.publish() }
        .onChange(of: background) { _ in SharedSettings.shared.publish() }
        .onChange(of: outline) { _ in SharedSettings.shared.publish() }
        .onChange(of: position) { _ in SharedSettings.shared.publish() }
    }
}

struct StyledSubtitleText: View {
    let text: String
    @AppStorage("subtitleSize") private var size = 24.0
    @AppStorage("subtitleColor") private var color = SubtitleColor.white.rawValue
    @AppStorage("subtitleFont") private var font = SubtitleFont.system.rawValue
    @AppStorage("subtitleBackground") private var background = 0.75
    @AppStorage("subtitleOutline") private var outline = true

    var body: some View {
        ZStack {
            if outline {
                ForEach(0..<8) { i in
                    Text(text).foregroundStyle(.black)
                        .offset(x: cos(Double(i) * .pi / 4) * 1.5, y: sin(Double(i) * .pi / 4) * 1.5)
                }
            }
            Text(text).foregroundStyle((SubtitleColor(rawValue: color) ?? .white).color)
        }
        .font(.system(size: size, weight: .semibold,
                      design: (SubtitleFont(rawValue: font) ?? .system).design))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.black.opacity(background), in: RoundedRectangle(cornerRadius: 6))
    }
}
