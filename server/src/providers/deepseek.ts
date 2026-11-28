import type { AppConfig } from "../config.js";
import { HttpError } from "../errors.js";
import { rewriteSystemPrompt } from "../prompts/rewritePrompt.js";
import { readSSE } from "./sse.js";
import type { RewriteEvent, RewriteProvider, TokenUsage } from "./types.js";

interface DeepSeekChunk {
  model?: string;
  choices?: Array<{
    delta?: { content?: string | null };
    finish_reason?: string | null;
  }>;
  usage?: {
    prompt_tokens?: number;
    completion_tokens?: number;
    total_tokens?: number;
  };
}

function usageFrom(chunk: DeepSeekChunk): TokenUsage | undefined {
  if (!chunk.usage) return undefined;
  return {
    ...(chunk.usage.prompt_tokens !== undefined ? { promptTokens: chunk.usage.prompt_tokens } : {}),
    ...(chunk.usage.completion_tokens !== undefined ? { completionTokens: chunk.usage.completion_tokens } : {}),
    ...(chunk.usage.total_tokens !== undefined ? { totalTokens: chunk.usage.total_tokens } : {}),
  };
}

export class DeepSeekProvider implements RewriteProvider {
  constructor(private readonly config: AppConfig) {}

  async *rewrite(
    text: string,
    systemPrompt: string | undefined,
    externalSignal: AbortSignal,
  ): AsyncIterable<RewriteEvent> {
    if (!this.config.deepseekApiKey) {
      throw new HttpError(500, "MODEL_NOT_CONFIGURED", "后端尚未配置模型服务。");
    }

    const timeoutSignal = AbortSignal.timeout(this.config.requestTimeoutMs);
    const signal = AbortSignal.any([externalSignal, timeoutSignal]);

    try {
      const response = await fetch(`${this.config.deepseekBaseURL}/chat/completions`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${this.config.deepseekApiKey}`,
          "Content-Type": "application/json",
          Accept: "text/event-stream",
        },
        body: JSON.stringify({
          model: this.config.deepseekModel,
          messages: [
            { role: "system", content: systemPrompt?.trim() || rewriteSystemPrompt },
            { role: "user", content: text },
          ],
          thinking: { type: "disabled" },
          temperature: this.config.temperature,
          max_tokens: this.config.maxTokens,
          stream: true,
          stream_options: { include_usage: true },
        }),
        signal,
      });

      if (!response.ok) {
        await response.body?.cancel();
        if (response.status === 401 || response.status === 403) {
          throw new HttpError(502, "MODEL_AUTHENTICATION_FAILED", "模型服务鉴权失败，请检查后端 API Key。");
        }
        if (response.status === 402) {
          throw new HttpError(502, "MODEL_BALANCE_INSUFFICIENT", "模型服务余额不足，请检查后端账户。");
        }
        if (response.status === 429) {
          throw new HttpError(429, "MODEL_RATE_LIMITED", "模型服务请求过于频繁，请稍后重试。");
        }
        throw new HttpError(502, "MODEL_UPSTREAM_ERROR", `模型服务返回异常（HTTP ${response.status}）。`);
      }

      if (!response.body) {
        throw new HttpError(502, "MODEL_EMPTY_RESPONSE", "模型服务没有返回内容。");
      }

      let finishReason: string | undefined;
      let model = this.config.deepseekModel;
      let usage: TokenUsage | undefined;
      let receivedDone = false;

      for await (const message of readSSE(response.body)) {
        if (message.data === "[DONE]") {
          receivedDone = true;
          break;
        }

        let chunk: DeepSeekChunk;
        try {
          chunk = JSON.parse(message.data) as DeepSeekChunk;
        } catch {
          throw new HttpError(502, "MODEL_INVALID_STREAM", "模型服务返回了无法解析的数据。");
        }

        if (chunk.model) model = chunk.model;
        usage = usageFrom(chunk) ?? usage;
        const choice = chunk.choices?.[0];
        const content = choice?.delta?.content;
        if (content) yield { type: "delta", text: content };
        if (choice?.finish_reason) finishReason = choice.finish_reason;
      }

      if (!receivedDone && !finishReason) {
        throw new HttpError(502, "MODEL_INCOMPLETE_STREAM", "模型连接在成品完成前中断，请重试。");
      }

      yield {
        type: "done",
        finishReason: finishReason ?? "stop",
        model,
        ...(usage ? { usage } : {}),
      };
    } catch (error) {
      if (externalSignal.aborted) {
        throw new DOMException("The operation was aborted", "AbortError");
      }
      if (timeoutSignal.aborted) {
        throw new HttpError(504, "MODEL_TIMEOUT", "模型生成超时，请稍后重试。");
      }
      if (error instanceof HttpError || (error instanceof DOMException && error.name === "AbortError")) {
        throw error;
      }
      throw new HttpError(502, "MODEL_CONNECTION_FAILED", "无法连接模型服务，请检查网络后重试。");
    }
  }
}
