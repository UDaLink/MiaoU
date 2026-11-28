import type { RewriteProvider } from "./types.js";
import type { RewriteEvent, TokenUsage } from "./types.js";

export class FakeProvider implements RewriteProvider {
  constructor(private readonly output = "雾还没有散。\n\n早点摊的人认得我，一句“又这么早”，让清晨有了温度。") {}

  async *rewrite(
    text: string,
    systemPrompt: string | undefined,
    signal: AbortSignal,
  ): AsyncIterable<RewriteEvent> {
    void text;
    void systemPrompt;
    const chunks = this.output.match(/[\s\S]{1,7}/g) ?? [];
    for (const text of chunks) {
      if (signal.aborted) {
        throw new DOMException("The operation was aborted", "AbortError");
      }
      await new Promise((resolve) => setTimeout(resolve, 1));
      yield { type: "delta", text };
    }
    const usage: TokenUsage = { promptTokens: 10, completionTokens: this.output.length, totalTokens: 10 + this.output.length };
    yield { type: "done", finishReason: "stop", model: "fake", usage };
  }
}
