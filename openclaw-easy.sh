#!/usr/bin/env bash
# Jiuliu OpenClaw Easy Installer
# https://github.com/nljie1103/jiuliu-openclaw-installer
#
# 一个面向中文用户的 OpenClaw 上层安装/管理器。
# 核心原则：不重打包 OpenClaw，不使用非官方镜像；本地安装调用 openclaw.ai 官方安装器，
# Docker 安装调用 openclaw/openclaw 官方仓库与 GHCR 官方镜像。

set -Eeuo pipefail

VERSION="1.0.0"
PROJECT_NAME="九流 OpenClaw 一键安装器"
OPENCLAW_INSTALLER_URL="https://openclaw.ai/install.sh"
OPENCLAW_REPO_URL="https://github.com/openclaw/openclaw.git"
OPENCLAW_IMAGE="ghcr.io/openclaw/openclaw:latest"
DOCKER_INSTALLER_URL="https://get.docker.com"
OPENCLAW_LOCALE_VALUE="zh-CN"
DOCKER_DIR_DEFAULT="${HOME}/.local/share/jiuliu-openclaw/openclaw"
DOCKER_DIR="${JIULIU_OPENCLAW_DOCKER_DIR:-$DOCKER_DIR_DEFAULT}"
STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/jiuliu-openclaw-easy"
LOG_DIR="${STATE_DIR}/logs"
DRY_RUN=0
ASSUME_YES=0
APT_UPDATED=0
DOCKER_ACCESS=""
OS_KIND=""
ARCH_KIND=""
PKG_MANAGER=""

if [[ "$(id -u)" -eq 0 && -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  echo "请不要使用 sudo 运行整个脚本。请以普通用户重新执行；需要管理员权限时脚本会自行调用 sudo。" >&2
  exit 1
fi

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_BLUE=$'\033[34m'
  C_CYAN=$'\033[36m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
else
  C_RESET=""; C_BOLD=""; C_BLUE=""; C_CYAN=""; C_GREEN=""; C_YELLOW=""; C_RED=""
fi

say()      { printf '%s\n' "$*"; }
info()     { printf '%s[信息]%s %s\n' "$C_CYAN" "$C_RESET" "$*"; }
ok()       { printf '%s[完成]%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()     { printf '%s[提醒]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
error()    { printf '%s[错误]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
section()  { printf '\n%s%s== %s ==%s\n' "$C_BOLD" "$C_BLUE" "$*" "$C_RESET"; }

shell_join() {
  local out="" q=""
  for q in "$@"; do
    printf -v q '%q' "$q"
    out+="${out:+ }${q}"
  done
  printf '%s' "$out"
}

run_cmd() {
  local rendered
  rendered="$(shell_join "$@")"
  printf '%s$%s %s\n' "$C_BLUE" "$C_RESET" "$rendered"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  "$@"
}

run_shell() {
  local cmd="$1"
  printf '%s$%s %s\n' "$C_BLUE" "$C_RESET" "$cmd"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  bash -lc "$cmd"
}

confirm() {
  local prompt="$1" default="${2:-N}" answer=""
  if [[ "$ASSUME_YES" -eq 1 ]]; then
    return 0
  fi
  if [[ "$default" == "Y" ]]; then
    read -r -p "$prompt [Y/n] " answer || true
    [[ -z "$answer" || "$answer" =~ ^[Yy]$ ]]
  else
    read -r -p "$prompt [y/N] " answer || true
    [[ "$answer" =~ ^[Yy]$ ]]
  fi
}

pause_enter() {
  if [[ -t 0 ]]; then
    read -r -p "按回车键继续..." _ || true
  fi
}

banner() {
  printf '\n%s%s' "$C_BOLD" "$C_CYAN"
  cat <<'BANNER'
============================================================
              九流 OpenClaw 一键安装器
============================================================
BANNER
  printf '%s' "$C_RESET"
  say "版本：v${VERSION}"
  say "定位：中文安装 / 配置 / 更新 / 诊断 / 管理"
  say "来源：仅调用 OpenClaw 官方安装器、官方 GitHub 与官方 GHCR 镜像"
}

detect_platform() {
  local s m
  s="$(uname -s 2>/dev/null || echo unknown)"
  m="$(uname -m 2>/dev/null || echo unknown)"

  case "$s" in
    Linux)
      if grep -qiE '(microsoft|wsl)' /proc/version 2>/dev/null || [[ -n "${WSL_DISTRO_NAME:-}" ]]; then
        OS_KIND="wsl"
      else
        OS_KIND="linux"
      fi
      ;;
    Darwin) OS_KIND="macos" ;;
    *) OS_KIND="unsupported" ;;
  esac

  case "$m" in
    x86_64|amd64) ARCH_KIND="amd64" ;;
    aarch64|arm64) ARCH_KIND="arm64" ;;
    armv7l|armv7) ARCH_KIND="armv7" ;;
    *) ARCH_KIND="$m" ;;
  esac

  if command -v apt-get >/dev/null 2>&1; then PKG_MANAGER="apt";
  elif command -v dnf >/dev/null 2>&1; then PKG_MANAGER="dnf";
  elif command -v yum >/dev/null 2>&1; then PKG_MANAGER="yum";
  elif command -v apk >/dev/null 2>&1; then PKG_MANAGER="apk";
  elif command -v pacman >/dev/null 2>&1; then PKG_MANAGER="pacman";
  elif command -v zypper >/dev/null 2>&1; then PKG_MANAGER="zypper";
  elif command -v brew >/dev/null 2>&1; then PKG_MANAGER="brew";
  else PKG_MANAGER="unknown";
  fi
}

