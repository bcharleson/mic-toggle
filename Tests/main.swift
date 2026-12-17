import AppKit

let a = Device(id: 1, uid: "a", name: "USB")
let b = Device(id: 2, uid: "b", name: "USB")

final class Fake: WritableHardware {
    var allows = true
    var accepts = true
    var writes: [Float] = []
    var otherDevice: Device?
    var writeDevices: [Device] = []
    func matches(_ device: Device) -> Bool { self.device == device || otherDevice == device }
    func writable(_ control: Control, on device: Device) -> Bool { allows }
    func write(_ value: Float, to control: Control, on device: Device) -> Bool {
        precondition(matches(device) && (control == .mute) == native)
        writeDevices.append(device)
        writes.append(value)
        return accepts
    }
    var device: Device?
    var switchDuringRead = false
    var native = true
    var gain = true
    var silent = false
    var db: Float?
    func currentDecibels(on device: Device) -> Float? { db }
    var mute: Float? = 0
    var level: Float? = 0.73

    func current() -> Device? { device }
    func has(_ control: Control, on device: Device) -> Bool { control == .mute ? native : gain }
    func read(_ control: Control, on device: Device) -> Float? {
        if switchDuringRead { self.device = b }
        return control == .mute ? mute : level
    }
    func zeroIsSilent(on device: Device) -> Bool { silent }
}

var count = 0
func check(_ condition: Bool, line: Int = #line) {
    precondition(condition, "Failed at line \(line)")
    count += 1
}

// Five independent local inputs. Reading status cannot toggle any of them.
let inputs = (0..<5).map { index -> Fake in
    let input = Fake()
    input.device = Device(id: UInt32(index + 1), uid: "fake-uid", name: "Private input")
    input.mute = index == 0 ? 0 : 1
    return input
}
func expectStatus(_ input: Fake, _ state: String, _ code: Int32, line: Int = #line) {
    let report = statusReport(input)
    let object = try? JSONSerialization.jsonObject(with: Data(report.json.utf8)) as? [String: String]
    check(object == ["scope": "local_default_input", "state": state], line: line)
    check(report.code == code && input.writes.isEmpty, line: line)
}
expectStatus(inputs[0], "unmuted", 1)
for input in inputs.dropFirst() { expectStatus(input, "muted", 0) }
inputs[0].mute = 1
expectStatus(inputs[0], "muted", 0)
inputs[1].mute = 0
expectStatus(inputs[1], "unmuted", 1)
inputs[2].device = nil
expectStatus(inputs[2], "unknown", 2)
inputs[3].native = false
expectStatus(inputs[3], "unsupported", 2)
inputs[3].level = 0
expectStatus(inputs[3], "zero_unverified", 2)
inputs[4].switchDuringRead = true
expectStatus(inputs[4], "unknown", 2)

// External notification bursts may precede the real change. The first
// follow-up must update the icon without a menu click or a second hotkey.
let external = Fake()
external.device = a
let observer = Controller(external)
var updates: [(State, MicIcon, Cue?)] = []
var scheduled: [() -> Void] = []
let inputRefresh = InputRefresh(schedule: { scheduled.append($0) }, refresh: {
    let event = observer.observe()
    updates.append((event.snapshot.state, MicIcon(event.snapshot.state), event.cue))
})
inputRefresh.notified()
inputRefresh.notified()
check(scheduled.count == 1 && updates.last!.1 == .open)
external.mute = 1
scheduled.removeFirst()()
check(updates.last!.1 == .muted && updates.last!.2 == .mute)
inputRefresh.notified()
check(updates.last!.2 == nil)
external.mute = 0
scheduled.removeFirst()()
check(updates.last!.1 == .open && updates.last!.2 == .unmute)
external.level = 0
external.db = -Float.infinity
inputRefresh.notified()
check(updates.last!.1 == .muted && updates.last!.2 == .mute)
expectStatus(external, "muted", 0)
scheduled.removeFirst()()
check(updates.last!.2 == nil)
external.level = 0.7
external.db = -5
inputRefresh.notified()
check(updates.last!.1 == .open && updates.last!.2 == .unmute)
check(updates.compactMap { $0.2 } == [.mute, .unmute, .mute, .unmute])
external.silent = true
external.level = 0
for db in [Float(-40), .nan, .infinity] {
    external.db = db
    inputRefresh.notified()
    check(updates.last!.0 == .zeroUnverified && updates.last!.1 == .uncertain && updates.last!.2 == nil)
    expectStatus(external, "zero_unverified", 2)
}
external.db = nil
external.device = b
scheduled.removeFirst()()
check(updates.last!.1 == .muted && updates.last!.2 == nil)
check(external.writes.isEmpty)

let fake = Fake()
let mic = Controller(fake)
func expect(_ state: State, _ cue: Cue? = nil, line: Int = #line) {
    let result = mic.observe()
    check(result.snapshot.state == state && result.cue == cue, line: line)
}

