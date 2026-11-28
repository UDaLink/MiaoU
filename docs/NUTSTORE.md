# 坚果云同步扩展设计

首版不开放坚果云连接和同步，只实现可测试的边界，避免把未经验证的同步行为带入本地数据。

## 已预留

- `CloudSyncProvider`：连接校验、上传、下载、删除的统一接口。
- `SyncCredentialStoring`：未来由 macOS Keychain 及其他平台安全凭据库实现。
- `SyncConnectionConfiguration`：只包含 Provider、WebDAV endpoint 和账号，不包含密码。
- `NoteRecord.ownerID`：未来账号归属；当前始终为 `nil`。
- `NoteRecord.syncRevision`：未来远端同步修订；当前为 0。
- `NutstoreMarkdownSerializer`：稳定文件路径与版本化 Markdown 元数据。

## 未来绑定流程

1. 用户在设置中选择坚果云，填写账号和坚果云独立应用密码。
2. 使用 WebDAV 做最小连接校验，不读取无关目录。
3. 应用密码写入 Keychain；数据库只保存 Provider、账号和 endpoint。
4. 用户主动启用后，才把指定范围的成品上传。
5. 解绑时删除凭据；是否保留远端文件由用户另行选择。

禁止使用坚果云主密码，禁止把应用密码写入源码、UserDefaults、SwiftData、日志或 Markdown。

## 远端目录

每个成品版本对应一个独立 Markdown 文件：

```text
MiaoU/
└── records/
    └── <record-uuid>/
        └── <version-uuid>.md
```

UUID 保证重命名记录和重新生成不会覆盖其他版本。首版同步设计只上传成品，不上传原文；真正开发同步时需再次确认范围。

## 文件格式

```markdown
---
schema_version: 1
app: MiaoU
title: "记录标题"
record_id: "..."
version_id: "..."
generation_number: 2
source_revision: 1
source_sha256: "..."
origin: "generated"
model: "deepseek-flash"
updated_at: "ISO-8601"
---

成品正文
```

`schema_version` 用于未来迁移；`source_revision` 与哈希只用于追踪来源，不用于在界面中展示原文对照。

## 后续必须单独决定

- 自动同步还是手动同步，以及频率
- 删除本地版本是否删除远端文件
- 多设备修改同一文件时的冲突策略
- 离线队列、重试、限流与流量控制
- 原文是否允许加入同步范围
- WebDAV 可用性与坚果云实际账号验收