require_supported_platform() {
  if [[ "$OS_KIND" == "unsupported" ]]; then
    error "当前脚本仅支持 Linux、macOS 和 WSL2。原生 Windows 请使用 OpenClaw 官方 PowerShell 安装器。"
    exit 2
  fi
  case "$ARCH_KIND" in
    amd64|arm64) ;;
    armv7)
      error "检测到 ARMv7。当前 OpenClaw 官方安装链路不支持 Linux ARMv7，本脚本不会强行安装。"
      exit 2
      ;;
    *)
      error "暂未验证架构：${ARCH_KIND}。为避免下载/运行错误，本脚本停止。"
      exit 2
      ;;
  esac
}

memory_text() {
  if [[ "$OS_KIND" == "macos" ]]; then
    if command -v sysctl >/dev/null 2>&1; then
      local bytes
      bytes="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
      if [[ "$bytes" =~ ^[0-9]+$ && "$bytes" -gt 0 ]]; then
        awk -v b="$bytes" 'BEGIN {printf "%.1f GB", b/1024/1024/1024}'
        return
      fi
    fi
  elif [[ -r /proc/meminfo ]]; then
    awk '/MemTotal:/ {printf "%.1f GB", $2/1024/1024; exit}' /proc/meminfo
    return
  fi
  printf '未知'
}

disk_text() {
  df -h "$HOME" 2>/dev/null | awk 'NR==2 {print $4 " 可用"}' || printf '未知'
}

system_summary() {
  section "环境检测"
  say "系统：      ${OS_KIND}"
  say "架构：      ${ARCH_KIND}"
  say "内存：      $(memory_text)"
  say "磁盘：      $(disk_text)"
  say "包管理器：  ${PKG_MANAGER}"
  say "Shell：     ${SHELL:-unknown}"
  if command -v openclaw >/dev/null 2>&1; then
    say "OpenClaw：  $(openclaw --version 2>/dev/null || echo 已安装)"
  else
    say "OpenClaw：  未检测到本地 CLI"
  fi
  if command -v docker >/dev/null 2>&1; then
    say "Docker：    $(docker --version 2>/dev/null || echo 已安装)"
  else
    say "Docker：    未安装"
  fi
  if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    say "Compose：   $(docker compose version 2>/dev/null | head -n1)"
  else
    say "Compose：   未检测到 Docker Compose v2"
  fi
  say "Docker目录：${DOCKER_DIR}"
}

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    run_cmd "$@"
  elif command -v sudo >/dev/null 2>&1; then
    run_cmd sudo "$@"
  else
    error "该步骤需要管理员权限，但系统没有 sudo。"
    return 1
  fi
}

apt_update_once() {
  if [[ "$APT_UPDATED" -eq 0 ]]; then
    as_root apt-get update
    APT_UPDATED=1
  fi
}

install_packages() {
  local packages=("$@")
  case "$PKG_MANAGER" in
    apt)
      apt_update_once
      as_root apt-get install -y "${packages[@]}"
      ;;
    dnf) as_root dnf install -y "${packages[@]}" ;;
    yum) as_root yum install -y "${packages[@]}" ;;
    apk) as_root apk add --no-cache "${packages[@]}" ;;
    pacman) as_root pacman -Sy --noconfirm "${packages[@]}" ;;
    zypper) as_root zypper --non-interactive install "${packages[@]}" ;;
    brew) run_cmd brew install "${packages[@]}" ;;
    *)
      error "无法自动识别包管理器，请先手动安装：${packages[*]}"
      return 1
      ;;
  esac
}

