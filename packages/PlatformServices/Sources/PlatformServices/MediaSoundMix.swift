import Foundation
import TelegramRust

private final class MediaSoundWindow {
    let segment: MediaSegment
    let channels: Int
    let rate: Int
    private let reader: PlatformMediaSoundReader
    private(set) var first = 0
    private(set) var samples: [Float] = []
    private var later: (start: Int, samples: [Float])?
    private var isOpen = false
    private var hasEnded = false

    init(_ segment: MediaSegment, _ decoder: PlatformMediaDecoding) throws {
        guard case let .sound(index, rate, channels) = segment.kind, let reader = decoder.openSound(of: segment.url, index: index) else { throw MediaDecodingFailure() }
        (self.segment, self.rate, self.channels, self.reader) = (segment, rate, channels, reader)
    }

    func load(_ range: Range<Int>) throws {
        if !isOpen || range.lowerBound < first || range.lowerBound > first + samples.count / channels + rate {
            let start = Double(max(0, range.lowerBound)) / Double(rate)
            guard let time = PlatformVideoTime(seconds: start, timescale: MediaTicks.scale), reader.seek(to: time) else { throw MediaDecodingFailure() }
            (first, samples, later, isOpen, hasEnded) = (range.lowerBound, [], nil, true, false)
        }
        let spare = min(range.lowerBound - first, samples.count / channels)
        if spare * channels == samples.count { samples = [] }
        else if spare > 0 { samples.removeFirst(spare * channels) }
        first = range.lowerBound
        while first + samples.count / channels < range.upperBound, !hasEnded { try read(before: range.upperBound) }
        let missing = range.count * channels - samples.count
        if missing > 0 { samples += repeatElement(0, count: missing) }
    }

    private func read(before limit: Int) throws {
        guard let part = try later ?? next() else {
            hasEnded = true
            return
        }
        let end = first + samples.count / channels
        later = part.start < limit ? nil : part
        if part.start > end { samples += repeatElement(0, count: (min(part.start, limit) - end) * channels) }
        if part.start == first && samples.isEmpty && part.samples.count == (limit - first) * channels {
            samples = part.samples
        } else if later == nil {
            samples += part.samples.dropFirst(max(0, end - part.start) * channels)
        }
    }

    private func next() throws -> (start: Int, samples: [Float])? {
        switch reader.read() {
        case .ended: return nil
        case .failed: throw MediaDecodingFailure()
        case let .next(sound):
            guard sound.samples.count.isMultiple(of: channels) else { throw MediaDecodingFailure() }
            return (Int((MediaTicks(sound.time).seconds * Double(rate)).rounded()), sound.samples)
        }
    }
}

final class MediaSoundMix {
    static let block = 8192
    let rate: Int
    let channels: Int
    let count: Int
    var composition: PortableMediaComposition
    private let decoder: PlatformMediaDecoding
    private let buffer: UInt64
    private var windows: [Int32: (index: Int, value: MediaSoundWindow)] = [:]
    private(set) var position: Int

    init?(_ composition: PortableMediaComposition, _ decoder: PlatformMediaDecoding, channels: Int, rate: Int? = nil, range: MediaSpan? = nil) {
        let rates = composition.sounds.flatMap(\.segments).compactMap { segment -> Int? in
            if case let .sound(_, rate, _) = segment.kind { return rate } else { return nil }
        }
        var empty: UInt8 = 0
        guard (1 ... 2).contains(channels), let rate = rate ?? rates.max(), rate > 0,
              let buffer = telegram_media_mix_buffer_open(0, &empty, 0).object else { return nil }
        (self.composition, self.decoder, self.channels, self.rate, self.buffer) = (composition, decoder, channels, rate, buffer)
        let end = composition.sounds.map(\.end).max() ?? .zero
        count = Int(((range.map { min($0.end, end) } ?? end).seconds * Double(rate) - 0.000_01).rounded(.up))
        position = range.map { Self.sample($0.start, rate) } ?? 0
    }

    deinit {
        _ = loom_bridge_free(buffer)
    }

    static func sample(_ time: MediaTicks, _ rate: Int) -> Int { Int((time.seconds * Double(rate) + 0.000_01).rounded()) }

    convenience init?(_ composition: PortableMediaComposition, _ decoder: PlatformMediaDecoding) {
        let channels = composition.sounds.flatMap(\.segments).compactMap { segment -> Int? in
            if case let .sound(_, _, channels) = segment.kind { return channels } else { return nil }
        }
        self.init(composition, decoder, channels: channels.max() ?? 0)
    }

    func move(to time: MediaTicks) { position = Self.sample(time, rate) }

    func read(_ maximum: Int = MediaSoundMix.block) throws -> [Float]? {
        let end = min(count, position + maximum)
        guard end > position else { return nil }
        let total = (end - position) * channels
        var block = SIMD4<Int64>(Int64(position), Int64(end - position), Int64(rate), Int64(channels))
        var ok: UInt8 = 0
        guard telegram_media_mix_reset(buffer, &block, 32, &ok, 1) == TELEGRAM_RUST_DONE else { throw MediaDecodingFailure() }
        for track in composition.sounds {
            let volume = composition.volume(of: track.id)
            guard volume != 0 else { continue }
            for (index, segment) in track.segments.enumerated() {
                let start = max(position, Self.sample(segment.span.start, rate))
                let part = start ..< max(start, min(end, Self.sample(segment.span.end, rate)))
                guard !part.isEmpty else { continue }
                let window: MediaSoundWindow
                if let open = windows[track.id], open.index == index {
                    window = open.value
                } else {
                    window = try MediaSoundWindow(segment, decoder)
                    windows[track.id] = (index, window)
                }
                var request = SIMD8<Int64>(
                    Int64(window.rate), Int64(window.channels), window.segment.source.value, window.segment.span.start.value,
                    Int64(part.lowerBound), Int64(part.upperBound), Int64(volume.bitPattern), 0
                )
                var bounds = SIMD2<Int64>()
                guard telegram_media_mix_prepare(buffer, &request, 56, &bounds, 16) == TELEGRAM_RUST_DONE else { throw MediaDecodingFailure() }
                let input = Int(bounds[0]) ..< Int(bounds[1])
                try window.load(input)
                let bytes = input.count * window.channels * MemoryLayout<Float>.size
                guard telegram_media_mix_add(buffer, window.samples, bytes, &ok, 1) == TELEGRAM_RUST_DONE else { throw MediaDecodingFailure() }
            }
        }
        var mixed = [Float](repeating: 0, count: total)
        var empty: UInt8 = 0
        guard telegram_media_mix_take(buffer, &empty, 0, &mixed, total * 4) == TELEGRAM_RUST_DONE else { throw MediaDecodingFailure() }
        position = end
        return mixed
    }
}
