import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var noteWindowController: NoteWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupMinimalMenu()

        noteWindowController = NoteWindowController()
        noteWindowController.showWindow(nil)
        noteWindowController.window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        noteWindowController.focusEditor()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        noteWindowController?.saveImmediately()
    }

    func applicationDidHide(_ notification: Notification) {
        // Keep the floating TODO visible even if "Hide Others" is triggered elsewhere
        DispatchQueue.main.async { [weak self] in
            NSApp.unhideWithoutActivation()
            self?.noteWindowController?.window?.orderFrontRegardless()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        noteWindowController?.window?.makeKeyAndOrderFront(nil)
        noteWindowController?.focusEditor()
        return true
    }

    private func setupMinimalMenu() {
        let mainMenu = NSMenu()

        // App Menu (Only Quit Cmd+Q — no Hide, no Hide Others, no Close!)
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "SimplestTODO")
        let quitItem = NSMenuItem(
            title: "退出 SimplestTODO",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (Undo, Redo, Cut, Copy, Paste, Select All)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Format Menu (Only Bold Cmd+B & Italic Cmd+I)
        let formatMenuItem = NSMenuItem()
        let formatMenu = NSMenu(title: "格式")
        formatMenu.addItem(withTitle: "加粗", action: #selector(LinedTextView.toggleBold(_:)), keyEquivalent: "b")
        formatMenu.addItem(withTitle: "斜体", action: #selector(LinedTextView.toggleItalic(_:)), keyEquivalent: "i")
        formatMenuItem.submenu = formatMenu
        mainMenu.addItem(formatMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