expect(.unknown)
fake.device = a
expect(.unmuted)
fake.mute = 1
expect(.muted, .mute)
expect(.muted) // duplicate notification
expect(.muted) // timer
fake.mute = 0
expect(.unmuted, .unmute)
fake.level = 0.25
expect(.unmuted)
fake.level = 0
expect(.zeroUnverified)
fake.level = 0.8
expect(.unmuted)
fake.silent = true
fake.level = 0
expect(.muted, .mute)
fake.mute = 1
expect(.muted)
fake.level = 0.5
expect(.muted)
fake.mute = 0
expect(.unmuted, .unmute)
fake.mute = nil
expect(.unknown)
fake.mute = 2
expect(.unknown)
fake.mute = 1
expect(.muted) // no cue across unreadable interval
fake.device = b
fake.mute = 0
expect(.unmuted) // switch is a fresh baseline
fake.device = nil
expect(.unknown)
fake.device = a
fake.switchDuringRead = true
expect(.unknown)
fake.switchDuringRead = false
expect(.unmuted)
fake.native = false
fake.level = 0
expect(.muted, .mute)
expect(.muted)
fake.level = 0.7
expect(.unmuted, .unmute)
fake.level = .nan
expect(.unknown)
fake.level = 1.1
expect(.unknown)
fake.level = nil
expect(.unknown)
fake.level = 0.5
fake.silent = false
expect(.unsupported)
fake.gain = false
expect(.unsupported)
fake.native = true
expect(.unmuted)
fake.mute = 1
expect(.muted, .mute)
check(Controller(fake).observe().cue == nil)

// Inspect the PCM bytes without opening any playback or recording device.
func crossings(_ cue: Cue) -> Int {
    let wave = cue.wave
    check(wave.count == 44 + 4410 * 2 && wave.prefix(4) == Data("RIFF".utf8))
    let samples = stride(from: 44, to: wave.count, by: 2).map { i in
        Int(Int16(bitPattern: UInt16(wave[i]) | UInt16(wave[i + 1]) << 8))
    }
    check(samples.first == 0 && samples.last == 0)
    let peak = samples.map { abs($0) }.max()!
    check((1750...1800).contains(peak))
    return zip(samples, samples.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
}
check(crossings(.mute) < crossings(.unmute))

check(State.unmuted.label == "Mic On" && State.muted.label == "Muted")
check(State.unknown.label == "Unknown" && State.unsupported.label == "Unsupported")
check(State.zeroUnverified.label.contains("mute unknown"))

// Render the actual NSImage into a transparent buffer without opening a window.
// Simulate AppKit applying black and white to the same template alpha mask.
func mask(_ image: NSImage, scale: Int) -> [UInt8] {
    let width = Int(image.size.width) * scale
    let height = Int(image.size.height) * scale
    let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                  CGBitmapInfo.byteOrder32Big.rawValue)!
    c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    image.draw(at: .zero, from: .zero, operation: .copy, fraction: 1)
    let bytes = c.data!.assumingMemoryBound(to: UInt8.self)
    return (0..<(width * height)).map { bytes[4 * $0 + 3] }
}

// A nonzero screen origin and reserved menu/Dock space must be respected.
let visible = NSRect(x: -1440, y: 40, width: 1440, height: 830)
check(HUDPosition.off.frame(in: visible) == nil)
check(HUDPosition.topRight.frame(in: visible) == NSRect(x: -96, y: 836, width: 88, height: 26))
check(HUDPosition.topLeft.frame(in: visible)?.origin == NSPoint(x: -1432, y: 836))
check(HUDPosition.bottomLeft.frame(in: visible)?.origin == NSPoint(x: -1432, y: 48))
check(HUDPosition.bottomRight.frame(in: visible)?.origin == NSPoint(x: -96, y: 48))
check(MicIcon(.muted).hudLabel == "MUTED")
check(MicIcon(.unmuted).hudLabel == "MIC ON")
for state in [State.unknown, .unsupported, .zeroUnverified] {
    check(Snapshot(device: nil, state: state).hudLabel == "UNKNOWN")
    check(Snapshot(device: a, state: state).hudLabel == a.name)
}
for scale in [1, 2] {
    let size = HUDPosition.topRight.frame(in: visible)!.size
    let badges = MicIcon.allCases.map { icon -> [UInt8] in
        let image = NSImage(size: size, flipped: false) { rect in
            icon.drawHUD(in: rect)
            return true
        }
        let pixels = mask(image, scale: scale)
        let width = Int(size.width) * scale
        check(pixels.first == 0 && pixels.last == 0)
        check((190...225).contains(pixels[13 * scale * width + 6 * scale]))
        for region in [8..<24, 28..<80] {
            check((5..<21).contains { y in
                region.contains { x in pixels[(y * width + x) * scale] > 245 }
            })
        }
        return pixels
    }
    check(Set(badges).count == 3)
}

