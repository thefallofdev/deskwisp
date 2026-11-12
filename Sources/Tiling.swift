import Foundation

enum TilingLayout: String, Codable, CaseIterable, Identifiable {
    case grid, columns, rows, side
    var id: String { rawValue }
    var title: String {
        switch self { case .grid: "Grid"; case .columns: "Columns"; case .rows: "Rows"; case .side: "Side" }
    }
}

enum TilingReservedEdge: String, Codable, CaseIterable, Identifiable {
    case none, left, right, top, bottom
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TilingHighlight: String, Codable, CaseIterable, Identifiable {
    case none, active, all, glow
    var id: String { rawValue }
    var title: String {
        switch self { case .none: "None"; case .active: "Active border"; case .all: "All borders"; case .glow: "Glow" }
    }
}

enum TilingColor: String, Codable, CaseIterable, Identifiable {
    case teal, purple, pink, orange, green, graphite
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TilingCleanSpaceColor: String, Codable, CaseIterable, Identifiable {
    case graphite, mist, stone
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TilingCrossDisplayOverflow: String, Codable, CaseIterable, Identifiable {
    case swap, stack
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum TilingNewWindows: String, Codable, CaseIterable, Identifiable {
    case joinTiling, `float`
    var id: String { rawValue }
    var title: String {
        switch self { case .joinTiling: "Join tiling"; case .float: "Float" }
    }
}

enum TilingDirection: String, CaseIterable {
    case left, right, up, down
}

struct TilingScreenSettings: Codable, Equatable {
    var layout = TilingLayout.grid
    var capacity = 3
    var gap = 8.0
    var mainShare = 0.5
    var reservedEdge = TilingReservedEdge.none
    var reservedSpace = 0.0

    var validated: Self {
        var value = self
        value.capacity = min(5, max(1, capacity))
        value.gap = gap.isFinite ? min(32, max(0, gap)) : 8
        value.mainShare = mainShare.isFinite ? min(0.75, max(0.25, mainShare)) : 0.5
        value.reservedSpace = reservedSpace.isFinite ? min(300, max(0, reservedSpace)) : 0
        return value
    }
}

extension TilingScreenSettings {
    private enum CodingKeys: String, CodingKey { case layout, capacity, gap, mainShare, reservedEdge, reservedSpace }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        layout = (try? values.decode(TilingLayout.self, forKey: .layout)) ?? .grid
        capacity = (try? values.decode(Int.self, forKey: .capacity)) ?? 3
        gap = (try? values.decode(Double.self, forKey: .gap)) ?? 8
        mainShare = (try? values.decode(Double.self, forKey: .mainShare)) ?? 0.5
        reservedEdge = (try? values.decode(TilingReservedEdge.self, forKey: .reservedEdge)) ?? .none
        reservedSpace = (try? values.decode(Double.self, forKey: .reservedSpace)) ?? 0
        self = validated
    }
}

struct TilingPreferences: Codable, Equatable {
    var enabled = false
    var newWindows = TilingNewWindows.joinTiling
    var stackOverflow = true
    var quickActions = true
    var focusFollowsMouse = false
    var keyboardEnabled = true
    var noPeek = false
    var highlight = TilingHighlight.active
    var highlightColor = TilingColor.teal
    var borderWidth = 3.0
    var dimAmount = 0.5
    var blurInactive = true
    var cleanSpaceColor = TilingCleanSpaceColor.graphite
    var crossDisplayOverflow = TilingCrossDisplayOverflow.swap
    var excludedApps: [String] = []
    var screens: [String: TilingScreenSettings] = [:]
    static let key = "Tiling.v1"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key), let preferences = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return preferences.validated
    }

