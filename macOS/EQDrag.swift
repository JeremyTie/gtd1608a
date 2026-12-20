import Foundation

enum GraphMode: String, CaseIterable {
    case select = "Select", drag = "Drag"
}

// Pure step math for keyboard, scroll and fine-drag edits. Kept free of UI types so
// OfflineTests can check it without a window.
enum EQStep {
    enum Size { case fine, normal, coarse }
    static func size(option: Bool, shift: Bool) -> Size { option ? .fine : (shift ? .coarse : .normal) }
    /// Raw EQ gain is 400...800 in 0.1 dB units, 600 = 0 dB.
    static let gainRange = 400...800
    /// Keyboard and scroll boosts stop here (+6 dB). Typing and dragging can still go higher.
    static let keyboardCeiling = 660
    /// Shift-drag moves the gain this much slower than a normal drag.
    static let fineDragScale = 0.2

    static func gain(_ current: Int, up: Bool, size: Size, ceiling: Int = keyboardCeiling) -> Int {
        let step = size == .normal ? 1 : (size == .fine ? 5 : 20)
        let raw = current + (up ? step : -step)
        // A value already above the ceiling is never raised further, but can always be cut.
        let upper = up ? max(ceiling, current) : gainRange.upperBound
        return min(max(raw, gainRange.lowerBound), upper)
    }

    /// `table` lists Q from narrowest (code 4) to widest (code 295). Returns the new bandwidth
    /// code. Always moves at least one entry in the requested direction unless at an end.
    static func qCode(_ current: Int, table: [Double], narrower: Bool, size: Size) -> Int {
        guard !table.isEmpty else { return current }
        let index = min(max(current - 4, 0), table.count - 1)
        let factor = size == .fine ? 1.02 : (size == .normal ? 1.12 : 1.5)
        let target = narrower ? table[index] * factor : table[index] / factor
        var best = nearestIndex(target, table: table)
        best = narrower ? min(best, index - 1) : max(best, index + 1)
        return min(max(best, 0), table.count - 1) + 4
    }

    static func nearestIndex(_ q: Double, table: [Double]) -> Int {
        guard q > 0, q.isFinite else { return 0 }
        var best = 0
        var distance = Double.infinity
        for i in table.indices {
            let d = abs(log(table[i]) - log(q))
            if d < distance { distance = d; best = i }
        }
        return best
    }

    /// Bandwidth code (4...295) whose Q is closest to `q`, compared on a log scale.
    static func nearestQCode(_ q: Double, table: [Double]) -> Int { nearestIndex(q, table: table) + 4 }
}

struct EQDrag {
    let id = UUID()
    let band: Int
    let mode: GraphMode
    let origin: Int
    private var moved = false
    private var anchorValue = 0
    private var anchorDY: CGFloat = 0
    private var lastValue = 0
    private var lastFine = false

    static func hit(points: [CGPoint], start: CGPoint, selected: Int) -> Int? {
        func distance(_ i: Int) -> CGFloat {
            hypot(points[i].x - start.x, points[i].y - start.y)
        }
        guard let closest = points.indices.min(by: { distance($0) < distance($1) }),
              distance(closest) <= 12 else { return nil }
        // Prefer the selected band when two centers coincide.
        return points.indices.contains(selected) && distance(selected) == distance(closest) ? selected : closest
    }

    init?(points: [CGPoint], start: CGPoint, selected: Int, mode: GraphMode, gain: (Int) -> Int) {
        guard let hit = Self.hit(points: points, start: start, selected: selected) else { return nil }
        band = hit
        self.mode = mode
        origin = gain(band)
        anchorValue = origin
        lastValue = origin
    }

    /// `fine` slows the drag down. Changing it mid-drag re-anchors at the current value,
    /// so pressing or releasing Shift never makes the dot jump.
    mutating func target(dy: CGFloat, height: CGFloat, span: Double, fine: Bool = false) -> Int? {
        guard mode != .select, height > 0, dy.isFinite else { return nil }
        if fine != lastFine { anchorValue = lastValue; anchorDY = dy; lastFine = fine }
        let scale = fine ? EQStep.fineDragScale : 1.0
        let delta = Double(dy - anchorDY) * span * 10 / Double(height) * scale
        let value = Int(max(400, min(800, Double(anchorValue) - delta.rounded())))
        if !moved && (abs(dy) <= 2 || value == origin) { return nil }
        moved = true
        lastValue = value
        return value
    }
}

// Prefer the closest clear placement. In a dense plot, hide as few dots as possible.
func eqLabelBox(plot: CGRect, dot: CGPoint, centers: [CGPoint], width: CGFloat) -> CGRect {
    let width = min(width,plot.width)
    let x = max(plot.minX,min(dot.x-width/2,plot.maxX-width))
    var best = CGRect(x:x,y:plot.minY,width:width,height:24)
    var fewest = Int.max
    for gap in stride(from:CGFloat(14), through:plot.height, by:6) {
        for y in [dot.y-gap-24, dot.y+gap] {
            let box = CGRect(x:x,y:y,width:width,height:24)
            guard box.minY >= plot.minY, box.maxY <= plot.maxY else { continue }
            let padded = box.insetBy(dx:-8,dy:-8)
            let count = centers.reduce(0) { $0 + (padded.contains($1) ? 1 : 0) }
            if count == 0 { return box }
            if count < fewest { best=box; fewest=count }
        }
    }
    return best
}
