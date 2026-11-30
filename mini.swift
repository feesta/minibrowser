import Cocoa
import WebKit

// mini: a one-window WebKit browser in the Putty & Ink style.
// Usage: ./mini [url-or-file]    (no argument opens home.html)
// The page fills the window. Move the mouse to the top edge for the bar.

// Putty & Ink tokens
let putty  = NSColor(srgbRed: 0xEA/255, green: 0xE8/255, blue: 0xE1/255, alpha: 1)
let panelColor = NSColor(srgbRed: 0xF4/255, green: 0xF2/255, blue: 0xEC/255, alpha: 1)
let ink    = NSColor(srgbRed: 0x1A/255, green: 0x1A/255, blue: 0x1A/255, alpha: 1)
let border = ink.withAlphaComponent(0.9)
let accent = NSColor(srgbRed: 0xFF/255, green: 0x4A/255, blue: 0x00/255, alpha: 1)
let mono   = NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
let glyph  = NSFont.monospacedSystemFont(ofSize: 15, weight: .bold)
let barH: CGFloat = 60, btn: CGFloat = 38, stroke: CGFloat = 1.5, radius: CGFloat = 8
let lightsW: CGFloat = 78   // room for the traffic lights

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 800),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
win.center()
win.backgroundColor = putty
win.titleVisibility = .hidden
win.titlebarAppearsTransparent = true
win.appearance = NSAppearance(named: .aqua)   // light only, by design
// Hover: the bar shows when the cursor is in the top strip, and hides 350ms after it is more than a strip below the bar.
// That gap means the bit of page the bar used to cover stays clickable while the bar is up.
var shown = false                                // where the bar is headed
var reveal: CGFloat = 0                          // where it is: 0 tucked behind the page .. 1 all the way up
var grown = (dy: CGFloat(0), dh: CGFloat(0))     // how much the window gets pushed and grown at full reveal
var applied = (dy: CGFloat(0), dh: CGFloat(0))   // how much of that is on the window right now
var tide: Timer?, ebb: Timer?                    // the 150ms slide, and the 350ms wait before a hide
func inZone() -> Bool {   // is the cursor where the bar should stay up?
    let p = root.convert(win.mouseLocationOutsideOfEventStream, from: nil)
    return root.bounds.contains(p) && root.bounds.height - p.y <= (shown ? barH * 2 : barH)
}
let root = win.contentView!
let W = root.bounds.width, H = root.bounds.height

// Page: fills the window, including where the title bar would be
// Nothing persists: cookies, cache, local storage, IndexedDB and history live in memory and die with the process.
// New Identity throws the whole page away and builds a fresh one, which is everything a quit does short of quitting.
let ctl = Ctl()
var ucc = WKUserContentController()   // the shield script and the cookie rule, rebuilt with each page
var rules: WKContentRuleList?         // compiled once at launch, see Start
func makeWeb() -> WKWebView {
    let c = WKWebViewConfiguration()
    c.websiteDataStore = WKWebsiteDataStore.nonPersistent()
    c.mediaTypesRequiringUserActionForPlayback = []   // mini asks about audio itself; WebKit's click rule would block playback right after an allow
    ucc = WKUserContentController()
    ucc.addScriptMessageHandler(ctl, contentWorld: .page, name: "mini")
    if let rules { ucc.add(rules) }
    ctl.arm()
    c.userContentController = ucc
    let w = WKWebView(frame: root.bounds, configuration: c)
    w.autoresizingMask = [.width]   // height is placeWeb's alone, so growing the window for the bar never stretches the page
    w.setValue(false, forKey: "drawsBackground")   // putty shows through until the page paints
    w.navigationDelegate = ctl; w.uiDelegate = ctl
    return w
}
var web = makeWeb()
root.addSubview(web)

// Hardware button: circular, flat, 1.5px ink border, panel fill, ink glyph; press = opacity .55 scale .96 over 80ms
class HW: NSButton {
    convenience init(_ g: String, _ a: Selector) {
        self.init(frame: NSRect(x: 0, y: 0, width: btn, height: btn))
        title = g; font = glyph; action = a
        isBordered = false; (cell as? NSButtonCell)?.highlightsBy = []
        attributedTitle = NSAttributedString(string: g, attributes: [.font: glyph, .foregroundColor: ink])
        wantsLayer = true
        layer!.backgroundColor = panelColor.cgColor; layer!.borderColor = border.cgColor
        layer!.borderWidth = stroke; layer!.cornerRadius = btn / 2
    }
    override func mouseDown(with e: NSEvent) {
        guard isEnabled else { return }
        NSAnimationContext.runAnimationGroup { c in c.duration = 0.08; animator().alphaValue = 0.55 }
        layer!.setAffineTransform(CGAffineTransform(translationX: btn/2, y: btn/2).scaledBy(x: 0.96, y: 0.96).translatedBy(x: -btn/2, y: -btn/2))
        super.mouseDown(with: e)   // tracks until mouse up, fires the action
        NSAnimationContext.runAnimationGroup { c in c.duration = 0.08; animator().alphaValue = self.isEnabled ? 1 : 0.35 }
        layer!.setAffineTransform(.identity)
    }
    func enable(_ on: Bool) { isEnabled = on; alphaValue = on ? 1 : 0.35 }
    // a drawn image in place of the text glyph, or back to the glyph when nil
    func show(_ g: String, _ img: NSImage? = nil) {
        image = img; imagePosition = img == nil ? .noImage : .imageOnly
        attributedTitle = NSAttributedString(string: img == nil ? g : "", attributes: [.font: glyph, .foregroundColor: ink])
    }
}

// Pill: a small text button for the bar's questions, in the same ink border, pressing the same way
class Pill: NSButton {
    convenience init(_ t: String, _ a: Selector) {
        let h = btn - 12, w = (t as NSString).size(withAttributes: [.font: mono]).width.rounded(.up) + 24
        self.init(frame: NSRect(x: 0, y: 0, width: w, height: h))
        action = a; target = ctl
        isBordered = false; (cell as? NSButtonCell)?.highlightsBy = []
        attributedTitle = NSAttributedString(string: t, attributes: [.font: mono, .foregroundColor: ink])
        wantsLayer = true
        layer!.backgroundColor = putty.cgColor; layer!.borderColor = border.cgColor
        layer!.borderWidth = stroke; layer!.cornerRadius = h / 2
    }
    override func mouseDown(with e: NSEvent) {
        NSAnimationContext.runAnimationGroup { c in c.duration = 0.08; animator().alphaValue = 0.55 }
        super.mouseDown(with: e)
        NSAnimationContext.runAnimationGroup { c in c.duration = 0.08; animator().alphaValue = 1 }
    }
}

