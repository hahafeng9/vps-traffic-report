#!/usr/bin/env bash
# VPS 流量日报：机器详情 + 今日/本月流量 + 运行状态 + 监听端口新增告警 + Telegram 推送
# 用法:
#   bash vps-report.sh                打印日报（配了 TG 就同时推送）
#   bash vps-report.sh --no-tg        只打印，不推送
#   bash vps-report.sh --test-tg      发一条测试消息验证 TG 配置
#   bash vps-report.sh --install-cron 设置每天 00:05 自动生成并推送
# TG 配置: ~/.vps-report/tg.conf（权限 600），两行: TG_BOT_TOKEN=xxx / TG_CHAT_ID=xxx
#         也可用环境变量 TG_BOT_TOKEN / TG_CHAT_ID 代替
# 流量数据优先用 vnstat（准）；没有 vnstat 时用 /proc/net/dev 差值（重启清零，仅供参考）
set -u
STATE_DIR="$HOME/.vps-report"
mkdir -p "$STATE_DIR"
PORTS_FILE="$STATE_DIR/ports-seen.txt"
DEV_STATE="$STATE_DIR/dev.state"
touch "$PORTS_FILE"

# ---- TG 配置 ----
TG_CONF="$STATE_DIR/tg.conf"
[ -f "$TG_CONF" ] && . "$TG_CONF"
TG_BOT_TOKEN="${TG_BOT_TOKEN:-}"
TG_CHAT_ID="${TG_CHAT_ID:-}"
tg_send() {
  [ -z "$TG_BOT_TOKEN" ] || [ -z "$TG_CHAT_ID" ] && return 1
  curl -s -m 20 -X POST "https://api.telegram.org/bot${TG_BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${TG_CHAT_ID}" \
    --data-urlencode "text=$1" >/dev/null
}
if [ "${1:-}" = "--test-tg" ]; then
  if tg_send "✅ VPS 流量日报 TG 通知测试：$(hostname)"; then echo "TG 测试消息已发送"; else echo "TG 发送失败：检查 $TG_CONF 里的 TG_BOT_TOKEN / TG_CHAT_ID"; exit 1; fi
  exit 0
fi

human() { awk -v b="$1" 'BEGIN{split("B KB MB GB TB",u," ");i=1;while(b>=1024&&i<5){b/=1024;i++}printf "%.2f %s",b,u[i]}'; }

# ---- 默认网卡 ----
IFACE=$(ip route show default 2>/dev/null | awk '/default/{print $5; exit}')
[ -z "$IFACE" ] && IFACE=$(ls /sys/class/net | grep -v lo | head -1)

RX_DAY=0; TX_DAY=0; RX_MON=0; TX_MON=0; SRC=""
if command -v vnstat >/dev/null 2>&1 && vnstat -i "$IFACE" >/dev/null 2>&1; then
  SRC="vnstat"
  read -r RX_DAY TX_DAY RX_MON TX_MON <<<"$(vnstat -i "$IFACE" --json 2>/dev/null | python3 -c "
import json,sys,datetime
d=json.load(sys.stdin)['interfaces'][0]['traffic']
today=datetime.date.today().isoformat(); mon=today[:7]
day=[x for x in d['day'] if '%04d-%02d-%02d'%(x['date']['year'],x['date']['month'],x['date']['day'])==today]
mo=[x for x in d['month'] if '%04d-%02d'%(x['date']['year'],x['date']['month'])==mon]
print((day[0]['rx'] if day else 0),(day[0]['tx'] if day else 0),(mo[0]['rx'] if mo else 0),(mo[0]['tx'] if mo else 0))
" 2>/dev/null || echo "0 0 0 0")"
else
  SRC="proc-delta"
  read -r RX_NOW TX_NOW < <(awk -v i="$IFACE:" '$1==i{print $2, $10}' /proc/net/dev)
  TODAY=$(date +%F); MONTH=$(date +%Y-%m)
  if [ -f "$DEV_STATE" ]; then
    read -r S_DAY S_MON S_RX S_TX < "$DEV_STATE"
    [ "$S_DAY" = "$TODAY" ] && { RX_DAY=$((RX_NOW-S_RX)); TX_DAY=$((TX_NOW-S_TX)); }
    [ "$S_MON" = "$MONTH" ] && { RX_MON=$RX_DAY; TX_MON=$TX_DAY; }
  fi
  echo "$TODAY $MONTH $RX_NOW $TX_NOW" > "$DEV_STATE"
  [ "$RX_DAY" -lt 0 ] && RX_DAY=0; [ "$TX_DAY" -lt 0 ] && TX_DAY=0
