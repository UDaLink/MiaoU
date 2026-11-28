import { afterEach, describe, expect, it, vi } from "vitest";
import { testConfig } from "../src/config.js";
import { DeepSeekProvider } from "../src/providers/deepseek.js";

afterEach(() => vi.unstubAllGlobals());

describe("DeepSeekProvider", () => {
  it("uses non-thinking streaming and parses text, model and usage", async () => {
    const chunks = [
      { model: "deepseek-flash", choices: [{ delta: { content: "清晨" }, finish_reason: null }] },
      { model: "deepseek-flash", choices: [{ delta: { content: "有雾。" }, finish_reason: null }] },
      { model: "deepseek-flash", choices: [{ delta: {}, finish_reason: "stop" }] },
      { model: "deepseek-flash", choices: [], usage: { prompt_tokens: 20, completion_tokens: 3, total_tokens: 23 } },
    ];
    const body = chunks.map((chunk) => `data: ${JSON.stringify(chunk)}\n\n`).join("") + "data: [DONE]\n\n";
    const fetchMock = vi.fn().mockResolvedValue(new Response(body, { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    const provider = new DeepSeekProvider(testConfig({ provider: "deepseek", deepseekApiKey: "test-key" }));
    const events = [];
    for await (const event of provider.rewrite("原文", undefined, new AbortController().signal)) events.push(event);

    expect(events).toEqual([
      { type: "delta", text: "清晨" },
      { type: "delta", text: "有雾。" },
      { type: "done", finishReason: "stop", model: "deepseek-flash", usage: { promptTokens: 20, completionTokens: 3, totalTokens: 23 } },
    ]);
    const request = fetchMock.mock.calls[0]?.[1] as RequestInit;
    const payload = JSON.parse(request.body as string) as Record<string, unknown>;
    expect(payload).toMatchObject({ model: "deepseek-flash", stream: true, thinking: { type: "disabled" } });
  });

  it("does not expose the API key in authentication errors", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response("secret upstream detail", { status: 401 })));
    const provider = new DeepSeekProvider(testConfig({ provider: "deepseek", deepseekApiKey: "private-key" }));
    const iterator = provider.rewrite("原文", undefined, new AbortController().signal);
    try {
      await iterator.next();
      throw new Error("Expected authentication to fail");
    } catch (error) {
      expect(error).toMatchObject({ code: "MODEL_AUTHENTICATION_FAILED" });
      expect(String(error)).not.toContain("private-key");
      expect(String(error)).not.toContain("secret upstream detail");
    }
  });

  it("sends the client's edited system prompt when one is supplied", async () => {
    const body = `data: ${JSON.stringify({ model: "deepseek-flash", choices: [{ delta: { content: "好" }, finish_reason: "stop" }] })}\n\ndata: [DONE]\n\n`;
    const fetchMock = vi.fn().mockResolvedValue(new Response(body, { status: 200 }));
    vi.stubGlobal("fetch", fetchMock);

    const provider = new DeepSeekProvider(testConfig({ provider: "deepseek", deepseekApiKey: "test-key" }));
    for await (const _ of provider.rewrite("原文", "这一篇专用的提示词", new AbortController().signal)) {
      // consume the stream
    }

    const request = fetchMock.mock.calls[0]?.[1] as RequestInit;
    const payload = JSON.parse(request.body as string) as { messages: Array<{ role: string; content: string }> };
    expect(payload.messages[0]).toEqual({ role: "system", content: "这一篇专用的提示词" });
  });
});