    var validated: Self {
        var value = self
        value.screens = screens.mapValues(\.validated)
        value.borderWidth = borderWidth.isFinite ? min(6, max(2, borderWidth)) : 3
        value.dimAmount = dimAmount.isFinite ? min(0.9, max(0.1, dimAmount)) : 0.5
        var seen: Set<String> = []
        value.excludedApps = excludedApps.filter { $0.hasPrefix("/") && $0.hasSuffix(".app") && seen.insert($0).inserted }
        return value
    }
}

extension TilingPreferences {
    private enum CodingKeys: String, CodingKey {
        case enabled, newWindows, stackOverflow, quickActions, focusFollowsMouse, keyboardEnabled, noPeek, highlight, highlightColor
        case borderWidth, dimAmount, blurInactive, cleanSpaceColor, crossDisplayOverflow, excludedApps, screens
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? values.decode(Bool.self, forKey: .enabled)) ?? false
        newWindows = (try? values.decode(TilingNewWindows.self, forKey: .newWindows)) ?? .joinTiling
        stackOverflow = (try? values.decode(Bool.self, forKey: .stackOverflow)) ?? true
        quickActions = (try? values.decode(Bool.self, forKey: .quickActions)) ?? true
        focusFollowsMouse = (try? values.decode(Bool.self, forKey: .focusFollowsMouse)) ?? false
        keyboardEnabled = (try? values.decode(Bool.self, forKey: .keyboardEnabled)) ?? true
        noPeek = (try? values.decode(Bool.self, forKey: .noPeek)) ?? false
        highlight = (try? values.decode(TilingHighlight.self, forKey: .highlight)) ?? .active
        highlightColor = (try? values.decode(TilingColor.self, forKey: .highlightColor)) ?? .teal
        borderWidth = (try? values.decode(Double.self, forKey: .borderWidth)) ?? 3
        dimAmount = (try? values.decode(Double.self, forKey: .dimAmount)) ?? 0.5
        blurInactive = (try? values.decode(Bool.self, forKey: .blurInactive)) ?? true
        cleanSpaceColor = (try? values.decode(TilingCleanSpaceColor.self, forKey: .cleanSpaceColor)) ?? .graphite
        crossDisplayOverflow = (try? values.decode(TilingCrossDisplayOverflow.self, forKey: .crossDisplayOverflow)) ?? .swap
        excludedApps = (try? values.decode([String].self, forKey: .excludedApps)) ?? []
        screens = (try? values.decode([String: TilingScreenSettings].self, forKey: .screens)) ?? [:]
        self = validated
    }
}

enum TilingGeometry {
    // AppKit coordinates throughout: row zero is at the top of the usable display.
    // These limits keep narrow tiles usable; an app's own minimum can lower them further.
    static func maxCapacity(in frame: CGRect, layout: TilingLayout = .side) -> Int {
        guard frame.width > 0, frame.height > 0 else { return 1 }
        let portrait = frame.height > frame.width
        let ultrawide = frame.width / frame.height >= 2
        switch layout {
        case .grid: return 4
        case .columns: return portrait ? 3 : (frame.width >= 1920 ? 4 : 3)
        case .rows: return portrait || frame.height >= 1200 ? 3 : 2
        case .side: return portrait || ultrawide ? 5 : (frame.width >= 1920 ? 4 : 3)
        }
    }