// Shield: an outline while the page has touched nothing protected, filled once it has, struck through when fuzzing is off for the site
enum Guard { case clear, caught, off }
func shieldIcon(_ g: Guard) -> NSImage {
    NSImage(size: NSSize(width: 24, height: 24), flipped: false) { _ in
        let p = NSBezierPath(), w: CGFloat = 1.8
        p.move(to: NSPoint(x: 12, y: 19.5))
        p.curve(to: NSPoint(x: 18, y: 17), controlPoint1: NSPoint(x: 14.2, y: 18.5), controlPoint2: NSPoint(x: 16, y: 17.6))
        p.curve(to: NSPoint(x: 12, y: 4.5), controlPoint1: NSPoint(x: 18, y: 10.5), controlPoint2: NSPoint(x: 15.6, y: 6.6))
        p.curve(to: NSPoint(x: 6, y: 17), controlPoint1: NSPoint(x: 8.4, y: 6.6), controlPoint2: NSPoint(x: 6, y: 10.5))
        p.curve(to: NSPoint(x: 12, y: 19.5), controlPoint1: NSPoint(x: 8, y: 17.6), controlPoint2: NSPoint(x: 9.8, y: 18.5))
        p.close()
        p.lineWidth = w; p.lineJoinStyle = .round
        ink.setStroke(); ink.setFill()
        if g == .caught { p.fill() }
        p.stroke()
        if g == .off {
            let s = NSBezierPath(); s.move(to: NSPoint(x: 5, y: 4.5)); s.line(to: NSPoint(x: 19, y: 20))
            s.lineWidth = w + 2.4; panelColor.setStroke(); s.stroke()   // a gap in the outline either side of the stroke
            s.lineWidth = w; ink.setStroke(); s.stroke()
        }
        return true
    }
}

// Reload: an open ring in the arrows' stroke, running clockwise up over the top into a short straight
// lead-in and the → arrow's chevron, which points straight right so both of its sides stand clear of the ring
let reloadIcon = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { _ in
    let c = NSPoint(x: 13.25, y: 12), r: CGFloat = 4.8, w: CGFloat = 1.8, leg: CGFloat = 3.6
    let end = 100 * CGFloat.pi / 180   // the ring stops just left of 12 o'clock, after 285° clockwise
    let ring = NSBezierPath()
    ring.appendArc(withCenter: c, radius: r, startAngle: 100 + 285, endAngle: 100, clockwise: true)
    let base = NSPoint(x: c.x + r * cos(end), y: c.y + r * sin(end)), tip = NSPoint(x: base.x + 2.6, y: base.y)
    ring.line(to: tip)
    ring.lineWidth = w; ink.setStroke(); ring.stroke()
    let head = NSBezierPath()   // one path, so the point is mitered rather than two butt ends
    head.move(to: NSPoint(x: tip.x - leg * 0.7071, y: tip.y + leg * 0.7071))
    head.line(to: tip)
    head.line(to: NSPoint(x: tip.x - leg * 0.7071, y: tip.y - leg * 0.7071))
    head.lineWidth = w; head.lineJoinStyle = .miter; head.stroke()
    return true
}

// Bar: lives in the strip above the page, clipped to it, invisible until the mouse arrives, lets clicks through while hidden
class Bar: NSView {
    var dragging = false
    override func mouseDown(with e: NSEvent) {   // putty background drags the window, like a title bar
        dragging = false
        if field.currentEditor() != nil { ctl.leaveField() }
    }
    override func mouseDragged(with e: NSEvent) {   // the move starts once the mouse moves, so a plain click starts none
        guard !dragging else { return }
        dragging = true
        dbg("drag")
        win.performDrag(with: e)
    }
    override func hitTest(_ p: NSPoint) -> NSView? { alphaValue == 0 ? nil : super.hitTest(p) }
}
func dbg(_ s: String) { if ProcessInfo.processInfo.environment["MINI_DEBUG"] != nil { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) } }
func placeWeb() {   // the bar sits above the page, never over it, in a strip as tall as it has slid up
    let b = root.bounds, full = win.styleMask.contains(.fullScreen)
    let strip = full ? 0 : (barH * reveal).rounded()
    let f = NSRect(x: 0, y: 0, width: b.width, height: b.height - strip)
    if web.frame != f { web.frame = f }
    let g = full ? NSRect(x: 0, y: b.height - barH, width: b.width, height: barH) : NSRect(x: 0, y: f.maxY, width: b.width, height: strip)
    if bar.frame != g { bar.frame = g }   // its contents hang from its top, so they rise out from behind the page
}
var lights: [NSButton] { [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { win.standardWindowButton($0) } }
func setReveal(_ p: CGFloat) {   // window, page, bar and traffic lights all where p says; the page only moves if the window has to slide down
    reveal = p
    if !win.styleMask.contains(.fullScreen) {
        let want = (dy: (grown.dy * p).rounded(), dh: (grown.dh * p).rounded())
        var t = win.frame; t.origin.y += want.dy - applied.dy; t.size.height += want.dh - applied.dh
        applied = want
        if t != win.frame { win.setFrame(t, display: true) }
    }
    placeWeb()
    bar.alphaValue = p
    lights.forEach { $0.isHidden = p == 0; $0.alphaValue = p }
}
func show(_ on: Bool, after wait: TimeInterval = 0) {   // the window grows up for the bar as it slides out from behind the page, fading in, and back after; 150ms, popping up and easing down
    if !on, !ctl.asks.isEmpty { return }   // a question in the bar keeps it down until it is answered
    if !on, wait > 0 {   // the mouse wandered off: hide in a moment, unless it comes back first
        if shown, ebb == nil {
            ebb = Timer(timeInterval: wait, repeats: false) { _ in ebb = nil; if field.currentEditor() == nil { show(false) } }
            RunLoop.main.add(ebb!, forMode: .common)
        }
        return
    }
    ebb?.invalidate(); ebb = nil
    guard on != shown else { return }
    shown = on
    dbg("show \(on) editing=\(field.currentEditor() != nil) from=\(reveal)")
    if on, reveal == 0, !win.styleMask.contains(.fullScreen) {
        let f = win.frame
        var t = f; t.size.height += barH   // same origin: the top edge moves up, the page stays put
        t = win.constrainFrameRect(t, to: win.screen)   // no room above the menu bar: the window slides down instead
        grown = (t.origin.y - f.origin.y, t.height - f.height); applied = (0, 0)
        dbg("growing \(f) by \(grown)")
    }
    // up: ease-out quint, a quick pop that lands without overshooting; down: ease-out cubic.
    // picked up from wherever the bar is on the curve, so turning back mid-slide never jumps
    tide?.invalidate()
    let ease = { (c: CGFloat) in on ? 1 - pow(1 - c, 5) : pow(1 - c, 3) }
    var c = on ? 1 - pow(1 - reveal, 0.2) : 1 - cbrt(reveal), last = CACurrentMediaTime()
    tide = Timer(timeInterval: 1.0 / 120, repeats: true) { t in
        let now = CACurrentMediaTime()
        c = min(1, c + CGFloat((now - last) / 0.15)); last = now
        setReveal(ease(c))
        if c == 1 { t.invalidate(); tide = nil; if !on { grown = (0, 0) } }
    }
    RunLoop.main.add(tide!, forMode: .common)
}

// Zone: see-through, covers the window, watches the cursor; clicks go straight through to the page
class Zone: NSView {
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func updateTrackingAreas() {   // add first, then super: super is what registers it with the window
        if trackingAreas.first?.rect != bounds {
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil))
        }
        super.updateTrackingAreas()
    }
    override func mouseEntered(with e: NSEvent) { track(e) }
    override func mouseMoved(with e: NSEvent) { track(e) }
    override func mouseExited(with e: NSEvent) {
        if bounds.contains(convert(e.locationInWindow, from: nil)) { return }   // relayout noise, still inside
        dbg("left window"); if shown, field.currentEditor() == nil { show(false, after: 0.35) }
    }
    func track(_ e: NSEvent) {
        let fromTop = bounds.height - convert(e.locationInWindow, from: nil).y
        if fromTop <= (shown ? barH * 2 : barH) { show(true) }   // back in the zone also calls off a pending hide
        else if shown, field.currentEditor() == nil { show(false, after: 0.35) }
    }
}
let zone = Zone(frame: root.bounds)
zone.autoresizingMask = [.width, .height]
root.addSubview(zone)