ensure_command() {
  local cmd="$1" package="${2:-$1}"
  if command -v "$cmd" >/dev/null 2>&1; then
    return 0
  fi
  warn "缺少依赖：${cmd}"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    info "dry-run：实际执行时会尝试安装 ${package}。"
    return 0
  fi
  if confirm "是否自动安装 ${package}？" Y; then
    install_packages "$package"
  else
    return 1
  fi
  command -v "$cmd" >/dev/null 2>&1 || {
    error "安装后仍未找到命令：${cmd}"
    return 1
  }
}

network_check() {
  section "网络检查"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    info "dry-run：跳过真实联网探测；实际执行会检查 openclaw.ai、GitHub 和 GHCR。"
    return 0
  fi
  ensure_command curl curl || return 1
  local ok_count=0
  for url in "https://openclaw.ai/install.sh" "https://github.com/openclaw/openclaw" "https://ghcr.io"; do
    if curl -fsSI --max-time 8 "$url" >/dev/null 2>&1; then
      ok "可访问：${url}"
      ok_count=$((ok_count + 1))
    else
      warn "无法确认访问：${url}"
    fi
  done
  if [[ "$ok_count" -eq 0 ]]; then
    error "OpenClaw 官方站点、GitHub 与 GHCR 均不可达。请先检查 DNS、代理或服务器网络。"
    return 1
  fi
}

download_file() {
  local url="$1" target="$2"
  printf '%s$%s curl -fL --proto =https --tlsv1.2 %q -o %q\n' "$C_BLUE" "$C_RESET" "$url" "$target"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  curl -fL --proto '=https' --tlsv1.2 --retry 3 --connect-timeout 10 "$url" -o "$target"
}

print_term_guide() {
  section "进入官方向导前：英文术语速查"
  cat <<'EOF_GUIDE'
OpenClaw        = 项目/客户端名称（保持英文）
Provider        = 模型服务商，例如 OpenAI、Anthropic、xAI
Model           = 具体模型
Custom Provider = 自定义兼容接口 / 第三方 API
Gateway         = OpenClaw 的核心网关服务
Workspace       = Agent 工作目录
Channels        = Telegram / WhatsApp / Discord 等消息接入
Skills          = 技能与可选依赖
Daemon          = 后台常驻服务
Token           = Gateway 访问令牌
QuickStart      = 快速配置
Manual setup    = 完整手动配置
EOF_GUIDE
  say ""
  info "脚本会设置 OPENCLAW_LOCALE=zh-CN。OpenClaw 官方固定提示会使用简体中文；产品名、模型名、Provider/Channel ID 等官方仍保留英文。"
}

choose_local_onboarding() {
  print_term_guide
  say ""
  say "请选择配置方式："
  say "  1) 推荐配置：Classic QuickStart（保留必要选择，同时可继续配置 Channel/Skill/后台服务）"
  say "  2) 完整配置：Classic Manual（逐项设置 Workspace、模型、Gateway、Channel、Skill、Daemon）"
  say "  3) 新版简洁向导：Guided onboarding（适合桌面用户）"
  say "  4) 暂时跳过，稍后再配置"
  local choice
  read -r -p "请输入 [1-4]：" choice || choice="1"
  case "${choice:-1}" in
    1) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard --classic --flow quickstart ;;
    2) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard --classic --flow manual ;;
    3) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard ;;
    4) warn "已跳过配置。稍后可重新运行本脚本并选择“重新配置”。" ;;
    *) warn "输入无效，使用推荐配置。"; run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard --classic --flow quickstart ;;
  esac
}

install_local() {
  banner
  detect_platform
  require_supported_platform
  system_summary
  network_check || return 1

  if command -v openclaw >/dev/null 2>&1; then
    warn "检测到 OpenClaw 已安装：$(openclaw --version 2>/dev/null || true)"
    if confirm "是否跳过重复安装，直接进入中文重新配置？" Y; then
      choose_local_onboarding
      return 0
    fi
  fi

  section "本地安装"
  info "将下载 OpenClaw 官方安装器到临时文件，先落盘再执行；不会使用第三方二进制或镜像。"
  local tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/openclaw-install.XXXXXX")"
  download_file "$OPENCLAW_INSTALLER_URL" "$tmp"
  if [[ "$DRY_RUN" -eq 0 ]]; then
    chmod 700 "$tmp"
  fi
  run_cmd bash "$tmp" --no-onboard
  rm -f "$tmp" 2>/dev/null || true

  if [[ "$DRY_RUN" -eq 0 ]] && ! command -v openclaw >/dev/null 2>&1; then
    error "官方安装器执行结束，但当前 Shell 仍找不到 openclaw。常见原因是 PATH 尚未刷新。"
    warn "请新开一个终端后重新运行本脚本的 doctor；也可以检查 npm prefix -g 与 PATH。"
    return 1
  fi

  ok "OpenClaw 本地安装阶段完成。"
  choose_local_onboarding
  local_postcheck
}

