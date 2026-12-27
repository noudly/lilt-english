import AppKit

protocol TextTarget {
    func selection() -> NSRange
    func read(_ range: NSRange) -> String?
    func anchor() -> NSRect
    func level() -> Int
    func mark(_ text:String)
    func insert(_ text:String, replacing:NSRange)
}

let currentRange = NSRange(location:NSNotFound,length:0)

enum Keyboard {
    static func event(_ event:NSEvent, composer:Composer) -> Composer.Key {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !flags.intersection([.command,.control]).isEmpty { return .bypass }
        if flags.contains(.option) {
            if composer.expanded, let c = event.characters?.first, "—–".contains(c) { return .text(c) }
            return .bypass
        }
        if flags.contains(.shift) && [48,123,124,125,126,36,76].contains(event.keyCode) { return .bypass }
        switch event.keyCode {
        case 51: return .backspace
        case 53: return .escape
        case 49: return event.isARepeat || flags.contains(.shift) ? .bypass : .space
        case 48: return .tab
        case 36,76: return .enter
        case 123,124:
            return .move(event.keyCode == 123 ? -1 : 1)
        case 125:
            if composer.canExpand && !composer.expanded { return .toggleExpanded }
            return .move(composer.expanded ? 3 : 1)
        case 126:
            if composer.expanded && composer.indexOnPage < 3 { return .toggleExpanded }
            return .move(composer.expanded ? -3 : -1)
        case 116: return .page(-1)
        case 121: return .page(1)
        default:
            guard let value = event.characters, value.count == 1, let ch = value.first else { return .bypass }
            if composer.expanded && "−–—".contains(ch) { return .text(ch) }
            guard ch.isASCII, ch.asciiValue ?? 0 >= 32, ch.asciiValue != 127 else { return .bypass }
            return .text(ch)
        }
    }
}

final class TypingSession {
    let composer: Composer
    weak var previewHost: NSView?
    private var panel: CandidatePanel?
    private var expectedCaret: Int?
    var panelKey: ((Composer.Key) -> Void)?
    init(_ engine: EnglishEngine, settings: Preferences) {
        composer = Composer(engine:engine,settings:settings)
    }
    func hide() { panel?.hide() }
    func reset() {
        composer.clear()
        hide()
        expectedCaret = nil
    }
    func finish(_ target: TextTarget) {
        let word = composer.finish()
        reset()
        if !word.isEmpty { target.insert(word,replacing:currentRange) }
    }

    func display(_ target: TextTarget) {
        guard composer.hasPanel else { hide(); return }
        let anchor = target.anchor()
        guard anchor.height > 0 else { hide(); return }
        if panel == nil {
            let p = CandidatePanel(embeddedIn:previewHost)
            p.onKey = { [weak self] key in self?.panelKey?(key) }
            panel = p
        }
        panel?.present(composer,anchor:anchor,clientLevel:target.level())
    }

    @discardableResult
    func handle(_ key: Composer.Key, in target: TextTarget,
                at time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Bool {
        var preceding = ""
        var selection: NSRange?
        if composer.raw.isEmpty {
            if let expectedCaret {
                let pos = target.selection()
                selection = pos
                if pos.length != 0 || pos.location != expectedCaret { reset() }
            }
            let needText: Bool
            switch key {
            case .text(let ch): needText = ch.isLetter
            case .space: needText = composer.settings.doubleSpacePeriod
            case .backspace: needText = composer.canUndo
            default: needText = false
            }
            if needText {
                let pos = selection ?? target.selection()
                selection = pos
                // If the editor hides the context, suppress speculative sentence capitalization.
                if pos.location == NSNotFound { preceding = "… " }
                else if pos.location > 0 {
                    let count = min(pos.location,96)
                    let range = NSRange(location:pos.location-count,length:count)
                    preceding = target.read(range) ?? "… "
                }
            }
        }
        let edit = composer.process(key,before:preceding,at:time)
        // Hide before a potentially synchronous round trip to the IMK client.
        if !composer.hasPanel { hide() }
        var handled = true
        switch edit {
        case .mark(let text):
            target.mark(text)
        case .insert(let text):
            target.insert(text,replacing:currentRange)
        case .insertAndPass(let text):
            target.insert(text,replacing:currentRange)
            handled = false
        case .replace(let suffix,let original):
            guard let s = selection, s.location != NSNotFound, s.length == 0,
                  s.location >= suffix.utf16.count else { reset(); return false }
            let range = NSRange(location:s.location - suffix.utf16.count,length:suffix.utf16.count)
            guard target.read(range) == suffix else { reset(); return false }
            target.insert(original,replacing:range)
        case .pass: handled = false
        case .consume: break
        }
        if composer.raw.isEmpty && (composer.canUndo || composer.waitingForSpace) {
            let pos = target.selection()
            guard pos.location != NSNotFound, pos.length == 0 else { reset(); return handled }
            expectedCaret = pos.location
        } else {
            expectedCaret = nil
        }
        if composer.hasPanel { display(target) }
        return handled
    }
}
