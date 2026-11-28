import { resolve } from "node:path";
import dotenv from "dotenv";

dotenv.config({ path: resolve(process.cwd(), ".env"), quiet: true });

export type ProviderKind = "deepseek" | "fake";

export interface AppConfig {
  host: string;
  port: number;
  provider: ProviderKind;
  deepseekApiKey?: string;
  deepseekBaseURL: string;
  deepseekModel: string;
  temperature: number;
  maxTokens: number;
  requestTimeoutMs: number;
  maxInputCharacters: number;
}

function numberFromEnv(name: string, fallback: number): number {
  const raw = process.env[name];
  if (raw === undefined || raw === "") return fallback;
  const value = Number(raw);
  if (!Number.isFinite(value)) {
    throw new Error(`${name} must be a finite number`);
  }
  return value;
}

export function loadConfig(): AppConfig {
  const providerValue = process.env.MODEL_PROVIDER ?? "deepseek";
  if (providerValue !== "deepseek" && providerValue !== "fake") {
    throw new Error("MODEL_PROVIDER must be deepseek or fake");
  }

  const deepseekApiKey = process.env.DEEPSEEK_API_KEY?.trim();
  if (providerValue === "deepseek" && !deepseekApiKey) {
    throw new Error("DEEPSEEK_API_KEY is required when MODEL_PROVIDER=deepseek");
  }

  return {
    host: process.env.HOST ?? "127.0.0.1",
    port: numberFromEnv("PORT", 8787),
    provider: providerValue,
    ...(deepseekApiKey ? { deepseekApiKey } : {}),
    deepseekBaseURL: (process.env.DEEPSEEK_BASE_URL ?? "https://api.deepseek.com").replace(/\/$/, ""),
    deepseekModel: process.env.DEEPSEEK_MODEL ?? "deepseek-flash",
    temperature: numberFromEnv("DEEPSEEK_TEMPERATURE", 1),
    maxTokens: numberFromEnv("DEEPSEEK_MAX_TOKENS", 8192),
    requestTimeoutMs: numberFromEnv("REQUEST_TIMEOUT_MS", 180_000),
    maxInputCharacters: numberFromEnv("MAX_INPUT_CHARACTERS", 30_000),
  };
}

export const testConfig = (overrides: Partial<AppConfig> = {}): AppConfig => ({
  host: "127.0.0.1",
  port: 8787,
  provider: "fake",
  deepseekBaseURL: "https://api.deepseek.com",
  deepseekModel: "deepseek-flash",
  temperature: 1,
  maxTokens: 8192,
  requestTimeoutMs: 180_000,
  maxInputCharacters: 30_000,
  ...overrides,
});