local_postcheck() {
  section "安装后检查"
  if command -v openclaw >/dev/null 2>&1; then
    run_cmd openclaw --version || true
    run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw doctor || true
    run_cmd openclaw gateway status || true
    run_cmd openclaw health || true
    say ""
    info "Control UI 默认地址通常为：http://127.0.0.1:18789/"
  fi
}

wait_for_docker_desktop() {
  local i
  for i in $(seq 1 60); do
    if docker info >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

install_docker_engine_linux() {
  ensure_command curl curl || return 1
  section "安装 Docker Engine"
  warn "将从 Docker 官方地址 get.docker.com 下载官方安装脚本。"
  if ! confirm "继续安装 Docker Engine？" Y; then
    return 1
  fi
  local tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/get-docker.XXXXXX")"
  download_file "$DOCKER_INSTALLER_URL" "$tmp"
  if [[ "$DRY_RUN" -eq 0 ]]; then chmod 700 "$tmp"; fi
  as_root sh "$tmp"
  rm -f "$tmp" 2>/dev/null || true

  if command -v systemctl >/dev/null 2>&1; then
    as_root systemctl enable --now docker || true
  fi

  if [[ "$(id -u)" -ne 0 && -n "${USER:-}" ]]; then
    as_root usermod -aG docker "$USER" || true
    info "已把当前用户加入 docker 组。脚本会尝试用 sg docker 在当前会话立即继续。"
  fi
}

ensure_docker() {
  if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    info "dry-run：未检测到完整 Docker/Compose；实际执行时会进入对应平台的 Docker 安装/提示流程。"
    return 0
  fi

  if [[ "$OS_KIND" == "macos" ]]; then
    if ! command -v docker >/dev/null 2>&1; then
      warn "macOS 未检测到 Docker Desktop。"
      if command -v brew >/dev/null 2>&1 && confirm "是否通过 Homebrew 安装 Docker Desktop？" Y; then
        run_cmd brew install --cask docker
        if [[ "$DRY_RUN" -eq 0 ]]; then
          open -a Docker || true
          info "Docker Desktop 已启动，正在等待 Docker Engine 就绪..."
          if ! wait_for_docker_desktop; then
            error "Docker Desktop 尚未就绪。请完成 Docker Desktop 首次启动，然后重新运行 Docker 安装。"
            return 1
          fi
        fi
      else
        error "请先安装并启动 Docker Desktop，然后重新运行本脚本。"
        return 1
      fi
    fi
  elif [[ "$OS_KIND" == "wsl" ]]; then
    warn "在 WSL2 中，推荐优先使用 Docker Desktop 的 WSL Integration。"
    if ! command -v docker >/dev/null 2>&1; then
      if confirm "当前未检测到 Docker。是否仍尝试在此 WSL 发行版内安装 Docker Engine？" N; then
        install_docker_engine_linux
      else
        return 1
      fi
    fi
  else
    install_docker_engine_linux
  fi

  command -v docker >/dev/null 2>&1 || {
    error "Docker 安装后仍未找到 docker 命令。"
    return 1
  }
  docker compose version >/dev/null 2>&1 || {
    error "未检测到 Docker Compose v2。请确认安装的是官方 Docker Engine / Docker Desktop。"
    return 1
  }
}

init_docker_access() {
  DOCKER_ACCESS=""
  if [[ "$DRY_RUN" -eq 1 ]]; then
    DOCKER_ACCESS="direct"
    return 0
  fi
  if docker info >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    DOCKER_ACCESS="direct"
    return 0
  fi

  if [[ "$(id -u)" -eq 0 ]]; then
    error "root 用户仍无法连接 Docker daemon。请检查 Docker 服务状态。"
    return 1
  fi

  if command -v sg >/dev/null 2>&1 && command -v getent >/dev/null 2>&1 && getent group docker >/dev/null 2>&1; then
    if sg docker -c 'docker info >/dev/null 2>&1 && docker compose version >/dev/null 2>&1'; then
      DOCKER_ACCESS="sg"
      return 0
    fi
  fi

  error "当前 Shell 还没有 Docker 权限。"
  warn "如果 Docker 是刚安装的，请退出当前登录会话并重新登录，使 docker 组权限生效，然后重新运行本脚本。"
  return 1
}

docker_shell() {
  local cmd="$1"
  printf '%s$%s %s\n' "$C_BLUE" "$C_RESET" "$cmd"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  case "$DOCKER_ACCESS" in
    direct) bash -lc "$cmd" ;;
    sg) sg docker -c "$cmd" ;;
    *) error "Docker 权限模式未初始化。"; return 1 ;;
  esac
}

