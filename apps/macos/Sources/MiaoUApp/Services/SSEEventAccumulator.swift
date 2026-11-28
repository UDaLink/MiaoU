import Foundation

struct SSEEvent {
    let name: String
    let data: String
}

/// Incremental SSE event accumulator. It also dispatches when a new `event:`
/// line arrives without a blank separator, because some URLSession line
/// sequences do not reliably surface blank lines to callers.
struct SSEEventAccumulator {
    private var eventName = "message"
    private var dataLines: [String] = []

    mutating func ingest(_ rawLine: String) -> SSEEvent? {
        let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
        if line.isEmpty { return dispatch() }
        if line.hasPrefix(":") { return nil }

        let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let field = String(parts[0])
        var value = parts.count > 1 ? String(parts[1]) : ""
        if value.hasPrefix(" ") { value.removeFirst() }

        if field == "event" {
            let previous = dispatch()
            eventName = value
            return previous
        }
        if field == "data" { dataLines.append(value) }
        return nil
    }

    mutating func finish() -> SSEEvent? {
        dispatch()
    }

    private mutating func dispatch() -> SSEEvent? {
        defer {
            eventName = "message"
            dataLines = []
        }
        guard !dataLines.isEmpty else { return nil }
        return SSEEvent(name: eventName, data: dataLines.joined(separator: "\n"))
    }
}
