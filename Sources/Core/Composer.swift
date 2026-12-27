import Foundation

/// One per input session. The controller translates these results into IMK or preview edits.
final class Composer {
    enum Key {
        case text(Character), backspace, space, tab, enter, escape, move(Int), page(Int)
        case toggleExpanded, pick(Int), bypass
    }
    enum Edit: Equatable {
        case pass, consume, mark(String), insert(String), insertAndPass(String)
        case replace(suffix: String, with: String)
    }
    let engine: EnglishEngine
    var settings: Preferences
    private(set) var raw = ""
    private(set) var result = Suggestions(typed: "")
    private(set) var expanded = false
    private(set) var selection = 0
    private(set) var navigated = false
    private var context = TextContext("")
    private var pendingUndo: (suffix: String, original: String)?
    static let doubleSpaceInterval: TimeInterval = 0.45
    private var lastSpace: (when: TimeInterval, suffix: String)?
    var waitingForSpace: Bool { lastSpace != nil }
    var canUndo: Bool { pendingUndo != nil }
    var hasPanel: Bool { !raw.isEmpty && !result.words.isEmpty }
    let compactCount = 5
    var pageSize: Int { expanded ? 9 : compactCount }
    var pageStart: Int { selection / pageSize * pageSize }
    var visible: [String] { Array(result.words.dropFirst(pageStart).prefix(pageSize)) }
    var indexOnPage: Int { selection - pageStart }
    var highlighted: Int? {
        guard hasPanel else { return nil }
        if navigated { return indexOnPage }
        if result.words[selection] == result.typed { return nil }
        return indexOnPage
    }
    var canExpand: Bool { result.words.count > compactCount }
    var numbered: Bool { hasPanel && settings.numbersSelect }
    init(engine: EnglishEngine, settings: Preferences = Preferences()) {
        self.engine = engine
        self.settings = settings
    }

    func clear() {
        raw = ""
        result = Suggestions(typed:"")
        selection = 0
        expanded = false
        navigated = false
        context = TextContext("")
        pendingUndo = nil
        lastSpace = nil
    }

    func finish() -> String {
        defer { clear() }
        return result.typed
    }

    private func refresh() -> Edit {
        result = engine.suggest(raw, context:context, settings:settings)
        expanded = false
        navigated = false
        selection = 0
        return .mark(result.typed)
    }

    private func commit(_ value: String, ending: String = "", fix: Bool = false) -> Edit {
        let restore = result.typed
        let text = value + ending
        clear()
        if fix && value != restore { pendingUndo = (text,restore) }
        return .insert(text)
    }

    private func passThrough() -> Edit {
        let value = finish()
        return value.isEmpty ? .pass : .insertAndPass(value)
    }

    /// Only regular prose can arm the period shortcut. Empty lines, existing
    /// punctuation, URLs, paths and identifiers must not be rewritten.
    static func canEndSentence(_ text: String) -> Bool {
        guard let token = text.split(whereSeparator:{ $0.isWhitespace }).last,
              text.last?.isWhitespace == false,
              !token.contains(where: { "@/_\\#=`".contains($0) }) else { return false }
        let closers = ")”’]}>\"'»"
        let body = token.reversed().drop(while: { closers.contains($0) })
        guard let end = body.first, end.isLetter || end.isNumber else { return false }
        // Conservatively leave domain names, version strings and decimals alone.
        return !token.contains(".")
    }