for scale in [1, 2] {
    var masks = [[UInt8]]()
    for icon in MicIcon.allCases {
        let image = icon.image()
        check(image.isTemplate && image.size == NSSize(width: 18, height: 18))
        let pixels = mask(image, scale: scale)
        masks.append(pixels)
        // Both ends of the diagonal must reach the corners of the muted
        // icon. A solid or hollow mic must leave those same pixels clear.
        for point in [2, 15] {
            let coordinate = point * scale
            let alpha = pixels[coordinate * 18 * scale + coordinate]
            check(icon == .muted ? alpha > 200 : alpha == 0)
        }
        // The capsule must be hollow only in the uncertain state.
        if icon != .muted {
            let center = pixels[(6 * scale) * (18 * scale) + 9 * scale]
            check(icon == .uncertain ? center < 20 : center > 235)
        }
        check(pixels.filter { $0 == 0 }.count > pixels.count / 3)
        for dark in [false, true] {
            let background = dark ? 30 : 240
            let ink = dark ? 255 : 0
            let visible = pixels.filter { alpha in
                let value = background + (ink - background) * Int(alpha) / 255
                return abs(background - value) > 175
            }
            check(visible.count > 35 * scale * scale)
        }
        let warning = icon.image(warning: true)
        let marked = mask(warning, scale: scale)
        check(warning.isTemplate && marked.indices.contains { index in
            index % (26 * scale) >= 18 * scale && marked[index] > 200
        })
    }
    for i in masks.indices {
        for j in 0..<i {
            let difference = zip(masks[i], masks[j]).filter { abs(Int($0) - Int($1)) > 100 }
            check(difference.count > 20 * scale * scale)
        }
    }
}
check(MicIcon(.unmuted) == .open && MicIcon(.muted) == .muted)
for state in [State.unsupported, .unknown, .zeroUnverified] {
    check(MicIcon(state) == .uncertain)
}

let suite = "MicToggle.test." + UUID().uuidString
let prefs = UserDefaults(suiteName: suite)!
defer { prefs.removePersistentDomain(forName: suite) }
let direct = Direct(fake, defaults: prefs)
for state in [State.unknown, .zeroUnverified, .unsupported] {
    direct.toggle(Snapshot(device: fake.device, state: state))
    check(!direct.busy && fake.writes.isEmpty)
}
let shortcut = Shortcut()
var released = 0
var registrations = 0
func register(_ mode: Mode) throws -> () -> Void {
    registrations += 1
    return { released += 1 }
}
shortcut.action = { direct.toggle(mic.observe().snapshot) }
shortcut.select(.monitor, register: register)
shortcut.event(.chord, pressed: true)
check(registrations == 0 && fake.writes.isEmpty)
check(Mode.chord.code == 46 && Mode.chord.flags == 0x1900)
check(Mode.single.code == 105 && Mode.single.flags == 0)
shortcut.select(.chord, register: register)
shortcut.event(.chord, pressed: true)
check(fake.writes == [0] && direct.busy)
direct.verify(mic.observe().snapshot)
check(direct.busy)
direct.toggle(mic.observe().snapshot)
check(fake.writes == [0])
fake.mute = 0
let confirmed = mic.observe()
check(confirmed.cue == .unmute)
direct.verify(confirmed.snapshot)
check(!direct.busy && direct.message == nil)
expect(.unmuted)
shortcut.event(.chord, pressed: true)
check(fake.writes == [0]) // held key
shortcut.event(.chord, pressed: false)
shortcut.event(.chord, pressed: true)
check(fake.writes == [0,1])
direct.verify(mic.observe().snapshot, timedOut: true)
check(!direct.busy && direct.message != nil)
shortcut.select(.single) { _ in throw NSError(domain: "test", code: 1) }
check(released == 1 && shortcut.mode == .monitor && shortcut.error != nil)
shortcut.event(.chord, pressed: true)
check(fake.writes.count == 2)
shortcut.select(.single, register: register)
check(shortcut.mode == .single && shortcut.error == nil)
shortcut.select(.monitor, register: register)
check(released == 2)
fake.accepts = false
direct.toggle(mic.observe().snapshot)
check(!direct.busy && direct.message != nil)
fake.accepts = true
fake.allows = false
direct.toggle(mic.observe().snapshot)
check(fake.writes.count == 3 && !direct.busy)
fake.allows = true
fake.gain = true
fake.native = false
fake.level = 0.63
direct.toggle(mic.observe().snapshot)
check(fake.writes.count == 3) // unsupported
fake.silent = true
let stale = mic.observe().snapshot
fake.device = a
direct.toggle(stale)
check(fake.writes.count == 3)
fake.device = b
direct.toggle(mic.observe().snapshot)
check(direct.busy && fake.writes.last == 0)
fake.device = a
fake.level = 0
direct.verify(mic.observe().snapshot)
check(!direct.busy && direct.message != nil)
direct.toggle(mic.observe().snapshot)
check(fake.writes.count == 4) // no saved level for a
fake.device = b
let restarted = Direct(fake, defaults: prefs)
restarted.toggle(mic.observe().snapshot)
check(fake.writes.last == 0.63)
fake.level = 0.2
let partial = mic.observe()
check(partial.cue == .unmute)
restarted.verify(partial.snapshot)
check(restarted.busy)
fake.level = 0.63
let restored = mic.observe()
restarted.verify(restored.snapshot)
check(!restarted.busy && restarted.message == nil && restored.cue == nil)

