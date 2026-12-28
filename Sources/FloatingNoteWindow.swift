import AppKit

final class FloatingNoteWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // Permanently block closing / minimizing; only app Cmd+Q terminates the app.
    override func performClose(_ sender: Any?) {}
    override func performMiniaturize(_ sender: Any?) {}
    override func close() {}
    override func miniaturize(_ sender: Any?) {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() {
            if key == "w" || key == "m" || key == "h" {
                // Silently swallow Close / Minimize / Hide shortcuts
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class NoteWindowController: NSWindowController, NSWindowDelegate, NSPopoverDelegate {
    private let headerHeight: CGFloat = 26.0
    private var theme: NoteTheme
    private var saveWorkItem: DispatchWorkItem?
    private var shadowRefreshWorkItem: DispatchWorkItem?

    private var containerView: NoteContainerView!
    private var headerView: NoteHeaderView!
    private var scrollView: NSScrollView!
    private var textView: LinedTextView!
    private var appearancePopover: NSPopover?
    private var popoverController: AppearancePopoverController?

    init() {
        let savedColor = NoteStorage.shared.loadColor()
        let savedOpacity = NoteStorage.shared.loadOpacity()
        self.theme = NoteTheme(baseColor: savedColor, opacity: savedOpacity)

        let initialFrame = Self.resolveInitialFrame()
        let window = FloatingNoteWindow(
            contentRect: initialFrame,
            styleMask: [.titled, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )

        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true

        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 200, height: 180)
        window.isMovableByWindowBackground = false

        super.init(window: window)
        window.delegate = self
        setupContent(in: window)
        loadSavedNote()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func resolveInitialFrame() -> NSRect {
        let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if let saved = NoteStorage.shared.loadWindowFrame() {
            // Ensure saved frame is at least partially visible on any active screen
            let isOnSomeScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(saved) }
            if isOnSomeScreen {
                return saved
            }
        }
        let width: CGFloat = 300
        let height: CGFloat = 380
        let x = visibleFrame.maxX - width - 28
        let y = visibleFrame.maxY - height - 28
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func setupContent(in window: NSWindow) {
        let bounds = NSRect(origin: .zero, size: window.frame.size)
        containerView = NoteContainerView(frame: bounds, theme: theme)
        containerView.autoresizingMask = [.width, .height]
        window.contentView = containerView

        headerView = NoteHeaderView(
            frame: NSRect(x: 0, y: bounds.height - headerHeight, width: bounds.width, height: headerHeight),
            theme: theme
        )
        headerView.autoresizingMask = [.width, .minYMargin]
        headerView.onSettingsClicked = { [weak self] button in
            self?.toggleAppearancePopover(relativeTo: button)
        }
        containerView.addSubview(headerView)

        let scrollFrame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - headerHeight)
        scrollView = NSScrollView(frame: scrollFrame)
        scrollView.autoresizingMask = [.width, .height]
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScrollElasticity = .none
        scrollView.wantsLayer = true
        scrollView.layer?.isOpaque = false
        scrollView.layer?.backgroundColor = nil
        scrollView.contentView.wantsLayer = true
        scrollView.contentView.layer?.isOpaque = false
        scrollView.contentView.layer?.backgroundColor = nil
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder

        textView = LinedTextView(
            frame: NSRect(origin: .zero, size: scrollView.contentSize),
            theme: theme
        )
        textView.minSize = NSSize(width: 0, height: scrollView.contentSize.height)
        textView.onDocumentChanged = { [weak self] in
            self?.scheduleSave()
        }
        textView.onVisualStateChanged = { [weak self] in
            self?.scheduleWindowSurfaceRefresh()
        }

        scrollView.documentView = textView
        containerView.addSubview(scrollView)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrollViewFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: scrollView
        )
        scrollView.postsFrameChangedNotifications = true

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrollViewDidScroll(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        scrollView.contentView.postsBoundsChangedNotifications = true
    }

    @objc private func scrollViewDidScroll(_ notification: Notification) {
        scheduleWindowSurfaceRefresh()
    }

    @objc private func scrollViewFrameDidChange(_ notification: Notification) {
        let contentHeight = scrollView.contentSize.height
        textView.minSize = NSSize(width: 0, height: contentHeight)
        if textView.frame.height < contentHeight {
            textView.setFrameSize(NSSize(width: scrollView.contentSize.width, height: contentHeight))
        }
        textView.needsDisplay = true
    }

    private func loadSavedNote() {
        let doc = NoteStorage.shared.loadDocument()
        textView.load(document: doc)
    }

    func focusEditor() {
        window?.makeFirstResponder(textView)
    }

    func saveImmediately() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        NoteStorage.shared.saveDocument(textView.exportDocument())
        if let frame = window?.frame {
            NoteStorage.shared.saveWindowFrame(frame)
        }
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NoteStorage.shared.saveDocument(self.textView.exportDocument())
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func scheduleWindowSurfaceRefresh() {
        shadowRefreshWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, let window = self.window else { return }
            self.textView.needsDisplay = true
            self.scrollView.contentView.needsDisplay = true
            window.displayIfNeeded()
            window.invalidateShadow()
        }
        shadowRefreshWorkItem = item
        // Run on the next frame after AppKit commits text/caret layout updates
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: item)
    }

    // MARK: - Appearance Popover

    private func toggleAppearancePopover(relativeTo button: NSButton) {
        if let existing = appearancePopover, existing.isShown {
            existing.performClose(nil)
            return
        }

        let controller = AppearancePopoverController(
            color: theme.baseColor,
            opacity: theme.opacity,
            onColorChange: { [weak self] newColor in
                self?.updateColor(newColor)
            },
            onOpacityChange: { [weak self] newOpacity in
                self?.updateOpacity(newOpacity)
            },
            onOpenCustomColorPicker: { [weak self] in
                self?.openCustomColorPanel()
            }
        )
        self.popoverController = controller

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = controller
        popover.delegate = self
        self.appearancePopover = popover

        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func openCustomColorPanel() {
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = theme.baseColor
        panel.level = .popUpMenu
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelDidChange(_:)))
        panel.orderFront(nil)
    }

    @objc private func colorPanelDidChange(_ sender: NSColorPanel) {
        let picked = sender.color.usingColorSpace(.sRGB) ?? sender.color
        let opaque = NSColor(
            srgbRed: picked.redComponent,
            green: picked.greenComponent,
            blue: picked.blueComponent,
            alpha: 1.0
        )
        updateColor(opaque)
        popoverController?.update(color: opaque, opacity: theme.opacity)
    }

    private func updateColor(_ newColor: NSColor) {
        theme = NoteTheme(baseColor: newColor, opacity: theme.opacity)
        NoteStorage.shared.saveColor(newColor)
        applyCurrentTheme()
    }

    private func updateOpacity(_ newOpacity: CGFloat) {
        theme = NoteTheme(baseColor: theme.baseColor, opacity: newOpacity)
        NoteStorage.shared.saveOpacity(newOpacity)
        applyCurrentTheme()
    }

    private func applyCurrentTheme() {
        containerView.applyTheme(theme)
        headerView.applyTheme(theme)
        textView.applyTheme(theme)
        window?.invalidateShadow()
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        return false
    }

    func windowDidMove(_ notification: Notification) {
        if let frame = window?.frame {
            NoteStorage.shared.saveWindowFrame(frame)
        }
    }

    func windowDidResize(_ notification: Notification) {
        if let frame = window?.frame {
            NoteStorage.shared.saveWindowFrame(frame)
        }
        textView.needsDisplay = true
    }

    func windowDidResignKey(_ notification: Notification) {
        saveImmediately()
    }

    func popoverDidClose(_ notification: Notification) {}
}

