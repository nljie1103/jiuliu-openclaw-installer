# Jiuliu OpenClaw Easy Installer

> OpenClaw 太难装？我做了一个真正的一键安装脚本：自动识别 x86/ARM、本地/Docker 部署。

**Jiuliu OpenClaw Easy Installer（九流 OpenClaw 一键安装器）** 是一个面向中文用户的 OpenClaw 上层安装与管理脚本。它不重打包 OpenClaw，也不提供任何第三方二进制，而是把官方安装器、官方 Docker 流程和官方中文 onboarding 组织成一个更容易理解的中文入口。

> 非 OpenClaw 官方项目。OpenClaw 及其商标、代码和发布物归各自权利人所有。

## 为什么做这个项目

OpenClaw 本身已经提供很完整的安装体系，但对第一次接触的人来说，仍然需要先判断：本地安装还是 Docker、系统是什么、CPU 是 x86_64 还是 ARM64、Node/Docker 是否满足条件、Gateway 是什么、Provider 怎么选、Channel/Skill/Daemon 又分别是什么。

这个脚本的目标不是替代官方安装器，而是做一个“上层中文导航器”：

- 自动检测 Linux / macOS / WSL2；
- 自动识别 `amd64` / `arm64`；
- 第一层只让用户选择 **本地安装** 或 **Docker 安装**；
- 本地安装调用 `https://openclaw.ai/install.sh`；
- Docker 安装只使用 `openclaw/openclaw` 官方仓库与 `ghcr.io/openclaw/openclaw:latest`；
- 自动设置 `OPENCLAW_LOCALE=zh-CN`，使用 OpenClaw 官方简体中文 onboarding；
- 在仍然保留英文的 Provider / Model / Channel / Skill 名称前给出中文解释；
- 安装后继续提供更新、重新配置、Doctor、状态和卸载功能；
- 不读取、不上传、不打印你的模型 API Key、Gateway Token、Cookie 等秘密。

## 一键运行

仓库公开后可以直接：

```bash
curl -fsSL https://raw.githubusercontent.com/nljie1103/jiuliu-openclaw-installer/master/openclaw-easy.sh -o openclaw-easy.sh
chmod +x openclaw-easy.sh
./openclaw-easy.sh
```

也可以下载后先查看脚本，再执行。这比直接 `curl | bash` 更容易审计。

## 支持范围

| 平台 | 本地安装 | Docker | 架构 |
|---|---:|---:|---|
| Linux | ✅ | ✅ | amd64 / arm64 |
| macOS | ✅ | ✅（Docker Desktop） | amd64 / arm64 |
| WSL2 | ✅ | ✅（优先 Docker Desktop WSL Integration） | amd64 / arm64 |
| 原生 Windows | 暂不由本脚本处理 | 暂不由本脚本处理 | 请用官方 Windows Hub / install.ps1 |
| ARMv7 | ❌ | ❌ | 官方当前安装链路不支持 |

Docker 版使用 OpenClaw 官方多架构镜像，Docker 会根据 manifest 自动选择与主机匹配的 `linux/amd64` 或 `linux/arm64`，用户不需要手工拼下载地址。

## 功能菜单

```text
============================================================
              九流 OpenClaw 一键安装器
============================================================

请选择功能：
  1) 安装 OpenClaw
  2) 更新 OpenClaw
  3) 中文重新配置
  4) Doctor / 环境诊断
  5) 查看运行状态
  6) 卸载
  7) 查看环境信息
  0) 退出
```

安装时再选择：

```text
1) 本地安装
2) Docker 安装
```

所以“本地 / Docker”只是第一层部署选择，并不是整个脚本只有两个按钮。

## 中文化策略

OpenClaw 当前官方 CLI onboarding 已支持：

```bash
OPENCLAW_LOCALE=zh-CN openclaw onboard
```

本项目直接使用官方 locale，不 fork、不修改 OpenClaw 的翻译文件。这样 OpenClaw 更新向导内容后，本脚本不需要重新维护一整套中文翻译。

官方仍会把产品名、命令、配置键、Provider ID、Model ID、Plugin/Channel 名称保留为英文，所以脚本会在进入向导前提供术语速查，例如：