sync_openclaw_repo() {
  ensure_command git git || return 1
  mkdir -p "$(dirname "$DOCKER_DIR")"
  if [[ -d "$DOCKER_DIR/.git" ]]; then
    section "更新 OpenClaw 官方仓库"
    local remote
    remote="$(git -C "$DOCKER_DIR" remote get-url origin 2>/dev/null || true)"
    if [[ "$remote" != "$OPENCLAW_REPO_URL" && "$remote" != "https://github.com/openclaw/openclaw" && "$remote" != "git@github.com:openclaw/openclaw.git" ]]; then
      error "Docker 目录已是 Git 仓库，但 origin 不是 OpenClaw 官方仓库：${remote}"
      return 1
    fi
    run_cmd git -C "$DOCKER_DIR" fetch --prune origin
    run_cmd git -C "$DOCKER_DIR" pull --ff-only
  elif [[ -e "$DOCKER_DIR" ]]; then
    error "Docker 目录已存在但不是 Git 仓库：${DOCKER_DIR}"
    return 1
  else
    section "获取 OpenClaw 官方仓库"
    run_cmd git clone --depth 1 "$OPENCLAW_REPO_URL" "$DOCKER_DIR"
  fi
}

auto_timezone() {
  if [[ -n "${OPENCLAW_TZ:-}" ]]; then
    printf '%s' "$OPENCLAW_TZ"
    return
  fi
  if [[ -r /etc/timezone ]]; then
    tr -d '\r\n' </etc/timezone
    return
  fi
  if command -v timedatectl >/dev/null 2>&1; then
    local tz
    tz="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
    if [[ -n "$tz" ]]; then printf '%s' "$tz"; return; fi
  fi
  printf 'UTC'
}

docker_setup_base() {
  local tz qdir qimg qtz cmd
  tz="$(auto_timezone)"
  printf -v qdir '%q' "$DOCKER_DIR"
  printf -v qimg '%q' "$OPENCLAW_IMAGE"
  printf -v qtz '%q' "$tz"
  cmd="cd ${qdir} && OPENCLAW_IMAGE=${qimg} OPENCLAW_SKIP_ONBOARDING=1 OPENCLAW_TZ=${qtz} ./scripts/docker/setup.sh"
  docker_shell "$cmd"
}

print_docker_onboarding_note() {
  print_term_guide
  say ""
  info "Docker 模式由 Docker Compose 管理 Gateway，因此不会安装 systemd/LaunchAgent Daemon。"
  info "Gateway Token 由官方 Docker setup 生成并保存，九流脚本不会打印或收集你的 Token/API Key。"
}

docker_onboard() {
  print_docker_onboarding_note
  say ""
  say "请选择 Docker 内的中文配置方式："
  say "  1) 推荐配置：Classic QuickStart"
  say "  2) 完整配置：Classic Manual"
  say "  3) 暂时跳过"
  local choice qdir common cmd
  read -r -p "请输入 [1-3]：" choice || choice="1"
  printf -v qdir '%q' "$DOCKER_DIR"
  common="--mode local --no-install-daemon --gateway-auth token --gateway-token-ref-env OPENCLAW_GATEWAY_TOKEN --skip-ui --suppress-gateway-token-output"
  case "${choice:-1}" in
    1)
      cmd="cd ${qdir} && docker compose run --rm -e OPENCLAW_LOCALE=${OPENCLAW_LOCALE_VALUE} openclaw-cli onboard --classic --flow quickstart ${common}"
      docker_shell "$cmd"
      ;;
    2)
      cmd="cd ${qdir} && docker compose run --rm -e OPENCLAW_LOCALE=${OPENCLAW_LOCALE_VALUE} openclaw-cli onboard --classic --flow manual ${common}"
      docker_shell "$cmd"
      ;;
    3) warn "已跳过 Provider/模型配置。Gateway 可以启动，但在配置可用模型前不能正常完成 AI 请求。" ;;
    *) warn "输入无效，使用推荐配置。"; docker_onboard; return ;;
  esac

  cmd="cd ${qdir} && docker compose restart openclaw-gateway"
  docker_shell "$cmd" || true
}

install_docker() {
  banner
  detect_platform
  require_supported_platform
  system_summary
  network_check || return 1
  ensure_command git git || return 1
  ensure_docker || return 1
  init_docker_access || return 1
  sync_openclaw_repo || return 1

  section "Docker 部署说明"
  say "镜像：${OPENCLAW_IMAGE}"
  say "架构：${ARCH_KIND}（由 Docker manifest 自动选择匹配的 amd64/arm64 镜像）"
  say "目录：${DOCKER_DIR}"
  warn "Docker 官方配置默认让容器内 Gateway 以 LAN 模式监听，并使用 Token 鉴权。不要把 18789 端口在无额外保护的情况下直接暴露到公网。"
  if ! confirm "继续使用 OpenClaw 官方预构建镜像部署？" Y; then
    return 0
  fi

  docker_setup_base
  ok "OpenClaw Docker 基础环境已启动。"
  docker_onboard
  docker_postcheck
}

