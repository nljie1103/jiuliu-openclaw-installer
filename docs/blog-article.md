# OpenClaw 太难装？我做了一个真正的一键安装脚本：自动识别 x86/ARM、本地/Docker 部署

OpenClaw 最近很火，但我真正准备把它装到自己的电脑和服务器上以后，第一感觉并不是“不会用”，而是**入口太多了**。

你打开官方文档，会看到本地安装、Docker、macOS、Windows、WSL2；再往下还有 Gateway、Control UI、Node、Provider、Channel、Skill、Daemon。换到客户端，又有 Android、iOS、Windows Hub、macOS App。对已经熟悉 Linux、Docker 和 Node 的人来说，这些概念并不难，但对第一次接触 OpenClaw 的人来说，很容易在真正开始使用 AI 之前，先花大量时间研究“我到底应该装哪个”。

所以我做了一个东西：**Jiuliu OpenClaw Easy Installer，九流 OpenClaw 一键安装器。**

它不是 OpenClaw 的魔改版，也不是把官方程序重新打包一次。我的思路恰恰相反：**尽量不碰 OpenClaw 本体，只把官方已经提供的安装方式重新组织成一个更适合中文用户的上层入口。**

## 我最开始想得其实太简单了

最初我的想法只是：写一个 Bash 脚本，先用 `uname -m` 判断电脑到底是 x86_64 还是 ARM64，然后根据架构下载对应的 OpenClaw，再让用户选择本地安装还是 Docker。

后来真正把官方现在的安装体系重新看了一遍，我发现如果只做到这里，价值其实不大。

因为 OpenClaw 官方安装器本身已经能识别系统、处理 Node 环境；Docker 官方镜像本身也是多架构镜像，Docker 会根据主机自动选择 `linux/amd64` 或 `linux/arm64`。也就是说，“判断架构然后换一个下载链接”这件事，官方其实已经帮我们做掉了一大半。

真正让普通用户困惑的，是这些问题：

- 我应该选本地还是 Docker？
- Node 没装怎么办？
- Docker 没装怎么办？
- Gateway 是什么？
- Provider、Model、Custom Provider 有什么区别？
- Channel 是不是客户端？
- Daemon 要不要安装？
- 安装完以后怎么检查？
- 以后怎么更新？
- 配错了怎么重新设置？
- Docker 和本地版的诊断命令又不一样怎么办？

所以最后我决定：**不要只做“一次性安装脚本”，而是做一个 OpenClaw 的中文安装和管理入口。**

## 第一层仍然只有两个选择：本地版和 Docker 版

我不想一上来就把用户扔进十几个高级选项里。

第一次运行脚本，最重要的决定仍然只有两个：

```text
请选择部署方式：

1) 本地安装
2) Docker 安装
```

本地版更适合普通电脑、开发机，以及希望直接使用 OpenClaw CLI 的 Linux/macOS 用户。

Docker 版更适合 VPS、服务器、希望环境隔离的人，或者不想让 OpenClaw 的 Node 依赖直接进入宿主机的人。

但区别在于：安装结束以后，这个脚本不会失去作用。

主菜单还有：

```text
1) 安装 OpenClaw
2) 更新 OpenClaw
3) 中文重新配置
4) Doctor / 环境诊断
5) 查看运行状态
6) 卸载
7) 查看环境信息
0) 退出
```

这才是我认为“一键脚本”真正应该有的样子。

## x86 和 ARM 不需要用户自己判断

脚本启动时会自动检测：

```bash
uname -s
uname -m
```

常见结果会被统一成：

```text
x86_64 / amd64 -> amd64
aarch64 / arm64 -> arm64
```

所以不管你用的是 Intel、AMD，还是 Apple Silicon、Oracle ARM、ARM64 VPS，用户看到的是最终识别结果，而不是让他自己去查 CPU 指令集。

Docker 路线更简单。脚本直接使用 OpenClaw 官方镜像：

```text
ghcr.io/openclaw/openclaw:latest
```

它本身就是多架构镜像，Docker 会自动拉取当前机器适用的版本，因此我们没有必要维护一堆容易过期的架构下载地址。

## 我没有重新写一个 OpenClaw 安装器

这一点非常重要。

本地安装路线最终仍然调用 OpenClaw 官方：

```text
https://openclaw.ai/install.sh
```

区别只是九流脚本不会默认把远程内容直接管道给 Shell，而是先下载到临时文件，再执行：

```bash
bash openclaw-install.xxxxxx.sh --no-onboard
```

为什么加 `--no-onboard`？

因为我要把“安装”和“配置”拆开。

官方安装器负责它最擅长的部分：Node、OpenClaw 包、PATH、平台兼容性。

九流脚本负责在安装完成以后，给中文用户解释接下来到底要选什么，然后再进入 OpenClaw 自己的 onboarding。

这样以后 OpenClaw 改 Node 版本要求、改安装细节，我不需要复制官方逻辑跟着维护。

## 一个意外惊喜：OpenClaw 官方其实已经支持简体中文向导

