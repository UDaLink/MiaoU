import { swaggerUI } from "@hono/swagger-ui";
import { createRoute, OpenAPIHono } from "@hono/zod-openapi";
import { z } from "zod";
import type { AppConfig } from "./config.js";
import { errorBody } from "./errors.js";
import { rewriteSystemPrompt } from "./prompts/rewritePrompt.js";
import { DeepSeekProvider } from "./providers/deepseek.js";
import { FakeProvider } from "./providers/fake.js";
import type { RewriteProvider } from "./providers/types.js";
import { MAX_SYSTEM_PROMPT_CHARACTERS, registerRewriteRoute } from "./routes/rewrites.js";

export interface AppOptions {
  config: AppConfig;
  provider?: RewriteProvider;
}

export function createApp(options: AppOptions): OpenAPIHono {
  const { config } = options;
  const provider = options.provider ?? (config.provider === "fake" ? new FakeProvider() : new DeepSeekProvider(config));

  const app = new OpenAPIHono({
    defaultHook: (result, c) => {
      if (!result.success) {
        const first = result.error.issues[0];
        return c.json({
          error: {
            code: "INVALID_INPUT",
            message: first?.path.includes("systemPrompt") && first.code === "too_big"
              ? `系统提示词不能超过 ${MAX_SYSTEM_PROMPT_CHARACTERS} 个字符。`
              : first?.path.includes("text") && first.code === "too_big"
                ? `记录内容不能超过 ${config.maxInputCharacters} 个字符。`
                : "请求内容无效，请检查后重试。",
          },
        }, 400);
      }
    },
  });

  const healthRoute = createRoute({
    method: "get",
    path: "/health",
    tags: ["System"],
    summary: "Check the local rewrite service",
    responses: {
      200: {
        description: "Service health; never includes credentials",
        content: {
          "application/json": {
            schema: z.object({ status: z.literal("ok"), provider: z.string(), model: z.string() }),
          },
        },
      },
    },
  });

  app.openapi(healthRoute, async (c) => c.json({
    status: "ok" as const,
    provider: config.provider,
    model: config.provider === "fake" ? "fake" : config.deepseekModel,
  }));

  const promptRoute = createRoute({
    method: "get",
    path: "/v1/system-prompt",
    tags: ["Rewrites"],
    summary: "Read the default system prompt",
    description: "Clients show this text to the user and may send an edited version back with each rewrite request.",
    responses: {
      200: {
        description: "Default prompt and its limit",
        content: {
          "application/json": {
            schema: z.object({ prompt: z.string(), maxCharacters: z.number() }),
          },
        },
      },
    },
  });

  app.openapi(promptRoute, async (c) => c.json({
    prompt: rewriteSystemPrompt,
    maxCharacters: MAX_SYSTEM_PROMPT_CHARACTERS,
  }));

  registerRewriteRoute(app, config, provider);

  app.doc("/openapi.json", {
    openapi: "3.1.0",
    info: {
      title: "MiaoU Rewrite API",
      version: "1.0.0",
      description: "Stateless streaming rewrite service for MiaoU clients. Source text is not persisted or logged.",
    },
    servers: [{ url: `http://${config.host}:${config.port}`, description: "Local development" }],
  });
  app.get("/docs", swaggerUI({ url: "/openapi.json" }));

  app.onError((error, c) => {
    const body = errorBody(error);
    const status = "status" in error && typeof error.status === "number" ? error.status : 500;
    console.error(`Request failed: ${body.error.code}`);
    return c.json(body, status as 400 | 500);
  });
  app.notFound((c) => c.json({ error: { code: "NOT_FOUND", message: "接口不存在。" } }, 404));

  return app;
}