docker_postcheck() {
  section "Docker 安装后检查"
  local qdir
  printf -v qdir '%q' "$DOCKER_DIR"
  docker_shell "cd ${qdir} && docker compose ps" || true
  docker_shell "cd ${qdir} && docker compose run --rm openclaw-cli doctor --json" || true
  say ""
  info "Control UI 默认地址：http://127.0.0.1:18789/"
  info "如果在远程服务器上使用，请优先通过 SSH 隧道、Tailscale 或受保护的反向代理访问，不要裸露管理入口。"
}

choose_install() {
  banner
  detect_platform
  require_supported_platform
  system_summary
  say ""
  say "请选择部署方式："
  say "  1) 本地安装（调用 OpenClaw 官方 install.sh，推荐桌面/普通 Linux）"
  say "  2) Docker 安装（官方 GitHub + GHCR 镜像，推荐隔离部署/VPS）"
  say "  0) 返回"
  local choice
  read -r -p "请输入 [0-2]：" choice || true
  case "$choice" in
    1) install_local ;;
    2) install_docker ;;
    0) return 0 ;;
    *) warn "无效选择。" ;;
  esac
}

update_local() {
  if ! command -v openclaw >/dev/null 2>&1; then
    error "未检测到本地 OpenClaw CLI。"
    return 1
  fi
  section "本地版更新预览"
  run_cmd openclaw update --dry-run || true
  if confirm "确认执行 openclaw update？" N; then
    run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw update
    run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw doctor || true
    run_cmd openclaw gateway status || true
  fi
}

update_docker() {
  detect_platform
  require_supported_platform
  ensure_docker || return 1
  init_docker_access || return 1
  sync_openclaw_repo || return 1
  section "Docker 版更新"
  info "将保留 ~/.openclaw 状态与 Workspace，拉取官方 latest 镜像并重新运行官方 setup（跳过 onboarding）。"
  if ! confirm "继续更新 Docker 版 OpenClaw？" N; then return 0; fi
  docker_setup_base
  docker_postcheck
}

update_menu() {
  detect_platform
  local has_local=0 has_docker=0
  command -v openclaw >/dev/null 2>&1 && has_local=1
  [[ -d "$DOCKER_DIR/.git" ]] && has_docker=1
  if [[ "$has_local" -eq 1 && "$has_docker" -eq 0 ]]; then update_local; return; fi
  if [[ "$has_docker" -eq 1 && "$has_local" -eq 0 ]]; then update_docker; return; fi
  say "请选择要更新的部署："
  say "  1) 本地版"
  say "  2) Docker 版"
  local c
  read -r -p "请输入 [1-2]：" c || true
  case "$c" in 1) update_local ;; 2) update_docker ;; *) warn "取消。" ;; esac
}

configure_local() {
  if ! command -v openclaw >/dev/null 2>&1; then error "未检测到本地 OpenClaw。"; return 1; fi
  print_term_guide
  say ""
  say "  1) 重新配置模型 / Provider（onboard）"
  say "  2) 完整手动配置（classic manual）"
  say "  3) 其它设置（configure）"
  local c
  read -r -p "请输入 [1-3]：" c || true
  case "$c" in
    1) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard ;;
    2) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw onboard --classic --flow manual ;;
    3) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw configure ;;
    *) warn "取消。" ;;
  esac
}

configure_docker() {
  detect_platform
  ensure_docker || return 1
  init_docker_access || return 1
  [[ -d "$DOCKER_DIR/.git" ]] || { error "未找到 Docker 部署目录。"; return 1; }
  docker_onboard
  docker_postcheck
}

configure_menu() {
  local has_local=0 has_docker=0
  command -v openclaw >/dev/null 2>&1 && has_local=1
  [[ -d "$DOCKER_DIR/.git" ]] && has_docker=1
  if [[ "$has_local" -eq 1 && "$has_docker" -eq 0 ]]; then configure_local; return; fi
  if [[ "$has_docker" -eq 1 && "$has_local" -eq 0 ]]; then configure_docker; return; fi
  say "请选择部署：1) 本地版  2) Docker 版"
  local c; read -r -p "请输入 [1-2]：" c || true
  case "$c" in 1) configure_local ;; 2) configure_docker ;; *) warn "取消。" ;; esac
}