我原本以为要把官方安装过程中所有英文选项全部自己翻译一遍。

但继续检查现在的 OpenClaw 文档和源码后发现，当前 CLI onboarding 已经支持：

```bash
OPENCLAW_LOCALE=zh-CN openclaw onboard
```

也就是说，OpenClaw 固定的向导提示已经可以使用官方简体中文。

这反而让我改变了“汉化”的做法。

我不准备 fork OpenClaw，也不准备复制一份中文翻译文件，因为那样 OpenClaw 每次更新 onboarding，我们都可能和官方脱节。

九流脚本做的是：

```bash
OPENCLAW_LOCALE=zh-CN
```

然后把控制权交还给官方 CLI。

不过官方明确保留了一部分英文内容，包括产品名、命令、配置键、Provider ID、Model ID、Plugin 和 Channel 名称。所以脚本在进入官方向导前，会先给一份中文术语速查：

```text
Provider        = 模型服务商
Custom Provider = 自定义兼容接口 / 第三方 API
Gateway         = OpenClaw 核心网关服务
Workspace       = Agent 工作目录
Channels        = Telegram / WhatsApp / Discord 等消息接入
Skills          = 技能与可选依赖
Daemon          = 后台常驻服务
Token           = Gateway 访问令牌
QuickStart      = 快速配置
Manual setup    = 完整手动配置
```

我觉得这种方式比“强行把所有英文字符串替换掉”稳得多。

## 本地版我保留了三种配置入口

本地安装结束后，不是直接替用户乱填配置，而是给三个层级：

第一种是 **Classic QuickStart**。这是我更推荐服务器和第一次使用者选择的方案：OpenClaw 使用合理默认值，但仍然可以继续处理 Channel、Skill 和后台服务等完整配置。

第二种是 **Classic Manual**。它适合真的想逐项控制 Workspace、模型认证、Gateway、Channel、Web Search、Skill、Daemon 的用户。

第三种是 OpenClaw 当前新版的 **Guided onboarding**，更适合桌面用户，希望尽快验证一个可用模型然后打开 Dashboard。

这样，“简单”和“完整”就不是二选一了。

## Docker 版没有自己造 docker-compose.yml

我非常不喜欢某些所谓一键脚本的做法：官方明明已经有 Compose 和 setup，第三方却自己抄一份旧版 YAML，然后半年以后变量、端口、挂载目录全和官方不一样。

九流脚本不会这样做。

Docker 版直接 clone：

```text
https://github.com/openclaw/openclaw.git
```

然后调用官方：

```bash
./scripts/docker/setup.sh
```

为了把 onboarding 中文化，我把 Docker 流程拆成两步。

第一步先让官方 setup 完成镜像、目录权限、Gateway Token、Compose 等基础工作，但临时跳过 onboarding：

```bash
OPENCLAW_IMAGE=ghcr.io/openclaw/openclaw:latest \
OPENCLAW_SKIP_ONBOARDING=1 \
./scripts/docker/setup.sh
```

第二步，再通过官方 `openclaw-cli` 容器进入中文向导：

```bash
docker compose run --rm \
  -e OPENCLAW_LOCALE=zh-CN \
  openclaw-cli onboard ...
```

这样做的好处是：**Docker 的真实部署逻辑仍然 100% 跟着 OpenClaw 官方走，我们只在 onboarding 那一层增加中文体验。**

## Docker 没装也可以处理

Linux 上如果没有 Docker，脚本会明确告诉用户接下来要发生什么，并询问是否从 Docker 官方：

```text
https://get.docker.com
```

安装 Docker Engine。

macOS 则优先使用 Docker Desktop；如果装了 Homebrew，可以选择通过 cask 安装。

WSL2 我做得更保守：优先推荐 Docker Desktop 的 WSL Integration，因为很多用户在 Windows + WSL 的环境里同时装两套 Docker daemon，最后反而会把 socket、端口和网络关系搞复杂。

## 安装脚本最重要的功能之一其实是 Doctor

我越来越觉得，一个真正好用的一键脚本，价值不应该只体现在“第一次安装成功”。

用户真正会回来找它的时候，往往是：

> 昨天还能用，今天怎么 Gateway 起不来了？

所以我加了 Doctor / 环境诊断。

它会检查：

- 当前系统和 CPU 架构；
- 内存与磁盘；
- OpenClaw 是否存在；
- Docker / Compose 是否存在；
- OpenClaw 官方站、GitHub、GHCR 网络；
- 18789 端口是否监听；
- 本地版 `openclaw doctor`；
- `openclaw gateway status`；
- `openclaw health`；
- Docker 版 `docker compose ps`；
- Docker 容器内 `openclaw-cli doctor --json`。

同时我刻意不做一件事：**不会把 `.env` 打出来。**

因为诊断脚本如果为了“方便”把 Gateway Token、API Key 一起复制到终端，用户再把整段发到群里求助，反而是严重的安全问题。

## 更新也不应该让用户重新安装

