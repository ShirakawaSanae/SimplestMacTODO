import AppKit
import Foundation

struct StyleRun: Codable, Equatable {
    let location: Int
    let length: Int
    let bold: Bool
    let italic: Bool
}

struct NoteDocument: Codable {
    let text: String
    let runs: [StyleRun]
}

struct NoteColorPreset {
    let name: String
    let hex: String
    let color: NSColor

    static let presets: [NoteColorPreset] = [
        NoteColorPreset(name: "暖黄", hex: "#FFF7C2", color: NSColor(hex: "#FFF7C2")),
        NoteColorPreset(name: "米白", hex: "#FAF8F2", color: NSColor(hex: "#FAF8F2")),
        NoteColorPreset(name: "薄荷", hex: "#E2F6EB", color: NSColor(hex: "#E2F6EB")),
        NoteColorPreset(name: "晴空", hex: "#E3F1FF", color: NSColor(hex: "#E3F1FF")),
        NoteColorPreset(name: "樱粉", hex: "#FFE7EC", color: NSColor(hex: "#FFE7EC")),
        NoteColorPreset(name: "暮灰", hex: "#282A2E", color: NSColor(hex: "#282A2E")),
    ]
}

struct NoteTheme {
    let baseColor: NSColor
    let opacity: CGFloat

    var isDark: Bool {
        let srgb = baseColor.usingColorSpace(.sRGB) ?? baseColor
        let luminance = 0.2126 * srgb.redComponent
            + 0.7152 * srgb.greenComponent
            + 0.0722 * srgb.blueComponent
        return luminance < 0.45
    }

    var backgroundColor: NSColor {
        let srgb = baseColor.usingColorSpace(.sRGB) ?? baseColor
        return srgb.withAlphaComponent(opacity)
    }

    var textColor: NSColor {
        let textAlpha = max(0.82, min(1.0, opacity + 0.25))
        if isDark {
            return NSColor(srgbRed: 0.94, green: 0.94, blue: 0.96, alpha: textAlpha)
        } else {
            return NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: textAlpha)
        }
    }

    var ruleLineColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.13)
        } else {
            return NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.10)
        }
    }

    var headerTintColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.05)
        } else {
            return NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.04)
        }
    }

    var headerSeparatorColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.10)
        } else {
            return NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.08)
        }
    }

    var borderColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.14)
        } else {
            return NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.12)
        }
    }

    var controlTintColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 0.92, green: 0.92, blue: 0.95, alpha: 0.85)
        } else {
            return NSColor(srgbRed: 0.18, green: 0.18, blue: 0.20, alpha: 0.72)
        }
    }

    var gripColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.22)
        } else {
            return NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 0.16)
        }
    }

    var insertionPointColor: NSColor {
        if isDark {
            return NSColor(srgbRed: 0.96, green: 0.96, blue: 0.98, alpha: 0.95)
        } else {
            return NSColor(srgbRed: 0.12, green: 0.12, blue: 0.14, alpha: 0.95)
        }
    }
}

final class NoteStorage {
    static let shared = NoteStorage()

    private let defaults = UserDefaults.standard
    private let colorRedKey = "noteColor.r"
    private let colorGreenKey = "noteColor.g"
    private let colorBlueKey = "noteColor.b"
    private let hasCustomColorKey = "noteColor.saved"
    private let opacityKey = "noteOpacity"
    private let windowFrameKey = "noteWindowFrame"

    static let minOpacity: CGFloat = 0.25
    static let maxOpacity: CGFloat = 1.00

    private init() {}

    private var storageDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("SimplestTODO", isDirectory: true)
    }

    private var noteFileURL: URL {
        storageDirectory.appendingPathComponent("note.json")
    }

    func loadDocument() -> NoteDocument {
        guard let data = try? Data(contentsOf: noteFileURL),
              let doc = try? JSONDecoder().decode(NoteDocument.self, from: data) else {
            return NoteDocument(text: "", runs: [])
        }
        return doc
    }

    func saveDocument(_ doc: NoteDocument) {
        do {
            try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            let data = try encoder.encode(doc)
            try data.write(to: noteFileURL, options: .atomic)
        } catch {
            NSLog("SimplestTODO failed to save note: \(error.localizedDescription)")
        }
    }

    func loadColor() -> NSColor {
        guard defaults.bool(forKey: hasCustomColorKey) else {
            return NoteColorPreset.presets[0].color
        }
        let r = CGFloat(defaults.double(forKey: colorRedKey))
        let g = CGFloat(defaults.double(forKey: colorGreenKey))
        let b = CGFloat(defaults.double(forKey: colorBlueKey))
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    func saveColor(_ color: NSColor) {
        let srgb = color.usingColorSpace(.sRGB) ?? color
        defaults.set(true, forKey: hasCustomColorKey)
        defaults.set(Double(srgb.redComponent), forKey: colorRedKey)
        defaults.set(Double(srgb.greenComponent), forKey: colorGreenKey)
        defaults.set(Double(srgb.blueComponent), forKey: colorBlueKey)
    }

    func loadOpacity() -> CGFloat {
        if defaults.object(forKey: opacityKey) == nil {
            return 0.95
        }
        let value = CGFloat(defaults.double(forKey: opacityKey))
        return max(Self.minOpacity, min(Self.maxOpacity, value))
    }

    func saveOpacity(_ opacity: CGFloat) {
        let clamped = max(Self.minOpacity, min(Self.maxOpacity, opacity))
        defaults.set(Double(clamped), forKey: opacityKey)
    }

    func loadWindowFrame() -> NSRect? {
        guard let raw = defaults.string(forKey: windowFrameKey) else { return nil }
        let rect = NSRectFromString(raw)
        if rect.width >= 180 && rect.height >= 160 {
            return rect
        }
        return nil
    }

    func saveWindowFrame(_ frame: NSRect) {
        defaults.set(NSStringFromRect(frame), forKey: windowFrameKey)
    }
}

extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    func isApproximatelyEqual(to other: NSColor, tolerance: CGFloat = 0.02) -> Bool {
        guard let a = usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else {
            return false
        }
        return abs(a.redComponent - b.redComponent) <= tolerance
            && abs(a.greenComponent - b.greenComponent) <= tolerance
            && abs(a.blueComponent - b.blueComponent) <= tolerance
    }
}