// No Carbon registration or live device. Driver readback is advanced by hand.
func exerciseHold() {
    let driver = Fake()
    driver.device = a
    driver.mute = 1
    let monitor = Controller(driver)
    var time = 0.0
    let control = Direct(driver, defaults: prefs, now: { time })
    let keys = Shortcut()
    keys.action = { control.beginHold(monitor.observe().snapshot) }
    keys.keyUp = { control.endHold() }
    keys.select(.chord, register: register)
    func press() { keys.event(.chord, pressed: true) }
    func release() { keys.event(.chord, pressed: false) }
    @discardableResult
    func observe(timeout: Bool = false) -> Cue? {
        let result = monitor.observe()
        control.verify(result.snapshot, timedOut: timeout)
        return result.cue
    }
    press()
    press()
    check(driver.writes == [0] && control.holding && control.checking)
    check(observe() == nil && control.holdDetail == "Checking input…")
    driver.mute = 0
    check(observe() == .unmute && control.holding && !control.checking)
    release()
    release()
    check(driver.writes == [0,1] && control.checking)
    check(observe() == nil && monitor.observe().snapshot.state == .unmuted)
    driver.mute = 1
    check(observe() == .mute && !control.busy && control.message == nil)

    // A key-up before readback must never be lost or toggle open again.
    press()
    release()
    check(driver.writes.suffix(2) == [0,1])
    observe()
    check(control.checking)
    driver.mute = 0
    time += 0.15
    observe()
    check(driver.writes.suffix(3) == [0,1,1])
    driver.mute = 1
    time += 0.7
    observe()
    check(!control.busy)

    // Already on, absent, read-only and unverified devices must not open.
    let countBefore = driver.writes.count
    driver.mute = 0
    press(); release()
    driver.device = nil
    press(); release()
    driver.device = a
    driver.mute = 1
    driver.allows = false
    press(); release()
    driver.allows = true
    for state in [State.unknown, .unsupported, .zeroUnverified, .unmuted] {
        control.beginHold(Snapshot(device: a, state: state))
        control.endHold()
    }
    check(driver.writes.count == countBefore && !control.busy)

    press()
    driver.mute = 0
    observe()
    driver.mute = 1
    observe()
    press()
    release()
    check(!control.busy && driver.writes.count == countBefore + 1)

    // Lost key-up. Cap the hold without accepting repeated key-downs.
    press()
    driver.mute = 0
    observe()
    time += Direct.holdLimit + 1
    observe()
    check(driver.writes.last == 1 && !control.holding)
    driver.mute = 1
    observe()
    press()
    check(!control.busy && control.message != nil)
    release()

    // Losing an active registration also closes the hold.
    press()
    driver.mute = 0
    observe()
    keys.select(.single) { _ in throw NSError(domain: "test", code: 1) }
    check(keys.mode == .monitor && keys.error != nil && driver.writes.last == 1)
    driver.mute = 1
    observe()
    keys.select(.chord, register: register)

    // Switch defaults while held. Target the original device only.
    press()
    driver.mute = 0
    observe()
    driver.otherDevice = a
    driver.device = b
    observe()
    check(driver.writeDevices.last == a && driver.writes.last == 1)
    driver.mute = 1
    observe()
    release()
    check(!control.busy && control.message != nil)
    driver.otherDevice = nil
    driver.device = a
    press()
    driver.device = Device(id: a.id, uid: "reused", name: a.name)
    let beforeReuse = driver.writes.count
    release()
    check(driver.writes.count == beforeReuse && control.message != nil && !control.busy)

    driver.device = a
    press()
    observe(timeout: true)
    check(!control.holding && driver.writes.suffix(2) == [0,1])
    release()
    time += 1
    observe()

    press()
    driver.mute = 0
    observe()
    driver.accepts = false
    release()
    check(control.message != nil && control.checking)
    time += 0.2
    observe()
    time += 1
    observe()
    check(!control.busy && control.message != nil && monitor.observe().snapshot.state == .unmuted)

    // Gain-only devices reuse their saved level. Never guess a new level.
    driver.accepts = true
    driver.native = false
    driver.silent = true
    driver.device = Device(id: 77, uid: "hold-gain", name: "USB")
    driver.level = 0
    let beforeGain = driver.writes.count
    press(); release()
    check(driver.writes.count == beforeGain && control.message != nil)
    driver.level = 0.42
    control.toggle(monitor.observe().snapshot)
    driver.level = 0
    observe()
    press()
    driver.level = 0.42
    observe()
    release()
    driver.level = 0
    observe()
    check(driver.writes.suffix(3) == [0,0.42,0] && !control.busy)
}
exerciseHold()
// Exercise the real panel button offscreen, connected only to fake hardware.
func exerciseHUD() {
    _ = NSApplication.shared
    let driver = Fake()
    driver.device = a
    let monitor = Controller(driver)
    let control = Direct(driver)
    let panel = MicHUD { shown in
        control.toggleFromHUD(shown, current: monitor.observe().snapshot)
    }
    let button = panel.contentView as! Badge
    check(!panel.ignoresMouseEvents && !panel.canBecomeKey && !panel.canBecomeMain)
    func show() {
        let snapshot = monitor.observe().snapshot
        control.verify(snapshot)
        button.show(snapshot, busy: control.busy)
    }
    show()
    check(driver.writes.isEmpty && button.isEnabled)
    button.performClick(nil)
    check(driver.writes == [1])
    show()
    check(!button.isEnabled)
    driver.mute = 1
    show()
    driver.device = b
    button.performClick(nil)
    check(driver.writes == [1])
    show()
    driver.mute = 0
    button.performClick(nil)
    check(driver.writes == [1])
    driver.mute = 1
    show()
    button.performClick(nil)
    check(driver.writes == [1, 0] && driver.writeDevices == [a, b])
    driver.mute = 0
    show()
    driver.mute = nil
    show()
    check(!button.isEnabled)
    driver.mute = 1
    show()
    control.beginHold(monitor.observe().snapshot)
    show()
    check(!button.isEnabled)
}
exerciseHUD()