本地版直接走 OpenClaw 官方推荐的：

```bash
openclaw update
```

而且九流脚本会先执行：

```bash
openclaw update --dry-run
```

让用户看到计划以后再真正更新。

Docker 版则会：

```text
git pull --ff-only
-> 拉取官方 latest 镜像
-> 重新执行官方 setup（跳过 onboarding）
-> 保留 ~/.openclaw 和 Workspace
-> doctor
```

我特别使用 `pull --ff-only`，而不是一言不合 `git reset --hard origin/main`。如果用户自己改过官方 checkout，脚本应该停下来告诉他有冲突，而不是把修改直接删掉。

## 卸载也分“停服务”和“真删除”

另外一个一键脚本经常做得很糟糕的地方，是卸载。

很多脚本所谓卸载就是：

```bash
rm -rf ~/.openclaw
```

这非常危险，因为里面可能有配置、会话和 Workspace。

所以九流脚本区分：

- 只卸载/停止 Gateway 服务；
- 删除 Docker 容器但保留数据；
- 删除脚本管理的官方 checkout；
- 真正完整删除状态和 Workspace。

涉及永久数据删除时，需要再次输入 `DELETE`。

这点我宁愿麻烦一点，也不希望“一键”变成“一键删库”。

## Android、iOS、Windows、macOS 客户端到底是什么关系？

这也是很多人第一次看 OpenClaw 文档时容易混乱的地方。

对大多数自建场景来说，可以先把 OpenClaw 理解为：

```text
一台机器运行 Gateway
        ↓
浏览器 / 桌面 / 手机客户端去连接它
```

Android 和 iOS 并不意味着你还要在服务器上再安装一套“安卓版 OpenClaw”。它们更多是 companion / node / 客户端入口。

所以这个脚本当前主要解决的是：**先把 Gateway 和 CLI 环境可靠地部署起来。**

Gateway 正常以后，再根据你的设备去选择 iPhone、Android、Windows Hub 或 macOS App，逻辑会清晰很多。

## 我为什么不做“国内魔改一键包”

因为 OpenClaw 这种 Agent 类软件，权限和密钥都非常敏感。

它可能接触：

- 模型 API Key；
- OAuth Token；
- Telegram/Discord 等 Channel 凭据；
- 本地文件；
- 浏览器；
- Shell；
- Gateway Token。

所以安装来源比“少输入两条命令”更重要。

九流脚本坚持三个来源：

```text
openclaw.ai
github.com/openclaw/openclaw
ghcr.io/openclaw/openclaw
```

Docker Hub 官方镜像当然也可以，但脚本默认使用 OpenClaw 文档当前首选的 GHCR。

我不准备自己托管 OpenClaw 二进制，也不会为了所谓“国内加速”默认替用户换成未知第三方镜像。

## 怎么使用

项目代码放在我的 GitHub：

```text
https://github.com/nljie1103/jiuliu-openclaw-installer
```

仓库公开后可以：

```bash
curl -fsSL https://raw.githubusercontent.com/nljie1103/jiuliu-openclaw-installer/master/openclaw-easy.sh -o openclaw-easy.sh
chmod +x openclaw-easy.sh
./openclaw-easy.sh
```

我更推荐这种“先下载、再执行”的方式，因为你随时可以先：

```bash
less openclaw-easy.sh
```

看看脚本到底准备在你的机器上做什么。

如果只想先看它会执行哪些关键命令，也可以：

```bash
./openclaw-easy.sh --dry-run install-local
```

## 最后

这个项目的目标从来不是证明“我也能写一个 OpenClaw 安装器”。

OpenClaw 官方安装器本身已经做得越来越完整，甚至现在连 CLI 固定提示都已经有官方简体中文。

我真正想解决的是另一件事：

> **把一个技术人员看起来很合理的安装体系，整理成普通中文用户也知道“下一步为什么这样选”的流程。**

如果以后 OpenClaw 增加新的 Provider、新的客户端、新的安装方式，我更希望九流脚本继续做那个稳定的“入口层”，而不是和官方分叉成另一套生态。

这也是为什么第一版就不只做安装，还一起做了更新、重新配置、Doctor、状态和卸载。

一个真正好的一键脚本，不应该只负责把东西装进去；它还应该让你以后知道怎么管它。

---

## 参考与核对来源

本文与脚本在 **2026 年 9 月 10 日** 按 OpenClaw 当前官方文档与官方仓库核对：

- OpenClaw 安装总览：https://docs.openclaw.ai/install
- OpenClaw CLI Onboarding：https://docs.openclaw.ai/start/wizard
- OpenClaw Docker：https://docs.openclaw.ai/install/docker
- OpenClaw 更新：https://docs.openclaw.ai/install/updating
- OpenClaw 卸载：https://docs.openclaw.ai/install/uninstall
- OpenClaw 官方仓库：https://github.com/openclaw/openclaw

OpenClaw 更新速度较快，脚本尽量调用官方入口而不是复制内部实现，也是为了降低文档或安装流程变化造成的失配。
