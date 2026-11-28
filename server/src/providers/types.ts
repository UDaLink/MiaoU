export interface TokenUsage {
  promptTokens?: number;
  completionTokens?: number;
  totalTokens?: number;
}

export type RewriteEvent =
  | { type: "delta"; text: string }
  | {
      type: "done";
      finishReason: string;
      model: string;
      usage?: TokenUsage;
    };

export interface RewriteProvider {
  rewrite(
    text: string,
    systemPrompt: string | undefined,
    signal: AbortSignal,
  ): AsyncIterable<RewriteEvent>;
}
