import AppKit

final class AppearancePopoverController: NSViewController {
    private var currentColor: NSColor
    private var currentOpacity: CGFloat
    private let onColorChange: (NSColor) -> Void
    private let onOpacityChange: (CGFloat) -> Void
    private let onOpenCustomColorPicker: () -> Void

    private var swatchButtons: [SwatchButton] = []
    private var customColorButton: CustomColorButton!
    private var opacitySlider: NSSlider!
    private var opacityValueLabel: NSTextField!

    init(
        color: NSColor,
        opacity: CGFloat,
        onColorChange: @escaping (NSColor) -> Void,
        onOpacityChange: @escaping (CGFloat) -> Void,
        onOpenCustomColorPicker: @escaping () -> Void
    ) {
        self.currentColor = color
        self.currentOpacity = opacity
        self.onColorChange = onColorChange
        self.onOpacityChange = onOpacityChange
        self.onOpenCustomColorPicker = onOpenCustomColorPicker
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 248, height: 126))
        self.view = root

        // Section 1: Color header
        let colorLabel = makeLabel("颜色")
        colorLabel.frame = NSRect(x: 14, y: 98, width: 60, height: 16)
        root.addSubview(colorLabel)

        // Color preset swatches + custom color wheel button in one clean row
        let presets = NoteColorPreset.presets
        let swatchSize: CGFloat = 24
        let spacing: CGFloat = 8.5
        let startX: CGFloat = 14
        let swatchY: CGFloat = 66

        for (index, preset) in presets.enumerated() {
            let x = startX + CGFloat(index) * (swatchSize + spacing)
            let btn = SwatchButton(
                frame: NSRect(x: x, y: swatchY, width: swatchSize, height: swatchSize),
                swatchColor: preset.color
            )
            btn.tag = index
            btn.toolTip = preset.name
            btn.target = self
            btn.action = #selector(presetSwatchClicked(_:))
            root.addSubview(btn)
            swatchButtons.append(btn)
        }

        let customX = startX + CGFloat(presets.count) * (swatchSize + spacing)
        let customBtn = CustomColorButton(frame: NSRect(x: customX, y: swatchY, width: swatchSize, height: swatchSize))
        customBtn.toolTip = "自定义颜色"
        customBtn.target = self
        customBtn.action = #selector(customColorClicked(_:))
        root.addSubview(customBtn)
        self.customColorButton = customBtn

        refreshSwatchSelection()

        // Hairline divider
        let divider = NSBox(frame: NSRect(x: 14, y: 52, width: 220, height: 1))
        divider.boxType = .separator
        root.addSubview(divider)

        // Section 2: Opacity label + value + slider
        let opacityLabel = makeLabel("透明度")
        opacityLabel.frame = NSRect(x: 14, y: 28, width: 60, height: 16)
        root.addSubview(opacityLabel)

        let valueLabel = makeLabel("\(Int(round(currentOpacity * 100)))%")
        valueLabel.alignment = .right
        valueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        valueLabel.frame = NSRect(x: 184, y: 28, width: 50, height: 16)
        root.addSubview(valueLabel)
        self.opacityValueLabel = valueLabel

        let slider = NSSlider(
            value: Double(currentOpacity),
            minValue: Double(NoteStorage.minOpacity),
            maxValue: Double(NoteStorage.maxOpacity),
            target: self,
            action: #selector(opacitySliderChanged(_:))
        )
        slider.frame = NSRect(x: 14, y: 8, width: 220, height: 18)
        slider.isContinuous = true
        slider.controlSize = .small
        root.addSubview(slider)
        self.opacitySlider = slider
    }

    private func makeLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        label.textColor = .secondaryLabelColor
        return label
    }

    func update(color: NSColor, opacity: CGFloat) {
        currentColor = color
        currentOpacity = opacity
        opacitySlider?.doubleValue = Double(opacity)
        opacityValueLabel?.stringValue = "\(Int(round(opacity * 100)))%"
        refreshSwatchSelection()
    }

    private func refreshSwatchSelection() {
        var matchedPreset = false
        for (index, button) in swatchButtons.enumerated() {
            let presetColor = NoteColorPreset.presets[index].color
            let isMatch = currentColor.isApproximatelyEqual(to: presetColor)
            button.isSelectedSwatch = isMatch
            if isMatch { matchedPreset = true }
        }
        customColorButton?.isSelectedSwatch = !matchedPreset
        customColorButton?.currentCustomColor = matchedPreset ? nil : currentColor
    }

    @objc private func presetSwatchClicked(_ sender: SwatchButton) {
        let preset = NoteColorPreset.presets[sender.tag]
        currentColor = preset.color
        refreshSwatchSelection()
        onColorChange(preset.color)
    }

    @objc private func customColorClicked(_ sender: Any?) {
        onOpenCustomColorPicker()
    }

    @objc private func opacitySliderChanged(_ sender: NSSlider) {
        let value = CGFloat(sender.doubleValue)
        currentOpacity = value
        opacityValueLabel.stringValue = "\(Int(round(value * 100)))%"
        onOpacityChange(value)
    }
}

