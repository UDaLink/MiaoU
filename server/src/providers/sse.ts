export interface SSEMessage {
  event: string;
  data: string;
}

function parseLines(lines: string[]): SSEMessage | undefined {
  let event = "message";
  const data: string[] = [];

  for (const line of lines) {
    if (!line || line.startsWith(":")) continue;
    const colon = line.indexOf(":");
    const field = colon === -1 ? line : line.slice(0, colon);
    let value = colon === -1 ? "" : line.slice(colon + 1);
    if (value.startsWith(" ")) value = value.slice(1);
    if (field === "event") event = value;
    if (field === "data") data.push(value);
  }

  if (data.length === 0) return undefined;
  return { event, data: data.join("\n") };
}

export async function* readSSE(
  body: ReadableStream<Uint8Array>,
): AsyncGenerator<SSEMessage> {
  const reader = body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  let pendingLines: string[] = [];

  try {
    while (true) {
      const { done, value } = await reader.read();
      buffer += decoder.decode(value, { stream: !done });
      const lines = buffer.split("\n");
      buffer = lines.pop() ?? "";

      for (const rawLine of lines) {
        const line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
        if (line === "") {
          const message = parseLines(pendingLines);
          pendingLines = [];
          if (message) yield message;
        } else {
          pendingLines.push(line);
        }
      }

      if (done) break;
    }

    if (buffer) pendingLines.push(buffer.endsWith("\r") ? buffer.slice(0, -1) : buffer);
    const finalMessage = parseLines(pendingLines);
    if (finalMessage) yield finalMessage;
  } finally {
    reader.releaseLock();
  }
}