    /// Commit the first space immediately. A second, independent keydown can
    /// replace that one space only while the caret and committed suffix match.
    func process(_ key: Key, before: String = "",
                 at time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Edit {
        let previousSpace = lastSpace
        lastSpace = nil
        guard case .space = key else { return processKey(key,before:before) }
        if let previousSpace, !before.hasSuffix(previousSpace.suffix) {
            clear()
            return .pass
        }
        if settings.doubleSpacePeriod, raw.isEmpty, let previousSpace,
           time >= previousSpace.when, time - previousSpace.when <= Self.doubleSpaceInterval {
            clear()
            pendingUndo = (". ", " ")
            return .replace(suffix:" ", with:". ")
        }
        let edit = processKey(key,before:before)
        if settings.doubleSpacePeriod, case .insert(let text) = edit, text.last == " " {
            let committed = text == " " ? before + text : text
            if Self.canEndSentence(String(committed.dropLast())) {
                lastSpace = (time, String(committed.suffix(24)))
            }
        }
        return edit
    }

    private func processKey(_ key:Key, before:String) -> Edit {
        let undo = pendingUndo
        pendingUndo = nil
        switch key {
        case .backspace:
            if raw.isEmpty {
                clear()
                if let undo, before.hasSuffix(undo.suffix) {
                    return .replace(suffix:undo.suffix,with:undo.original)
                }
                return .pass
            }
            raw.removeLast()
            if raw.isEmpty { clear(); return .mark("") }
            return refresh()
        case .text(let ch):
            if ch.isASCII && ch.isLetter || ((ch == "'" || ch == "’") && !raw.isEmpty && raw.last != "'") {
                if raw.isEmpty {
                    clear()
                    context = TextContext(before)
                    if context.literal { return .pass }
                }
                raw.append(ch == "’" ? "'" : ch)
                return refresh()
            }
            if canExpand && (ch == "+" || ch == "=") {
                // Keep common literal C++ expressions usable.
                if ch == "+" && raw == "C" && !expanded { return commit(raw,ending:"+") }
                if !expanded { expanded = true; return .consume }
                return scroll(1)
            }
            if expanded && "-−–—".contains(ch) {
                if pageStart > 0 { return scroll(-1) }
                collapse()
                return .consume
            }
            if numbered,
               let n = ch.wholeNumberValue, n >= 1, n <= visible.count {
                return commit(visible[n-1])
            }
            if hasPanel && (ch == "[" || ch == "]") {
                return scroll(ch == "]" ? 1 : -1)
            }
            guard !raw.isEmpty else { clear(); return .pass }
            if ch.isNumber || "@_/\\-+=#".contains(ch) {
                return commit(raw, ending:String(ch))
            }
            let chosen = navigated ? result.words[selection] : (result.automatic ?? result.typed)
            return commit(chosen, ending:String(ch), fix:!navigated && result.automatic != nil)
        case .space:
            guard !raw.isEmpty else {
                guard settings.doubleSpacePeriod, Self.canEndSentence(before) else { clear(); return .pass }
                return commit("", ending:" ")
            }
            // Accept immediately and clear the list in the same key event.
            let chosen = highlighted != nil ? result.words[selection] : (result.automatic ?? result.typed)
            return commit(chosen, ending:" ", fix:chosen != result.typed)
        case .tab:
            return passThrough()
        case .pick(let index):
            guard visible.indices.contains(index) else { return .consume }
            return commit(visible[index])
        case .enter:
            if navigated && hasPanel { return commit(result.words[selection]) }
            return passThrough()
        case .escape:
            if expanded { collapse(); return .consume }
            if !raw.isEmpty { return commit(raw) }
            return .pass
        case .toggleExpanded:
            guard canExpand else { return .consume }
            if expanded { collapse() } else { expanded = true }
            return .consume
        case .move(let step):
            guard hasPanel else { return passThrough() }
            navigated = true
            selection = (selection + step + result.words.count) % result.words.count
            return .consume
        case .page(let direction):
            guard hasPanel else { return passThrough() }
            return scroll(direction)
        case .bypass: return passThrough()
        }
    }

    private func collapse() {
        expanded = false
    }

    private func scroll(_ direction: Int) -> Edit {
        let count = result.words.count
        if count > 0 {
            let pages = (count + pageSize - 1) / pageSize
            let page = (selection / pageSize + direction + pages) % pages
            selection = page * pageSize
            navigated = true
        }
        return .consume
    }
}