// MARK: - Root Container View

private final class NoteContainerView: NSView {
    private var theme: NoteTheme

    init(frame frameRect: NSRect, theme: NoteTheme) {
        self.theme = theme
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 11.0
        layer?.masksToBounds = true
        layer?.borderWidth = 1.0
        applyTheme(theme)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyTheme(_ newTheme: NoteTheme) {
        theme = newTheme
        // Keep root container layer transparent so header & textView paint the exact translucent color once with .copy blend mode.
        layer?.backgroundColor = nil
        layer?.borderColor = newTheme.borderColor.cgColor
        needsDisplay = true
    }
}

// MARK: - Minimal Top Drag Header & Subtle Settings Trigger

private final class NoteHeaderView: NSView {
    private var theme: NoteTheme
    private var settingsButton: NSButton!
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    var onSettingsClicked: ((NSButton) -> Void)?

    init(frame frameRect: NSRect, theme: NoteTheme) {
        self.theme = theme
        super.init(frame: frameRect)
        wantsLayer = true

        let btn = NSButton(frame: NSRect(x: frameRect.width - 28, y: 3, width: 22, height: 20))
        btn.autoresizingMask = [.minXMargin]
        btn.isBordered = false
        btn.title = ""
        btn.toolTip = "颜色与透明度"
        btn.target = self
        btn.action = #selector(settingsTapped(_:))
        btn.alphaValue = 0.48
        if let symbol = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: "颜色与透明度") {
            let config = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .regular)
            btn.image = symbol.withSymbolConfiguration(config)
            btn.imageScaling = .scaleProportionallyDown
        }
        addSubview(btn)
        self.settingsButton = btn
        applyTheme(theme)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyTheme(_ newTheme: NoteTheme) {
        theme = newTheme
        settingsButton.contentTintColor = newTheme.controlTintColor
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            settingsButton.animator().alphaValue = 0.95
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            settingsButton.animator().alphaValue = 0.48
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        if let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.setBlendMode(.copy)
            ctx.setFillColor(theme.backgroundColor.cgColor)
            ctx.fill(dirtyRect)
            ctx.restoreGState()
        }

        theme.headerTintColor.setFill()
        bounds.fill()

        // Bottom subtle hairline
        let sepRect = NSRect(x: 0, y: 0, width: bounds.width, height: 1.0 / (window?.backingScaleFactor ?? 2.0))
        theme.headerSeparatorColor.setFill()
        sepRect.fill()

        // Tiny subtle drag grip pill centered in header
        let gripW: CGFloat = 28
        let gripH: CGFloat = 3
        let gripRect = NSRect(
            x: (bounds.width - gripW) * 0.5,
            y: (bounds.height - gripH) * 0.5,
            width: gripW,
            height: gripH
        )
        let gripPath = NSBezierPath(roundedRect: gripRect, xRadius: 1.5, yRadius: 1.5)
        theme.gripColor.setFill()
        gripPath.fill()
    }

    @objc private func settingsTapped(_ sender: NSButton) {
        onSettingsClicked?(sender)
    }
}