let bar = Bar(frame: NSRect(x: 0, y: H - barH, width: W, height: barH))
bar.autoresizingMask = [.width, .minYMargin]
bar.wantsLayer = true
bar.layer!.backgroundColor = putty.cgColor
bar.layer!.masksToBounds = true
root.addSubview(bar)

let y = (barH - btn) / 2
let backBtn = HW("←", #selector(Ctl.back(_:)));       backBtn.frame.origin = NSPoint(x: lightsW, y: y)
let fwdBtn = HW("→", #selector(Ctl.forward(_:)));    fwdBtn.frame.origin  = NSPoint(x: lightsW + btn + 8, y: y)
let loadBtn = HW("", #selector(Ctl.stopOrReload(_:))); loadBtn.frame.origin = NSPoint(x: W - 12 - btn, y: y)
loadBtn.show("", reloadIcon)
loadBtn.autoresizingMask = [.minXMargin]
let shieldBtn = HW("", #selector(Ctl.shield(_:))); shieldBtn.frame.origin = NSPoint(x: W - 12 - btn - 8 - btn, y: y)
shieldBtn.autoresizingMask = [.minXMargin]
let boxX = lightsW + btn * 2 + 8 + 12
let box = NSView(frame: NSRect(x: boxX, y: y, width: W - boxX - 12 - btn - 8 - btn - 12, height: btn))
box.autoresizingMask = [.width]
box.wantsLayer = true
box.layer!.backgroundColor = panelColor.cgColor; box.layer!.borderColor = border.cgColor
box.layer!.borderWidth = stroke; box.layer!.cornerRadius = radius
let field = NSTextField(frame: NSRect(x: 10, y: (btn - 18) / 2, width: box.bounds.width - 20, height: 18))
field.autoresizingMask = [.width]
field.isBezeled = false; field.drawsBackground = false; field.focusRingType = .none
field.font = mono; field.textColor = ink
field.placeholderAttributedString = NSAttributedString(string: "url or file",
    attributes: [.font: mono, .foregroundColor: ink.withAlphaComponent(0.55)])
box.addSubview(field)
// The audio question takes the address's place in the box: the question on the left, allow and block on the right
let askView = NSView(frame: box.bounds)
askView.autoresizingMask = [.width]
askView.isHidden = true
let blockPill = Pill("block", #selector(Ctl.blockAudio(_:))), allowPill = Pill("allow", #selector(Ctl.allowAudio(_:)))
blockPill.frame.origin = NSPoint(x: box.bounds.width - 6 - blockPill.frame.width, y: 6)
allowPill.frame.origin = NSPoint(x: blockPill.frame.minX - 6 - allowPill.frame.width, y: 6)
let askLabel = NSTextField(labelWithString: "")
askLabel.frame = NSRect(x: 10, y: (btn - 18) / 2, width: allowPill.frame.minX - 20, height: 18)
askLabel.font = mono; askLabel.textColor = ink; askLabel.lineBreakMode = .byTruncatingMiddle
askLabel.autoresizingMask = [.width]
[blockPill, allowPill].forEach { $0.autoresizingMask = [.minXMargin] }
[askLabel, allowPill, blockPill].forEach { askView.addSubview($0) }
box.addSubview(askView)
[backBtn, fwdBtn, box, shieldBtn, loadBtn].forEach { $0.autoresizingMask.insert(.minYMargin); bar.addSubview($0) }   // pinned to the bar's top edge

func go(_ s: String) {
    let t = s.trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty else { return }
    var u: URL?
    if let x = URL(string: t), let sc = x.scheme?.lowercased(), ["http", "https", "file"].contains(sc) {
        u = x   // a real scheme; "host:8001" also parses as a scheme, so anything else falls through
    } else {
        let p = (t as NSString).expandingTildeInPath
        if FileManager.default.fileExists(atPath: p) { u = URL(fileURLWithPath: p) }
        else {
            let host = t.split(separator: "/", maxSplits: 1)[0].lowercased()
            let name = host.split(separator: ":")[0]
            let local = name == "localhost" || name.hasSuffix(".local") || !name.contains(".") || name.allSatisfy { $0.isNumber || $0 == "." }
            u = URL(string: (local ? "http://" : "https://") + t)   // local hosts and ips rarely speak tls
        }
    }
    guard let url = u else { return }
    loadURL(url)
}
func loadURL(_ url: URL) {
    if url.isFileURL { web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent()) }
    else { web.load(URLRequest(url: url)) }
}

// About panel text. The LICENSE file next to the source is the same text.
let mit = """
Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
"""

// Shield: runs in every frame before the page's own scripts, and swaps out what sites read to tell one visitor from another.
// Everything fuzzed comes from the identity's seed and the top page's hostname, so a site sees the same values all session
// and different ones after a relaunch or New Identity, and two sites never see the same ones.
// Audio of any kind waits for mini's own question in the bar. That part stays on even when fuzzing is off for a site.
// Pages can tell these were replaced, and some will break; mini accepts that.
enum Shield {
    static let js = #"""
function (M) {
'use strict';
const H = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.mini;
let site = location.hostname;   // the top page's, even in a frame from somewhere else
try { const a = location.ancestorOrigins; if (a && a.length) site = new URL(a[a.length - 1]).hostname; } catch (e) {}
const post = (o) => { o.site = site; try { return Promise.resolve(H.postMessage(o)); } catch (e) { return Promise.resolve(false); } };
const fuzz = !M.off.includes(site);

// a number for this site and identity, and a cheap hash of it with an index
let seed = 2166136261;
for (const ch of M.seed + '|' + site) seed = Math.imul(seed ^ ch.charCodeAt(0), 16777619) >>> 0;
const mix = (i) => {
  let x = (seed ^ Math.imul(i | 0, 0x9E3779B1)) >>> 0;
  x = Math.imul(x ^ (x >>> 16), 0x85EBCA6B); x = Math.imul(x ^ (x >>> 13), 0xC2B2AE35);
  return (x ^ (x >>> 16)) >>> 0;
};
const unit = (i) => mix(i) / 4294967296;
const hashStr = (s) => { let h = 0; for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619); return h; };

// tell mini the first time a page reads each kind of thing, for the shield
const told = new Set();
const hit = (k) => { if (!told.has(k)) { told.add(k); post({ t: 'hit', k: k }); } };

// replacements answer toString like the built-ins they replace
const natives = new WeakMap();
const disguise = (fake, real) => {
  try { Object.defineProperty(fake, 'name', { value: real.name }); Object.defineProperty(fake, 'length', { value: real.length }); } catch (e) {}
  natives.set(fake, real); return fake;
};
const wrap = (o, name, make) => {
  const d = o && Object.getOwnPropertyDescriptor(o, name);
  if (d && typeof d.value === 'function') Object.defineProperty(o, name, Object.assign({}, d, { value: disguise(make(d.value), d.value) }));
};
const getter = (o, name, make) => {
  const d = o && Object.getOwnPropertyDescriptor(o, name);
  if (d && d.get) Object.defineProperty(o, name, Object.assign({}, d, { get: disguise(make(d.get), d.get) }));
};

// pixels: flip the lowest bit of one channel in about one visible pixel in eight
const noisePixels = (d) => {
  for (let i = 0, n = d.length - 3; i < n; i += 4) {
    if (!d[i + 3]) continue;
    const r = mix(i >> 2);
    if (r & 7) continue;
    d[i + ((r >>> 3) % 3)] ^= 1;
  }
};
// audio samples: a nudge far below hearing on about one sample in sixteen
const noiseFloats = (a, salt) => {
  for (let i = 0; i < a.length; i++) { const r = mix(i + salt); if (!(r & 15)) a[i] += ((r >>> 4) / 268435456 - 0.5) * 2e-5; }
};
// time: whole steps of q ms, where each step's edge falls at a random point inside it, so the edge can't be timed either
const Q = M.q;
const fz = (t) => { const b = Math.floor(t / Q); return (t - b * Q >= unit(b) * Q ? b + 1 : b) * Q; };

// audio waits for an answer from the bar; a yes is remembered here for the rest of the page
let audioOK = M.allowed.includes(site), asking = null;
const askAudio = () => audioOK ? Promise.resolve(true) :
  (asking = asking || post({ t: 'audio' }).then((ok) => { asking = null; if (ok === true) audioOK = true; return ok === true; }));
const no = (W) => new W.DOMException('audio is off for this site', 'NotAllowedError');

const mark = Symbol.for('mini');
const install = (W) => {
  if (W[mark]) return;
  Object.defineProperty(W, mark, { value: true });
  wrap(W.Function.prototype, 'toString', (real) => function () { return real.call(natives.get(this) || this); });
  // a frame the page makes and reaches into gets all of this before the page can use it
  const IF = W.HTMLIFrameElement && W.HTMLIFrameElement.prototype;
  getter(IF, 'contentWindow', (real) => function () { const w = real.call(this); try { if (w) install(w); } catch (e) {} return w; });
  getter(IF, 'contentDocument', (real) => function () { const d = real.call(this); try { if (d && d.defaultView) install(d.defaultView); } catch (e) {} return d; });

  // Audio gate. Media plays freely while muted; with sound it waits for the bar.
  const ME = W.HTMLMediaElement && W.HTMLMediaElement.prototype;
  if (ME) {
    const play = ME.play, pause = ME.pause;
    const audible = (el) => !el.muted && el.volume > 0;
    wrap(ME, 'play', (real) => function () {
      if (audioOK || !audible(this)) return real.apply(this, arguments);
      return askAudio().then((ok) => { if (!ok) throw no(W); return real.call(this); });
    });
    // autoplay, the built-in controls, and unmuting don't go through play(): stop those as they start and ask
    const hold = (e) => {
      const el = e.target;
      if (audioOK || !(el instanceof W.HTMLMediaElement) || el.paused || !audible(el)) return;
      pause.call(el);
      askAudio().then((ok) => { if (ok) play.call(el); });
    };
    W.document.addEventListener('play', hold, true);
    W.document.addEventListener('volumechange', hold, true);
  }
  // Web Audio: a context starts suspended and only runs after a yes
  const AC = W.AudioContext;
  if (AC) {
    const resume = AC.prototype.resume, suspend = AC.prototype.suspend;
    wrap(AC.prototype, 'resume', (real) => function () {
      if (audioOK) return real.apply(this, arguments);
      return askAudio().then((ok) => { if (!ok) throw no(W); return real.call(this); });
    });
    const Fake = disguise(class AudioContext extends AC { constructor(...a) { super(...a); if (!audioOK) suspend.call(this); } }, AC);
    if (W.webkitAudioContext === AC) W.webkitAudioContext = Fake;
    W.AudioContext = Fake;
    const S = W.AudioScheduledSourceNode && W.AudioScheduledSourceNode.prototype;
    wrap(S, 'start', (real) => function () {   // a page that starts a sound without calling resume() gets asked too
      const c = this.context;
      if (!audioOK && c instanceof AC) askAudio().then((ok) => { if (ok) resume.call(c); });
      return real.apply(this, arguments);
    });
  }

  if (!fuzz) return;

  // Canvas: pixels read back come with noise
  const C2D = W.CanvasRenderingContext2D && W.CanvasRenderingContext2D.prototype;
  const OC2D = W.OffscreenCanvasRenderingContext2D && W.OffscreenCanvasRenderingContext2D.prototype;
  const getImageData = C2D && C2D.getImageData, offGetImageData = OC2D && OC2D.getImageData;
  const noisyCopy = (cv, c, read) => {   // draw cv into c, noise it, hand c back
    c.width = cv.width; c.height = cv.height;
    const x = c.getContext('2d');
    x.drawImage(cv, 0, 0);
    const img = read.call(x, 0, 0, c.width, c.height);
    noisePixels(img.data); x.putImageData(img, 0, 0);
    return c;
  };
  for (const P of [C2D, OC2D]) wrap(P, 'getImageData', (real) => function () {
    const img = real.apply(this, arguments);
    hit('canvas'); noisePixels(img.data);
    return img;
  });
  const CE = W.HTMLCanvasElement && W.HTMLCanvasElement.prototype;
  for (const name of ['toDataURL', 'toBlob']) wrap(CE, name, (real) => function () {
    hit('canvas');
    let c = this;   // a canvas with pictures from other sites can't be read; the real call throws as it should
    try { if (this.width && this.height) c = noisyCopy(this, W.document.createElement('canvas'), getImageData); } catch (e) { c = this; }
    return real.apply(c, arguments);
  });
  const OCV = W.OffscreenCanvas && W.OffscreenCanvas.prototype;
  wrap(OCV, 'convertToBlob', (real) => function () {
    hit('canvas');
    let c = this;
    try { if (this.width && this.height) c = noisyCopy(this, new W.OffscreenCanvas(1, 1), offGetImageData); } catch (e) { c = this; }
    return real.apply(c, arguments);
  });
  // text widths shift by a hair, a different hair per font and string, so font probing sees noise
  wrap(C2D, 'measureText', (real) => function (t) {
    const m = real.apply(this, arguments);
    const k = 1 + (unit(hashStr(this.font + '|' + t)) - 0.5) * 2e-4;
    try { Object.defineProperty(m, 'width', { value: m.width * k }); } catch (e) {}
    return m;
  });
  // WebGL: pixels read back come with noise; the graphics card reads as Safari's generic one
  for (const G of [W.WebGLRenderingContext, W.WebGL2RenderingContext]) {
    const P = G && G.prototype;
    wrap(P, 'readPixels', (real) => function () {
      const r = real.apply(this, arguments), px = arguments[6];
      if (ArrayBuffer.isView(px) && px.BYTES_PER_ELEMENT === 1) { hit('canvas'); noisePixels(px); }
      return r;
    });
    wrap(P, 'getParameter', (real) => function (p) {
      if (p === 0x9245) { hit('webgl'); return 'Apple Inc.'; }   // UNMASKED_VENDOR_WEBGL
      if (p === 0x9246) { hit('webgl'); return 'Apple GPU'; }    // UNMASKED_RENDERER_WEBGL
      return real.apply(this, arguments);
    });
  }

  // Audio data: samples and analyser readings read back come with noise
  const AB = W.AudioBuffer && W.AudioBuffer.prototype, done = new WeakSet();
  wrap(AB, 'getChannelData', (real) => function (ch) {
    const d = real.apply(this, arguments);
    if (!done.has(d)) { done.add(d); hit('audio'); noiseFloats(d, ch * 7919); }
    return d;
  });
  wrap(AB, 'copyFromChannel', (real) => function (dest, ch) {
    const r = real.apply(this, arguments);
    hit('audio'); noiseFloats(dest, ch * 7919);
    return r;
  });
  const AN = W.AnalyserNode && W.AnalyserNode.prototype;
  for (const name of ['getFloatFrequencyData', 'getFloatTimeDomainData']) wrap(AN, name, (real) => function (a) {
    real.apply(this, arguments); hit('audio'); noiseFloats(a, 0);
  });
  for (const name of ['getByteFrequencyData', 'getByteTimeDomainData']) wrap(AN, name, (real) => function (a) {
    real.apply(this, arguments); hit('audio');
    for (let i = 0; i < a.length; i++) if (!(mix(i) & 15)) a[i] ^= 1;
  });

  // Timing: clocks in jittered q ms steps; load timings for the page and everything it fetched are withheld
  const PP = W.Performance && W.Performance.prototype;
  wrap(PP, 'now', (real) => function () { return fz(real.call(this)); });
  for (const o of [W, W.Window && W.Window.prototype])
    wrap(o, 'requestAnimationFrame', (real) => function (cb) { return real.call(this, typeof cb === 'function' ? (t) => cb(fz(t)) : cb); });
  getter(W.Event && W.Event.prototype, 'timeStamp', (real) => function () { return fz(real.call(this)); });
  const PE = W.PerformanceEntry && W.PerformanceEntry.prototype;
  const start = PE && Object.getOwnPropertyDescriptor(PE, 'startTime');
  getter(PE, 'startTime', (real) => function () { return fz(real.call(this)); });
  if (start) getter(PE, 'duration', (real) => function () { const s = start.get.call(this); return fz(s + real.call(this)) - fz(s); });
  const keep = new Set(['mark', 'measure']);   // the page's own marks; nothing the browser measured
  const only = (list) => { const k = list.filter((e) => keep.has(e.entryType)); if (k.length < list.length) hit('timing'); return k; };
  for (const name of ['getEntries', 'getEntriesByType', 'getEntriesByName']) wrap(PP, name, (real) => function () { return only(real.apply(this, arguments)); });
  const PO = W.PerformanceObserver;
  if (PO) {
    wrap(PO.prototype, 'observe', (real) => function (o) {
      if (o && typeof o === 'object') {
        if (o.entryTypes) {
          const t = Array.from(o.entryTypes).filter((x) => keep.has(x));
          if (t.length < o.entryTypes.length) hit('timing');
          if (!t.length) return;
          o = Object.assign({}, o, { entryTypes: t });
        } else if (o.type && !keep.has(o.type)) { hit('timing'); return; }
      }
      return real.call(this, o);
    });
    getter(PO, 'supportedEntryTypes', (real) => function () { return Object.freeze(real.call(this).filter((t) => keep.has(t))); });
  }
  const PT = W.PerformanceTiming && W.PerformanceTiming.prototype;   // the old navigation timings: to the nearest 100 ms
  if (PT) for (const name of Object.getOwnPropertyNames(PT))
    getter(PT, name, (real) => function () { const v = real.call(this); hit('timing'); return v ? Math.round(v / 100) * 100 : v; });

  // The machine: a common shape for the cores, languages and screen, and no window position
  const N = W.Navigator && W.Navigator.prototype;
  getter(N, 'hardwareConcurrency', () => function () { return 8; });
  const langs = Object.freeze([W.navigator.language]);
  getter(N, 'languages', () => function () { return langs; });
  const screen = { width: 1920, height: 1080, availWidth: 1920, availHeight: 1080, availLeft: 0, availTop: 0, colorDepth: 24, pixelDepth: 24 };
  for (const k in screen) getter(W.Screen && W.Screen.prototype, k, () => function () { return screen[k]; });
  for (const k of ['screenX', 'screenY', 'screenLeft', 'screenTop'])
    for (const o of [W, W.Window && W.Window.prototype]) getter(o, k, () => function () { return 0; });
  wrap(W.MediaDevices && W.MediaDevices.prototype, 'enumerateDevices', () => function () { hit('devices'); return W.Promise.resolve([]); });

  // WebRTC can show the local network address: gone
  for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection']) {
    const real = W[name];
    if (!real) continue;
    const fake = disguise(function RTCPeerConnection() { hit('webrtc'); throw new W.DOMException('webrtc is off', 'NotAllowedError'); }, real);
    fake.prototype = real.prototype;
    W[name] = fake;
  }
};
try { install(window); } catch (e) {}
}
"""#
}

class Ctl: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply, NSApplicationDelegate, NSTextFieldDelegate {
    // Shield state. All of it lives in memory and goes at quit or New Identity.
    var seed = Ctl.freshSeed()            // every fuzzed value is derived from this and the site
    var off = Set<String>()               // sites with fuzzing turned off
    var audio = [String: Bool]()          // sites' audio answers: true allowed, false blocked
    var caught = Set<String>()            // what the page in the window has been caught reading
    var asks: [(site: String, reply: (Any?, String?) -> Void)] = []   // audio requests waiting on the bar's question
    static func freshSeed() -> String { (0..<4).map { _ in String(UInt32.random(in: .min ... .max), radix: 16) }.joined() }
    static let kinds = ["canvas": "canvas pixels", "webgl": "graphics card name", "audio": "audio samples",
                        "timing": "load timings", "webrtc": "webrtc (local network)", "devices": "camera and mic list"]
    var site: String { web.url?.host ?? "" }   // the same name the shield script keys on: the top page's hostname
    // the shield script, with this identity's seed and the per-site choices baked in, for every frame of every page from here on
    func arm() {
        let opts: [String: Any] = ["seed": seed, "off": Array(off), "allowed": audio.filter { $0.value }.map { $0.key }, "q": 2]
        let json = String(data: try! JSONSerialization.data(withJSONObject: opts), encoding: .utf8)!
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: "(\(Shield.js))(\(json));", injectionTime: .atDocumentStart, forMainFrameOnly: false))
    }
    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage, replyHandler r: @escaping (Any?, String?) -> Void) {
        guard let b = m.body as? [String: Any], let t = b["t"] as? String, let s = b["site"] as? String else { return r(nil, nil) }
        if t == "hit", let k = b["k"] as? String {
            if s == site, caught.insert(k).inserted { dbg("caught \(k) on \(s)"); drawShield() }
            r(nil, nil)
        } else if t == "audio" {
            dbg("audio asked by \(s): \(audio[s].map { $0 ? "allowed" : "blocked" } ?? "asking")")
            if let ok = audio[s] { r(ok, nil) }
            else if s != site { r(false, nil) }   // a page that is no longer up
            else { asks.append((s, r)); if asks.count == 1 { ask() } }
        } else { r(nil, nil) }
    }
    // the bar comes down with the question in place of the address, and stays down until it is answered
    func ask() {
        guard let s = asks.first?.site else { return }
        askLabel.stringValue = "play audio from \(s.isEmpty ? "this page" : s)?"
        field.isHidden = true; askView.isHidden = false
        show(true)
    }
    func answer(_ ok: Bool) {
        guard let s = asks.first?.site else { return }
        audio[s] = ok; arm()
        let waiting = asks.filter { $0.site == s }; asks.removeAll { $0.site == s }
        waiting.forEach { $0.reply(ok, nil) }
        if asks.isEmpty { askView.isHidden = true; field.isHidden = false; if !inZone() { show(false) } } else { ask() }
    }
    @objc func allowAudio(_ s: Any?) { answer(true) }
    @objc func blockAudio(_ s: Any?) { answer(false) }
    func drawShield() { shieldBtn.show("", shieldIcon(off.contains(site) ? .off : caught.isEmpty ? .clear : .caught)) }
    @objc func shield(_ s: Any?) {
        let m = NSMenu(), name = site.isEmpty ? "this page" : site
        m.autoenablesItems = false
        func item(_ t: String, _ a: Selector? = nil, on: Bool? = nil, indent: Int = 0) {
            let i = m.addItem(withTitle: t, action: a, keyEquivalent: "")
            i.target = self; i.isEnabled = a != nil; i.indentationLevel = indent
            if let on { i.state = on ? .on : .off }
        }
        if off.contains(site) { item("Fuzzing is off for \(name)") }
        else if caught.isEmpty { item("Nothing caught on \(name)") }
        else { item("Fuzzed on \(name):"); for k in caught.sorted() { item(Ctl.kinds[k] ?? k, indent: 1) } }
        m.addItem(.separator())
        item("Fuzz \(name)", #selector(toggleFuzz(_:)), on: !off.contains(site))
        item("Allow audio on \(name)", #selector(toggleAudio(_:)), on: audio[site] == true)
        m.addItem(.separator())
        item("New Identity", #selector(newIdentity(_:)))
        item("new fuzzing, no cookies, reload", indent: 1)
        m.popUp(positioning: nil, at: NSPoint(x: 0, y: shieldBtn.isFlipped ? btn + 6 : -6), in: shieldBtn)
    }
    @objc func toggleFuzz(_ s: Any?) {
        if off.contains(site) { off.remove(site) } else { off.insert(site) }
        arm(); web.reload(); drawShield()
    }
    @objc func toggleAudio(_ s: Any?) {
        let ok = audio[site] != true
        if !asks.isEmpty { answer(ok) } else { audio[site] = ok; arm() }
    }
    // everything a quit forgets, forgotten: a new page with its own empty in-memory store (cookies, storage, cache,
    // connections, history), a new seed, no per-site choices; then the same address loads in it
    @objc func newIdentity(_ s: Any?) {
        let old = web, u = old.url
        let waiting = asks; asks.removeAll(); waiting.forEach { $0.reply(false, nil) }
        askView.isHidden = true; field.isHidden = false
        seed = Ctl.freshSeed(); off.removeAll(); audio.removeAll(); caught.removeAll()
        old.stopLoading(); old.navigationDelegate = nil; old.uiDelegate = nil
        old.configuration.userContentController.removeAllScriptMessageHandlers()
        old.configuration.websiteDataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        web = makeWeb()
        web.frame = old.frame
        root.addSubview(web, positioned: .below, relativeTo: nil)   // under everything, as the first page was
        old.removeFromSuperview()
        win.makeFirstResponder(web)
        if let u { loadURL(u) }
        sync()
        dbg("new identity")
    }
    func windowWillClose(_ n: Notification) { NSApp.terminate(nil) }
    func windowDidResize(_ n: Notification) { placeWeb() }
    // belt and braces: wipe anything WebKit may have written to the default store for this app, then quit.
    // The wipe reports back on the main thread, so we must not block it: say "later" and keep the run loop
    // going until the wipe is done. Blocking on a semaphore here silently waited out its whole timeout on every quit.
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        let t0 = Date(); var replied = false
        func finish(_ how: String) {
            if replied { return }; replied = true
            dbg("quit: \(how) after \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        try? FileManager.default.removeItem(at: rulesDir)
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { finish("wiped") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { finish("gave up on the wipe") }   // never hang on quit
        return .terminateLater
    }
    @objc func enter(_ s: Any?) { go(field.stringValue); leaveField() }
    @objc func openLocation(_ s: Any?) { show(true); win.makeFirstResponder(field); field.selectText(nil) }
    // ⌘← / ⌘→ still jump to the ends of the address while it is being typed in
    @objc func back(_ s: Any?) { if let e = typing() { e.moveToBeginningOfLine(s) } else { web.goBack() } }
    @objc func forward(_ s: Any?) { if let e = typing() { e.moveToEndOfLine(s) } else { web.goForward() } }
    func typing() -> NSText? { NSApp.currentEvent?.type == .keyDown ? field.currentEditor() : nil }
    @objc func stopOrReload(_ s: Any?) { if web.isLoading { web.stopLoading(); sync() } else { web.reload() } }
    @objc func reload(_ s: Any?) { web.reload() }
    // About: a small putty panel with the name, what it is, who made it and the license
    var aboutPanel: NSPanel?
    @objc func about(_ s: Any?) {
        if aboutPanel == nil {
            let w: CGFloat = 420, pad: CGFloat = 24, inner = w - pad * 2, faint = ink.withAlphaComponent(0.55)
            let lines: [(String, CGFloat, NSFont.Weight, NSColor, CGFloat, CGFloat)] = [   // text, size, weight, color, kern, gap below
                ("mini browser", 22, .bold, ink, 3, 6),
                ("© 2026 jeff easter · mit license\nbuilt on apple's appkit and webkit; no third-party code", 12, .regular, faint, 0, 14),
                (mit.trimmingCharacters(in: .newlines), 11, .regular, faint, 0, 0),
            ]
            var labels: [(NSTextField, CGFloat, CGFloat)] = [], total = pad + 20   // paddings: 20 top, 24 bottom
            for (text, size, weight, color, kern, gap) in lines {
                let t = NSTextField(wrappingLabelWithString: "")
                t.attributedStringValue = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: kern])
                let h = t.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: inner, height: 10_000)).height.rounded(.up)
                labels.append((t, h, gap)); total += h + gap
            }
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: total), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            p.titleVisibility = .hidden; p.titlebarAppearsTransparent = true
            p.backgroundColor = putty; p.appearance = NSAppearance(named: .aqua); p.isReleasedWhenClosed = false
            var top = total - 20
            for (t, h, gap) in labels {
                t.frame = NSRect(x: pad, y: top - h, width: inner, height: h)
                p.contentView!.addSubview(t); top -= h + gap
            }
            aboutPanel = p
        }
        aboutPanel!.center(); aboutPanel!.makeKeyAndOrderFront(nil)
    }
    func leaveField() { win.makeFirstResponder(web); if !inZone() { show(false) } }
    // esc in the field: give up and hide the bar
    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)) { sync(); leaveField(); return true }
        return false
    }
    // orange means one thing here: loading
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler d: @escaping (WKNavigationActionPolicy) -> Void) {
        let sc = a.request.url?.scheme?.lowercased() ?? ""
        d(["http", "https", "file", "about", "blob", "data"].contains(sc) ? .allow : .cancel)   // http, https, file, plus webkit-internal pseudo-schemes that never leave the process; nothing is ever handed to another app
    }
    // WebCrypto: a page that keeps a CryptoKey in IndexedDB makes WebKit encrypt it with a master key, which by default
    // it reads from (or writes to) the login keychain, and macOS prompts for the keychain password. Hand WebKit a random
    // key that lives only in memory instead; the IndexedDB it protects is in memory too, so nothing ever needs it after quit.
    static let cryptoKey: NSData = { var b = [UInt8](repeating: 0, count: 16); _ = SecRandomCopyBytes(kSecRandomDefault, b.count, &b); return NSData(bytes: b, length: b.count) }()
    @objc(_webCryptoMasterKeyForWebView:) func webCryptoMasterKey(_ w: WKWebView) -> NSData { dbg("webcrypto: in-memory key"); return Ctl.cryptoKey }
    @objc(_webCryptoMasterKeyForWebView:completionHandler:) func webCryptoMasterKey(_ w: WKWebView, completionHandler c: @escaping (NSData?) -> Void) { dbg("webcrypto: in-memory key"); c(Ctl.cryptoKey) }
    // Camera, microphone and location: the answer is always no, and nothing is ever asked
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type t: WKMediaCaptureType, decisionHandler d: @escaping (WKPermissionDecision) -> Void) { d(.deny) }
    @objc(_webView:requestGeolocationPermissionForOrigin:initiatedByFrame:decisionHandler:) func geolocation(_ w: WKWebView, origin o: WKSecurityOrigin, frame f: WKFrameInfo, decisionHandler d: @escaping (Bool) -> Void) { d(false) }
    @objc(_webView:requestGeolocationPermissionForFrame:decisionHandler:) func geolocation(_ w: WKWebView, frame f: WKFrameInfo, decisionHandler d: @escaping (Bool) -> Void) { d(false) }
    func webView(_ w: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { box.layer!.borderColor = accent.cgColor; sync() }
    // a new page: what the last one was caught at no longer applies, and a question it asked has nobody to answer
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) {
        caught.removeAll()
        let gone = asks.filter { $0.site != site }; asks.removeAll { $0.site != site }
        gone.forEach { $0.reply(false, nil) }
        if asks.isEmpty, !askView.isHidden { askView.isHidden = true; field.isHidden = false; if !inZone() { show(false) } }
        sync()
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { box.layer!.borderColor = border.cgColor; sync() }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { box.layer!.borderColor = border.cgColor; sync() }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { box.layer!.borderColor = border.cgColor; sync() }
    func sync() {
        if field.currentEditor() == nil {
            if let u = web.url, !u.isFileURL || !u.lastPathComponent.hasPrefix("home.html") { field.stringValue = u.absoluteString }
            else { field.stringValue = "" }
        }
        win.title = (web.title?.isEmpty == false ? web.title! : "mini").lowercased()
        backBtn.enable(web.canGoBack); fwdBtn.enable(web.canGoForward)
        loadBtn.show("×", web.isLoading ? nil : reloadIcon)
        drawShield()
    }
}
win.delegate = ctl
app.delegate = ctl
field.delegate = ctl
field.target = ctl; field.action = #selector(Ctl.enter(_:))
[backBtn, fwdBtn, shieldBtn, loadBtn].forEach { $0.target = ctl }

// Menus: app (navigation) + edit (so paste works in the field)
let menu = NSMenu()
let appItem = NSMenuItem(); menu.addItem(appItem); let m = NSMenu()
m.addItem(withTitle: "About mini", action: #selector(Ctl.about(_:)), keyEquivalent: "").target = ctl
m.addItem(NSMenuItem.separator())
m.addItem(withTitle: "Open Location…", action: #selector(Ctl.openLocation(_:)), keyEquivalent: "l").target = ctl
m.addItem(withTitle: "Reload", action: #selector(Ctl.reload(_:)), keyEquivalent: "r").target = ctl
m.addItem(withTitle: "Back", action: #selector(Ctl.back(_:)), keyEquivalent: String(UnicodeScalar(NSLeftArrowFunctionKey)!)).target = ctl
m.addItem(withTitle: "Forward", action: #selector(Ctl.forward(_:)), keyEquivalent: String(UnicodeScalar(NSRightArrowFunctionKey)!)).target = ctl
m.addItem(NSMenuItem.separator())
m.addItem(withTitle: "New Identity", action: #selector(Ctl.newIdentity(_:)), keyEquivalent: "N").target = ctl
m.addItem(NSMenuItem.separator())
m.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
appItem.submenu = m
let editItem = NSMenuItem(); menu.addItem(editItem); let e = NSMenu(title: "Edit")
e.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
e.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
e.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
e.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
e.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = e
app.mainMenu = menu

// Start
// Resources sit next to a bare binary, or in Contents/Resources when running as mini.app (see build.sh).
let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
let bundled = Bundle.main.bundleURL.pathExtension == "app"
let here = bundled ? (Bundle.main.resourceURL ?? exeDir) : exeDir
// Dock icon. A bundled app gets its icon from Info.plist and macOS shapes it itself, but a bare binary's image
// shows as-is, so mask icon.png here the way the Dock would: the shape fills 824 of a 1024 canvas with clear margin around it.
if !bundled, let png = NSImage(contentsOfFile: here.appendingPathComponent("icon.png").path) {
    let side: CGFloat = 1024, inset: CGFloat = 100
    let shape = NSRect(x: inset, y: inset, width: side - 2 * inset, height: side - 2 * inset)
    app.applicationIconImage = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
        NSBezierPath(roundedRect: shape, xRadius: shape.width * 0.2237, yRadius: shape.width * 0.2237).addClip()
        png.draw(in: shape)
        return true
    }
}
// Third-party cookies: blocked outright by a content rule, on top of WebKit's own blocking. WebKit keeps compiled
// rules in a file, so this one goes in a folder of its own in the temp directory, removed at quit. It holds only the rule.
// The first page waits for the rule, which takes a few milliseconds.
let rulesDir = FileManager.default.temporaryDirectory.appendingPathComponent("mini-rules", isDirectory: true)
func begin() {
    // Finder and `open` can pass flags; the first plain argument is the url.
    if let first = CommandLine.arguments.dropFirst().first(where: { !$0.hasPrefix("-") }) { go(first) }
    else { go(here.appendingPathComponent("home.html").path) }
}
if let store = WKContentRuleListStore(url: rulesDir) {
    store.compileContentRuleList(forIdentifier: "third-party-cookies", encodedContentRuleList:
        #"[{"trigger":{"url-filter":".*","load-type":["third-party"]},"action":{"type":"block-cookies"}}]"#) { list, err in
        if let list { rules = list; ucc.add(list) } else { dbg("cookie rule: \(String(describing: err))") }
        begin()
    }
} else { begin() }
setReveal(0)
ctl.sync()
win.makeKeyAndOrderFront(nil)
win.makeFirstResponder(web)
app.activate(ignoringOtherApps: true)
app.run()
