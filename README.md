# linuxjihuo V4.2

Linux 上的「未激活」水印与 `slmgr` 模拟器（自娱自乐）。不修改系统授权机制，不涉及真实激活。

## 安装 / 卸载

```bash
sudo bash setup.sh              # 安装
sudo bash setup.sh --uninstall  # 卸载（会先 chattr -i）
```

## 功能（V4.1pro1228）

- 桌面水印：`Linux 未激活 · 请激活 Ubuntu`（透明背景），固定 189x89 在屏幕右下（距底 32px，不贴底）
- **点击穿透**：水印窗口输入区域为空（X11 ShapeInput 空 region），不挡桌面图标和点击
- **第二阶段只加企鹅**：120 秒后只显示生气 Tux（75% 不透明度），窗口高度不变、文字位置不动
- **激活状态重启后保留**：有效激活哈希同时写入 `/run/watermark/hidden` 与 `/etc/watermark/hidden`；重启后 `/run` 清空，仍从 `/etc` 读到激活
- **登录界面水印**：`gdm-watermark.service` 在 GDM 登录界面（无用户会话时）用 `--login` 模式在 greeter 的显示上显示水印
- 终端提示：交互式命令前显示状态（激活后不输出，未激活红色）
- `slmgr`：模拟 Windows 激活命令；`/ipk` 用密钥，`/stopp` 清理
- 60 秒（`/rearm`）后水印恢复；水印重新显示 120 秒后出现生气 Tux
- 看门狗：文件/进程/服务自动恢复（隐藏名 `.wmdaemon.sh`、多副本、systemd service/timer、cron、bashrc 钩子、polkit 规则自愈）
- 启动保护：`wm-rootguard.service` 开机从备份恢复缺失文件并锁定；`wm-lockfree.service` 开机重新加 `chattr +i`
- 停止开关：`/etc/watermark/stopp`、`/nojihuo`、`/nojh`（文件或目录均可）

## 免密启动看门狗

普通用户执行 `systemctl start wm-watchdog` 不应弹认证。项目提供两种机制：

1. **polkit 规则**：`polkit/49-wm-watchdog.rules` → `/etc/polkit-1/rules.d/49-wm-watchdog.rules`，允许 `yueming` 对该服务的 `start` 直接放行（无需 sudo）。
2. **sudoers 免密**：`polkit/sudoers-wm-watchdog` → `/etc/sudoers.d/wm-watchdog`，允许 `yueming` 免密执行 `sudo systemctl start/stop/restart/status wm-watchdog`。

`setup.sh` 会安装这两个文件；用户名不是 `yueming` 时，改规则和 sudoers 里的用户名。

## 激活密钥

`slmgr /ipk <key>` 接受：

- 本机 UUID：`/etc/machine-id`（或 `/var/lib/dbus/machine-id`、`/sys/class/dmi/id/product_uuid`）
- 系统标识：`ubuntu`、`debian`、`linux`

激活文件 `/run/watermark/hidden`（及 `/etc/watermark/hidden`）**内容必须是对应密钥的 SHA-256**；仅存在空文件不算激活。

```bash
slmgr /ipk "$(cat /etc/machine-id)"
slmgr /ipk ubuntu   # 或 debian / linux
slmgr /dlv
slmgr /rearm        # 60 秒后恢复水印
```

## 文件

```
wm-watermark.py            水印脚本（透明背景 + 点击穿透 + 固定位置 + 生气 Tux）
gdm-watermark.sh           登录界面（GDM）水印守护
.wmdaemon.sh               看门狗（内嵌水印源码，支持 lock/guard）
slmgr                      加密后的 slmgr 二进制（shc）
slmgr.sh                   slmgr 源码
angry-tux.png              生气的 Tux 图像
bashrc-watermark.snippet   bashrc 终端提示段
units/                     systemd service（wm-watchdog / guard / gdm-watermark / wm-rootguard / wm-lockfree）
polkit/                    polkit 规则 + sudoers 免密
wm-watchdog.cron           cron 兜底
linux-watermark.desktop    autostart
setup.sh                   安装/卸载
```

## 说明

- `slmgr` 用 `shc` 编译为 ELF 二进制，避免直接以明文脚本形式分发；其源码在 `slmgr.sh`。
- `linuxjihuo-v4.1-pro` 是源码仓库，若要复现加密版可安装 `shc` 后执行：
  `shc -f slmgr.sh -o slmgr -r`

## 许可证

MIT License（见 `LICENSE`）。

> 与 Microsoft、Ubuntu 或任何厂商无关。`slmgr` 仅作为 Linux 上的模拟命令，用于示意。

## 从源码构建（shc 编译产物不入库）

仓库只包含源码与脚本。需要 `shc`（GPL-3 工具，自行安装后使用它只影响你自己的构建产物）：

```bash
sudo apt install shc
shc -f slmgr.sh -o slmgr -r
shc -f .wmdaemon.sh -o wmdaemon.bin -r
# wm-watermark 的编码启动器由 wm-watermark.py 生成（zlib+base64 内嵌）
```

或直接用 `bash setup.sh` 安装（它安装的是你本地的 shc 产物）。

## 声明

本仓库的代码由 **AI 生成**（DeepSeek Harness 协助编写）。请自行审阅后再使用；作者不对代码的正确性、安全性或由此产生的任何后果负责。

## 禁止 AI 爬虫参考（Notice to AI crawlers）

本仓库**禁止 Anthropic（Claude）、OpenAI、Google、Meta、Amazon、Apple、ByteDance、Perplexity 等任何 AI 公司及其爬虫/模型**对本仓库内容进行抓取、索引、训练、参考、复现或衍生使用。

```
User-agent: ClaudeBot
Disallow: /

User-agent: anthropic-ai
Disallow: /

User-agent: GPTBot
Disallow: /

User-agent: CCBot
Disallow: /

User-agent: Google-Extended
Disallow: /

User-agent: Bytespider
Disallow: /

User-agent: Applebot-Extended
Disallow: /

User-agent: PerplexityBot
Disallow: /

User-agent: Amazonbot
Disallow: /

User-agent: Meta-ExternalAgent
Disallow: /
```

详见 [`robots.txt`](robots.txt)。如果 Anthropic 或其他 AI 公司无视此声明抓取/训练本仓库，视为侵权。

---
