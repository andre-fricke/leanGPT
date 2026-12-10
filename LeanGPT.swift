import AppKit

final class ChatPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // Floating nonactivating panels also need to dispatch editing shortcuts themselves.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let action: Selector?
        if modifiers == .command {
            switch key {
            case "a": action = #selector(NSText.selectAll(_:))
            case "c": action = #selector(NSText.copy(_:))
            case "v": action = #selector(NSText.paste(_:))
            case "x": action = #selector(NSText.cut(_:))
            case "z": action = Selector(("undo:"))
            default: action = nil
            }
        } else if modifiers == [.command, .shift] && key == "z" {
            action = Selector(("redo:"))
        } else {
            action = nil
        }
        if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

final class DragArea: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

// Filled pixels keep these small controls easy to hit in a click-through clear window.
final class SolidHitButton: NSButton {
    enum Shape { case square, circle }
    enum Mark { case none, plus, history }
    var mark: Mark = .none
    var shape: Shape = .square
    var drawSolid = true { didSet { needsDisplay = true } }
    var fillColor = NSColor.controlAccentColor
    var fillOpacity: CGFloat = 0.35
    var outlines = false
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }
    override var firstBaselineOffsetFromTop: CGFloat {
        bounds.height / 2 + (font ?? NSFont.systemFont(ofSize: 13)).capHeight / 2
    }
    override var lastBaselineOffsetFromBottom: CGFloat {
        bounds.height / 2 - (font ?? NSFont.systemFont(ofSize: 13)).capHeight / 2
    }
    override func draw(_ dirtyRect: NSRect) {
        guard drawSolid else { super.draw(dirtyRect); return }
        let color = isEnabled ? fillColor : fillColor.withAlphaComponent(0.4)
        (isHighlighted ? color.blended(withFraction: 0.2, of: .white) ?? color : color).setFill()
        let side = min(CGFloat(12), min(bounds.width, bounds.height))
        let rect = NSRect(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2, width: side, height: side)
        let path = shape == .circle ? NSBezierPath(ovalIn: rect) : NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
        color.withAlphaComponent(isEnabled ? fillOpacity : fillOpacity * 0.4).setFill()
        path.fill()
        if outlines {
            color.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        let glyph = NSBezierPath()
        glyph.lineCapStyle = .round
        switch mark {
        case .none: return
        case .plus:
            glyph.lineWidth = 1.7
            glyph.move(to: NSPoint(x: rect.midX - 3, y: rect.midY))
            glyph.line(to: NSPoint(x: rect.midX + 3, y: rect.midY))
            glyph.move(to: NSPoint(x: rect.midX, y: rect.midY - 3))
            glyph.line(to: NSPoint(x: rect.midX, y: rect.midY + 3))
        case .history:
            glyph.lineWidth = 1
            glyph.move(to: NSPoint(x: rect.midX, y: rect.midY + 3))
            glyph.line(to: NSPoint(x: rect.midX, y: rect.midY))
            glyph.line(to: NSPoint(x: rect.midX + 2.5, y: rect.midY - 1.5))
        }
        color.setStroke()
        glyph.stroke()
    }
}

// A translucent interior gives outline icons a continuous clickable surface.
final class FilledIconButton: NSButton {
    enum Interior { case folder, history }
    var interior: Interior = .history
    var fillsInterior = false { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        if fillsInterior {
            (contentTintColor ?? .controlAccentColor).withAlphaComponent(isEnabled ? 0.35 : 0.15).setFill()
            let path: NSBezierPath
            switch interior {
            case .folder:
                path = NSBezierPath(roundedRect: NSRect(x: bounds.midX - 7, y: bounds.midY - 5, width: 14, height: 9), xRadius: 1, yRadius: 1)
            case .history:
                path = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 6, y: bounds.midY - 6, width: 12, height: 12))
            }
            path.fill()
        }
        super.draw(dirtyRect)
    }
}

