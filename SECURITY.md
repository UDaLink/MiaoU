# Security Policy

## Reporting a vulnerability

Please do not open a public issue for a vulnerability that could expose user records, API keys or local service access. Use GitHub's private vulnerability reporting on this repository:

https://github.com/UDaLink/MiaoU/security/advisories/new

Include the affected version, reproduction steps and impact. Never include a real model API Key, personal record content or other users' data.

## Security model

- The Mac app stores the model API Key in the system Keychain and passes it to the bundled service only through the child process environment. The current default provider is DeepSeek; the key handling is provider-agnostic.
- The service binds to `127.0.0.1` only and is started by the app for the lifetime of the app.
- Records, rewrites and versions stay in SwiftData on the local Mac. The only network request is the record text sent to the configured model provider for generation.
- The repository, app bundle and release archives must never contain `.env` files, keys, logs or local user data.

## Scope

This policy covers the code in this repository and the official release artifacts. Ad-hoc signed builds are not notarized by Apple; verify that you downloaded them from this repository's Releases page.