    static func workArea(in frame: CGRect, settings: TilingScreenSettings) -> CGRect {
        guard frame.width > 0, frame.height > 0, frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width.isFinite, frame.height.isFinite else { return .zero }
        let settings = settings.validated
        let horizontal = settings.reservedEdge == .left || settings.reservedEdge == .right
        let space = min(settings.reservedSpace, (horizontal ? frame.width : frame.height) / 2)
        switch settings.reservedEdge {
        case .none: return frame
        case .left: return CGRect(x: frame.minX + space, y: frame.minY, width: frame.width - space, height: frame.height)
        case .right: return CGRect(x: frame.minX, y: frame.minY, width: frame.width - space, height: frame.height)
        case .top: return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height - space)
        case .bottom: return CGRect(x: frame.minX, y: frame.minY + space, width: frame.width, height: frame.height - space)
        }
    }

    static func frames(in frame: CGRect, settings: TilingScreenSettings, count: Int) -> [CGRect] {
        guard count > 0 else { return [] }
        let settings = settings.validated
        let area = workArea(in: frame, settings: settings)
        guard area.width > 0, area.height > 0 else { return [] }
        let count = min(count, min(settings.capacity, maxCapacity(in: frame, layout: settings.layout)))
        let gap = min(CGFloat(settings.gap), min(area.width, area.height) / CGFloat(count + 1) / CGFloat(2))
        let inset = area.insetBy(dx: gap, dy: gap)
        guard count > 1 else { return [inset] }
        let portrait = frame.height > frame.width

        func columns(_ area: CGRect, count: Int, primaryShare: Double? = nil) -> [CGRect] {
            let room = area.width - gap * CGFloat(count - 1)
            let first = primaryShare.map { room * $0 } ?? room / CGFloat(count)
            let remainder = (room - first) / CGFloat(max(1, count - 1))
            return (0..<count).map { index in
                let width = index == 0 ? first : remainder
                let x = index == 0 ? area.minX : area.minX + first + gap + CGFloat(index - 1) * (remainder + gap)
                return CGRect(x: x, y: area.minY, width: width, height: area.height)
            }
        }
        func rows(_ area: CGRect, count: Int, primaryShare: Double? = nil) -> [CGRect] {
            let room = area.height - gap * CGFloat(count - 1)
            let first = primaryShare.map { room * $0 } ?? room / CGFloat(count)
            let remainder = (room - first) / CGFloat(max(1, count - 1))
            return (0..<count).map { index in
                let height = index == 0 ? first : remainder
                let top = index == 0 ? area.maxY : area.maxY - first - gap - CGFloat(index - 1) * (remainder + gap)
                return CGRect(x: area.minX, y: top - height, width: area.width, height: height)
            }
        }

        // The default half choice means equal Columns/Rows. A changed split
        // reserves that fraction for the primary and divides the rest equally.
        let weighted = settings.mainShare != 0.5 ? settings.mainShare : nil
        switch settings.layout {
        case .columns: return portrait ? rows(inset, count: count, primaryShare: weighted) : columns(inset, count: count, primaryShare: weighted)
        case .rows: return rows(inset, count: count, primaryShare: weighted)
        case .grid, .side: break
        }

        if count == 2 {
            return portrait ? rows(inset, count: 2, primaryShare: settings.mainShare) : columns(inset, count: 2, primaryShare: settings.mainShare)
        }
        if settings.layout == .grid && count == 4 {
            let bands = columns(inset, count: 2, primaryShare: settings.mainShare)
            let left = rows(bands[0], count: 2), right = rows(bands[1], count: 2)
            // Clockwise from the top left, matching the menu and keyboard numbers.
            return [left[0], right[0], right[1], left[1]]
        }
        if portrait {
            let mainHeight = (inset.height - gap) * settings.mainShare
            let main = CGRect(x: inset.minX, y: inset.maxY - mainHeight, width: inset.width, height: mainHeight)
            let rest = CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: inset.height - gap - mainHeight)
            return [main] + columns(rest, count: count - 1)
        }
        if settings.layout == .side && frame.width / frame.height >= 2 {
            let sideWidth = (inset.width - gap * 2) * 0.25
            let bigRoom = inset.width - gap * 2 - sideWidth
            let first = CGRect(x: inset.minX, y: inset.minY, width: bigRoom * settings.mainShare, height: inset.height)
            let second = CGRect(x: first.maxX + gap, y: inset.minY, width: bigRoom - first.width, height: inset.height)
            let rest = CGRect(x: second.maxX + gap, y: inset.minY, width: sideWidth, height: inset.height)
            return [first, second] + rows(rest, count: count - 2)
        }
        let mainWidth = (inset.width - gap) * settings.mainShare
        let main = CGRect(x: inset.minX, y: inset.minY, width: mainWidth, height: inset.height)
        let rest = CGRect(x: main.maxX + gap, y: inset.minY, width: inset.width - gap - mainWidth, height: inset.height)
        return [main] + rows(rest, count: count - 1)
    }

    static func neighbor(of index: Int, direction: TilingDirection, frames: [CGRect]) -> Int? {
        guard frames.indices.contains(index) else { return nil }
        let center = CGPoint(x: frames[index].midX, y: frames[index].midY)
        return frames.indices.filter { candidate in
            guard candidate != index else { return false }
            switch direction {
            case .left: return frames[candidate].midX < center.x - 1
            case .right: return frames[candidate].midX > center.x + 1
            case .up: return frames[candidate].midY > center.y + 1
            case .down: return frames[candidate].midY < center.y - 1
            }
        }.min { lhs, rhs in
            func cost(_ index: Int) -> CGFloat {
                let dx = abs(frames[index].midX - center.x), dy = abs(frames[index].midY - center.y)
                return direction == .left || direction == .right ? dx + dy * 2 : dy + dx * 2
            }
            return cost(lhs) < cost(rhs)
        }
    }

    // Fit app minimums by moving shared split lines, retaining tile order and
    // gutters. Spanning rectangles impose constraints across several cells.
    // There are at most five tiles, so a small forward constraint graph gives
    // an exact feasibility answer without probing or resizing a real window.
    static func fittedFrames(in frame: CGRect, settings: TilingScreenSettings, minimums: [CGSize]) -> [CGRect]? {
        let desired = frames(in: frame, settings: settings, count: minimums.count)
        guard desired.count == minimums.count, !desired.isEmpty,
              minimums.allSatisfy({ $0.width.isFinite && $0.height.isFinite && $0.width >= 0 && $0.height >= 0 }) else { return nil }
        if zip(desired, minimums).allSatisfy({ $0.width >= $1.width && $0.height >= $1.height }) { return desired }

        func fitAxis(_ ranges: [(lower: CGFloat, upper: CGFloat, minimum: CGFloat)]) -> [(CGFloat, CGFloat)]? {
            let edges = ranges.flatMap { [$0.lower, $0.upper] }.sorted().reduce(into: [CGFloat]()) { values, edge in
                if let last = values.last, abs(last - edge) < 0.001 { return }
                values.append(edge)
            }
            guard edges.count > 1 else { return nil }
            let tolerance: CGFloat = 0.001
            let lowers = ranges.map(\.lower), uppers = ranges.map(\.upper)
            let fixed = (0..<edges.count - 1).map { index -> CGFloat in
                let width = edges[index + 1] - edges[index]
                let isGutter = width <= settings.validated.gap + tolerance &&
                    uppers.contains(where: { abs($0 - edges[index]) < tolerance }) &&
                    lowers.contains(where: { abs($0 - edges[index + 1]) < tolerance })
                return isGutter ? width : 0
            }
            var freeCounts = [0], fixedSums: [CGFloat] = [0], desiredCuts: [CGFloat] = [0]
            for index in fixed.indices {
                let free = fixed[index] == 0
                freeCounts.append(freeCounts[index] + (free ? 1 : 0))
                fixedSums.append(fixedSums[index] + fixed[index])
                if free { desiredCuts.append(desiredCuts.last! + edges[index + 1] - edges[index]) }
            }
            let count = freeCounts.last!
            guard count > 0 else { return nil }
            let room = edges.last! - edges[0] - fixedSums.last!
            struct Constraint { let from: Int; let to: Int; let minimum: CGFloat }
            var constraints = (0..<count).map { Constraint(from: $0, to: $0 + 1, minimum: 0.001) }
            var indices: [(Int, Int)] = []
            for range in ranges {
                guard let lower = edges.firstIndex(where: { abs($0 - range.lower) < tolerance }),
                      let upper = edges.firstIndex(where: { abs($0 - range.upper) < tolerance }) else { return nil }
                indices.append((lower, upper))
                constraints.append(Constraint(from: freeCounts[lower], to: freeCounts[upper],
                    minimum: max(0, range.minimum - fixedSums[upper] + fixedSums[lower])))
            }
            var latest = Array(repeating: CGFloat.infinity, count: count + 1)
            latest[count] = room
            for index in stride(from: count - 1, through: 0, by: -1) {
                latest[index] = constraints.filter { $0.from == index }.map { latest[$0.to] - $0.minimum }.min() ?? 0
            }
            guard latest[0] >= -tolerance else { return nil }
            var cuts: [CGFloat] = [0]
            for index in 1...count {
                let earliest = constraints.filter { $0.to == index }.map { cuts[$0.from] + $0.minimum }.max() ?? 0
                guard earliest <= latest[index] + tolerance else { return nil }
                cuts.append(index == count ? room : min(latest[index], max(earliest, desiredCuts[index])))
            }
            return indices.map { lower, upper in
                (edges[0] + cuts[freeCounts[lower]] + fixedSums[lower], edges[0] + cuts[freeCounts[upper]] + fixedSums[upper])
            }
        }
        guard let horizontal = fitAxis(zip(desired, minimums).map { ($0.minX, $0.maxX, $1.width) }),
              let vertical = fitAxis(zip(desired, minimums).map { ($0.minY, $0.maxY, $1.height) }) else { return nil }
        return desired.indices.map { index in
            CGRect(x: horizontal[index].0, y: vertical[index].0,
                   width: horizontal[index].1 - horizontal[index].0, height: vertical[index].1 - vertical[index].0)
        }
    }
}

