import { randomUUID } from "node:crypto";
import { streamSSE } from "hono/streaming";
import { createRoute, type OpenAPIHono } from "@hono/zod-openapi";
import { z } from "zod";
import type { AppConfig } from "../config.js";
import { HttpError } from "../errors.js";
import type { RewriteProvider } from "../providers/types.js";

const errorSchema = z.object({
  error: z.object({ code: z.string(), message: z.string() }),
});

export const MAX_SYSTEM_PROMPT_CHARACTERS = 20_000;

function routeFor(maxInputCharacters: number) {
  return createRoute({
    method: "post",
    path: "/v1/rewrites",
    tags: ["Rewrites"],
    summary: "Rewrite an entire draft as one coherent piece",
    description: "Streams SSE events: meta, delta, and done. Errors after streaming begins use the error event.",
    request: {
      body: {
        required: true,
        content: {
          "application/json": {
            schema: z.object({
              text: z.string().min(1).max(maxInputCharacters).openapi({ example: "今天早上醒得很早，也不知道在等什么。" }),
              clientRequestId: z.string().uuid().optional(),
              systemPrompt: z.string().min(1).max(MAX_SYSTEM_PROMPT_CHARACTERS).optional(),
            }),
          },
        },
      },
    },
    responses: {
      200: { description: "Server-sent event stream (text/event-stream)" },
      400: { description: "Invalid input", content: { "application/json": { schema: errorSchema } } },
      500: { description: "Server error", content: { "application/json": { schema: errorSchema } } },
    },
  });
}

export function registerRewriteRoute(
  app: OpenAPIHono,
  config: AppConfig,
  provider: RewriteProvider,
): void {
  app.openapi(routeFor(config.maxInputCharacters), async (c) => {
    const { text, clientRequestId, systemPrompt } = c.req.valid("json");
    if (!text.trim()) {
      throw new HttpError(400, "EMPTY_INPUT", "先写下一些内容，再生成妙语。");
    }

    const requestId = clientRequestId ?? randomUUID();
    const abortController = new AbortController();
    const upstreamSignal = AbortSignal.any([c.req.raw.signal, abortController.signal]);

    return streamSSE(c, async (stream) => {
      stream.onAbort(() => abortController.abort());
      await stream.writeSSE({ event: "meta", data: JSON.stringify({ requestId }) });

      try {
        for await (const event of provider.rewrite(text, systemPrompt, upstreamSignal)) {
          if (upstreamSignal.aborted) break;

          if (event.type === "delta") {
            await stream.writeSSE({ event: "delta", data: JSON.stringify({ text: event.text }) });
            continue;
          }

          if (event.finishReason === "length") {
            await stream.writeSSE({
              event: "error",
              data: JSON.stringify({ code: "OUTPUT_TRUNCATED", message: "成品达到本次输出长度上限，未保存为完整版本。请缩短原文或调大输出限制后重试。" }),
            });
            return;
          }
          if (event.finishReason !== "stop") {
            await stream.writeSSE({
              event: "error",
              data: JSON.stringify({ code: "MODEL_STOPPED_EARLY", message: "模型未能完整生成成品，请重试。" }),
            });
            return;
          }

          await stream.writeSSE({
            event: "done",
            data: JSON.stringify({
              requestId,
              model: event.model,
              finishReason: event.finishReason,
              ...(event.usage ? { usage: event.usage } : {}),
            }),
          });
        }
      } catch (error) {
        if (upstreamSignal.aborted || (error instanceof DOMException && error.name === "AbortError")) return;
        const known = error instanceof HttpError;
        const code = known ? error.code : "INTERNAL_ERROR";
        const message = known ? error.message : "服务暂时不可用，请稍后重试。";
        console.error(`[${requestId}] generation failed: ${code}`);
        await stream.writeSSE({ event: "error", data: JSON.stringify({ code, message }) });
      }
    });
  });
}
