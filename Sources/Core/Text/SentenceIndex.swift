// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// UTF-16 sentence partitions. Whitespace belongs to a neighbour, so reading forward or backward
/// never skips it. Native readers validate their text before reuse; web indexes belong to a snapshot.
package struct SentenceIndex {
    package let boundaries: [Int]

    package init(_ paragraph: NSString, base: Int) {
        var values = [base]
        var first = true
        paragraph.enumerateSubstrings(in: NSRange(location: 0, length: paragraph.length), options: [.bySentences, .substringNotRequired]) { _, range, _, _ in
            if first { first = false; return }
            let next = base + range.location
            if next > values.last!, next < base + paragraph.length { values.append(next) }
        }
        if paragraph.length > 0 { values.append(base + paragraph.length) }
        boundaries = values
    }

    package func range(at offset: Int) -> (Int, Int) {
        guard boundaries.count > 1 else { return (boundaries[0], boundaries[0]) }
        let target = min(max(boundaries[0], offset), boundaries.last! - 1)
        var lo = 0, hi = boundaries.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if boundaries[mid] <= target { lo = mid } else { hi = mid }
        }
        return (boundaries[lo], boundaries[lo + 1])
    }
}