// Runtime identities stay in memory. No window titles, documents, or references
// are persisted with a screen's layout preferences.
struct TilingAssignment: Equatable {
    private(set) var stacks: [[WindowReference]] = []
    private(set) var floating: [WindowReference] = []
    private var previousCapacity: Int?
    var visible: [WindowReference] { stacks.compactMap(\.first) }
    var windows: [WindowReference] { stacks.flatMap { $0 } + floating }
    func tile(for reference: WindowReference) -> Int? { stacks.firstIndex { $0.contains(reference) } }

    init() {}
    init(stacks: [[WindowReference]]) {
        var seen: Set<WindowReference> = []
        let unique = stacks.map { $0.filter { seen.insert($0).inserted } }.filter { !$0.isEmpty }
        self.stacks = Array(unique.prefix(5))
        if unique.count > 5 { self.stacks[4].append(contentsOf: unique.dropFirst(5).flatMap { $0 }) }
    }
    mutating func restore(stacks: [[WindowReference]]) { self = Self(stacks: stacks) }

    mutating func remove(_ reference: WindowReference) {
        stacks = stacks.map { $0.filter { $0 != reference } }.filter { !$0.isEmpty }
        floating.removeAll { $0 == reference }
    }

    mutating func reconcile(_ references: [WindowReference], capacity: Int, active: WindowReference?, stackOverflow: Bool) {
        let capacity = min(5, max(1, capacity))
        let previous = Set(windows)
        var seen: Set<WindowReference> = []
        let references = references.filter { seen.insert($0).inserted }
        let available = Set(references)
        let mayUnstack = capacity > (previousCapacity ?? capacity) || !previous.isSubset(of: available)
        previousCapacity = capacity
        stacks = stacks.map { $0.filter(available.contains) }.filter { !$0.isEmpty }
        floating = floating.filter(available.contains)
        let overflow = stacks.dropFirst(capacity).flatMap { $0 }
        stacks = Array(stacks.prefix(capacity))
        if !overflow.isEmpty {
            if stackOverflow { stacks[capacity - 1].append(contentsOf: overflow) }
            else { floating.append(contentsOf: overflow) }
            if let active, overflow.contains(active), stackOverflow { activate(active) }
        }
        let known = Set(windows)
        var waiting = floating + references.filter { !known.contains($0) }
        floating = []
        while stacks.count < capacity {
            if !waiting.isEmpty { stacks.append([waiting.removeFirst()]); continue }
            guard mayUnstack, let source = stacks.indices.first(where: { stacks[$0].count > 1 }) else { break }
            let promoted = stacks[source].removeLast()
            stacks.append([promoted])
        }
        if stackOverflow {
            for reference in waiting {
                let target = active.flatMap { tile(for: $0) } ?? max(0, stacks.count - 1)
                if stacks.isEmpty { stacks.append([reference]) }
                else { stacks[target].insert(reference, at: 0) }
            }
        } else { floating = waiting }
    }