port_check() {
  section "端口检查"
  if command -v ss >/dev/null 2>&1; then
    ss -lntp 2>/dev/null | grep -E '(:18789\b|Local Address)' || warn "未在 ss 输出中看到 18789 监听。"
  elif command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP:18789 -sTCP:LISTEN 2>/dev/null || warn "未看到 18789 监听。"
  else
    warn "系统没有 ss/lsof，跳过端口监听检查。"
  fi
}

doctor_all() {
  banner
  detect_platform
  system_summary
  network_check || true
  port_check

  if command -v openclaw >/dev/null 2>&1; then
    section "本地 OpenClaw 诊断"
    run_cmd openclaw --version || true
    run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw doctor || true
    run_cmd openclaw gateway status || true
    run_cmd openclaw health || true
  fi

  if [[ -d "$DOCKER_DIR/.git" ]] && command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    section "Docker OpenClaw 诊断"
    if init_docker_access; then
      local qdir
      printf -v qdir '%q' "$DOCKER_DIR"
      docker_shell "cd ${qdir} && docker compose ps" || true
      docker_shell "cd ${qdir} && docker compose run --rm openclaw-cli doctor --json" || true
    fi
  fi

  section "诊断说明"
  info "本脚本不会读取或打印 .env 中的 Gateway Token、模型 API Key、Cookie 等敏感值。"
}

status_all() {
  banner
  detect_platform
  system_summary
  if command -v openclaw >/dev/null 2>&1; then
    section "本地版状态"
    run_cmd openclaw gateway status || true
    run_cmd openclaw health || true
  fi
  if [[ -d "$DOCKER_DIR/.git" ]] && command -v docker >/dev/null 2>&1; then
    if init_docker_access; then
      local qdir
      printf -v qdir '%q' "$DOCKER_DIR"
      section "Docker 版状态"
      docker_shell "cd ${qdir} && docker compose ps" || true
    fi
  fi
  say ""
  info "Control UI 默认：http://127.0.0.1:18789/"
}

remove_local_cli_if_owned() {
  if ! command -v openclaw >/dev/null 2>&1; then return 0; fi
  if command -v npm >/dev/null 2>&1 && npm list -g --depth=0 openclaw >/dev/null 2>&1; then
    if confirm "检测到 npm 全局安装的 OpenClaw CLI，是否一并 npm rm -g openclaw？" N; then
      run_cmd npm rm -g openclaw
    fi
    return
  fi
  if command -v pnpm >/dev/null 2>&1 && pnpm list -g --depth=0 2>/dev/null | grep -qE '(^|[[:space:]])openclaw(@|[[:space:]]|$)'; then
    if confirm "检测到 pnpm 全局 OpenClaw，是否一并移除？" N; then run_cmd pnpm remove -g openclaw; fi
    return
  fi
  if command -v bun >/dev/null 2>&1 && bun pm ls -g 2>/dev/null | grep -q 'openclaw'; then
    if confirm "检测到 Bun 全局 OpenClaw，是否一并移除？" N; then run_cmd bun remove -g openclaw; fi
    return
  fi
  warn "CLI 仍存在，但无法安全确认它属于哪个安装器。为避免误删共享 Node/自定义 checkout，脚本保留它。"
}

uninstall_local() {
  if ! command -v openclaw >/dev/null 2>&1; then error "未检测到本地 OpenClaw。"; return 1; fi
  section "本地版卸载"
  say "  1) 只卸载 Gateway 后台服务，保留配置/Workspace"
  say "  2) 完整卸载 OpenClaw 状态、Workspace、App（先 dry-run，再二次确认）"
  say "  0) 取消"
  local c phrase
  read -r -p "请输入 [0-2]：" c || true
  case "$c" in
    1) run_cmd env OPENCLAW_LOCALE="$OPENCLAW_LOCALE_VALUE" openclaw uninstall --service ;;
    2)
      run_cmd openclaw uninstall --dry-run --all || true
      read -r -p "如确认完整删除，请输入 DELETE：" phrase || true
      if [[ "$phrase" == "DELETE" ]]; then
        run_cmd openclaw uninstall --all --yes --non-interactive
        remove_local_cli_if_owned
      else
        warn "未确认，取消完整卸载。"
      fi
      ;;
    *) warn "取消。" ;;
  esac
}

