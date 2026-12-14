import AppKit

let a = Device(id: 1, uid: "a", name: "USB")
let b = Device(id: 2, uid: "b", name: "USB")

final class Fake: WritableHardware {
    var allows = true
    var accepts = true
    var writes: [Float] = []
    func writable(_ control: Control, on device: Device) -> Bool { allows }
    func write(_ value: Float, to control: Control, on device: Device) -> Bool {
        precondition(device == self.device && (control == .mute) == native)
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
    check((1100...1200).contains(peak))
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
print("Passed \(count) simulated checks.")