// A process-only mute cannot serve as the device mute. The virtual input
// starts without either of the two controls the device monitor can use.
func exerciseVirtualInput() {
    let driver = Fake()
    let nimvo = Device(id: 91, uid: "dev.codewithbeto.duo.microphone.test", name: "Nimvo Microphone")
    driver.device = nimvo
    driver.native = false
    driver.gain = false
    let monitor = Controller(driver)
    let control = Direct(driver, defaults: prefs)
    let panel = MicHUD { _ in preconditionFailure("Unsupported input fired a HUD action") }
    let button = panel.contentView as! Badge
    let unsupported = monitor.observe().snapshot
    check(unsupported.state == .unsupported && unsupported.device == nimvo)
    check(unsupported.inputDetail.contains("unknown"))
    check(unsupported.inputHelp?.contains("Use as Mac mic") == true)
    check(!unsupported.inputHelp!.contains(nimvo.uid))
    expectStatus(driver, "unsupported", 2)
    button.show(unsupported, busy: false)
    check(!button.isEnabled && button.toolTip?.contains("Nimvo") == true)
    button.performClick(nil)
    control.toggle(unsupported)
    control.beginHold(unsupported)
    check(control.message != nil && !control.busy && driver.writes.isEmpty)

    // A same-named input is not sufficient for provider-specific guidance.
    driver.device = Device(id: 92, uid: "other", name: nimvo.name)
    let other = monitor.observe().snapshot
    check(other.state == .unsupported && other.inputHelp?.contains("Nimvo") == false)

    // The previous default may return live. No click or hold from the old
    // device should open or silence this one, or produce a transition cue.
    driver.device = a
    driver.native = true
    driver.mute = 0
    let restored = monitor.observe()
    check(restored.snapshot.state == .unmuted && restored.cue == nil)
    control.toggleFromHUD(unsupported, current: restored.snapshot)
    control.endHold()
    check(driver.writes.isEmpty)
    button.show(restored.snapshot, busy: false)
    check(button.isEnabled && button.toolTip?.contains("Nimvo") == false)

    // Recognition never overrides a future real control, or masks a read failure.
    driver.device = nimvo
    driver.mute = nil
    let failed = monitor.observe().snapshot
    check(failed.state == .unknown && failed.inputHelp == nil)
    driver.mute = 1
    let supported = monitor.observe().snapshot
    check(supported.state == .muted && supported.inputHelp == nil)
    driver.allows = false
    control.toggle(supported)
    check(control.message == "Input control is read-only" && driver.writes.isEmpty)
    driver.allows = true
    driver.accepts = false
    control.toggle(supported)
    check(!control.busy && control.message == "Input write failed")
    check(monitor.observe().snapshot.state == .muted)
}
exerciseVirtualInput()