uninstall_docker() {
  detect_platform
  ensure_docker || return 1
  init_docker_access || return 1
  [[ -d "$DOCKER_DIR/.git" ]] || { error "未找到 Docker 部署目录。"; return 1; }
  section "Docker 版卸载"
  say "  1) 仅停止并删除容器/网络，保留 ~/.openclaw 和仓库目录"
  say "  2) 删除容器 + 本脚本管理的 OpenClaw 官方仓库目录，仍保留 ~/.openclaw 数据"
  say "  3) 完整删除容器 + 仓库目录 + ~/.openclaw（危险）"
  say "  0) 取消"
  local c qdir phrase
  read -r -p "请输入 [0-3]：" c || true
  printf -v qdir '%q' "$DOCKER_DIR"
  case "$c" in
    1) docker_shell "cd ${qdir} && docker compose down" ;;
    2)
      docker_shell "cd ${qdir} && docker compose down"
      if confirm "确认删除仓库目录 ${DOCKER_DIR}？" N; then run_cmd rm -rf "$DOCKER_DIR"; fi
      ;;
    3)
      warn "完整删除会移除 ~/.openclaw 中的配置、会话和默认 Workspace。"
      read -r -p "如确认永久删除，请输入 DELETE：" phrase || true
      if [[ "$phrase" == "DELETE" ]]; then
        docker_shell "cd ${qdir} && docker compose down"
        run_cmd rm -rf "$DOCKER_DIR"
        run_cmd rm -rf "${OPENCLAW_STATE_DIR:-$HOME/.openclaw}"
      else
        warn "未确认，取消完整卸载。"
      fi
      ;;
    *) warn "取消。" ;;
  esac
}

uninstall_menu() {
  local has_local=0 has_docker=0
  command -v openclaw >/dev/null 2>&1 && has_local=1
  [[ -d "$DOCKER_DIR/.git" ]] && has_docker=1
  if [[ "$has_local" -eq 1 && "$has_docker" -eq 0 ]]; then uninstall_local; return; fi
  if [[ "$has_docker" -eq 1 && "$has_local" -eq 0 ]]; then uninstall_docker; return; fi
  say "请选择部署：1) 本地版  2) Docker 版"
  local c; read -r -p "请输入 [1-2]：" c || true
  case "$c" in 1) uninstall_local ;; 2) uninstall_docker ;; *) warn "取消。" ;; esac
}

main_menu() {
  while true; do
    banner
    detect_platform
    system_summary
    say ""
    say "请选择功能："
    say "  1) 安装 OpenClaw"
    say "  2) 更新 OpenClaw"
    say "  3) 中文重新配置"
    say "  4) Doctor / 环境诊断"
    say "  5) 查看运行状态"
    say "  6) 卸载"
    say "  7) 查看环境信息"
    say "  0) 退出"
    local choice
    read -r -p "请输入 [0-7]：" choice || choice="0"
    case "$choice" in
      1) choose_install ;;
      2) update_menu ;;
      3) configure_menu ;;
      4) doctor_all ;;
      5) status_all ;;
      6) uninstall_menu ;;
      7) system_summary ;;
      0) say "已退出。"; break ;;
      *) warn "无效选择。" ;;
    esac
    pause_enter
  done
}

usage() {
  cat <<EOF_USAGE
${PROJECT_NAME} v${VERSION}

用法：
  bash openclaw-easy.sh                    # 交互式中文菜单
  bash openclaw-easy.sh install            # 选择本地 / Docker
  bash openclaw-easy.sh install-local      # 本地安装
  bash openclaw-easy.sh install-docker     # Docker 安装
  bash openclaw-easy.sh update             # 更新
  bash openclaw-easy.sh configure          # 中文重新配置
  bash openclaw-easy.sh doctor             # 诊断
  bash openclaw-easy.sh status             # 状态
  bash openclaw-easy.sh uninstall          # 卸载
  bash openclaw-easy.sh env                # 环境检测

全局参数：
  --dry-run    仅显示关键执行命令，不做修改
  --yes        对普通确认自动回答 Yes；危险完整删除仍保留显式 DELETE 语义
  -h, --help   显示帮助

支持：Linux / macOS / WSL2；CPU 架构 amd64 / arm64。
原生 Windows 当前请使用 OpenClaw 官方 install.ps1 或 Windows Hub。
EOF_USAGE
}

main() {
  local command=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --yes) ASSUME_YES=1; shift ;;
      -h|--help) usage; return 0 ;;
      *) command="$1"; shift; break ;;
    esac
  done

  mkdir -p "$LOG_DIR" 2>/dev/null || true
  detect_platform

  case "$command" in
    "") main_menu ;;
    install) choose_install ;;
    install-local) install_local ;;
    install-docker) install_docker ;;
    update) update_menu ;;
    configure) configure_menu ;;
    doctor) doctor_all ;;
    status) status_all ;;
    uninstall) uninstall_menu ;;
    env) banner; system_summary ;;
    help) usage ;;
    *) error "未知命令：$command"; usage; return 2 ;;
  esac
}

main "$@"
