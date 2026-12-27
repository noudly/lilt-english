import AppKit

// Geometry in Cocoa points. Labels share the same system metrics in the IME and the typing demo.
enum CandidateStyle {
    static let bar: CGFloat = 31
    static let row: CGFloat = 25
    static let inset: CGFloat = 3
    static let more: CGFloat = 30
    static let cellGap: CGFloat = 3
    static let labelStart: CGFloat = 16
    static let wordFont = NSFont.systemFont(ofSize: 15.5, weight: .regular)
    static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium)
}

private final class ChoiceButton: NSButton {
    var word = ""
    var number = ""
    var chosen = false
    var actionBlock: (() -> Void)?
    private var hovering = false { didSet { needsDisplay = true } }
    private var hoverArea: NSTrackingArea?
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init() {
        super.init(frame:.zero)
        isBordered = false
        title = ""
        focusRingType = .none
        target = self
        action = #selector(choose)
        setButtonType(.momentaryChange)
    }
    required init?(coder:NSCoder) { fatalError("programmatic") }
    @objc func choose() { actionBlock?() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = hoverArea { removeTrackingArea(old) }
        let area = NSTrackingArea(rect:.zero, options:[.inVisibleRect,.activeAlways,.mouseEnteredAndExited], owner:self)
        addTrackingArea(area)
        hoverArea = area
    }
    override func mouseEntered(with event:NSEvent) { hovering = true }
    override func mouseExited(with event:NSEvent) { hovering = false }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect:bounds,xRadius:12.5,yRadius:12.5)
        if chosen || hovering || isHighlighted {
            let color: NSColor = chosen ? .controlAccentColor : NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.17 : 0.08)
            color.setFill()
            path.fill()
        }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        func label(_ text:String, font:NSFont, color:NSColor, x:CGFloat, width:CGFloat) {
            let attributes: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color,.paragraphStyle:style]
            let height = (text as NSString).size(withAttributes:attributes).height
            let area = NSRect(x:x,y:round(bounds.height-height)/2,width:width,height:height)
            (text as NSString).draw(in:area,withAttributes:attributes)
        }
        if !number.isEmpty {
            label(number,font:CandidateStyle.numberFont,color:chosen ? .white : .secondaryLabelColor,x:5,width:9)
        }
        let x = number.isEmpty ? 9 : CandidateStyle.labelStart
        label(word,font:CandidateStyle.wordFont,color:chosen ? .white : .labelColor,x:x,width:bounds.width-x-7)
    }
}

private final class MoreButton: NSButton {
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}

private final class Strip: NSView {
    var turn: ((Int) -> Void)?
    private var accumulated: CGFloat = 0
    private var last: TimeInterval = 0

