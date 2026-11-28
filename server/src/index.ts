import { serve } from "@hono/node-server";
import { createApp } from "./app.js";
import { loadConfig } from "./config.js";

const config = loadConfig();
const app = createApp({ config });

const server = serve({
  fetch: app.fetch,
  hostname: config.host,
  port: config.port,
}, (info) => {
  console.log(`MiaoU server listening on http://${info.address}:${info.port}`);
  console.log(`Provider: ${config.provider}; model: ${config.provider === "fake" ? "fake" : config.deepseekModel}`);
});

function shutdown(): void {
  server.close(() => process.exit(0));
}

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

// When the Mac app starts this service as a child process it keeps our stdin
// pipe open. If the app quits or crashes, the pipe closes and we exit with it
// instead of leaving an orphaned server behind.
if (process.env.MIAOU_PARENT_GUARD === "1") {
  process.stdin.resume();
  process.stdin.on("end", shutdown);
  process.stdin.on("close", shutdown);
}
