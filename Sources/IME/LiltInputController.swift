import AppKit
import InputMethodKit

private struct IMKTarget: TextTarget {
    var client: IMKTextInput
    func selection() -> NSRange { client.selectedRange() }
    func read(_ range:NSRange) -> String? {
        var actual = currentRange
        guard let string = client.string(from:range,actualRange:&actual),
              actual.location != NSNotFound, actual.location <= range.location,
              actual.length <= 1024, actual.location + actual.length == range.location + range.length
        else { return nil }
        return string
    }
    func mark(_ text:String) {
        let attributes: [NSAttributedString.Key: Any] = [
            .underlineStyle:NSUnderlineStyle.single.rawValue,
            .underlineColor:NSColor.controlAccentColor
        ]
        let marked = NSAttributedString(string:text,attributes:attributes)
        client.setMarkedText(marked,selectionRange:NSRange(location:marked.length,length:0),replacementRange:currentRange)
        if text.isEmpty, client.markedRange().location != NSNotFound {
            client.insertText("",replacementRange:currentRange)
        }
    }
    func insert(_ text:String, replacing range:NSRange) { client.insertText(text,replacementRange:range) }
    func anchor() -> NSRect {
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex:0, lineHeightRectangle:&rect)
        if rect.height <= 0 {
            var actual = currentRange
            let marked = client.markedRange()
            let pos = marked.location == NSNotFound ? selection().location : marked.location
            if pos != NSNotFound {
                rect = client.firstRect(forCharacterRange:NSRange(location:pos,length:0), actualRange:&actual)
            }
        }
        return rect
    }
    func level() -> Int { Int(client.windowLevel()) }
}

@objc(LiltInputController)
final class LiltInputController: IMKInputController {
    static let sharedEngine: EnglishEngine? = {
        guard let url = Bundle.main.resourceURL, let model = try? LanguageModel(directory:url) else { return nil }
        return EnglishEngine(model:model)
    }()
    private lazy var typing: TypingSession? = {
        guard let engine = Self.sharedEngine else { return nil }
        let session = TypingSession(engine,settings:Option.load())
        session.panelKey = { [weak self] key in
            guard let self, let client = self.client() else { return }
            self.typing?.handle(key,in:IMKTarget(client:client))
        }
        return session
    }()
    private var literalMode = false
    private static let terminals: Set<String> = [
        "com.apple.Terminal","com.googlecode.iterm2","com.mitchellh.ghostty",
        "dev.warp.Warp-Stable","org.alacritty","net.kovidgoyal.kitty"
    ]
    override func recognizedEvents(_ sender:Any!) -> Int { Int(NSEvent.EventTypeMask.keyDown.rawValue) }
    override func activateServer(_ sender:Any!) {
        super.activateServer(sender)
        typing?.reset()
        typing?.composer.settings = Option.load()
        let bundleID = (sender as? IMKTextInput)?.bundleIdentifier() ?? ""
        literalMode = Self.terminals.contains(bundleID)
    }
    override func handle(_ event:NSEvent!, client sender:Any!) -> Bool {
        guard let event, event.type == .keyDown, !literalMode, let typing,
              let client = sender as? IMKTextInput else { return false }
        let target = IMKTarget(client:client)
        let key = Keyboard.event(event,composer:typing.composer)
        return typing.handle(key,in:target,at:event.timestamp)
    }
    override func composedString(_ sender:Any!) -> Any! { typing?.composer.result.typed ?? "" }
    override func originalString(_ sender:Any!) -> NSAttributedString! {
        NSAttributedString(string:typing?.composer.raw ?? "")
    }
    override func commitComposition(_ sender:Any!) {
        guard let client = (sender as? IMKTextInput) ?? self.client() else { typing?.reset(); return }
        typing?.finish(IMKTarget(client:client))
    }
    override func deactivateServer(_ sender:Any!) {
        commitComposition(sender)
        super.deactivateServer(sender)
    }
    override func hidePalettes() {
        typing?.hide()
        super.hidePalettes()
    }
    override func inputControllerWillClose() {
        typing?.reset()
        super.inputControllerWillClose()
    }

    override func menu() -> NSMenu! {
        let menu = NSMenu(title:"Lilt English")
        menu.autoenablesItems = false
        let settings = Option.load()
        let selectors = [#selector(togglePredictions(_:)),#selector(toggleCapitalization(_:)),
                         #selector(toggleCorrection(_:)),#selector(togglePeriod(_:)),#selector(toggleNumbers(_:))]
        for opt in Option.allCases {
            if opt == .doubleSpacePeriod { menu.addItem(.separator()) }
            let item = NSMenuItem(title:opt.title,action:selectors[opt.rawValue],keyEquivalent:"")
            item.target = self
            item.state = settings[keyPath:opt.property] ? .on : .off
            menu.addItem(item)
        }
        return menu
    }
    private func toggle(_ option:Option) {
        var prefs = Option.load()
        prefs[keyPath:option.property].toggle()
        UserDefaults.standard.set(prefs[keyPath:option.property],forKey:option.storageKey)
        commitComposition(nil)
        typing?.composer.settings = prefs
    }
    @objc func togglePredictions(_ sender:Any?) { toggle(.predictions) }
    @objc func toggleCapitalization(_ sender:Any?) { toggle(.capitalize) }
    @objc func toggleCorrection(_ sender:Any?) { toggle(.corrections) }
    @objc func togglePeriod(_ sender:Any?) { toggle(.doubleSpacePeriod) }
    @objc func toggleNumbers(_ sender:Any?) { toggle(.numbersSelect) }
}
