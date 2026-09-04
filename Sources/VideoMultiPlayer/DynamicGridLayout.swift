import Foundation

// MARK: - Dynamic Grid Layout Engine
//
// Chooses a slot arrangement (normalized rects) that best fits the aspect
// ratios of the currently visible videos, minimizing letterboxed black space.
// For example: two portrait videos + one landscape video yields a
// full-width row for the landscape video beside/below the portrait columns.

enum DynamicGridArranger {

    /// Returns one normalized rect (in 0...1 space) per lane, in lane order.
    static func arrange(aspects: [CGFloat], containerAspect: CGFloat, focused: Int?) -> [CGRect] {
        let n = aspects.count
        guard n > 0, containerAspect > 0 else { return [] }

        if let f = focused, n > 1, (0..<n).contains(f) {
            // Focused lane keeps its own aspect: width = aspect / containerAspect
            let fraction = min(max(aspects[f] / containerAspect, 0.45), 0.72)
            let focusedRect = CGRect(x: 0, y: 0, width: fraction, height: 1)
            let restRegion = CGRect(x: fraction, y: 0, width: 1 - fraction, height: 1)
            let restAspects = aspects.enumerated().filter { $0.offset != f }.map(\.element)
            let restRects = bestFit(aspects: restAspects, in: restRegion, containerAspect: containerAspect)
            var rects = [CGRect](repeating: restRegion, count: n)
            rects[f] = focusedRect
            var i = 0
            for lane in 0..<n where lane != f {
                rects[lane] = restRects[i]
                i += 1
            }
            return rects
        }

        return bestFit(aspects: aspects, in: CGRect(x: 0, y: 0, width: 1, height: 1),
                       containerAspect: containerAspect)
    }

    /// Tries every template × every lane→slot assignment and keeps the
    /// arrangement that maximizes covered area (least letterboxing).
    private static func bestFit(aspects: [CGFloat], in region: CGRect,
                                containerAspect: CGFloat) -> [CGRect] {
        let n = aspects.count
        guard n > 0 else { return [] }
        let regionAspect = region.width * containerAspect / region.height

        var bestScore = -Double.infinity
        var bestRects = [CGRect](repeating: region, count: n)

        for template in templates(count: n) {
            let slotAspects = template.map { $0.width * regionAspect / $0.height }
            for perm in permutations(Array(0..<n)) {
                var score = 0.0
                for (slot, lane) in perm.enumerated() {
                    let a = max(aspects[lane], 0.1)
                    let s = max(slotAspects[slot], 0.1)
                    let coverage = min(1, min(s / a, a / s))
                    score += Double(template[slot].width * template[slot].height * coverage)
                }
                if score > bestScore {
                    bestScore = score
                    for (slot, lane) in perm.enumerated() {
                        let r = template[slot]
                        bestRects[lane] = CGRect(
                            x: region.minX + r.minX * region.width,
                            y: region.minY + r.minY * region.height,
                            width: r.width * region.width,
                            height: r.height * region.height
                        )
                    }
                }
            }
        }
        return bestRects
    }

    /// Candidate arrangements for a given number of visible videos.
    private static func templates(count: Int) -> [[CGRect]] {
        let half = CGFloat(0.5), third = CGFloat(1.0 / 3.0), twoThirds = CGFloat(2.0 / 3.0)
        switch count {
        case 1:
            return [[CGRect(x: 0, y: 0, width: 1, height: 1)]]
        case 2:
            return [
                [rect(0, 0, 1, half), rect(0, half, 1, half)],          // stacked rows
                [rect(0, 0, half, 1), rect(half, 0, half, 1)],          // side by side
            ]
        case 3:
            return [
                [rect(0, 0, 1, half), rect(0, half, half, half), rect(half, half, half, half)],  // full top + 2
                [rect(0, 0, half, half), rect(half, 0, half, half), rect(0, half, 1, half)],     // 2 + full bottom
                [rect(0, 0, third, 1), rect(third, 0, third, 1), rect(twoThirds, 0, third, 1)],  // 3 columns (portraits)
                [rect(0, 0, 1, third), rect(0, third, 1, third), rect(0, twoThirds, 1, third)],  // 3 rows (wide)
            ]
        case 4:
            return [
                [rect(0, 0, half, half), rect(half, 0, half, half),
                 rect(0, half, half, half), rect(half, half, half, half)],                        // 2×2
                [rect(0, 0, 1, half), rect(0, half, third, half),
                 rect(third, half, third, half), rect(twoThirds, half, third, half)],             // full top + 3
                [rect(0, 0, third, half), rect(third, 0, third, half),
                 rect(twoThirds, 0, third, half), rect(0, half, 1, half)],                        // 3 + full bottom
                [rect(0, 0, half, 1), rect(half, 0, half, third),
                 rect(half, third, half, third), rect(half, twoThirds, half, third)],             // tall column + 3
                [rect(0, 0, half, third), rect(0, third, half, third),
                 rect(0, twoThirds, half, third), rect(half, 0, half, 1)],                        // 3 + tall column
            ]
        default:
            // Fall back to even columns for anything larger
            let w = 1.0 / CGFloat(count)
            return [(0..<count).map { rect(CGFloat($0) * w, 0, w, 1) }]
        }
    }

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }

    private static func permutations(_ items: [Int]) -> [[Int]] {
        guard items.count > 1 else { return [items] }
        var result: [[Int]] = []
        for i in items.indices {
            var rest = items
            rest.remove(at: i)
            for p in permutations(rest) {
                result.append([items[i]] + p)
            }
        }
        return result
    }
}