private final class SwatchButton: NSButton {
    let swatchColor: NSColor
    var isSelectedSwatch: Bool = false {
        didSet { needsDisplay = true }
    }

    init(frame frameRect: NSRect, swatchColor: NSColor) {
        self.swatchColor = swatchColor
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let circleRect = bounds.insetBy(dx: 2.5, dy: 2.5)
        let path = NSBezierPath(ovalIn: circleRect)
        swatchColor.setFill()
        path.fill()

        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        path.lineWidth = 1.0
        path.stroke()

        if isSelectedSwatch {
            let ringPath = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.0, dy: 1.0))
            NSColor.controlAccentColor.setStroke()
            ringPath.lineWidth = 1.8
            ringPath.stroke()
        }
    }
}

private final class CustomColorButton: NSButton {
    var isSelectedSwatch: Bool = false {
        didSet { needsDisplay = true }
    }
    var currentCustomColor: NSColor? {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let circleRect = bounds.insetBy(dx: 2.5, dy: 2.5)
        let center = CGPoint(x: circleRect.midX, y: circleRect.midY)
        let radius = circleRect.width * 0.5

        ctx.saveGState()
        let clipPath = CGPath(ellipseIn: circleRect, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()

        // Draw subtle conic-like rainbow ring using wedges
        let segments = 24
        for i in 0..<segments {
            let startAngle = CGFloat(i) / CGFloat(segments) * 2.0 * .pi
            let endAngle = CGFloat(i + 1) / CGFloat(segments) * 2.0 * .pi
            let hue = CGFloat(i) / CGFloat(segments)
            ctx.move(to: center)
            ctx.addArc(center: center, radius: radius + 1, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            ctx.closePath()
            ctx.setFillColor(NSColor(calibratedHue: hue, saturation: 0.72, brightness: 0.96, alpha: 1.0).cgColor)
            ctx.fillPath()
        }

        // Inner center dot showing custom color if active, or white dot
        let innerRadius = radius * 0.48
        let innerRect = CGRect(
            x: center.x - innerRadius,
            y: center.y - innerRadius,
            width: innerRadius * 2,
            height: innerRadius * 2
        )
        ctx.setFillColor((currentCustomColor ?? NSColor.white).cgColor)
        ctx.fillEllipse(in: innerRect)
        ctx.restoreGState()

        let borderPath = NSBezierPath(ovalIn: circleRect)
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        borderPath.lineWidth = 1.0
        borderPath.stroke()

        if isSelectedSwatch {
            let ringPath = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.0, dy: 1.0))
            NSColor.controlAccentColor.setStroke()
            ringPath.lineWidth = 1.8
            ringPath.stroke()
        }
    }
}