// Only verified state chooses the toggle action. The name is presentation only.
func exerciseNamedWarnings() {
    let driver = Fake()
    driver.native = false
    driver.gain = false
    let monitor = Controller(driver)
    let panel = MicHUD { _ in preconditionFailure("Warning must not toggle") }
    let badge = panel.contentView as! Badge
    func show(_ name: String?) -> Snapshot {
        driver.device = name.map { Device(id: 7, uid: "virtual", name: $0) }
        let result = monitor.observe()
        check(result.cue == nil)
        badge.show(result.snapshot, busy: false)
        return result.snapshot
    }
    let original = show("Nimvo Microphone")
    check(original.hudLabel == "Nimvo Microphone" && !badge.isEnabled)
    check(badge.toolTip?.contains("Mute unknown") == true)
    check(badge.accessibilityLabel()?.contains(original.hudLabel) == true)
    let longName = "Studio " + String(repeating: "🎙️ Audio Interface ", count: 30) + "Channel 12"
    let renamed = show(longName)
    check(renamed.hudLabel == longName && !badge.isEnabled)
    check(badge.accessibilityLabel()?.contains(longName) == true)
    check(badge.toolTip?.contains(longName) == true && badge.toolTip?.contains("Nimvo") == false)
    for width: CGFloat in [88, 226, 440] {
        panel.setContentSize(HUDSize(width).size)
        for scale in [1, 2] {
            func render(_ value: Snapshot) -> [UInt8] {
                let image = NSImage(size: panel.frame.size, flipped: false) { rect in
                    MicIcon(value.state).drawHUD(in: rect, label: value.hudLabel)
                    return true
                }
                return mask(image, scale: scale)
            }
            let short = render(original), long = render(renamed)
            check(short != long && long.first == 0 && long.last == 0)
            let stride = Int(width) * scale
            // Neither a long name nor its ellipsis may cover the warning triangle.
            check((0..<(long.count / stride)).allSatisfy { y in
                let start = y * stride
                let part = start..<(start + stride / 4)
                return short[part] == long[part]
            })
        }
    }
    for name in ["ON", "MIC ON", "Muted", "UNKNOWN"] {
        let value = show(name)
        check(value.hudLabel == "Input: " + name && !badge.isEnabled)
        badge.performClick(nil)
    }
    check(show("  Desk\nMic  ").hudLabel == "Desk Mic")
    check(show(" \t\n ").hudLabel == "UNKNOWN")
    check(show("").hudLabel == "UNKNOWN")
    check(show(nil).hudLabel == "UNKNOWN" && !badge.isEnabled)
    check(badge.toolTip?.contains("Desk") == false)
    driver.gain = true
    driver.level = 0
    let zero = show("Line In")
    check(zero.state == .zeroUnverified && zero.hudLabel == "Line In" && !badge.isEnabled)
    driver.level = nil
    let failed = show("Line In")
    check(failed.state == .unknown && failed.hudLabel == "Line In" && !badge.isEnabled)
    driver.native = true
    driver.mute = 1
    check(show("Line In").hudLabel == "MUTED" && badge.isEnabled)
    driver.mute = 0
    driver.level = 0.5
    driver.device = a
    let live = monitor.observe().snapshot
    badge.show(live, busy: false)
    check(live.hudLabel == "MIC ON" && badge.isEnabled)
    driver.native = false
    driver.gain = false
    check(show("Nimvo Microphone").hudLabel == original.hudLabel && !badge.isEnabled)
    check(driver.writes.isEmpty)
}
exerciseNamedWarnings()

