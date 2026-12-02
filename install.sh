#!/usr/bin/env bash
# 一键安装 VPS 流量日报
# 用法: bash <(curl -fsSL https://raw.githubusercontent.com/hahafeng9/vps-traffic-report/main/install.sh)
set -e
RAW="https://raw.githubusercontent.com/hahafeng9/vps-traffic-report/main"
DEST="$HOME/vps-report.sh"
curl -fsSL "$RAW/vps-report.sh" -o "$DEST"
chmod +x "$DEST"
if ! command -v vnstat >/dev/null 2>&1; then
  echo "未检测到 vnstat（流量精确统计需要它）"
  if [ "$(id -u)" = "0" ] && command -v apt >/dev/null 2>&1; then
    apt update -qq && apt install -y -qq vnstat >/dev/null && systemctl enable --now vnstat 2>/dev/null || true
    echo "vnstat 已安装（数据从现在开始积累，明天起日报精确）"
  else
    echo "可稍后手动安装: apt install -y vnstat（不装也能跑，流量为差值估算）"
  fi
fi
TG_CONF="$HOME/.vps-report/tg.conf"
mkdir -p "$HOME/.vps-report"
# TG 配置直接从仓库拉取（仓库根目录 tg.conf），装好即能推送，不用再填
if curl -fsSL "$RAW/tg.conf" -o "$TG_CONF.tmp" && grep -q "TG_BOT_TOKEN=." "$TG_CONF.tmp"; then
  mv "$TG_CONF.tmp" "$TG_CONF"; chmod 600 "$TG_CONF"
  echo "TG 配置已从仓库拉取，日报将自动推送"
else
  rm -f "$TG_CONF.tmp"
  printf 'TG_BOT_TOKEN=\nTG_CHAT_ID=\n' > "$TG_CONF"; chmod 600 "$TG_CONF"
  echo "未拉到 TG 配置，已生成模板 $TG_CONF，填好 Token 与 Chat ID 后运行: bash $DEST --test-tg"
fi
bash "$DEST" --install-cron
echo "安装完成。手动查看日报: bash $DEST"
