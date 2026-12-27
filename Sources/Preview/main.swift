import AppKit

private let isChinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
private func tr(_ zh: String, _ en: String) -> String { isChinese ? zh : en }

final class DemoEditor: NSTextView {
    var typing: TypingSession!

    override func keyDown(with event:NSEvent) {
        if !typing.handle(Keyboard.event(event, composer:typing.composer), in:DemoTarget(editor:self),at:event.timestamp) {
            super.keyDown(with:event)
        }
    }
    override func mouseDown(with event:NSEvent) {
        typing.finish(DemoTarget(editor:self))
        super.mouseDown(with:event)
    }
    override func scrollWheel(with event:NSEvent) {
        super.scrollWheel(with:event)
        typing.display(DemoTarget(editor:self))
    }
    override func resignFirstResponder() -> Bool {
        typing?.finish(DemoTarget(editor:self))
        return super.resignFirstResponder()
    }
    func example(_ text: String) {
        window?.makeFirstResponder(self)
        typing.reset()
        unmarkText()
        string = ""
        setSelectedRange(NSRange(location:0,length:0))
        let target = DemoTarget(editor:self)
        for ch in text {
            if !typing.handle(ch == " " ? .space : .text(ch),in:target) { insertText(String(ch),replacementRange:currentRange) }
        }
    }
}
private struct DemoTarget: TextTarget {
    let editor: DemoEditor
    func selection() -> NSRange { editor.selectedRange() }
    func read(_ range:NSRange) -> String? {
        let text = editor.string as NSString
        guard range.location <= text.length, range.length <= text.length-range.location else { return nil }
        return text.substring(with:range)
    }
    func anchor() -> NSRect {
        let r = editor.hasMarkedText() ? editor.markedRange() : editor.selectedRange()
        guard r.location != NSNotFound else { return .zero }
        return editor.firstRect(forCharacterRange:NSRange(location:r.location,length:0),actualRange:nil)
    }
    func level() -> Int { editor.window?.level.rawValue ?? 0 }
    func mark(_ text:String) {
        let attributes:[NSAttributedString.Key:Any] = [
            .underlineStyle:NSUnderlineStyle.single.rawValue, .underlineColor:NSColor.controlAccentColor,
            .foregroundColor:NSColor.textColor, .font:editor.font ?? NSFont.systemFont(ofSize:23)
        ]
        let marked = NSAttributedString(string:text,attributes:attributes)
        editor.setMarkedText(marked,selectedRange:NSRange(location:marked.length,length:0),replacementRange:currentRange)
        if text.isEmpty { editor.unmarkText() }
    }
    func insert(_ text:String, replacing range:NSRange) {
        editor.insertText(text,replacementRange:range)
    }
}