    override func scrollWheel(with event:NSEvent) {
        guard event.momentumPhase.isEmpty else { return }
        if event.timestamp - last > 0.35 { accumulated = 0 }
        let amount = abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) ? event.scrollingDeltaY : event.scrollingDeltaX
        accumulated += amount
        if abs(accumulated) >= (event.hasPreciseScrollingDeltas ? 24 : 1) {
            turn?(accumulated < 0 ? 1 : -1)
            accumulated = 0
        }
        last = event.timestamp
    }
}

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class CandidatePanel: NSObject {
    private let panel: FloatingPanel
    private let strip = Strip()
    private let more = MoreButton()
    private let divider = NSBox()
    private let buttons = (0..<9).map { _ in ChoiceButton() }
    private let setRadius: (CGFloat) -> Void
    var onKey: ((Composer.Key) -> Void)?
    private weak var host: NSView?
    private let surface: NSView

    init(embeddedIn host: NSView? = nil) {
        self.host = host
        let frame = NSRect(x:0,y:0,width:400,height:CandidateStyle.bar)
        panel = FloatingPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],
                              backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.transient,.ignoresCycle,.fullScreenAuxiliary,.canJoinAllSpaces]
        strip.frame = frame
        strip.autoresizingMask = [.width,.height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame:frame)
            glass.style = .regular
            glass.contentView = strip
            surface = glass
            setRadius = { [weak glass] r in glass?.cornerRadius = r }
        } else {
            let blur = NSVisualEffectView(frame:frame)
            blur.material = .popover
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.wantsLayer = true
            blur.layer?.masksToBounds = true
            blur.addSubview(strip)
            surface = blur
            setRadius = { [weak blur] r in blur?.layer?.cornerRadius = r }
        }
        super.init()
        if let host {
            surface.isHidden = true
            surface.wantsLayer = true
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.2)
            shadow.shadowOffset = NSSize(width:0,height:-3)
            shadow.shadowBlurRadius = 10
            surface.shadow = shadow
            host.addSubview(surface)
        } else {
            panel.contentView = surface
        }
        for (i,button) in buttons.enumerated() {
            button.actionBlock = { [weak self] in self?.onKey?(.pick(i)) }
            strip.addSubview(button)
        }
        strip.turn = { [weak self] direction in self?.onKey?(.page(direction)) }
        more.title = ""
        more.isBordered = false
        more.focusRingType = .none
        more.imagePosition = .imageOnly
        more.contentTintColor = .secondaryLabelColor
        more.target = self
        more.action = #selector(toggle)
        strip.addSubview(more)
        divider.boxType = .separator
        strip.addSubview(divider)
    }

    @objc private func toggle() { onKey?(.toggleExpanded) }
    func hide() {
        if host != nil { surface.isHidden = true } else { panel.orderOut(nil) }
    }

    func present(_ composer: Composer, anchor: NSRect, clientLevel: Int) {
        let visible = composer.visible
        let mid = NSPoint(x:anchor.minX,y:anchor.midY)
        guard !visible.isEmpty, anchor.height > 0,
              let screen = NSScreen.screens.first(where:{ $0.frame.insetBy(dx:-2,dy:-2).contains(mid) })
        else { hide(); return }
        var area = screen.visibleFrame.insetBy(dx:6,dy:6)
        if let host, let window = host.window {
            area = window.convertToScreen(host.convert(host.bounds,to:nil)).insetBy(dx:10,dy:6)
        }
        let expanded = composer.expanded
        let cols = expanded ? 3 : visible.count
        let rows = (visible.count + cols-1)/cols
        let showMore = composer.canExpand
        let numbered = composer.numbered
        let tail: CGFloat = showMore ? CandidateStyle.more : 0
        let gap = CandidateStyle.cellGap
        let spare = 2*CandidateStyle.inset + gap * CGFloat(cols-1) + tail
        let cap = max(52, floor((min(680,area.width) - spare)/CGFloat(cols)))
        var widths = [CGFloat](repeating:expanded ? min(cap,105) : 40,count:cols)
        for (i, word) in visible.enumerated() {
            let w = ceil((word as NSString).size(withAttributes:[.font:CandidateStyle.wordFont]).width)
            widths[i%cols] = max(widths[i%cols],min(cap,w+(numbered ? 25 : 18)))
        }
        let width = widths.reduce(spare,+)
        let height = CandidateStyle.bar + CGFloat(rows-1)*(CandidateStyle.row+gap)
        let offset: CGFloat = numbered ? 19 : 12
        let x = min(max(area.minX,anchor.minX - offset),area.maxX - width)
        let below = anchor.minY-4-height
        let preferred = below >= area.minY ? below : anchor.maxY+4
        let y = max(area.minY,min(preferred,area.maxY-height))
        let frame = NSRect(x:floor(x),y:floor(y),width:ceil(width),height:height)
        if let host, let window = host.window {
            surface.frame = host.convert(window.convertFromScreen(frame),from:nil)
            surface.isHidden = false
        } else {
            let level = NSWindow.Level(rawValue:max(NSWindow.Level.floating.rawValue,clientLevel+1))
            if panel.level != level { panel.level = level }
            if frame != panel.frame { panel.setFrame(frame,display:false) }
        }
        setRadius(CandidateStyle.bar/2)
        strip.frame = NSRect(origin:.zero,size:frame.size)
        for (i,button) in buttons.enumerated() {
            button.isHidden = i >= visible.count
            if button.isHidden { continue }
            let col = i%cols
            let left = CandidateStyle.inset + widths.prefix(col).reduce(0,+) + CGFloat(col)*gap
            let top = CandidateStyle.inset + CGFloat(i/cols)*(CandidateStyle.row+gap)
            button.frame = NSRect(x:left,y:height-top-CandidateStyle.row,width:widths[col],height:CandidateStyle.row)
            button.word = visible[i]
            button.number = numbered ? String(i+1) : ""
            button.chosen = composer.highlighted == i
            button.setAccessibilityLabel(button.number.isEmpty ? button.word : button.number + " " + button.word)
            button.setAccessibilityValue(button.chosen ? "Selected" : nil)
            button.toolTip = button.word
            button.needsDisplay = true
        }
        more.isHidden = !showMore
        divider.isHidden = !showMore
        if showMore {
            more.frame = NSRect(x:width-tail,y:0,width:tail,height:height)
            divider.frame = NSRect(x:width-tail,y:5,width:1,height:height-10)
            let symbol = expanded ? "chevron.up" : "chevron.down"
            let title = expanded ? "Collapse" : "More candidates"
            more.image = NSImage(systemSymbolName:symbol,accessibilityDescription:title)?
                .withSymbolConfiguration(.init(pointSize:10,weight:.semibold))
            more.setAccessibilityLabel(title)
            more.toolTip = expanded ? "−  Previous page / Collapse" : "+  Expand / Next page"
        }
        if host == nil {
            if !panel.isVisible { panel.orderFrontRegardless() }
            panel.displayIfNeeded()
        }
    }
}
