import Foundation

/// UTF-16 offsets of the first character in each logical line, matching TextKit.
final class LineIndex {
    private(set) var starts = [0]
    private(set) var length = 0
    var count: Int { starts.count }

    func reset(_ text: String) {
        starts = [0]
        length = 0
        var copy = text
        copy.withUTF8 { bytes in
            var offset = 0
            for byte in bytes {
                if byte & 0xc0 != 0x80 { offset += byte >= 0xf0 ? 2 : 1 }
                if byte == 10 { starts.append(offset) }
            }
            length = offset
        }
    }

    func position(_ offset: Int) -> (line: Int, column: Int) {
        let location = min(length, max(0, offset))
        var lo = 1
        var hi = starts.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if starts[mid] <= location { lo = mid + 1 } else { hi = mid }
        }
        return (lo, location - starts[lo - 1] + 1)
    }

    func update(_ text: NSString, range: NSRange, delta: Int) {
        guard range.location != NSNotFound, NSMaxRange(range) <= text.length,
            text.length == length + delta, range.length >= delta
        else {
            reset(text as String)
            return
        }
        let start = position(range.location).line
        let end = position(NSMaxRange(range) - delta).line
        var inserted = [Int]()
        if range.length == 1 {
            if text.character(at: range.location) == 10 { inserted.append(range.location + 1) }
        } else if range.length > 1 {
            var offset = range.location
            for u in text.substring(with: range).utf16 {
                offset += 1
                if u == 10 { inserted.append(offset) }
            }
        }
        if delta != 0 {
            for i in end..<starts.count { starts[i] += delta }
        }
        if start != end || !inserted.isEmpty { starts.replaceSubrange(start..<end, with: inserted) }
        length = text.length
    }
}
