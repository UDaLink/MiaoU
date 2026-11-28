# Rewrite API 与 SSE

服务默认地址：`http://127.0.0.1:8787`。机器可读契约见 `contracts/openapi.json`。

## GET /health

返回服务状态、Provider 和模型，不包含密钥。

```json
{"status":"ok","provider":"deepseek","model":"deepseek-flash"}
```

## GET /v1/system-prompt

返回内置默认系统提示词，供客户端展示和编辑。`maxCharacters` 是提示词长度上限。

```json
{"prompt":"你是“妙语”的中文重写者……","maxCharacters":20000}
```

## POST /v1/rewrites

请求：

```json
{
  "text": "整篇原始口水话",
  "clientRequestId": "可选 UUID",
  "systemPrompt": "可选；不传则使用内置默认提示词"
}
```

成功响应为 `text/event-stream`。不接受风格、模板或文体参数。`systemPrompt` 最多 20000 字符，超限返回 400；客户端传入后会完整替换内置提示词。

### meta

连接建立后首先返回：

```text
event: meta
data: {"requestId":"..."}
```

### delta

`text` 是可直接追加的成品片段：

```text
event: delta
data: {"text":"一段成品文字"}
```

### done

仅在模型完整结束时出现：

```text
event: done
data: {"requestId":"...","model":"deepseek-flash","finishReason":"stop","usage":{"promptTokens":10,"completionTokens":20,"totalTokens":30}}
```

客户端收到 `done` 后才可建立完整版本。

### error

流开始后发生错误时返回：

```text
event: error
data: {"code":"MODEL_TIMEOUT","message":"模型生成超时，请稍后重试。"}
```

常见错误码：

- `EMPTY_INPUT` / `INVALID_INPUT`：空内容、超长或请求格式错误
- `MODEL_AUTHENTICATION_FAILED`：后端 Key 无效
- `MODEL_BALANCE_INSUFFICIENT`：模型账户余额不足
- `MODEL_RATE_LIMITED`：请求过于频繁
- `MODEL_TIMEOUT`：生成超时
- `MODEL_INCOMPLETE_STREAM`：完成前连接中断
- `OUTPUT_TRUNCATED`：达到输出长度上限，不保存半成品
- `MODEL_STOPPED_EARLY`：非自然结束
- `MODEL_UPSTREAM_ERROR` / `MODEL_CONNECTION_FAILED`：上游或网络异常

取消请求由客户端中断连接，后端不返回正式 `done`。