// Local events go straight to the offscreen button. No system input is posted.
func exerciseDrag() {
    let defaultsName = "MicToggleTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: defaultsName)!
    defer { defaults.removePersistentDomain(forName: defaultsName) }
    let area = NSRect(x: -1500, y: 60, width: 1500, height: 900)
    let saved = HUDPlacement(origin: NSPoint(x: -1200, y: 600), display: "external", visible: area)
    saved.save(to: defaults)
    check(HUDPlacement.load(from: defaults) == saved)
    check(saved.frame(in: area).origin == NSPoint(x: -1200, y: 600))
    check(saved.frame(in: area.offsetBy(dx: 1500, dy: -60)).origin == NSPoint(x: 300, y: 540))
    check(saved.frame(in: NSRect(x: 0, y: 0, width: 200, height: 120)).origin == NSPoint(x: 112, y: 0))
    var clicks = 0
    let panel = MicHUD { _ in clicks += 1 }
    panel.setFrame(NSRect(origin: NSPoint(x: 80, y: 100), size: HUDPosition.size), display: false)
    let badge = panel.contentView as! Badge
    check(!badge.isFlipped && panel.level.rawValue > NSWindow.Level.floating.rawValue)
    check(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]))
    let live = Snapshot(device: a, state: .unmuted)
    badge.show(live, busy: false)
    var drops = 0
    badge.moveHUD = { _, _, ended in if ended { drops += 1 } }
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat) {
        let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 12),
            modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        switch type {
        case .mouseMoved: badge.mouseMoved(with: event)
        case .leftMouseDown: badge.mouseDown(with: event)
        case .leftMouseDragged: badge.mouseDragged(with: event)
        case .leftMouseUp: badge.mouseUp(with: event)
        default: preconditionFailure()
        }
    }
    check(panel.acceptsMouseMovedEvents)
    badge.updateTrackingAreas()
    badge.updateTrackingAreas()
    let tracking = badge.trackingAreas.filter {
        $0.options.contains([.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited])
    }
    check(tracking.count == 1)
    for width: CGFloat in [88, 226, 440] {
        panel.setContentSize(HUDSize(width).size)
        let grip = min(14, width * 0.09)
        for x in [1, grip - 0.5, width - grip, width - 1] {
            mouse(.mouseMoved, x)
            check(NSCursor.current == .resizeLeftRight)
            if !NSApp.isActive {
                check(badge.resizeHint != nil && (badge.resizeHint!.midX < width / 2) == (x < width / 2))
            }
        }
        for x in [grip, width / 2, width - grip - 0.5] {
            mouse(.mouseMoved, x)
            check(NSCursor.current == .arrow && badge.resizeHint == nil)
        }
        mouse(.mouseMoved, 2)
        badge.mouseExited(with: NSEvent())
        check(NSCursor.current == .arrow && badge.resizeHint == nil)
    }
    check(clicks == 0 && drops == 0)
    panel.setContentSize(HUDPosition.size)
    mouse(.leftMouseDown, 20); mouse(.leftMouseUp, 22)
    check(clicks == 1 && drops == 0)
    mouse(.leftMouseDown, 20); mouse(.leftMouseDragged, 24)
    check(badge.dragging)
    mouse(.leftMouseUp, 20)
    check(!badge.dragging && drops == 1 && clicks == 1)
    mouse(.leftMouseDown, 20); mouse(.leftMouseUp, 170)
    check(drops == 2 && clicks == 1)
    mouse(.leftMouseDown, 20)
    badge.show(Snapshot(device: b, state: .muted), busy: false)
    mouse(.leftMouseUp, 20)
    check(clicks == 1)
    badge.show(live, busy: true)
    mouse(.leftMouseDown, 20); mouse(.leftMouseUp, 60)
    check(drops == 3 && clicks == 1)
    badge.show(live, busy: false)
    var resized: NSRect?
    badge.resizeHUD = { frame, ending in if ending { resized = frame } }
    mouse(.leftMouseDown, 85); mouse(.leftMouseUp, 85)
    check(clicks == 1 && resized == nil)
    mouse(.leftMouseDown, 85); mouse(.leftMouseDragged, 180); mouse(.leftMouseUp, 85)
    check(resized?.width == 88 && clicks == 1 && drops == 3)
    mouse(.leftMouseDown, 3); mouse(.leftMouseUp, -85)
    check(resized?.size == NSSize(width: 176, height: 52) && resized?.maxX == panel.frame.maxX)
    mouse(.leftMouseDown, 84); mouse(.leftMouseUp, 900)
    check(resized?.width == 440 && clicks == 1 && drops == 3)
    mouse(.leftMouseDown, 32); mouse(.leftMouseUp, 32)
    check(clicks == 2)
    HUDSize(208).save(defaults)
    check(HUDSize.load(defaults).width == 208 && HUDSize(-1).width == 88)
    for factor in 1...5 {
        let size = HUDSize(CGFloat(88 * factor)).size
        let rect = HUDPosition.topRight.frame(in: area, size: size)!
        check(rect.maxX == area.maxX - 8 && rect.maxY == area.maxY - 8)
        let location = HUDPlacement(origin: rect.origin, display: "test", visible: area, size: size)
        check(location.frame(in: area, size: size) == rect)
        for icon in MicIcon.allCases {
            let image = NSImage(size: size, flipped: false) { icon.drawHUD(in: $0); return true }
            let pixels = mask(image, scale: 1)
            for region in [8..<24, 28..<80] {
                check((5*factor..<21*factor).contains { y in
                    (region.lowerBound*factor..<region.upperBound*factor).contains { x in
                        pixels[y * Int(size.width) + x] > 245
                    }
                })
            }
            check(pixels.last == 0)
        }
    }
    let plain = KeyBinding(code: 0, modifiers: [], characters: "a")!
    let combo = KeyBinding(code: 0, modifiers: [.shift,.command,.option], characters: "a")!
    check(plain.label == "A" && plain.flags == 0 && plain.mode == .custom)
    check(combo.label == "⌥⇧⌘A" && combo.flags == 0xB00)
    check(KeyBinding(code: 46, modifiers: [.control,.option,.command], characters: "m")?.mode == .chord)
    check(KeyBinding(code: 105, modifiers: [], characters: "")?.mode == .single)
    check(KeyBinding(code: 0, modifiers: [.control, .shift], characters: "a")?.mode == .leftHand)
    check(Mode.leftHand.code == 0 && Mode.leftHand.flags == 0x1200)
    check(Set(Mode.allCases.map(\.hotKeyID)).count == Mode.allCases.count)
    check(Mode(rawValue: "Direct ⌃⌥⌘M") == .chord && Mode(rawValue: "Direct F13") == .single)
    check(Mode(rawValue: "Custom Shortcut") == .custom)
    check(KeyBinding(code: 122, modifiers: [], characters: "")?.label == "F1")
    check(KeyBinding(code: 53, modifiers: [], characters: "") == nil)
    check(KeyBinding(code: 56, modifiers: [.shift], characters: "") == nil)
    combo.save(defaults)
    check(KeyBinding.load(defaults) == combo)
    let keys = Shortcut()
    var fired = 0
    keys.action = { fired += 1 }
    keys.select(.custom) { _ in return {} }
    keys.recording = true
    keys.event(.custom, pressed: true)
    keys.event(.custom, pressed: false)
    check(fired == 0)
    keys.recording = false
    keys.event(.custom, pressed: true)
    keys.event(.custom, pressed: true)
    keys.event(.custom, pressed: false)
    check(fired == 1)
    var registrations = 0
    var releases = 0
    for selected in [Mode.chord, .single, .leftHand] {
        keys.select(selected) { mode in
            check(mode == selected && registrations == releases)
            registrations += 1
            return { releases += 1 }
        }
    }
    check(keys.mode == .leftHand && registrations == 3 && releases == 2)
    var ups = 0
    keys.keyUp = { ups += 1 }
    keys.event(.chord, pressed: true)
    keys.event(.single, pressed: true)
    keys.event(.leftHand, pressed: true)
    keys.event(.leftHand, pressed: true)
    keys.event(.leftHand, pressed: false)
    check(fired == 2 && ups == 1)
    keys.select(.leftHand) { _ in throw NSError(domain: "conflict", code: 1) }
    keys.event(.leftHand, pressed: true)
    check(keys.mode == .monitor && releases == 3 && fired == 2 && keys.error != nil)
    keys.select(.custom) { _ in throw NSError(domain: "conflict", code: 1) }
    check(keys.mode == .monitor && keys.error != nil)
}
func exerciseCueGate() {
    let muted = Snapshot(device: a, state: .muted)
    let live = Snapshot(device: a, state: .unmuted)
    var gate = CueGate()
    // Deliberate toggles cue at once.
    check(gate.pass(muted, cue: .mute, intentional: true, at: 0) == .mute)
    check(gate.pass(live, cue: .unmute, intentional: true, at: 0.1) == .unmute)
    // Outside changes never cue, brief or lasting.
    check(gate.pass(muted, cue: .mute, intentional: false, at: 1) == nil)
    check(gate.pass(muted, cue: nil, intentional: false, at: 5) == nil)
    check(gate.pass(live, cue: .unmute, intentional: false, at: 6) == nil)
    // Repeated outside flips (corespeechd every ~3.4 s) raise the hint.
    var siri = CueGate()
    var time = 0.0
    for _ in 0..<2 {
        _ = siri.pass(muted, cue: .mute, intentional: false, at: time)
        _ = siri.pass(live, cue: .unmute, intentional: false, at: time + 3.4)
        time += 6.8
    }
    check(siri.overridden)
    check(siri.pass(live, cue: .unmute, intentional: true, at: time) == .unmute)
    check(siri.pass(live, cue: nil, intentional: false, at: time + 30) == nil && !siri.overridden)
}
exerciseCueGate()