final class ChatApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, NSTextViewDelegate {
    private var panel: ChatPanel!
    private var item: NSStatusItem!
    private let transcript = NSTextView()
    private let input = NSTextField()
    private var statusMessage = "Bereit" {
        didSet {
            input.toolTip = statusMessage
            item?.button?.toolTip = "leanGPT · " + statusMessage
        }
    }
    private var reset: SolidHitButton!
    private var historyButton: SolidHitButton!
    private let historyPopover = NSPopover()
    private var historyOverlay: ChatHistoryList?
    private var historyMouseMonitor: Any?
    private var activeHistoryList: ChatHistoryList? { historyOverlay ?? historyPopover.contentViewController as? ChatHistoryList }
    private var historyIsShown: Bool { historyOverlay != nil || historyPopover.isShown }
    private var historyStore: ChatHistoryStore!
    private var currentChat = ChatRecord()
    private var requestChat: ChatRecord?
    private var draftSave: DispatchWorkItem?
    private var testHistoryDirectory: URL?
    private var capture: NSButton!
    private var folder: FilledIconButton!
    private var transparency: SolidHitButton!
    private var inputFocus: SolidHitButton!
    private var inputRow: NSStackView!
    private var transparencyMenu: NSMenuItem!
    private let glass = NSVisualEffectView()
    private var headerTop: NSLayoutConstraint!
    private var transparentMode = UserDefaults.standard.bool(forKey: "transparentMode")
    private var folderInfo: NSMenuItem!
    private var revokeFolder: NSMenuItem!
    private var sharedFolder: URL?
    private var attachment: Data?
    private let attachmentImage = NSImageView()
    private var capturing = false
    private var request: CodexRequest?
    private var requestID = UUID()
    private var turns: [ChatTurn] = []
    private var lastExternalApplication: NSRunningApplication?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var escapeMonitor: Any?
    private let accent = NSColor(calibratedRed: 0.42, green: 0.84, blue: 0.77, alpha: 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        startFocusTracking()
        prepareHistory()
        if let path = UserDefaults.standard.string(forKey: "sharedDirectory") {
            let url = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
            var directory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &directory), directory.boolValue { sharedFolder = url }
        }
        buildMenu()
        buildPanel()
        show()
        if CommandLine.arguments.contains("--check-history") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.checkHistoryUI() }
            return
        }
        if CommandLine.arguments.contains("--check-focus") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.setTransparentMode(true, persist: false)
                self.input.stringValue = "Entwurf bleibt erhalten 🐉"
                self.inputFocus.performClick(nil)
                guard self.input.currentEditor() != nil, self.panel.isKeyWindow else {
                    fputs("Input focus check failed\n", stderr); exit(1)
                }
                for button in [self.inputFocus!, self.transparency!] {
                    guard let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds) else { exit(1) }
                    button.cacheDisplay(in: button.bounds, to: bitmap)
                    let alpha = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.alphaComponent ?? 0
                    guard alpha >= 0.3 && alpha <= (button === self.inputFocus ? 0.6 : 0.5) else {
                        fputs("Filled control check failed\n", stderr); exit(1)
                    }
                }
                for button in [self.folder!, self.historyButton!] {
                    guard let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds) else { exit(1) }
                    button.cacheDisplay(in: button.bounds, to: bitmap)
                    guard (bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.alphaComponent ?? 0) >= 0.3 else {
                        fputs("Filled toolbar interior check failed\n", stderr); exit(1)
                    }
                }
                guard self.inputFocus.frame.midX > self.input.frame.maxX,
                      abs(self.inputFocus.frame.midY - self.input.frame.midY) < 1 else {
                    fputs("Right-side input square alignment failed: input=\(self.input.frame), square=\(self.inputFocus.frame)\n", stderr); exit(1)
                }
                let target = self.lastExternalApplication
                let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: self.panel.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
                NSApp.sendEvent(escape)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    guard !self.panel.isKeyWindow, self.input.stringValue == "Entwurf bleibt erhalten 🐉" else {
                        fputs("Escape focus/draft check failed\n", stderr); exit(1)
                    }
                    if let target, !target.isTerminated {
                        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier else {
                            fputs("Previous application focus check failed\n", stderr); exit(1)
                        }
                    }
                    print("PASS: square focuses input; square/circle interiors translucent; folder/history interiors filled; Esc leaves focus; draft preserved; previous app restored when available")
                    NSApp.terminate(nil)
                }
            }
            return
        }
        if let index = CommandLine.arguments.firstIndex(of: "--preview"), CommandLine.arguments.count > index + 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.setTransparentMode(CommandLine.arguments.contains("--preview-transparent"), persist: false)
                self.append("Du", "Kannst du aktuelle Informationen im Internet nachschlagen?")
                self.append("Antwort", "Ja, bei Bedarf recherchiere ich selbst und nenne anklickbare Quellen, zum Beispiel die [Codex-Dokumentation](https://learn.chatgpt.com/docs/web-search).")
                guard let view = self.panel.contentView,
                      let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                do {
                    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
                    if CommandLine.arguments.contains("--preview-history") {
                        for i in 1...18 {
                            let record = ChatRecord()
                            record.messages = [ChatMessage(speaker: "Du", text: "Beispielchat \(i): Frage zu meinen Notizen")]
                            record.updatedAt = Date().addingTimeInterval(-Double(i) * 3600)
                            self.saveRecord(record)
                        }
                        self.showHistory()
                        let list = self.activeHistoryList!.view
                        list.layoutSubtreeIfNeeded()
                        let image = list.bitmapImageRepForCachingDisplay(in: list.bounds)!
                        list.cacheDisplay(in: list.bounds, to: image)
                        try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1] + ".chats.png"))
                        let full = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                        view.cacheDisplay(in: view.bounds, to: full)
                        try full.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1] + ".history.png"))
                    }
                } catch { exit(1) }
                NSApp.terminate(nil)
            }
        }
    }

    private func buildMenu() {
        let main = NSMenu()
        let applicationItem = NSMenuItem()
        let applicationMenu = NSMenu(title: "leanGPT")
        let quitApplication = NSMenuItem(title: "Quit leanGPT", action: #selector(quit), keyEquivalent: "q")
        quitApplication.target = self
        applicationMenu.addItem(quitApplication)
        applicationItem.submenu = applicationMenu
        main.addItem(applicationItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "bubble.left.and.bubble.right", accessibilityDescription: "leanGPT")
        item.button?.toolTip = "leanGPT"
        let menu = NSMenu()
        let showItem = NSMenuItem(title: "Chat einblenden", action: #selector(show), keyEquivalent: "")
        showItem.target = self; menu.addItem(showItem)
        let newItem = NSMenuItem(title: "Neuer Chat", action: #selector(newChat), keyEquivalent: "")
        newItem.target = self; menu.addItem(newItem)
        transparencyMenu = NSMenuItem(title: "Transparenter Modus", action: #selector(toggleTransparency), keyEquivalent: "")
        transparencyMenu.target = self; menu.addItem(transparencyMenu)
        menu.addItem(.separator())
        folderInfo = NSMenuItem(title: "Kein Ordner freigegeben", action: nil, keyEquivalent: "")
        menu.addItem(folderInfo)
        let choose = NSMenuItem(title: "Ordner freigeben …", action: #selector(chooseFolder), keyEquivalent: "")
        choose.target = self; menu.addItem(choose)
        revokeFolder = NSMenuItem(title: "Ordnerfreigabe entfernen und Chat leeren", action: #selector(removeFolder), keyEquivalent: "")
        revokeFolder.target = self; menu.addItem(revokeFolder)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "leanGPT beenden", action: #selector(quit), keyEquivalent: "q")
        quit.target = self; menu.addItem(quit)
        item.menu = menu
        updateFolderMenu()
    }

    private func buildPanel() {
        panel = ChatPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 330),
                          styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel.title = "leanGPT"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.minSize = NSSize(width: 340, height: 240)
        panel.maxSize = NSSize(width: 700, height: 800)
        panel.delegate = self
        panel.center()
        panel.setFrameAutosaveName("ScreenChatPanel")

        let content = NSView()
        content.appearance = NSAppearance(named: .darkAqua)
        panel.contentView = content
        glass.frame = content.bounds
        glass.autoresizingMask = [.width, .height]
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 13
        glass.layer?.masksToBounds = true
        content.addSubview(glass)

        let dragArea = DragArea()
        dragArea.toolTip = "Zum Verschieben ziehen"
        reset = SolidHitButton()
        reset.shape = .circle; reset.mark = .plus; reset.outlines = true
        reset.fillColor = accent
        reset.target = self; reset.action = #selector(newChat)
        reset.setAccessibilityLabel("Neuer Chat")
        reset.isBordered = false
        reset.contentTintColor = accent
        reset.toolTip = "Neuer Chat"
        reset.widthAnchor.constraint(equalToConstant: 22).isActive = true
        reset.heightAnchor.constraint(equalToConstant: 22).isActive = true
        historyButton = SolidHitButton()
        historyButton.shape = .circle; historyButton.mark = .history; historyButton.outlines = true
        historyButton.fillColor = accent
        historyButton.target = self; historyButton.action = #selector(showHistory)
        historyButton.setAccessibilityLabel("Bisherige Chats")
        historyButton.isBordered = false
        historyButton.contentTintColor = accent
        historyButton.toolTip = "Bisherige Chats öffnen"
        historyButton.widthAnchor.constraint(equalToConstant: 22).isActive = true
        historyButton.heightAnchor.constraint(equalToConstant: 22).isActive = true
        capture = NSButton(image: NSImage(systemSymbolName: "display", accessibilityDescription: "Bildschirm aufnehmen")!, target: self, action: #selector(captureScreen))
        capture.isBordered = false
        capture.contentTintColor = accent
        capture.widthAnchor.constraint(equalToConstant: 22).isActive = true
        capture.heightAnchor.constraint(equalToConstant: 22).isActive = true
        capture.toolTip = "Gesamten Bildschirm dieses Fensters aufnehmen und an die nächste Nachricht anhängen; erneut klicken entfernt das Bild."
        folder = FilledIconButton(image: NSImage(systemSymbolName: "folder", accessibilityDescription: "Ordner freigeben")!, target: self, action: #selector(chooseFolder))
        folder.interior = .folder
        folder.isBordered = false
        folder.contentTintColor = accent
        folder.toolTip = sharedFolder.map { "Freigegeben: " + $0.path + " · Klick zum Ändern" } ?? "Ordner zum Suchen und Lesen freigeben"
        folder.widthAnchor.constraint(equalToConstant: 22).isActive = true
        transparency = SolidHitButton()
        transparency.shape = .circle
        transparency.fillColor = accent
        transparency.target = self; transparency.action = #selector(toggleTransparency)
        transparency.setAccessibilityLabel("Transparenter Modus")
        transparency.isBordered = false
        transparency.contentTintColor = accent
        transparency.widthAnchor.constraint(equalToConstant: 22).isActive = true
        transparency.heightAnchor.constraint(equalToConstant: 22).isActive = true
        attachmentImage.imageScaling = .scaleProportionallyUpOrDown
        attachmentImage.isHidden = true
        attachmentImage.toolTip = "Bildschirmbild wird mit deiner nächsten Nachricht gesendet. Zum Entfernen erneut auf das Monitor-Symbol klicken."
        let top = NSStackView(views: [dragArea, attachmentImage, capture, folder, transparency, historyButton, reset])
        top.orientation = .horizontal; top.spacing = 7; top.alignment = .centerY
        dragArea.heightAnchor.constraint(equalTo: top.heightAnchor).isActive = true
        dragArea.widthAnchor.constraint(greaterThanOrEqualToConstant: 16).isActive = true
        attachmentImage.widthAnchor.constraint(equalToConstant: 35).isActive = true
        attachmentImage.heightAnchor.constraint(equalToConstant: 21).isActive = true

        transcript.isEditable = false
        transcript.isSelectable = true
        transcript.delegate = self
        transcript.isAutomaticLinkDetectionEnabled = false
        transcript.linkTextAttributes = [.foregroundColor: accent, .underlineStyle: NSUnderlineStyle.single.rawValue]
        transcript.drawsBackground = false
        transcript.textContainerInset = NSSize(width: 2, height: 8)
        transcript.isVerticallyResizable = true
        transcript.isHorizontallyResizable = false
        transcript.autoresizingMask = [.width]
        transcript.textContainer?.widthTracksTextView = true
        transcript.font = .systemFont(ofSize: 13)
        let scroll = NSScrollView()
        scroll.documentView = transcript
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        input.placeholderString = nil
        input.font = .systemFont(ofSize: 13)
        input.focusRingType = .none
        input.bezelStyle = .roundedBezel
        input.target = self; input.action = #selector(submit)
        input.delegate = self
        input.cell?.isScrollable = true
        input.cell?.sendsActionOnEndEditing = false
        input.setContentHuggingPriority(.defaultLow, for: .horizontal)
        inputFocus = SolidHitButton(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        inputFocus.font = input.font
        inputFocus.shape = .square
        inputFocus.fillColor = accent
        inputFocus.contentTintColor = accent
        // Match the visual weight of the outlined toolbar icons without adding a border.
        inputFocus.fillOpacity = 0.55
        inputFocus.isBordered = false
        inputFocus.target = self; inputFocus.action = #selector(focusInput)
        inputFocus.setAccessibilityLabel("Chat-Eingabe fokussieren")
        inputFocus.toolTip = "Hier klicken zum Schreiben · Esc zurück zur vorherigen App"
        inputFocus.widthAnchor.constraint(equalToConstant: 22).isActive = true
        inputFocus.heightAnchor.constraint(equalToConstant: 22).isActive = true
        let bottom = NSStackView(views: [input, inputFocus])
        inputRow = bottom
        bottom.orientation = .horizontal; bottom.spacing = 8; bottom.alignment = .centerY
        for view in [top, scroll, bottom] { view.translatesAutoresizingMaskIntoConstraints = false; content.addSubview(view) }
        headerTop = top.topAnchor.constraint(equalTo: content.topAnchor, constant: 34)
        NSLayoutConstraint.activate([
            headerTop,
            top.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            top.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            top.heightAnchor.constraint(equalToConstant: 22),
            scroll.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 5),
            scroll.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: top.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -10),
            bottom.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: top.trailingAnchor),
            bottom.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            input.heightAnchor.constraint(equalToConstant: 30)
        ])
        renderCurrentChat()
        setTransparentMode(transparentMode, persist: false)
    }

    private func prepareHistory() {
        let fm = FileManager.default
        let testing = CommandLine.arguments.contains("--preview") || CommandLine.arguments.contains("--check-focus") || CommandLine.arguments.contains("--check-history")
        var directory = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Screen Chat/Chats")
        if testing {
            directory = fm.temporaryDirectory.appendingPathComponent("screen-chat-history-test-" + UUID().uuidString)
            testHistoryDirectory = directory
        }
        do {
            historyStore = try ChatHistoryStore(directory: directory)
        } catch {
            let fallback = fm.temporaryDirectory.appendingPathComponent("screen-chat-history-fallback-" + UUID().uuidString)
            do { historyStore = try ChatHistoryStore(directory: fallback) }
            catch { NSApp.terminate(nil); return }
            currentChat.messages.append(ChatMessage(speaker: "Hinweis", text: "Der Chatverlauf kann derzeit nur vorübergehend gespeichert werden. Bitte den freien Speicher und die Zugriffsrechte prüfen."))
        }
        if let id = historyStore.activeID, let record = try? historyStore.load(id) { currentChat = record }
        try? historyStore.save(currentChat)
        try? historyStore.activate(currentChat.id)
    }

    private func saveRecord(_ record: ChatRecord) {
        do { try historyStore.save(record) }
        catch { statusMessage = "Chatverlauf konnte nicht gespeichert werden: " + error.localizedDescription }
    }

    private func saveActiveState() {
        draftSave?.cancel(); draftSave = nil
        currentChat.draft = input.currentEditor()?.string ?? input.stringValue
        currentChat.draftImage = attachment
        currentChat.turns = turns
        saveRecord(currentChat)
    }

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSTextField === input else { return }
        currentChat.updatedAt = Date()
        draftSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveActiveState() }
        draftSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func renderCurrentChat() {
        transcript.textStorage?.setAttributedString(NSAttributedString(string: ""))
        for message in currentChat.messages { drawMessage(message.speaker, message.text) }
        turns = currentChat.turns
        input.stringValue = currentChat.draft
        attachment = currentChat.draftImage
        attachmentImage.image = attachment.flatMap { NSImage(data: $0) }
        attachmentImage.isHidden = attachment == nil
        capture.setAccessibilityLabel(attachment == nil ? "Bildschirm aufnehmen" : "Angehängtes Bildschirmbild entfernen")
        capture.toolTip = attachment == nil ? "Bildschirm aufnehmen" : "Bild angehängt · Erneut klicken zum Entfernen"
        setBusy(false)
    }

    @objc private func showHistory() {
        guard !capturing else { return }
        if historyIsShown { closeHistory(); return }
        saveActiveState()
        let content = panel.contentView!
        let anchor = historyButton.convert(historyButton.bounds, to: content)
        let below = content.isFlipped ? content.bounds.maxY - anchor.maxY : anchor.minY - content.bounds.minY
        let maximumHeight = max(96, min(below - 64, min(panel.frame.height - 28, (panel.screen?.visibleFrame.height ?? panel.frame.height) - 64)))
        let controller = ChatHistoryList(entries: historyStore.entries, activeID: currentChat.id,
            maximumHeight: maximumHeight, width: min(300, panel.frame.width - 24), transparent: transparentMode) { [weak self] id in
                self?.closeHistory()
                self?.switchChat(id)
            }
        if transparentMode {
            let view = controller.view
            let size = controller.preferredContentSize
            view.frame = NSRect(x: content.bounds.maxX - size.width - 14, y: anchor.minY - size.height - 8, width: size.width, height: size.height)
            view.autoresizingMask = [.minXMargin, .minYMargin]
            historyOverlay = controller
            transcript.enclosingScrollView?.isHidden = true
            content.addSubview(view)
            view.layoutSubtreeIfNeeded()
            historyMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self, let list = self.historyOverlay else { return event }
                let point = content.convert(event.locationInWindow, from: nil)
                if event.window !== self.panel || (!list.view.frame.contains(point) && !anchor.contains(point)) { self.closeHistory() }
                return event
            }
            return
        }
        historyPopover.contentViewController = controller
        historyPopover.behavior = .transient
        historyPopover.animates = false
        historyPopover.show(relativeTo: historyButton.bounds, of: historyButton, preferredEdge: .minY)
    }

    private func closeHistory() {
        historyPopover.performClose(nil)
        historyOverlay?.view.removeFromSuperview()
        historyOverlay = nil
        transcript.enclosingScrollView?.isHidden = false
        if let monitor = historyMouseMonitor { NSEvent.removeMonitor(monitor); historyMouseMonitor = nil }
    }

    private func switchChat(_ id: UUID) {
        guard !capturing, id != currentChat.id else { return }
        saveActiveState()
        do {
            let record: ChatRecord
            if let pending = requestChat, pending.id == id { record = pending }
            else { record = try historyStore.load(id) }
            try historyStore.activate(id)
            currentChat = record
            renderCurrentChat()
            show()
        } catch { append("Hinweis", "Dieser Chat konnte nicht geöffnet werden: " + error.localizedDescription) }
    }

    private func checkHistoryUI() {
        func check(_ condition: Bool, _ message: String) {
            if !condition { fputs("History check failed: \(message)\n", stderr); exit(1) }
        }
        append("Du", "Erster Chat")
        append("Antwort", "Antwort eins")
        turns = [ChatTurn(question: "Erster Chat", answer: "Antwort eins")]
        input.stringValue = "Mein ungesendeter Entwurf 🐉"
        let first = currentChat.id
        newChat()
        check(currentChat.id != first && transcript.string.isEmpty, "new chat")
        append("Du", "Zweiter Chat")
        let second = currentChat
        let simulated = CodexRequest()
        request = simulated; requestChat = second
        second.pendingQuestion = "Zweiter Chat"
        newChat()
        let third = currentChat.id
        check(input.isEnabled && inputFocus.isEnabled, "background request allows drafting")
        finishReply(.success("Antwort im ursprünglichen Chat"), question: "Zweiter Chat", destination: second, active: simulated)
        check(currentChat.id == third && transcript.string.isEmpty, "background reply routing")
        switchChat(second.id)
        check(transcript.string.contains("Antwort im ursprünglichen Chat") && turns.count == 1, "restore completed reply/context")
        switchChat(first)
        check(input.stringValue == "Mein ungesendeter Entwurf 🐉" && turns.first?.answer == "Antwort eins", "restore draft/context")
        newChat()
        let empty = currentChat.id
        newChat()
        check(currentChat.id == empty, "avoid duplicate empty tabs")
        for i in 1...30 {
            let record = ChatRecord()
            record.messages = [ChatMessage(speaker: "Du", text: "Testchat \(i)")]
            saveRecord(record)
        }
        for transparent in [false, true] {
            setTransparentMode(transparent, persist: false)
            showHistory()
            let controller = activeHistoryList!
            controller.view.layoutSubtreeIfNeeded()
            check(controller.view.frame.height + 24 <= panel.frame.height, "height bound")
            check(controller.table.numberOfRows == historyStore.entries.count, "all chats listed")
            controller.table.scrollRowToVisible(controller.table.numberOfRows - 1)
            check(controller.scroll.contentView.bounds.minY > 0, "scrollable older chats")
            if transparent {
                check(historyOverlay != nil && !historyPopover.isShown, "transparent in-window history")
                check(panel.contentView!.bounds.contains(controller.view.frame), "history stays inside panel")
            }
            closeHistory()
            check(!historyIsShown && transcript.enclosingScrollView?.isHidden == false, "dismiss restores transcript")
        }
        print("PASS: new/switch chat, persisted draft/context, background answer routing, no duplicate empty chats, capped list height, scrollable older chats")
        NSApp.terminate(nil)
    }

    @objc private func toggleTransparency() { setTransparentMode(!transparentMode) }

    private func setTransparentMode(_ enabled: Bool, persist: Bool = true) {
        closeHistory()
        let frame = panel.frame
        let wasKey = panel.isKeyWindow
        let editor = input.currentEditor() as? NSTextView
        let selection = editor?.selectedRange()
        let draft = editor?.string ?? input.stringValue
        transparentMode = enabled
        if persist { UserDefaults.standard.set(enabled, forKey: "transparentMode") }
        panel.styleMask = enabled ? [.borderless, .resizable, .nonactivatingPanel] : [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = !enabled
        panel.isMovableByWindowBackground = true
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(type)?.isHidden = enabled
        }
        glass.isHidden = enabled
        headerTop.constant = enabled ? 12 : 34
        input.isBordered = false
        input.isBezeled = !enabled
        input.drawsBackground = !enabled
        inputRow.alignment = .centerY
        capture.isBordered = false
        reset.isBordered = false
        if !enabled { input.bezelStyle = .roundedBezel }
        folder.fillsInterior = enabled
        transparency.outlines = true
        transparency.drawSolid = true
        transparency.image = enabled ? nil : NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Transparenter Modus")
        transparency.toolTip = enabled ? "Transparenter Modus aus · Normalen Hintergrund wiederherstellen" : "Transparenter Modus ein · Hintergrund, Rand und Fensterknöpfe ausblenden"
        transparencyMenu.state = enabled ? .on : .off
        let range = NSRange(location: 0, length: transcript.textStorage?.length ?? 0)
        if enabled {
            transcript.textStorage?.addAttribute(.shadow, value: textShadow(), range: range)
        } else {
            transcript.textStorage?.removeAttribute(.shadow, range: range)
        }
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
        if editor != nil {
            input.stringValue = draft
            if wasKey {
                panel.makeKeyAndOrderFront(nil)
                panel.makeFirstResponder(input)
                if let selection, selection.location + selection.length <= (draft as NSString).length {
                    (input.currentEditor() as? NSTextView)?.setSelectedRange(selection)
                }
            }
        }
    }

    private func textShadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.85)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        return shadow
    }

    @objc private func show() {
        rememberExternalApplication(NSWorkspace.shared.frontmostApplication)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeFirstResponder(input)
    }

    @objc private func focusInput() {
        closeHistory()
        if let request, requestChat?.id == currentChat.id { request.cancel(); statusMessage = "Wird abgebrochen …"; return }
        show()
    }

    private func rememberExternalApplication(_ application: NSRunningApplication?) {
        guard let application, !application.isTerminated,
              application.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              application.bundleIdentifier != Bundle.main.bundleIdentifier,
              application.activationPolicy == .regular else { return }
        lastExternalApplication = application
    }

    private func startFocusTracking() {
        rememberExternalApplication(NSWorkspace.shared.frontmostApplication)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                self?.rememberExternalApplication(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
            })
        }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 53, event.window === self.panel,
                  self.panel.isKeyWindow, NSApp.modalWindow == nil else { return event }
            if self.historyIsShown { self.closeHistory(); return nil }
            self.releaseChatFocus()
            return nil
        }
    }

    private func releaseChatFocus() {
        closeHistory()
        let draft = input.currentEditor()?.string ?? input.stringValue
        panel.makeFirstResponder(nil)
        input.stringValue = draft
        saveActiveState()
        panel.resignKey()
        panel.resignMain()
        if let application = lastExternalApplication, !application.isTerminated,
           application.activate(options: []) { return }
        NSApp.deactivate()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if control === input && commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            releaseChatFocus()
            return true
        }
        return false
    }

    @objc private func newChat() {
        guard !capturing else { return }
        closeHistory()
        saveActiveState()
        if currentChat.hasContent { currentChat = ChatRecord() }
        else { currentChat.messages = [] }
        saveRecord(currentChat)
        try? historyStore.activate(currentChat.id)
        renderCurrentChat()
        statusMessage = "Neuer Chat · Enter zum Senden"
        show()
    }

    private func append(_ speaker: String, _ text: String) {
        currentChat.messages.append(ChatMessage(speaker: speaker, text: text))
        currentChat.updatedAt = Date()
        drawMessage(speaker, text)
        saveActiveState()
    }

    private func drawMessage(_ speaker: String, _ text: String) {
        let storage = transcript.textStorage!
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 6
        storage.append(NSAttributedString(string: speaker.uppercased() + "\n", attributes: [
            .font: NSFont.systemFont(ofSize: 9, weight: .semibold),
            .foregroundColor: speaker == "Du" ? accent : NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph]))
        var base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(white: 0.94, alpha: 1),
            .paragraphStyle: paragraph]
        if transparentMode { base[.shadow] = textShadow() }
        for segment in WebSources.segments(text) {
            var attributes = base
            if let url = segment.url {
                attributes[.link] = url
                attributes[.foregroundColor] = accent
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            storage.append(NSAttributedString(string: segment.text, attributes: attributes))
        }
        storage.append(NSAttributedString(string: "\n\n", attributes: base))
        if storage.length > 100000 {
            let range = (storage.string as NSString).range(of: "\n\n", options: [], range: NSRange(location: storage.length - 80000, length: 80000))
            if range.location != NSNotFound { storage.deleteCharacters(in: NSRange(location: 0, length: NSMaxRange(range))) }
        }
        transcript.scrollToEndOfDocument(nil)
    }

    private func setBusy(_ busy: Bool) {
        let busyHere = request != nil && requestChat?.id == currentChat.id
        input.isEnabled = !busyHere
        inputFocus.isEnabled = !capturing
        capture.isEnabled = !busyHere && !capturing
        folder.isEnabled = request == nil && !capturing
        inputFocus.toolTip = busyHere ? "Anfrage abbrechen" : "Hier klicken zum Schreiben · Enter sendet · Esc zurück zur vorherigen App"
        inputFocus.setAccessibilityLabel(busyHere ? "Anfrage abbrechen" : "Chat-Eingabe fokussieren")
        item.button?.toolTip = request != nil ? "leanGPT · Antwort wird erstellt" : "leanGPT"
    }

    @objc private func submit() {
        guard !capturing else { return }
        if let active = request {
            if requestChat?.id == currentChat.id {
                active.cancel()
                statusMessage = "Wird abgebrochen …"
            }
            return
        }
        let question = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        let prompt: String
        do { prompt = try ChatCore.prompt(turns: turns, question: question, fileRoot: sharedFolder) }
        catch { append("Hinweis", error.localizedDescription); return }
        guard ChatCore.codexPath() != nil else { append("Hinweis", OverlayError.missingCodex.localizedDescription); return }
        let active = CodexRequest()
        var fileAccess: FileAccess?
        if let root = sharedFolder {
            guard let helper = ChatCore.fileToolPath() else {
                append("Hinweis", "Das lokale Dateiwerkzeug fehlt. Bitte die App erneut installieren."); return
            }
            fileAccess = FileAccess(root: root, helper: helper)
        }
        let imageData = attachment
        let id = UUID(); requestID = id; request = active
        requestChat = currentChat
        append("Du", imageData == nil ? question : "▧ Bildschirmbild\n" + question)
        input.stringValue = ""
        currentChat.draft = ""
        currentChat.draftImage = imageData
        currentChat.pendingQuestion = question
        saveRecord(currentChat)
        let destination = currentChat
        setBusy(true)
        statusMessage = "Antwort wird erstellt · Websuche bei Bedarf …"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try active.run(prompt: prompt, imageData: imageData, fileAccess: fileAccess) }
            DispatchQueue.main.async {
                guard let self, self.requestID == id else { return }
                self.finishReply(result, question: question, destination: destination, active: active)
            }
        }
    }

    private func finishReply(_ result: Result<String, Error>, question: String, destination: ChatRecord, active: CodexRequest) {
        request = nil; requestChat = nil
        destination.pendingQuestion = nil
        destination.updatedAt = Date()
        switch result {
        case .success(let answer):
            destination.draft = ""; destination.draftImage = nil
            destination.turns = Array((destination.turns + [ChatTurn(question: question, answer: answer)]).suffix(8))
            destination.messages.append(ChatMessage(speaker: "Antwort", text: answer))
        case .failure(let error):
            destination.draft = question
            destination.messages.append(ChatMessage(speaker: "Hinweis", text: error.localizedDescription))
        }
        saveRecord(destination)
        if currentChat.id == destination.id {
            renderCurrentChat()
            let tools = [active.fileToolCount > 0 ? "Lokale Dateien" : nil, active.searchCount > 0 ? "Websuche" : nil].compactMap { $0 }
            statusMessage = tools.isEmpty ? "Bereit" : tools.joined(separator: " · ")
            if panel.isKeyWindow { panel.makeFirstResponder(input) }
        } else { setBusy(false) }
    }

    private func clearAttachment() {
        attachment = nil
        currentChat.draftImage = nil
        attachmentImage.image = nil
        attachmentImage.isHidden = true
        capture.setAccessibilityLabel("Bildschirm aufnehmen")
        capture.toolTip = "Bildschirm aufnehmen · Bild an die nächste Nachricht anhängen"
        saveActiveState()
    }

    private func updateFolderMenu() {
        folderInfo.title = sharedFolder.map { "Freigegeben: " + $0.lastPathComponent } ?? "Kein Ordner freigegeben"
        revokeFolder.isHidden = sharedFolder == nil
    }

    @objc private func chooseFolder() {
        guard request == nil && !capturing else { statusMessage = "Zuerst die laufende Anfrage beenden."; return }
        let dialog = NSOpenPanel()
        dialog.title = "Ordner zum Lesen freigeben"
        dialog.message = "Der Assistent kann darin Dateien auflisten, suchen und lesen. Gelesene Inhalte werden zur Beantwortung an Codex gesendet. Dateien werden nicht verändert."
        dialog.prompt = "Freigeben"
        dialog.canChooseFiles = false; dialog.canChooseDirectories = true
        dialog.allowsMultipleSelection = false; dialog.canCreateDirectories = false
        if dialog.runModal() == .OK, let url = dialog.url {
            let text = input.stringValue
            sharedFolder = url.standardizedFileURL.resolvingSymlinksInPath()
            UserDefaults.standard.set(sharedFolder!.path, forKey: "sharedDirectory")
            newChat(); input.stringValue = text
            folder.toolTip = "Freigegeben: " + sharedFolder!.path + " · Klick zum Ändern"
            updateFolderMenu()
            append("Dateien", "Freigegeben: " + sharedFolder!.path + ". Du kannst jetzt Fragen zu den Dateien stellen.")
        }
    }

    @objc private func removeFolder() {
        guard !capturing else { return }
        requestID = UUID()
        request?.cancel(); request = nil
        if let pending = requestChat {
            pending.draft = pending.pendingQuestion ?? pending.draft
            pending.pendingQuestion = nil
            if currentChat.id == pending.id { input.stringValue = pending.draft }
            saveRecord(pending)
        }
        requestChat = nil
        sharedFolder = nil
        UserDefaults.standard.removeObject(forKey: "sharedDirectory")
        newChat()
        folder.toolTip = "Ordner zum Suchen und Lesen freigeben"
        updateFolderMenu()
        statusMessage = "Ordnerfreigabe entfernt · Neuer Chat"
    }

    @objc private func captureScreen() {
        guard request == nil && !capturing else { return }
        if attachment != nil {
            clearAttachment()
            statusMessage = "Bild entfernt · Enter zum Senden"
            return
        }
        capturing = true
        capture.isEnabled = false; inputFocus.isEnabled = false; reset.isEnabled = false; folder.isEnabled = false; historyButton.isEnabled = false
        statusMessage = "Bildschirm wird aufgenommen …"
        let preferredDisplayID = (panel.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        Task { @MainActor in
            defer {
                capturing = false
                reset.isEnabled = true; historyButton.isEnabled = true
                setBusy(false)
            }
            do {
                let data = try await ScreenCapture.capture(preferredDisplayID: preferredDisplayID)
                attachment = data
                attachmentImage.image = NSImage(data: data)
                attachmentImage.isHidden = false
                capture.setAccessibilityLabel("Angehängtes Bildschirmbild entfernen")
                capture.toolTip = "Bild angehängt · Erneut klicken zum Entfernen"
                statusMessage = "Bildschirmbild angehängt · Frage schreiben und Enter"
                saveActiveState()
            } catch {
                append("Hinweis", error.localizedDescription)
                statusMessage = "Keine Aufnahme · Chat ohne Bild weiter möglich"
            }
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        closeHistory()
        saveActiveState()
        panel.orderOut(nil)
        return false
    }
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let value = (link as? URL)?.absoluteString ?? (link as? String ?? "")
        if let url = WebSources.safeURL(value) { NSWorkspace.shared.open(url) }
        return true
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        closeHistory()
        saveActiveState()
        if let requestChat { saveRecord(requestChat) }
        request?.cancel()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        if let testHistoryDirectory { try? FileManager.default.removeItem(at: testHistoryDirectory) }
    }
}