- `Provider`：模型服务商；
- `Custom Provider`：自定义兼容 API；
- `Gateway`：OpenClaw 核心网关；
- `Workspace`：Agent 工作目录；
- `Channels`：Telegram / WhatsApp / Discord 等消息接入；
- `Skills`：技能和可选依赖；
- `Daemon`：后台常驻服务。

## 本地安装是怎么做的

脚本会：

1. 检测系统、架构、内存、磁盘、网络；
2. 从 `https://openclaw.ai/install.sh` 下载官方安装器到临时文件；
3. 使用 `--no-onboard` 先只完成 OpenClaw 安装；
4. 再由九流脚本进入中文配置菜单；
5. 用户可以选择 Classic QuickStart、Classic Manual 或新版 Guided onboarding；
6. 最后运行 `openclaw doctor`、`openclaw gateway status`、`openclaw health` 做检查。

## Docker 安装是怎么做的

Docker 路线不会自己造 Compose 文件，而是复用官方仓库的 `scripts/docker/setup.sh`：

1. 检测 Docker Engine / Docker Desktop 与 Compose v2；
2. Linux 缺少 Docker 时，可选择从 Docker 官方 `get.docker.com` 安装；
3. clone `https://github.com/openclaw/openclaw.git`；
4. 使用官方 `ghcr.io/openclaw/openclaw:latest` 预构建镜像；
5. 先以 `OPENCLAW_SKIP_ONBOARDING=1` 跑完官方 Docker 基础 setup；
6. 再用 `docker compose run ... -e OPENCLAW_LOCALE=zh-CN` 进入官方中文 onboarding；
7. 重启 Gateway 并运行容器内 `doctor --json`。

这样既能实现中文化，又不会去修改 OpenClaw 官方 Docker 脚本。

## 命令行模式

```bash
./openclaw-easy.sh install
./openclaw-easy.sh install-local
./openclaw-easy.sh install-docker
./openclaw-easy.sh update
./openclaw-easy.sh configure
./openclaw-easy.sh doctor
./openclaw-easy.sh status
./openclaw-easy.sh uninstall
./openclaw-easy.sh env
```

预演关键操作：

```bash
./openclaw-easy.sh --dry-run install-local
```

## 安全设计

- 只信任 OpenClaw 官方站点、官方 GitHub 仓库和官方 GHCR 镜像；
- 不使用所谓“国内魔改镜像”或来历不明的一键包；
- 下载官方安装脚本后先落盘再执行，而不是默认 `curl | bash`；
- 不在诊断输出中读取 `.env` 的 Gateway Token 或模型 API Key；
- Docker 完整删除、本地完整卸载都有二次确认；
- Git 仓库更新只执行 `pull --ff-only`，遇到本地改动不会强行 reset；
- Docker 管理入口不建议直接裸露到公网。

## OpenClaw 客户端怎么理解

本项目主要部署的是 OpenClaw Gateway / CLI 环境。Android、iOS、Windows Hub、macOS App 等更多是连接或承载 Gateway/Node 的客户端形态，不需要在服务器上“每种客户端都安装一次”。

第一次使用时先把 Gateway 正常跑起来，再按自己的设备选择客户端即可。

## 版本

### v1.0.0

- Linux / macOS / WSL2；
- amd64 / arm64 自动检测；
- 本地 / Docker 两种部署；
- 官方简体中文 onboarding；
- Classic QuickStart / Manual / Guided 三种本地配置入口；
- 更新、重新配置、Doctor、状态、卸载；
- Docker 官方 GHCR 多架构镜像；
- Docker 新装自动处理官方仓库与 setup；
- 危险删除保护与 dry-run。

## License

本项目自己的脚本与文档使用 MIT License。OpenClaw 本体不包含在本仓库中，其许可证以 OpenClaw 官方仓库为准。

## 官方参考

- https://docs.openclaw.ai/install
- https://docs.openclaw.ai/start/wizard
- https://docs.openclaw.ai/install/docker
- https://docs.openclaw.ai/install/updating
- https://docs.openclaw.ai/install/uninstall
- https://github.com/openclaw/openclaw

最后核对：2026-09-10。
