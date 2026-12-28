import AppKit

final class LinedTextView: NSTextView {
    static let fontSize: CGFloat = 14.5
    static let lineHeight: CGFloat = 28.0
    static let horizontalInset: CGFloat = 16.0
    static let topInset: CGFloat = 6.0
    static let baselineLift: CGFloat = 3.5
    static let italicObliqueness: CGFloat = 0.22

    private var theme: NoteTheme
    private var isNormalizing = false
    var onDocumentChanged: (() -> Void)?
    var onVisualStateChanged: (() -> Void)?

    private lazy var ruledParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = Self.lineHeight
        style.maximumLineHeight = Self.lineHeight
        style.lineSpacing = 0
        style.paragraphSpacing = 0
        style.paragraphSpacingBefore = 0
        style.lineBreakMode = .byWordWrapping
        return style
    }()

    init(frame frameRect: NSRect, theme: NoteTheme) {
        self.theme = theme
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(size: NSSize(width: frameRect.width, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)

        super.init(frame: frameRect, textContainer: textContainer)
        configureEditor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureEditor() {
        isEditable = true
        isSelectable = true
        isRichText = true
        allowsUndo = true
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = nil
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        drawsBackground = false
        backgroundColor = .clear
        usesFontPanel = false
        usesRuler = false
        importsGraphics = false
        allowsImageEditing = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        smartInsertDeleteEnabled = false

        isHorizontallyResizable = false
        isVerticallyResizable = true
        autoresizingMask = [.width]
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textContainerInset = NSSize(width: Self.horizontalInset, height: Self.topInset)

        defaultParagraphStyle = ruledParagraphStyle
        insertionPointColor = theme.insertionPointColor
        selectedTextAttributes = selectionAttributes(for: theme)
        typingAttributes = attributes(bold: false, italic: false)
    }

    private func selectionAttributes(for theme: NoteTheme) -> [NSAttributedString.Key: Any] {
        let bg = theme.isDark
            ? NSColor(srgbRed: 0.36, green: 0.58, blue: 0.92, alpha: 0.42)
            : NSColor(srgbRed: 0.22, green: 0.50, blue: 0.96, alpha: 0.22)
        return [.backgroundColor: bg]
    }

    func applyTheme(_ newTheme: NoteTheme) {
        theme = newTheme
        insertionPointColor = newTheme.insertionPointColor
        selectedTextAttributes = selectionAttributes(for: newTheme)

        if let storage = textStorage, storage.length > 0 {
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.addAttribute(.foregroundColor, value: newTheme.textColor, range: fullRange)
            storage.endEditing()
        }

        var updatedTyping = typingAttributes
        updatedTyping[.foregroundColor] = newTheme.textColor
        updatedTyping[.paragraphStyle] = ruledParagraphStyle
        updatedTyping[.baselineOffset] = Self.baselineLift
        if updatedTyping[.font] == nil {
            updatedTyping[.font] = Self.systemFont(bold: false)
        }
        typingAttributes = updatedTyping
        needsDisplay = true
    }

    static func systemFont(bold: Bool) -> NSFont {
        NSFont.systemFont(ofSize: fontSize, weight: bold ? .bold : .regular)
    }

    private func attributes(bold: Bool, italic: Bool) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: Self.systemFont(bold: bold),
            .foregroundColor: theme.textColor,
            .paragraphStyle: ruledParagraphStyle,
            .baselineOffset: Self.baselineLift,
        ]
        if italic {
            attrs[.obliqueness] = NSNumber(value: Double(Self.italicObliqueness))
        }
        return attrs
    }

    private static func isBold(_ attrs: [NSAttributedString.Key: Any]) -> Bool {
        guard let font = attrs[.font] as? NSFont else { return false }
        if NSFontManager.shared.traits(of: font).contains(.boldFontMask) {
            return true
        }
        return font.fontDescriptor.symbolicTraits.contains(.bold)
    }

    private static func isItalic(_ attrs: [NSAttributedString.Key: Any]) -> Bool {
        if let obliqueness = attrs[.obliqueness] as? NSNumber, obliqueness.doubleValue > 0.05 {
            return true
        }
        if let font = attrs[.font] as? NSFont {
            if NSFontManager.shared.traits(of: font).contains(.italicFontMask) {
                return true
            }
            if font.fontDescriptor.symbolicTraits.contains(.italic) {
                return true
            }
        }
        return false
    }

    // MARK: - Document Load & Export

    func load(document: NoteDocument) {
        guard let storage = textStorage else { return }
        isNormalizing = true
        defer { isNormalizing = false }

        let attributed = NSMutableAttributedString(
            string: document.text,
            attributes: attributes(bold: false, italic: false)
        )
        let totalLength = (document.text as NSString).length

        for run in document.runs {
            guard run.location >= 0, run.length > 0, run.location + run.length <= totalLength else {
                continue
            }
            let range = NSRange(location: run.location, length: run.length)
            attributed.setAttributes(attributes(bold: run.bold, italic: run.italic), range: range)
        }

        storage.setAttributedString(attributed)
        typingAttributes = attributes(bold: false, italic: false)
        setSelectedRange(NSRange(location: totalLength, length: 0))
        needsDisplay = true
    }

    func exportDocument() -> NoteDocument {
        guard let storage = textStorage else {
            return NoteDocument(text: "", runs: [])
        }
        let text = storage.string
        let fullLength = storage.length
        guard fullLength > 0 else {
            return NoteDocument(text: "", runs: [])
        }

        var runs: [StyleRun] = []
        storage.enumerateAttributes(in: NSRange(location: 0, length: fullLength), options: []) { attrs, range, _ in
            let bold = Self.isBold(attrs)
            let italic = Self.isItalic(attrs)
            if bold || italic {
                if let last = runs.last,
                   last.location + last.length == range.location,
                   last.bold == bold,
                   last.italic == italic {
                    runs[runs.count - 1] = StyleRun(
                        location: last.location,
                        length: last.length + range.length,
                        bold: bold,
                        italic: italic
                    )
                } else {
                    runs.append(StyleRun(
                        location: range.location,
                        length: range.length,
                        bold: bold,
                        italic: italic
                    ))
                }
            }
        }
        return NoteDocument(text: text, runs: runs)
    }

    // MARK: - Bold (Cmd+B) & Italic (Cmd+I)

    @objc func toggleBold(_ sender: Any?) {
        toggleTrait(.bold)
    }

    @objc func toggleItalic(_ sender: Any?) {
        toggleTrait(.italic)
    }

    private enum SimpleTrait {
        case bold
        case italic
    }

    private func toggleTrait(_ trait: SimpleTrait) {
        if hasMarkedText() {
            return
        }

        let range = selectedRange()
        if range.length == 0 {
            let currentlyBold = Self.isBold(typingAttributes)
            let currentlyItalic = Self.isItalic(typingAttributes)
            let newBold = (trait == .bold) ? !currentlyBold : currentlyBold
            let newItalic = (trait == .italic) ? !currentlyItalic : currentlyItalic
            typingAttributes = attributes(bold: newBold, italic: newItalic)
            return
        }

        guard let storage = textStorage, range.location + range.length <= storage.length else { return }

        // Determine whether entire selection already has the trait
        var allHaveTrait = true
        storage.enumerateAttributes(in: range, options: []) { attrs, _, stop in
            let hasTrait = (trait == .bold) ? Self.isBold(attrs) : Self.isItalic(attrs)
            if !hasTrait {
                allHaveTrait = false
                stop.pointee = true
            }
        }
        let targetState = !allHaveTrait

        // Snapshot previous styles in range for clean Undo/Redo
        var previousRuns: [(NSRange, Bool, Bool)] = []
        storage.enumerateAttributes(in: range, options: []) { attrs, subrange, _ in
            previousRuns.append((subrange, Self.isBold(attrs), Self.isItalic(attrs)))
        }

        let newRuns: [(NSRange, Bool, Bool)] = previousRuns.map { (subrange, b, i) in
            let nextB = (trait == .bold) ? targetState : b
            let nextI = (trait == .italic) ? targetState : i
            return (subrange, nextB, nextI)
        }

        applyStyleRuns(newRuns, undoPreviousRuns: previousRuns, actionName: trait == .bold ? "加粗" : "斜体")
    }

    private func applyStyleRuns(
        _ runs: [(NSRange, Bool, Bool)],
        undoPreviousRuns: [(NSRange, Bool, Bool)],
        actionName: String
    ) {
        guard let storage = textStorage else { return }
        let undoMgr = undoManager

        undoMgr?.registerUndo(withTarget: self) { target in
            target.applyStyleRuns(undoPreviousRuns, undoPreviousRuns: runs, actionName: actionName)
        }
        undoMgr?.setActionName(actionName)

        isNormalizing = true
        storage.beginEditing()
        for (subrange, bold, italic) in runs {
            if subrange.location + subrange.length <= storage.length {
                storage.setAttributes(attributes(bold: bold, italic: italic), range: subrange)
            }
        }
        storage.endEditing()
        isNormalizing = false

        if let first = runs.first {
            typingAttributes = attributes(bold: first.1, italic: first.2)
        }
        needsDisplay = true
        onDocumentChanged?()
    }

    // MARK: - Clean Paste & Normalization

    override func paste(_ sender: Any?) {
        pasteNormalized()
    }

    override func pasteAsPlainText(_ sender: Any?) {
        pasteNormalized(preserveBoldItalic: false)
    }

    override func pasteAsRichText(_ sender: Any?) {
        pasteNormalized(preserveBoldItalic: true)
    }

    private func pasteNormalized(preserveBoldItalic: Bool = true) {
        let pb = NSPasteboard.general
        let normalized: NSMutableAttributedString

        if preserveBoldItalic,
           let rtfData = pb.data(forType: .rtf),
           let rawAttributed = NSAttributedString(rtf: rtfData, documentAttributes: nil) {
            normalized = normalizeAttributedString(rawAttributed)
        } else if let plainText = pb.string(forType: .string) {
            let baseBold = Self.isBold(typingAttributes)
            let baseItalic = Self.isItalic(typingAttributes)
            normalized = NSMutableAttributedString(
                string: plainText,
                attributes: attributes(bold: baseBold, italic: baseItalic)
            )
        } else {
            return
        }

        let range = selectedRange()
        guard shouldChangeText(in: range, replacementString: normalized.string) else { return }

        isNormalizing = true
        textStorage?.replaceCharacters(in: range, with: normalized)
        isNormalizing = false
        didChangeText()

        let newCursor = range.location + normalized.length
        setSelectedRange(NSRange(location: newCursor, length: 0))
    }

    private func normalizeAttributedString(_ source: NSAttributedString) -> NSMutableAttributedString {
        // Strip object replacement characters (images/attachments)
        let cleaned = NSMutableAttributedString()
        let fullRange = NSRange(location: 0, length: source.length)
        source.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            let sub = (source.string as NSString).substring(with: range)
                .replacingOccurrences(of: "\u{FFFC}", with: "")
            guard !sub.isEmpty else { return }
            let bold = Self.isBold(attrs)
            let italic = Self.isItalic(attrs)
            cleaned.append(NSAttributedString(string: sub, attributes: attributes(bold: bold, italic: italic)))
        }
        return cleaned
    }

    override func didChangeText() {
        super.didChangeText()
        if !isNormalizing && !hasMarkedText() {
            normalizeStorageAttributes()
        }
        needsDisplay = true
        enclosingScrollView?.contentView.needsDisplay = true
        onDocumentChanged?()
        onVisualStateChanged?()
    }

    private func normalizeStorageAttributes() {
        guard let storage = textStorage, storage.length > 0 else { return }
        isNormalizing = true
        defer { isNormalizing = false }

        let fullRange = NSRange(location: 0, length: storage.length)
        var updates: [(NSRange, Bool, Bool)] = []
        var needsFix = false

        storage.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            let bold = Self.isBold(attrs)
            let italic = Self.isItalic(attrs)
            let expectedFont = Self.systemFont(bold: bold)
            let currentFont = attrs[.font] as? NSFont
            let currentPara = attrs[.paragraphStyle] as? NSParagraphStyle
            let currentOffset = attrs[.baselineOffset] as? CGFloat
            let currentColor = attrs[.foregroundColor] as? NSColor
            let hasExtraKeys = attrs.keys.contains { key in
                key != .font && key != .foregroundColor && key != .paragraphStyle
                    && key != .baselineOffset && key != .obliqueness
            }

            if currentFont?.fontName != expectedFont.fontName
                || currentFont?.pointSize != expectedFont.pointSize
                || currentPara?.minimumLineHeight != Self.lineHeight
                || currentPara?.maximumLineHeight != Self.lineHeight
                || currentOffset != Self.baselineLift
                || currentColor != theme.textColor
                || hasExtraKeys {
                needsFix = true
            }
            updates.append((range, bold, italic))
        }

        if needsFix {
            storage.beginEditing()
            for (range, bold, italic) in updates {
                storage.setAttributes(attributes(bold: bold, italic: italic), range: range)
            }
            storage.endEditing()
        }
    }

    // Ensure typing attributes stay normalized when moving caret
    override func setSelectedRange(_ charRange: NSRange, affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        super.setSelectedRange(charRange, affinity: affinity, stillSelecting: stillSelectingFlag)
        if !stillSelectingFlag && !hasMarkedText() {
            let bold = Self.isBold(typingAttributes)
            let italic = Self.isItalic(typingAttributes)
            typingAttributes = attributes(bold: bold, italic: italic)
            onVisualStateChanged?()
        }
    }

    // Block unused formatting shortcuts like Cmd+U (underline) / Cmd+T (font panel)
    override func underline(_ sender: Any?) {}
    @objc func orderFrontFontPanel(_ sender: Any?) {}

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(toggleBold(_:)) || item.action == #selector(toggleItalic(_:)) {
            return true
        }
        if item.action == #selector(underline(_:)) || item.action == #selector(NSFontManager.orderFrontFontPanel(_:)) {
            return false
        }
        return super.validateUserInterfaceItem(item)
    }

    // Keep context menu ultra clean
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let cutItem = NSMenuItem(title: "剪切", action: #selector(cut(_:)), keyEquivalent: "")
        let copyItem = NSMenuItem(title: "拷贝", action: #selector(copy(_:)), keyEquivalent: "")
        let pasteItem = NSMenuItem(title: "粘贴", action: #selector(paste(_:)), keyEquivalent: "")
        let boldItem = NSMenuItem(title: "加粗", action: #selector(toggleBold(_:)), keyEquivalent: "b")
        let italicItem = NSMenuItem(title: "斜体", action: #selector(toggleItalic(_:)), keyEquivalent: "i")
        let selectAllItem = NSMenuItem(title: "全选", action: #selector(selectAll(_:)), keyEquivalent: "")

        menu.addItem(cutItem)
        menu.addItem(copyItem)
        menu.addItem(pasteItem)
        menu.addItem(.separator())
        menu.addItem(boldItem)
        menu.addItem(italicItem)
        menu.addItem(.separator())
        menu.addItem(selectAllItem)
        return menu
    }

    // MARK: - Ruled Lined-Paper Background Drawing

    override func drawBackground(in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        // Overwrite dirty rect using .copy blend mode so translucent backgrounds never accumulate ghosted glyphs or carets.
        context.saveGState()
        context.setBlendMode(.copy)
        context.setFillColor(theme.backgroundColor.cgColor)
        context.fill(rect)
        context.restoreGState()

        let scale = window?.backingScaleFactor ?? 2.0
        let lineWidth = 1.0 / scale
        let step = Self.lineHeight
        let originY = Self.topInset

        let minLineIndex = max(1, Int(floor((rect.minY - originY) / step)))
        let maxY = max(bounds.maxY, rect.maxY)
        let maxLineIndex = Int(ceil((maxY - originY) / step)) + 1

        let leftX = Self.horizontalInset - 2.0
        let rightX = bounds.width - Self.horizontalInset + 2.0
        guard rightX > leftX else { return }

        context.saveGState()
        context.setStrokeColor(theme.ruleLineColor.cgColor)
        context.setLineWidth(lineWidth)

        for idx in minLineIndex...maxLineIndex {
            let rawY = originY + CGFloat(idx) * step
            if rawY > maxY { break }
            // Align to device pixel center for razor-sharp hairline
            let alignedY = floor(rawY * scale) / scale + (lineWidth * 0.5)
            context.move(to: CGPoint(x: leftX, y: alignedY))
            context.addLine(to: CGPoint(x: rightX, y: alignedY))
        }
        context.strokePath()
        context.restoreGState()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }
}
