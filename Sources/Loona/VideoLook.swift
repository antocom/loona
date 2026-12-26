import Foundation
import CoreImage

/// Colour presets applied to the video layer. Values mirror the Flutter client.
struct VideoLook: Identifiable, Equatable {
    let id: String
    let name: String
    let detail: String
    var saturation: Double = 1
    var contrast: Double = 1
    var brightness: Double = 0
    /// -1 cool, +1 warm. Zero leaves the colours unchanged.
    var warmth: Double = 0

    static let all: [VideoLook] = [
        VideoLook(id: "standard", name: "Originale", detail: "Colori del file"),
        VideoLook(id: "vivid", name: "Vivace", detail: "Colori più pieni",
                  saturation: 1.28, contrast: 1.08, brightness: 0.02),
        VideoLook(id: "cinema", name: "Cinema", detail: "Contrasto e toni caldi",
                  saturation: 0.94, contrast: 1.12, brightness: -0.01, warmth: 0.4),
        VideoLook(id: "night", name: "Notte", detail: "Meno luce, toni freddi",
                  saturation: 0.88, contrast: 0.96, brightness: -0.10, warmth: -0.4),
        VideoLook(id: "noir", name: "Bianco e nero", detail: "Solo scala di grigi",
                  saturation: 0, contrast: 1.14)
    ]

    static let standard = all[0]

    var isDefault: Bool { id == Self.standard.id }

    static func lookup(_ id: String?) -> VideoLook {
        all.first { $0.id == id } ?? standard
    }

    static func load(from defaults: UserDefaults = .standard) -> VideoLook {
        lookup(defaults.string(forKey: "videoLook"))
    }

    /// Core Image filters for this preset. Empty for the original picture.
    var filters: [CIFilter] {
        var result: [CIFilter] = []
        if saturation != 1 || contrast != 1 || brightness != 0,
           let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(saturation, forKey: kCIInputSaturationKey)
            controls.setValue(contrast, forKey: kCIInputContrastKey)
            controls.setValue(brightness, forKey: kCIInputBrightnessKey)
            result.append(controls)
        }
        if warmth != 0, let matrix = CIFilter(name: "CIColorMatrix") {
            let red = 1 + 0.12 * warmth
            let blue = 1 - 0.12 * warmth
            matrix.setValue(CIVector(x: red, y: 0, z: 0, w: 0),
                            forKey: "inputRVector")
            matrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0),
                            forKey: "inputGVector")
            matrix.setValue(CIVector(x: 0, y: 0, z: blue, w: 0),
                            forKey: "inputBVector")
            result.append(matrix)
        }
        return result
    }
}
