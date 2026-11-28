import XCTest
@testable import MiaoUApp

final class SSEEventAccumulatorTests: XCTestCase {
    func testStandardBlankSeparatedEvents() {
        var parser = SSEEventAccumulator()
        XCTAssertNil(parser.ingest("event: delta"))
        XCTAssertNil(parser.ingest("data: {\"text\":\"你\"}"))
        let event = parser.ingest("")
        XCTAssertEqual(event?.name, "delta")
        XCTAssertEqual(event?.data, "{\"text\":\"你\"}")
    }

    func testMissingBlankLinesNeverConcatenateDifferentEvents() {
        var parser = SSEEventAccumulator()
        var events: [SSEEvent] = []
        for line in [
            "event: meta",
            "data: {\"requestId\":\"one\"}",
            "event: delta",
            "data: {\"text\":\"成品\"}",
            "event: done",
            "data: {\"model\":\"fake\",\"finishReason\":\"stop\"}"
        ] {
            if let event = parser.ingest(line) { events.append(event) }
        }
        if let last = parser.finish() { events.append(last) }

        XCTAssertEqual(events.map(\.name), ["meta", "delta", "done"])
        XCTAssertEqual(events[1].data, "{\"text\":\"成品\"}")
        XCTAssertEqual(events[2].data, "{\"model\":\"fake\",\"finishReason\":\"stop\"}")
    }

    func testMultilineDataAndComments() {
        var parser = SSEEventAccumulator()
        XCTAssertNil(parser.ingest(": keepalive"))
        XCTAssertNil(parser.ingest("data: first"))
        XCTAssertNil(parser.ingest("data: second"))
        XCTAssertEqual(parser.finish()?.data, "first\nsecond")
    }
}
