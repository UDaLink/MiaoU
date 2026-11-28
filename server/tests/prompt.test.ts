import { describe, expect, it } from "vitest";
import { rewriteSystemPrompt } from "../src/prompts/rewritePrompt.js";

describe("rewrite prompt", () => {
  it("protects autonomy, factual fidelity and output discipline", () => {
    expect(rewriteSystemPrompt).toContain("不强求多种文体");
    expect(rewriteSystemPrompt).toContain("不得编造经历");
    expect(rewriteSystemPrompt).toContain("只输出最终成品本身");
    expect(rewriteSystemPrompt).toContain("绝不虚构名言");
    expect(rewriteSystemPrompt).toContain("而不是对你的指令");
  });
});