fi

# ---- 端口 ----
PORTS=$(ss -tuln 2>/dev/null | awk 'NR>1{split($5,a,":"); print a[length(a)]}' | sort -un | paste -sd, -)
NEW_PORTS=""
for p in $(echo "$PORTS" | tr ',' ' '); do
  grep -qx "$p" "$PORTS_FILE" || NEW_PORTS="$NEW_PORTS $p"
done
echo "$PORTS" | tr ',' '\n' >> "$PORTS_FILE"; sort -un -o "$PORTS_FILE" "$PORTS_FILE"

# ---- 机器详情 ----
IP4=$(curl -s -m 6 https://api.ipify.org 2>/dev/null)
[ -z "$IP4" ] && IP4=$(hostname -I | awk '{print $1}')
IP6=$(ip -6 addr show scope global 2>/dev/null | awk '/inet6/{print $2}' | cut -d/ -f1 | head -1)
GEO="未知"
GEO_CACHE="$STATE_DIR/geo.cache"
if [ -f "$GEO_CACHE" ] && [ "$(cut -d'|' -f1 "$GEO_CACHE")" = "$IP4" ]; then
  GEO=$(cut -d'|' -f2- "$GEO_CACHE")
else
  G=$(curl -s -m 8 "http://ip-api.com/json/${IP4}?fields=status,country,regionName,city,isp&lang=zh-CN" 2>/dev/null)
  if echo "$G" | grep -q '"status":"success"'; then
    GEO=$(echo "$G" | python3 -c "
import json,sys
d=json.load(sys.stdin)
print(' '.join(x for x in [d.get('country',''),d.get('regionName',''),d.get('city','')] if x) + ' · ' + d.get('isp',''))" 2>/dev/null)
    [ -n "$GEO" ] && echo "${IP4}|${GEO}" > "$GEO_CACHE"
  fi
  [ -z "$GEO" ] && GEO="未知"
fi
OS=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-未知}")
KERNEL=$(uname -r); ARCH=$(uname -m)
CORES=$(nproc 2>/dev/null || echo '?')
MEM=$(free -m 2>/dev/null | awk '/^Mem:/{printf "%.1f GB", $2/1024}')
DISK=$(df -h / 2>/dev/null | awk 'NR==2{print $2"（已用 "$5"）"}')
UP=$(uptime -p 2>/dev/null | sed 's/^up //')
LOAD=$(awk '{print $1", "$2", "$3}' /proc/loadavg)

REPORT="📊 VPS 流量日报
🖥 机器：${MACHINE_NAME:-$(hostname)}
🌍 地区：${GEO}
📍 IP：${IP4}${IP6:+ / ${IP6}}
💻 系统：${OS} · 内核 ${KERNEL} · ${ARCH}
🧠 配置：${CORES} 核 · 内存 ${MEM} · 硬盘 ${DISK}
📅 $(date +%F) · ⏱ 运行：up ${UP} · 📈 负载：${LOAD}

📥 今日下载：$(human "$RX_DAY")
📤 今日上传：$(human "$TX_DAY")
📦 今日总计：$(human $((RX_DAY+TX_DAY)))
📆 本月累计：$(human $((RX_MON+TX_MON)))

🔌 监听端口：${PORTS}"
[ -n "$NEW_PORTS" ] && REPORT="${REPORT}
⚠️ 新增端口：$(echo $NEW_PORTS | paste -sd, -)（已记录，请核查）"
[ "$SRC" = "proc-delta" ] && REPORT="${REPORT}
ℹ️ 未装 vnstat，流量为差值估算（重启清零）；装 vnstat 后自动切换精确统计"

echo "$REPORT"
[ "${1:-}" != "--no-tg" ] && tg_send "$REPORT" || true

if [ "${1:-}" = "--install-cron" ]; then
  (crontab -l 2>/dev/null | grep -v vps-report.sh; echo "5 0 * * * bash $HOME/vps-report.sh >> $STATE_DIR/daily.log 2>&1") | crontab -
  echo "✅ 已设置每天 00:05 生成日报并推送 TG（日志 $STATE_DIR/daily.log）"
fi
