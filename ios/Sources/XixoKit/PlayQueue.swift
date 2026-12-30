import CoreGraphics
import Foundation
import ImageIO

public struct PlayQueue<Item: Equatable & Sendable>: Equatable, Sendable {
    public enum Repeats: Sendable {
        case off, all, one

        public var after: Repeats {
            switch self {
            case .off: .all
            case .all: .one
            case .one: .off
            }
        }
    }

    public private(set) var source: [Item] = []
    public private(set) var order: [Int] = []
    public private(set) var index = 0
    public private(set) var shuffled = false
    public var repeats = Repeats.off

    public init() {}

    public var items: [Item] { order.map { source[$0] } }
    public var current: Item? { order.indices.contains(index) ? source[order[index]] : nil }

    public var next: Int? {
        if index + 1 < order.count { return index + 1 }
        return repeats == .all && !order.isEmpty ? 0 : nil
    }

    public var previous: Int? {
        if index > 0 { return index - 1 }
        return repeats == .all && order.count > 1 ? order.count - 1 : nil
    }

    public mutating func load(_ items: [Item], at place: Int? = nil) {
        source = items
        order = Array(items.indices)
        index = 0
        guard !items.isEmpty else { return }

        let first = place ?? (shuffled ? items.indices.randomElement()! : 0)
        if shuffled { mix(around: first) } else { index = first }
    }

    public mutating func move(to place: Int) {
        if order.indices.contains(place) { index = place }
    }

    public mutating func add(_ items: [Item], next: Bool) {
        var fresh: [Item] = []
        for item in items where item != current && !fresh.contains(item) { fresh.append(item) }
        guard !fresh.isEmpty else { return }
        guard order.indices.contains(index) else {
            load(fresh, at: 0)
            return
        }

        for item in fresh {
            if let place = self.items.firstIndex(of: item) { remove(at: place) }
        }

        if next, !shuffled {
            source.insert(contentsOf: fresh, at: order[index] + 1)
            order = Array(source.indices)
            return
        }

        let added = Array(source.count..<source.count + fresh.count)
        source += fresh
        order.insert(contentsOf: added, at: next ? index + 1 : order.count)
    }

    public mutating func remove(at place: Int) {
        guard order.indices.contains(place), place != index else { return }

        let gone = order.remove(at: place)
        source.remove(at: gone)
        order = order.map { $0 > gone ? $0 - 1 : $0 }
        if place < index { index -= 1 }
    }

    public mutating func shuffle(_ on: Bool) {
        guard on != shuffled else { return }
        shuffled = on
        guard order.indices.contains(index) else { return }

        let now = order[index]
        if on {
            mix(around: now)
        } else {
            order = Array(source.indices)
            index = now
        }
    }

    private mutating func mix(around first: Int) {
        order = [first] + source.indices.filter { $0 != first }.shuffled()
        index = 0
    }
}

public struct Tone: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init?(_ data: Data) {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 32] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }

        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { held -> Bool in
            guard let context = CGContext(data: held.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        var total = (red: 0.0, green: 0.0, blue: 0.0, weight: 0.0)
        for start in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[start]) / 255, green = Double(pixels[start + 1]) / 255, blue = Double(pixels[start + 2]) / 255
            let weight = 0.05 + max(red, green, blue) - min(red, green, blue)
            total = (total.red + red * weight, total.green + green * weight, total.blue + blue * weight, total.weight + weight)
        }
        self.init(red: total.red / total.weight, green: total.green / total.weight, blue: total.blue / total.weight)
    }

    public init(red: Double, green: Double, blue: Double) {
        let brightest = max(red, green, blue)
        let scale = brightest > 0 ? min(max(brightest, 0.22), 0.42) / brightest : 0
        self.red = brightest > 0 ? red * scale : 0.22
        self.green = brightest > 0 ? green * scale : 0.22
        self.blue = brightest > 0 ? blue * scale : 0.22
    }
}