@main enum Main {
    static func main() {
        if CommandLine.arguments.contains("--smoke-files") {
            do {
                let fm = FileManager.default
                let root = fm.temporaryDirectory.appendingPathComponent("screen-chat-file-smoke-" + UUID().uuidString)
                try fm.createDirectory(at: root, withIntermediateDirectories: false)
                defer { try? fm.removeItem(at: root) }
                let token = UUID().uuidString
                try ("Nur synthetische Testdaten. Prüfcode: " + token).write(to: root.appendingPathComponent("notiz.txt"), atomically: true, encoding: .utf8)
                guard let helper = ChatCore.fileToolPath() else { throw OverlayError.failed("Dateiwerkzeug fehlt.") }
                let prompt = try ChatCore.prompt(turns: [], question: "Lies notiz.txt mit dem lokalen Dateiwerkzeug und nenne genau den darin enthaltenen Prüfcode. Keine Websuche.", fileRoot: root)
                let request = CodexRequest()
                let answer = try request.run(prompt: prompt, fileAccess: FileAccess(root: root, helper: helper))
                print(answer)
                print("Completed file tools: \(request.fileToolCount)")
                guard answer.contains(token), request.fileToolCount > 0 else {
                    throw OverlayError.failed("Lokaler Dateizugriff im Integrationstest nicht nachgewiesen.")
                }
            } catch { fputs(error.localizedDescription + "\n", stderr); exit(1) }
            return
        }
        if CommandLine.arguments.contains("--smoke-codex") || CommandLine.arguments.contains("--smoke-image") || CommandLine.arguments.contains("--smoke-search") {
            do {
                var image: Data?
                let withImage = CommandLine.arguments.contains("--smoke-image")
                if withImage {
                    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 80, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    let red = NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1)
                    for x in 0..<80 { for y in 0..<80 { bitmap.setColor(red, atX: x, y: y) } }
                    image = bitmap.representation(using: .png, properties: [:])!
                }
                let search = CommandLine.arguments.contains("--smoke-search")
                let question = search ? "Welche Version der Python-3.15-Reihe wird auf python.org aktuell angeboten? Bitte überprüfe das jetzt online auf der offiziellen Seite und nenne einen direkten Quellenlink." : (withImage ? "Welche Farbe hat das angehängte Bild? Antworte mit genau einem deutschen Farbwort." : "Antworte ausschließlich mit: Verbindung funktioniert")
                let prompt = try ChatCore.prompt(turns: [], question: question)
                let request = CodexRequest()
                let answer = try request.run(prompt: prompt, imageData: image, timeout: 180)
                print(answer)
                if search {
                    print("Completed web searches: \(request.searchCount)")
                    guard request.searchCount > 0, WebSources.segments(answer).contains(where: { $0.url != nil }) else {
                        fputs("Websuche oder Quellenlink im Integrationstest nicht nachgewiesen.\n", stderr); exit(1)
                    }
                } else if !withImage {
                    print("Completed web searches: \(request.searchCount)")
                    guard request.searchCount == 0 else {
                        fputs("Unerwartete Websuche für eine einfache Testnachricht.\n", stderr); exit(1)
                    }
                }
            } catch { fputs(error.localizedDescription + "\n", stderr); exit(1) }
            return
        }
        let app = NSApplication.shared
        let delegate = ChatApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
