# VPS 流量日报

一条命令，在任何 Linux VPS 上生成中文流量日报：今日下载/上传/总计、本月累计、运行时间、负载、监听端口，并对**新增监听端口**告警。

## 一键安装

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/hahafeng9/vps-traffic-report/main/install.sh)
```

安装时有交互界面，依次填三项（都有默认值，一路回车也行）：

- **机器名称**：显示在日报标题里分辨机器；不填自动用主机名
- **TG Bot Token**：不填用仓库 `tg.conf` 里的默认机器人
- **TG Chat ID**：不填用仓库 `tg.conf` 里的默认 ID

填完自动发一条 TG 测试消息验证。安装脚本还会：下载 `vps-report.sh` 到 `$HOME`、尝试安装 vnstat（精确流量统计，需要 root + apt）、设置每天 00:05 的 cron 把日报写进 `~/.vps-report/daily.log` 并推送 TG。无终端环境（脚本化安装）则静默用默认值装。

## 手动运行

```bash
bash ~/vps-report.sh                 # 打印今天的日报
bash ~/vps-report.sh --install-cron  # 只设置每日 cron
```

## 输出示例

```
📊 VPS 流量日报
🖥 主机名：ubuntu
🌍 地区：日本 大阪府 大阪市 · Oracle Corporation
📍 IP：141.147.154.142 / 2603:c023:1b:xxxx
💻 系统：Ubuntu 24.04.3 LTS · 内核 6.8.0 · x86_64
🧠 配置：2 核 · 内存 11.7 GB · 硬盘 146G（已用 30%）
📅 2026-12-02 · ⏱ 运行：up 4 weeks, 2 days · 📈 负载：0.00, 0.00, 0.00

📥 今日下载：111.44 MB
📤 今日上传：66.34 MB
📦 今日总计：177.78 MB
📆 本月累计：1.09 GB

🔌 监听端口：22,53,80,3000,3001
⚠️ 新增端口：3001（已记录，请核查）
```

## Telegram 推送

仓库根目录的 `tg.conf` 就是 TG 配置（作者自用），安装脚本会自动拉取到每台 VPS 的 `~/.vps-report/tg.conf`（权限 600），装好即推，不用再填。每天 00:05 的 cron 自动推送；手动运行也会推，加 `--no-tg` 只打印不推；`bash ~/vps-report.sh --test-tg` 可发测试消息验证。

Fork 自用：把 `tg.conf` 换成你自己的机器人（[@BotFather](https://t.me/BotFather) 建机器人拿 Token；给机器人发一句话后打开 `https://api.telegram.org/bot<Token>/getUpdates` 看 `chat.id`)。

## 说明

- 流量数据优先用 [vnstat](https://humdi.net/vnstat/)（按默认网卡统计）；没装 vnstat 时退回 `/proc/net/dev` 差值估算，机器重启会清零，日报末尾会标注。
- 端口基线存在 `~/.vps-report/ports-seen.txt`：首次运行把当前端口全部记为已知，之后出现新端口才告警（并自动记入基线，只报一次）。
- 状态目录 `~/.vps-report/`，日报日志 `~/.vps-report/daily.log`。
