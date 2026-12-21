// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

nonisolated public enum BrailleStatusPosition: String, Codable, CaseIterable, Sendable {
    case none, left, right
}

/// The same regions drive output and routing, so reserving cells never shifts a routing key onto other text.
nonisolated package struct BrailleCellLayout: Equatable, Sendable {
    package let count: Int
    package let statusPosition: BrailleStatusPosition
    package let statusWidth: Int
    package let contextWidth: Int
    package let contentWidth: Int
    package var contentOffset: Int { statusPosition == .left ? statusWidth : 0 }

    package init(count: Int, status: BrailleStatusPosition, context: Int) {
        self.count = max(1, count)
        statusPosition = status
        statusWidth = count >= 10 && status != .none ? 2 : 0
        contextWidth = max(0, min(context, self.count - statusWidth - 8))
        contentWidth = self.count - statusWidth - contextWidth
    }
    package func contentCell(at physicalCell: Int) -> Int? {
        let cell = physicalCell - contentOffset
        return (0..<contentWidth).contains(cell) ? cell : nil
    }
    package func frame(content: [UInt8], context: [UInt8], status: [UInt8]) -> [UInt8] {
        func fitted(_ cells: [UInt8], _ width: Int) -> [UInt8] {
            Array(cells.prefix(width)) + Array(repeating: 0, count: max(0, width - cells.count))
        }
        let main = fitted(content, contentWidth) + fitted(context, contextWidth)
        let indicators = fitted(status, statusWidth)
        return statusPosition == .left ? indicators + main : main + indicators
    }
}