func exerciseMuteLock() {
    let muted = Snapshot(device: a, state: .muted)
    let live = Snapshot(device: a, state: .unmuted)
    var lock = MuteLock()
    // No recorded choice: leave the input alone.
    check(lock.correction(for: live, at: 0) == nil)
    // Off stays off.
    lock.choose(.muted, for: a)
    check(lock.correction(for: muted, at: 1) == nil)
    check(lock.correction(for: live, at: 2) == 1)
    // Restores are spaced out.
    check(lock.correction(for: live, at: 2.05) == nil)
    check(lock.correction(for: live, at: 2.3) == 1)
    // On stays on.
    lock.choose(.unmuted, for: a)
    check(lock.correction(for: muted, at: 3) == 0)
    // Each input keeps its own choice; uncertain inputs are never written.
    check(lock.correction(for: Snapshot(device: b, state: .unmuted), at: 4) == nil)
    check(lock.correction(for: Snapshot(device: a, state: .unsupported), at: 4) == nil)
    check(lock.correction(for: Snapshot(device: nil, state: .unknown), at: 4) == nil)
    // A sustained fight pauses instead of spinning, then resumes.
    var fight = MuteLock()
    fight.choose(.muted, for: a)
    var writes = 0
    for step in 0..<40 where fight.correction(for: live, at: Double(step) * 0.25) != nil { writes += 1 }
    check(writes == MuteLock.burst && fight.paused(at: 10))
    check(fight.correction(for: live, at: 14) == 1)
    // Choices survive a relaunch.
    let restored = MuteLock(saved: lock.saved)
    check(restored.desired == ["a": .unmuted])
    check(MuteLock(saved: ["a": "bogus"]).desired.isEmpty)
}
exerciseMuteLock()
exerciseDrag()
MainActor.assumeIsolated { exerciseUpdates() }
exerciseReleaseCheck()
print("Passed \(count) simulated checks.")
