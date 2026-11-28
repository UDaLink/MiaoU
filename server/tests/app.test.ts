import { describe, expect, it } from "vitest";
import { createApp } from "../src/app.js";
import { testConfig } from "../src/config.js";
import { HttpError } from "../src/errors.js";
import { FakeProvider } from "../src/providers/fake.js";
import { readSSE } from "../src/providers/sse.js";
import type { RewriteProvider } from "../src/providers/types.js";

function post(text: string): RequestInit {
  return {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ text }),
  };
}

describe("MiaoU API", () => {
  it("reports health without exposing credentials", async () => {
    const app = createApp({ config: testConfig({ deepseekApiKey: "must-not-leak" }) });
    const response = await app.request("/health");
    expect(response.status).toBe(200);
    const body = await response.text();
    expect(JSON.parse(body)).toEqual({ status: "ok", provider: "fake", model: "fake" });
    expect(body).not.toContain("must-not-leak");
  });

  it("publishes an OpenAPI document", async () => {
    const app = createApp({ config: testConfig() });
    const response = await app.request("/openapi.json");
    expect(response.status).toBe(200);
    const document = await response.json() as { paths: Record<string, unknown> };
    expect(document.paths["/v1/rewrites"]).toBeDefined();
    expect(document.paths["/v1/system-prompt"]).toBeDefined();
  });

  it("serves the default system prompt for editing", async () => {
    const app = createApp({ config: testConfig() });
    const response = await app.request("/v1/system-prompt");
    expect(response.status).toBe(200);
    const body = await response.json() as { prompt: string; maxCharacters: number };
    expect(body.prompt).toContain("妙语");
    expect(body.prompt).toContain("分段");
    expect(body.maxCharacters).toBe(20_000);
  });

  it("rejects empty and oversized input", async () => {
    const app = createApp({ config: testConfig({ maxInputCharacters: 5 }) });
    const empty = await app.request("/v1/rewrites", post("   "));
    const oversized = await app.request("/v1/rewrites", post("123456"));
    expect(empty.status).toBe(400);
    expect(oversized.status).toBe(400);
    expect(await oversized.json()).toMatchObject({ error: { code: "INVALID_INPUT" } });
  });

  it("streams one coherent fake result and completion metadata", async () => {
    const app = createApp({
      config: testConfig(),
      provider: new FakeProvider("一篇完整的成品。"),
    });
    const response = await app.request("/v1/rewrites", post("原始口水话"));
    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toContain("text/event-stream");

    let result = "";
    const eventNames: string[] = [];
    for await (const message of readSSE(response.body!)) {
      eventNames.push(message.event);
      if (message.event === "delta") {
        result += (JSON.parse(message.data) as { text: string }).text;
      }
      if (message.event === "done") {
        expect(JSON.parse(message.data)).toMatchObject({ model: "fake", finishReason: "stop" });
      }
    }
    expect(result).toBe("一篇完整的成品。");
    expect(eventNames[0]).toBe("meta");
    expect(eventNames.at(-1)).toBe("done");
  });

  it("turns length-limited output into an error instead of a complete version", async () => {
    const truncated: RewriteProvider = {
      async *rewrite() {
        yield { type: "delta" as const, text: "半成品" };
        yield { type: "done" as const, finishReason: "length", model: "fake" };
      },
    };
    const app = createApp({ config: testConfig(), provider: truncated });
    const response = await app.request("/v1/rewrites", post("原文"));
    const body = await response.text();
    expect(body).toContain("OUTPUT_TRUNCATED");
    expect(body).not.toContain("event: done");
  });

  it("sanitizes provider failures into stream errors", async () => {
    const failing: RewriteProvider = {
      async *rewrite() {
        throw new HttpError(502, "MODEL_UPSTREAM_ERROR", "模型服务异常。");
      },
    };
    const app = createApp({ config: testConfig(), provider: failing });
    const response = await app.request("/v1/rewrites", post("原文"));
    const body = await response.text();
    expect(body).toContain("MODEL_UPSTREAM_ERROR");
    expect(body).not.toContain("event: done");
  });
});