final class PreviewDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var editor: DemoEditor!
    private let examples = ["hel","i would li","teh","how are you? i","electrical eng"]
    private let labels = ["hel", "I would li", "teh", "…? i", "electrical eng"]

    func applicationDidFinishLaunching(_ notification:Notification) {
        guard let resources = Bundle.main.resourceURL, let model = try? LanguageModel(directory:resources)
        else { NSApp.terminate(nil); return }
        let appmenu = NSMenu()
        let appitem = NSMenuItem()
        let file = NSMenu()
        file.addItem(withTitle:tr("退出 Lilt 试打","Quit Lilt Preview"),action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        appitem.submenu = file
        appmenu.addItem(appitem)
        let edititem = NSMenuItem()
        let editmenu = NSMenu(title:tr("编辑","Edit"))
        for (title, action, key) in [(tr("撤销","Undo"),Selector(("undo:")),"z"),(tr("剪切","Cut"),#selector(NSText.cut(_:)),"x"),
                                     (tr("拷贝","Copy"),#selector(NSText.copy(_:)),"c"),(tr("粘贴","Paste"),#selector(NSText.paste(_:)),"v"),
                                     (tr("全选","Select All"),#selector(NSText.selectAll(_:)),"a")] {
            editmenu.addItem(withTitle:title, action:action,keyEquivalent:key)
        }
        edititem.submenu = editmenu
        appmenu.addItem(edititem)
        NSApp.mainMenu = appmenu
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:790,height:408),
                          styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        window.title = tr("Lilt English 0.4 · 离线试打","Lilt English 0.4 · Offline Preview")
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.center()
        let base = window.contentView!
        let heading = NSTextField(labelWithString:tr("试试英文输入","Try typing in English"))
        heading.font = .systemFont(ofSize:23,weight:.semibold)
        heading.frame = NSRect(x:26,y:352,width:450,height:31)
        base.addSubview(heading)
        let clear = NSButton(title:tr("清空","Clear"),target:self,action:#selector(clearText))
        clear.bezelStyle = .rounded
        clear.frame = NSRect(x:671,y:351,width:95,height:32)
        base.addSubview(clear)
        let help = NSTextField(labelWithString:tr("只补全当前单词。按空格接受高亮词并收起候选栏，双空格加句号。＋ 展开，− 收起。",
            "Space accepts the highlighted word and closes the bar. Double-space adds a period. + expands, − collapses."))
        help.font = .systemFont(ofSize:13)
        help.textColor = .secondaryLabelColor
        help.frame = NSRect(x:27,y:323,width:744,height:23)
        base.addSubview(help)
        let scroll = NSScrollView(frame:NSRect(x:26,y:113,width:738,height:198))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 14
        scroll.layer?.masksToBounds = true
        scroll.layer?.borderWidth = 0.75
        scroll.layer?.borderColor = NSColor.separatorColor.cgColor
        editor = DemoEditor(frame:NSRect(origin:.zero,size:scroll.contentSize))
        let session = TypingSession(EnglishEngine(model:model),settings:Preferences())
        session.previewHost = base
        editor.typing = session
        session.panelKey = { [weak editor] key in
            guard let editor else { return }
            editor.typing.handle(key,in:DemoTarget(editor:editor))
        }
        editor.font = .systemFont(ofSize:23)
        editor.isRichText = false
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.textContainerInset = NSSize(width:22,height:20)
        editor.textContainer?.widthTracksTextView = true
        editor.autoresizingMask = [.width]
        editor.isContinuousSpellCheckingEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticTextCompletionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.allowsUndo = true
        editor.setAccessibilityLabel(tr("英文输入区","English typing area"))
        scroll.documentView = editor
        base.addSubview(scroll)
        var x: CGFloat = 27
        let prompt = NSTextField(labelWithString:tr("示例","Examples"))
        prompt.textColor = .secondaryLabelColor
        prompt.sizeToFit()
        prompt.setFrameOrigin(NSPoint(x:x,y:75))
        base.addSubview(prompt)
        x += ceil(prompt.frame.width) + 10
        for (i,title) in labels.enumerated() {
            let button = NSButton(title:title,target:self,action:#selector(example(_:)))
            button.tag = i
            button.bezelStyle = .rounded
            button.sizeToFit()
            button.setFrameOrigin(NSPoint(x:x,y:round(84-button.frame.height/2)))
            base.addSubview(button)
            x += ceil(button.frame.width)+6
        }
        let separator = NSBox(frame:NSRect(x:27,y:56,width:736,height:1))
        separator.boxType = .separator
        base.addSubview(separator)
        x = 27
        for option in Option.allCases {
            let button = NSButton(checkboxWithTitle:option.title,target:self,action:#selector(toggle(_:)))
            button.tag = option.rawValue
            button.state = session.composer.settings[keyPath:option.property] ? .on : .off
            button.font = .systemFont(ofSize:12)
            button.sizeToFit()
            button.setFrameOrigin(NSPoint(x:x,y:22))
            base.addSubview(button)
            x += ceil(button.frame.width)+18
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        window.makeFirstResponder(editor)
        DispatchQueue.main.async { [weak self] in self?.editor.example("hel") }
    }

    @objc func example(_ sender:NSButton) { editor.example(examples[sender.tag]) }
    @objc func clearText() { editor.example("") }
    @objc func toggle(_ sender:NSButton) {
        guard let option = Option(rawValue:sender.tag) else { return }
        editor.typing.finish(DemoTarget(editor:editor))
        editor.typing.composer.settings[keyPath:option.property] = sender.state == .on
        window.makeFirstResponder(editor)
    }
    func windowDidMove(_ notification: Notification) {
        if let editor { editor.typing.display(DemoTarget(editor:editor)) }
    }
    func windowDidResignKey(_ notification:Notification) { editor?.typing.hide() }
    func windowDidBecomeKey(_ notification:Notification) {
        if let editor { editor.typing.display(DemoTarget(editor:editor)) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = PreviewDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
