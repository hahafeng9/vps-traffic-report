#!/usr/bin/env bash
# 一键安装 VPS 流量日报（交互式：装的时候填 TG 信息和机器名，机器名不填自动用主机名）
# 用法: bash <(curl -fsSL https://raw.githubusercontent.com/hahafeng9/vps-traffic-report/main/install.sh)
set -e
RAW="https://raw.githubusercontent.com/hahafeng9/vps-traffic-report/main"
DEST="$HOME/vps-report.sh"
STATE_DIR="$HOME/.vps-report"
TG_CONF="$STATE_DIR/tg.conf"
mkdir -p "$STATE_DIR"
curl -fsSL "$RAW/vps-report.sh" -o "$DEST"
chmod +x "$DEST"

# ---- 默认值：本机已有配置 > 仓库 tg.conf ----
DEF_TOKEN=""; DEF_CHAT=""; DEF_NAME=""
[ -f "$TG_CONF" ] && { . "$TG_CONF"; DEF_TOKEN="$TG_BOT_TOKEN"; DEF_CHAT="$TG_CHAT_ID"; DEF_NAME="${MACHINE_NAME:-}"; }
if [ -z "$DEF_TOKEN" ] && curl -fsSL "$RAW/tg.conf" -o /tmp/vps-tg-default.conf 2>/dev/null; then
  . /tmp/vps-tg-default.conf; DEF_TOKEN="$TG_BOT_TOKEN"; DEF_CHAT="$TG_CHAT_ID"; rm -f /tmp/vps-tg-default.conf
fi
[ -z "$DEF_NAME" ] && DEF_NAME=$(hostname)

# ---- 交互填写（有终端才问；无终端用默认值静默装）----
TOKEN="$DEF_TOKEN"; CHAT="$DEF_CHAT"; NAME="$DEF_NAME"
TTY_IN=""
[ -t 0 ] && TTY_IN="/dev/stdin"
[ -z "$TTY_IN" ] && [ -e /dev/tty ] && TTY_IN="/dev/tty"
if [ -n "$TTY_IN" ]; then
  echo "=== VPS 流量日报安装 ==="
  printf "机器名称（回车 = %s）: " "$DEF_NAME"; read -r NAME < "$TTY_IN" || NAME=""
  [ -z "$NAME" ] && NAME="$DEF_NAME"
  printf "TG Bot Token（回车 = 用默认）: "; read -r TOKEN < "$TTY_IN" || TOKEN=""
  [ -z "$TOKEN" ] && TOKEN="$DEF_TOKEN"
  printf "TG Chat ID（回车 = 用默认）: "; read -r CHAT < "$TTY_IN" || CHAT=""
  [ -z "$CHAT" ] && CHAT="$DEF_CHAT"
fi
printf 'TG_BOT_TOKEN=%s\nTG_CHAT_ID=%s\nMACHINE_NAME=%s\n' "$TOKEN" "$CHAT" "$NAME" > "$TG_CONF"
chmod 600 "$TG_CONF"
echo "配置已写入 $TG_CONF（机器名: $NAME）"

if ! command -v vnstat >/dev/null 2>&1; then
  echo "未检测到 vnstat（流量精确统计需要它）"
  if [ "$(id -u)" = "0" ] && command -v apt >/dev/null 2>&1; then
    apt update -qq && apt install -y -qq vnstat >/dev/null && systemctl enable --now vnstat 2>/dev/null || true
    echo "vnstat 已安装（数据从现在开始积累，明天起日报精确）"
  else
    echo "可稍后手动安装: apt install -y vnstat（不装也能跑，流量为差值估算）"
  fi
fi
bash "$DEST" --install-cron
if [ -n "$TOKEN" ] && [ -n "$CHAT" ]; then
  bash "$DEST" --test-tg && echo "TG 测试消息已发送，去 Telegram 看一下" || echo "TG 测试发送失败，检查 Token/Chat ID"
fi
echo "安装完成。手动查看日报: bash $DEST"