    @discardableResult mutating func swap(_ reference: WindowReference, withTile target: Int) -> Bool {
        guard let source = tile(for: reference), stacks.indices.contains(target), source != target,
              let showing = stacks[target].first, let offset = stacks[source].firstIndex(of: reference) else { return false }
        stacks[source][offset] = showing
        stacks[target][0] = reference
        return true
    }

    @discardableResult mutating func cycle(tile: Int, forward: Bool = true) -> WindowReference? {
        guard stacks.indices.contains(tile), !stacks[tile].isEmpty else { return nil }
        if stacks[tile].count > 1 {
            if forward {
                let previous = stacks[tile].removeFirst()
                stacks[tile].append(previous)
            } else {
                let previous = stacks[tile].removeLast()
                stacks[tile].insert(previous, at: 0)
            }
        }
        return stacks[tile].first
    }

    @discardableResult mutating func activate(_ reference: WindowReference) -> Bool {
        guard let tile = tile(for: reference), let index = stacks[tile].firstIndex(of: reference) else { return false }
        stacks[tile].remove(at: index)
        stacks[tile].insert(reference, at: 0)
        return true
    }

    @discardableResult mutating func stack(_ reference: WindowReference, inTile target: Int) -> Bool {
        guard stacks.indices.contains(target), let source = tile(for: reference), source != target,
              let index = stacks[source].firstIndex(of: reference) else { return false }
        stacks[source].remove(at: index)
        stacks[target].insert(reference, at: 0)
        stacks = stacks.filter { !$0.isEmpty }
        return true
    }

    @discardableResult mutating func promoteToMain(_ reference: WindowReference) -> Bool { swap(reference, withTile: 0) }
}
