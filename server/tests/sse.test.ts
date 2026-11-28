import { describe, expect, it } from "vitest";
import { readSSE } from "../src/providers/sse.js";

describe("SSE parser", () => {
  it("handles CRLF, split chunks, multiline data and comments", async () => {
    const encoder = new TextEncoder();
    const stream = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(encoder.encode(": comment\r\nevent: delta\r\nda"));
        controller.enqueue(encoder.encode("ta: {\"text\":\"你\"}\r\n\r\nevent: delta\r\ndata: {\"text\":\"好"));
        controller.enqueue(encoder.encode("\"}\r\n\r\n"));
        controller.close();
      },
    });

    const messages = [];
    for await (const message of readSSE(stream)) messages.push(message);
    expect(messages).toEqual([
      { event: "delta", data: "{\"text\":\"你\"}" },
      { event: "delta", data: "{\"text\":\"好\"}" },
    ]);
  });
});
