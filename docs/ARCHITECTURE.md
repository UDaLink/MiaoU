# 架构与目录

## 总体方案

妙语采用“原生 Mac 客户端 + 无状态后端”的本地优先架构。为了让普通用户双击即用，Mac 版把 Node 运行时和单文件服务一起放进 App 包，由客户端在启动时拉起、退出时关闭；同一份服务仍可独立部署，供未来 Windows、iOS、Android、鸿蒙客户端共用。

```text
SwiftUI / SwiftData Mac App
   │  启动 / 停止子进程，Keychain 取 Key
   ├──────────────► 内置 Node 运行时 + server.cjs（127.0.0.1:47821+）
   │                        │ versioned JSON + SSE
   │                        ▼
   │                 Model Provider（默认可替换：DeepSeek / deepseek-flash）
   └── 未来：同一无状态服务部署到服务器，客户端只改地址
```

模型提示词、Provider 适配、流式协议和错误语义在服务端。各平台界面和本地数据层独立实现，避免为了形式上的“一套代码”牺牲原生体验。

## 项目目录

```text
MiaoU/
├── apps/
│   └── macos/
│       ├── Package.swift
│       ├── Sources/MiaoUApp/
│       │   ├── Models/       # SwiftData 记录与版本
│       │   ├── Services/     # SSE、导出、未来同步契约
│       │   ├── ViewModels/   # 生成状态、版本与自动保存
│       │   ├── Views/        # 原生双栏界面与设置
│       │   └── Utilities/    # 校验、标题、哈希与外观
│       ├── Tests/MiaoUAppTests/
│       └── Resources/        # Info.plist 与应用图标
├── server/
│   ├── src/
│   │   ├── prompts/          # 自主文体重写规则
│   │   ├── providers/        # Provider 适配层（默认 DeepSeek）、Fake 与 SSE 解析
│   │   ├── routes/           /v1/rewrites、/v1/system-prompt
│   │   ├── app.ts            # OpenAPI、健康检查、错误映射
│   │   ├── config.ts         # 环境配置，不输出密钥
│   │   └── index.ts          # Node 服务入口，支持父进程守护
│   └── tests/
├── contracts/openapi.json    # 跨平台接口契约
├── docs/                     # 产品、架构、同步与验证文档
├── scripts/                  # 开发、测试、打包与图标脚本
├── build/                    # 构建缓存：Node 运行时与 server.cjs，不进入 Git
├── dist/                     # 生成的 App 和 zip，不进入 Git
├── package.json
├── pnpm-workspace.yaml
└── .gitignore
```

## 客户端边界

- `AppStore` 是唯一生成状态协调者，以记录 ID 管理任务，可切换记录而不丢失进度。
- 提示词分三层：内置默认（启动后从 `GET /v1/system-prompt` 拉取并缓存到 `UserDefaults`）→ 全局覆盖（`globalPromptOverride`）→ 单篇覆盖（`NoteRecord.customPrompt`）。`promptForGeneration` 依次取第一个非空值，`promptOrigin` 只用于界面展示来源。
- 记录标题由用户维护：新记录为「未命名记录」，正文变化不再改标题；`rename` 负责去空白、空值回退和 80 字上限。
- `MiaoURewriteClient` 只负责 HTTP 与 SSE，不触碰 SwiftData。
- `SSEEventAccumulator` 同时兼容标准空行分隔和空行被 URLSession 隐藏的情况，避免事件 JSON 串联。
- `NoteRecord` 与 `RewriteVersion` 只保存完整数据；流式文本在内存中，退出或失败不会成为正式版本。
- `CloudSyncProvider` 与 `SyncCredentialStoring` 是未来同步边界，当前没有远端实现或 UI。
- `BackendManager` 管理内置服务的生命周期：从 App 包定位 `Resources/backend/node` 与 `server.cjs`，选择空闲端口（47821 起），以子进程启动，轮询 `/health` 就绪后把地址交给 `AppStore`；App 退出时终止进程，并保持 stdin 管道，让服务在异常退出时也能自行结束。
- `KeychainSecretStore` 读写模型服务的 API Key（当前默认 DeepSeek）；Key 不参与 `UserDefaults`、SwiftData 或日志，只在启动子进程时通过环境变量传入。
- 设置页「高级」允许关闭自动模式并改连外部服务，供开发调试；普通用户无需接触。

## 后端边界

- 无数据库、无会话、无用户内容日志。
- Provider 可替换为 Fake 或其他 OpenAI 兼容服务。
- 路由接受完整记录文本，不接受风格或模板参数；可选 `systemPrompt` 整体替换内置提示词，上限 20000 字符。
- `GET /v1/system-prompt` 暴露内置提示词供客户端展示与编辑，不包含密钥或其它配置。
- SSE 事件：`meta`、`delta`、`done`、`error`。
- 鉴权、限流、超时、连接中断和长度截断使用不同错误码。
- OpenAPI 位于 `/openapi.json`，可视化文档位于 `/docs`。
- 发行形态：`scripts/build-app.sh` 用 esbuild 打成单文件 `server.cjs`，与官方 Node 22 运行时一起嵌入 `Contents/Resources/backend/`，因此 Mac App 不依赖用户安装 Node。
- 服务设置 `MIAOU_PARENT_GUARD=1` 时监听 stdin：父进程退出或崩溃导致管道关闭，服务随之退出，避免遗留孤儿进程。

## 跨平台演进

1. 部署同一后端到安全服务器，客户端只修改后端地址。
2. iOS 可复用部分 Swift 领域概念与接口定义，重新实现平台 UI 和存储。
3. Windows、Android、鸿蒙按照 `contracts/openapi.json` 实现客户端。
4. 账号系统启用预留的 `ownerID`，远端同步使用 `syncRevision`。
5. 坚果云按 `docs/NUTSTORE.md` 实现 WebDAV Provider，应用密码使用各平台安全凭据库。

## 安全约束

- `server/.env` 权限为仅当前用户读写，且被 Git 忽略；它只服务终端开发模式。
- 发行版用户的 Key 存在系统钥匙串，仅以子进程环境变量传入；客户端仓库、App bundle 和 zip 均不包含任何 Key。
- 后端只绑定 `127.0.0.1`，首版不开放局域网访问；端口由客户端挑选空闲值，避免与其它服务冲突。
- 错误返回不附带上游响应正文或密钥；日志只记录启动信息、请求 ID 与错误码，并在超过 1 MB 时轮转。
- 内置 Node 运行时来自官方 nodejs.org 发行包，许可证随包放在 `Resources/backend/LICENSE.node.txt`。
