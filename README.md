# 妙语 · MiaoU

[![CI](https://github.com/UDaLink/MiaoU/actions/workflows/ci.yml/badge.svg)](https://github.com/UDaLink/MiaoU/actions/workflows/ci.yml)

MiaoU (妙语) is a local-first macOS app that turns messy, spoken-style notes into polished Chinese prose with a configurable model provider. Records, versions and API keys stay on your Mac; nothing is uploaded except the text you explicitly send for a rewrite.

> 让口水话重新伟大。

妙语是一款本地优先的原生 Mac 文字应用：你用口水话记录生活或想法，模型通读整篇记录，自主决定表达形式，把它写成一篇连贯的妙语。没有风格卡片、模板、判断说明，也没有记录与妙语的并排对照。

![妙语主窗口](docs/assets/main-window.png)

## 当前版本

1.0.0，首个开源版本：

- 记录新建、编辑、删除、搜索与自动保存；标题固定为「未命名记录」，只有手动改名才变
- 模型流式生成（当前默认 `deepseek-flash`）、取消、失败重试；Provider 层可替换
- 按内容自然分段，段落之间空一行，不再整篇挤成一大段
- 系统提示词可见、可改：设置页改全局，单篇记录可单独覆盖并随时恢复默认
- 记录修订追踪、完整妙语版本、重新生成、历史版本恢复
- 妙语阅读、人工编辑、复制、Markdown / TXT 导出
- 浅色 / 深色纸墨风原生双栏界面
- 内置生成服务：双击 App 即用，不需要单独启动后端
- 内置 Node 运行时与单文件服务，退出 App 时服务自动停止
- 模型服务的 API Key 保存在系统钥匙串，首次启动时填写一次（当前默认 DeepSeek）
- Hono + Zod 后端、OpenAPI 文档、无状态模型适配层
- 跨平台 API、账号字段及坚果云 WebDAV 同步契约预留

## 下载安装

到 [Releases](https://github.com/UDaLink/MiaoU/releases/latest) 下载 `MiaoU-macOS.zip`，解压后把「妙语.app」拖到「应用程序」文件夹，双击打开。

这是本地 ad-hoc 签名、未经过 Apple 公证的构建。首次打开若被系统拦截，请在「系统设置 → 隐私与安全性」里允许本次打开。需要 macOS 14 或更高版本。

首次启动会请你填写一次模型服务的 API Key。当前构建默认接入 DeepSeek，下面以它为例；模型提供方在服务端可替换：

1. 到 [DeepSeek 开放平台](https://platform.deepseek.com/api_keys) 创建一个 Key（或其他兼容服务的 Key）。
2. 粘贴到妙语的欢迎窗口，点「保存并开始」。
3. Key 只写入这台 Mac 的系统钥匙串，不进入 App、源码、交付包或日志。以后启动不再需要填写。

不需要安装 Node、不需要开终端、不需要单独启动任何服务。生成服务由 App 自己在后台拉起，退出 App 时一并结束。

## 开发环境

- macOS 14 或更高版本
- Xcode 16 或更高版本（完整安装，含 SwiftUI / SwiftData 宏插件）
- Node.js 22+
- pnpm 10

```bash
pnpm install
pnpm test               # 后端测试 + 类型检查 + Swift 测试
pnpm build:app          # 首次会下载 Node 运行时，之后复用 build/ 缓存
open dist/妙语.app
```

`scripts/build-app.sh` 会：

1. 用 esbuild 把 `server/src/index.ts` 打成单文件 `build/server.cjs`；
2. 准备 Node 22 运行时到 `build/node-runtime/`；
3. 一起放进 `妙语.app/Contents/Resources/backend/`；
4. 对嵌套运行时和 App 做 ad-hoc 签名，并生成 `dist/MiaoU-macOS.zip`。

首次打包需要联网下载 Node 运行时（约 48 MB）。

## 开发调试

```bash
cp server/.env.example server/.env   # 填入 DEEPSEEK_API_KEY
pnpm dev                             # 启动 8787 开发服务，并以开发模式打开 App
```

开发模式直接运行 SwiftPM 可执行文件，没有内置服务资源，因此连接 `http://127.0.0.1:8787`。发行包则由 App 自己拉起内置服务（从 47821 起选空闲端口）。若要让发行版 App 连接终端里的开发服务，在 设置 → 高级 关闭「自动启动内置生成服务」并填入 8787。

## 常用操作

- `⌘N`：新建记录
- `⌘Return`：生成 / 重新生成
- `⌘,`：设置
- 点标题直接改名；右键侧栏记录也有「重命名」
- 记录页「提示词」：查看这一篇生效的提示词、单独修改或恢复默认
- 设置页「系统提示词」：修改全局默认，所有未单独设置的记录都跟随它
- 右键侧栏记录：删除记录
- 妙语页版本菜单：查看历史、恢复为新版本
- 妙语页「编辑」：人工润色并自动保存

## 标题与提示词

- 新记录一律叫「未命名记录」，写正文不会自动改标题；只有你手动改名才会变。
- 全局提示词存放在本机偏好设置里，单篇提示词存放在该记录上。生成时优先级是：单篇 > 全局 > 内置默认。
- 修改提示词只影响之后生成的妙语，不会重写已有版本。
- 未完成、失败或取消的生成不会进入版本历史。

## 项目结构

```text
apps/macos/      原生 SwiftUI 客户端与 SwiftData 模型
server/          Hono 重写服务、提示词与 Provider 适配层（默认 DeepSeek）
contracts/       跨平台 OpenAPI 契约
docs/            产品、架构、API、同步设计与验证记录
scripts/         开发、测试与打包脚本
```

## 测试

```bash
# 后端 + 客户端默认测试
pnpm test

# 可选：真实模型联调（当前默认 DeepSeek；需先启动本地开发服务 pnpm server:dev）
MIAOU_LIVE_TEST=1 swift test --package-path apps/macos --filter LiveRewriteTests
```

CI 在 GitHub Actions 上分两个任务：Ubuntu 运行后端类型检查、测试与构建；macOS 运行 Swift 测试并执行一次完整打包。CI 不配置真实 API Key，真实联调测试默认跳过。

## 隐私与边界

- 记录、妙语和版本只通过 SwiftData 保存在本机；当前没有账号、遥测或云同步。
- 记录内容会经本机内置服务发送给配置的模型服务用于生成（当前默认 DeepSeek）。服务不保存记录和妙语，也不把内容写进业务日志。
- 模型服务的 API Key 存放在系统钥匙串，只在启动内置服务时作为子进程环境变量传入，不进入 App 包、源码或交付压缩包。
- 服务只绑定 `127.0.0.1`，不对局域网开放。
- 运行日志位于 `~/Library/Application Support/MiaoU/logs/service.log`，只记录启动信息与错误码。
- 坚果云目前只有同步协议、钥匙串接口和 Markdown 文件契约，尚未开放连接或同步功能。

## 文档

- [产品规格](docs/PRODUCT.md)
- [架构与目录](docs/ARCHITECTURE.md)
- [API 与 SSE](docs/API.md)
- [坚果云扩展设计](docs/NUTSTORE.md)
- [验证记录](docs/VERIFICATION.md)

## 贡献

欢迎提交 Issue 和 Pull Request。开始前请先跑通 `pnpm test`；涉及数据库模型、提示词或生成协议的改动请附上验证说明。请勿在 Issue、日志或提交里粘贴真实 API Key、个人记录或本机绝对路径。

## 许可证

[MIT](LICENSE) © 2026 UDaLink
