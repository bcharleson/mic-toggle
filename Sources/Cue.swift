import Foundation

enum Cue {
    case mute, unmute

    // Short mono PCM tones with smooth edges and a peak below -28 dBFS.
    var wave: Data {
        let rate = 44100
        let frames = rate / 10
        let frequency = self == .mute ? 392.0 : 659.25
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(36 + frames * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1)) // PCM
        append(UInt16(1)) // mono
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(UInt32(frames * 2))
        for i in 0..<frames {
            let envelope = sin(.pi * Double(i) / Double(frames - 1))
            let phase = 2 * .pi * frequency * Double(i) / Double(rate)
            append(Int16(1200 * envelope * envelope * sin(phase)))
        }
        return data
    }
}
