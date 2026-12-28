#!/bin/bash
# slmgr (Linux)
RED=$'\e[31m'; GRN=$'\e[32m'; RST=$'\e[0m'; BLD=$'\e[1m'
HIDDEN_FILES="/run/watermark/hidden /etc/watermark/hidden"
SUSPEND_FILES="/run/watermark/suspend_until /etc/watermark/suspend_until"

banner() { echo -e "${RED}${BLD}"; cat <<'B'
   .-----------------------------------------------.
   |            WINDOWS  ACTIVATION                 |
   |            slmgr  (Linux)                      |
   '-----------------------------------------------'
B
echo -e "${RST}"; }

valid_key() {
  local k="${1:-}"
  [ -z "$k" ] && return 1
  k=$(printf '%s' "$k" | tr 'A-Z' 'a-z')
  case "$k" in ubuntu|debian|linux) return 0 ;; esac
  local f v
  for f in /etc/machine-id /var/lib/dbus/machine-id /sys/class/dmi/id/product_uuid; do
    [ -r "$f" ] || continue
    v=$(tr -d ' \t\r\n' < "$f" | tr 'A-Z' 'a-z')
    [ -n "$v" ] && [ "$k" = "$v" ] && return 0
  done
  return 1
}

_accept_hashes() {
  local t
  for t in ubuntu debian linux; do
    printf '%s' "$t" | sha256sum | cut -d' ' -f1
  done
  local f v
  for f in /etc/machine-id /var/lib/dbus/machine-id /sys/class/dmi/id/product_uuid; do
    [ -r "$f" ] || continue
    v=$(tr -d ' \t\r\n' < "$f" | tr 'A-Z' 'a-z')
    [ -n "$v" ] && printf '%s' "$v" | sha256sum | cut -d' ' -f1
  done
}

is_activated() {
  local f h accepted
  accepted=$(_accept_hashes)
  for f in $HIDDEN_FILES; do
    [ -f "$f" ] || continue
    h=$(head -c 128 "$f" 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
    [ -n "$h" ] || continue
    while IFS= read -r k; do
      [ -n "$k" ] && [ "$h" = "$k" ] && return 0
    done <<< "$accepted"
  done
  return 1
}

is_suspended() {
  local f u
  for f in $SUSPEND_FILES; do
    [ -f "$f" ] || continue
    u=$(cat "$f" 2>/dev/null || echo 0)
    [ "${u:-0}" -gt "$(date +%s)" ] && return 0
  done
  return 1
}

write_hidden() {
  local k h
  k=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
  h=$(printf '%s' "$k" | sha256sum | cut -d' ' -f1)
  mkdir -p /run/watermark /etc/watermark
  printf '%s' "$h" > /run/watermark/hidden
  printf '%s' "$h" > /etc/watermark/hidden
  rm -f /run/watermark/suspend_until /etc/watermark/suspend_until
}

show_status() {
  if is_activated; then
    echo -e "${GRN}${BLD}系统已激活${RST}"
  else
    echo -e "${RED}${BLD}系统未激活${RST}"
  fi
}

case "${1:-}" in
  /dlv|--dlv)
    banner; show_status
    if is_activated; then echo "许可证状态: 已激活"; echo "      错误:      无"
    else echo "许可证状态: 未激活"; echo "      错误:      0xC004F069 - 未找到许可证"; fi ;;
  /xpr|--xpr) banner; show_status; echo "许可证状态: $(is_activated && echo '已激活' || echo '未激活')"; echo "剩余时间: 永久" ;;
  /ato|--ato)
    banner
    if is_activated; then show_status; echo -e "${GRN}系统已经激活${RST}"
    else echo -e "${RED}错误: 0xC004F0AA - 激活失败${RST}"; echo "描述: 未找到有效的产品密钥。"; fi ;;
  /ipk|--ipk)
    banner; echo "正在安装产品密钥..."; sleep 0.4
    if valid_key "${2:-}"; then
      write_hidden "${2:-}"
      echo -e "${GRN}产品密钥安装成功。${RST}"
      echo "系统已激活。"
      echo -e "${GRN}激活成功。${RST}"
    else
      echo -e "${RED}错误: 0xC004F010 - 产品密钥无效${RST}"
      echo "描述: 请使用本机 UUID 或系统标识作为密钥。"
    fi ;;
  /rearm|--rearm)
    banner; echo "正在重置激活状态..."; sleep 0.5
    echo "系统已重新激活。"
    mkdir -p /run/watermark /etc/watermark
    rm -f /run/watermark/hidden /etc/watermark/hidden
    u=$(( $(date +%s) + 60 ))
    printf '%s' "$u" > /run/watermark/suspend_until
    printf '%s' "$u" > /etc/watermark/suspend_until
    rm -f /run/watermark/shown_since
    echo "激活状态已重置，60 秒后恢复。" ;;
  /stopp|--stopp)
    banner; echo "正在停止并清理..."
    mkdir -p /etc/watermark; : > /etc/watermark/stopp
    systemctl disable --now wm-watchdog.service wm-watchdog.timer wm-watchdog-guard.service 2>/dev/null || true
    pkill -f '\.wmdaemon\.sh run' 2>/dev/null || true
    pkill -f '^/usr/bin/python3 /usr/local/bin/wm-watermark\.py' 2>/dev/null || true
    for f in /usr/local/bin/.wmdaemon.sh /usr/local/bin/wm-watermark.py /usr/local/bin/slmgr \
             /etc/bash.bashrc /etc/cron.d/wm-watchdog \
             /etc/systemd/system/wm-watchdog.service /etc/systemd/system/wm-watchdog.timer \
             /etc/systemd/system/wm-watchdog-guard.service \
             /etc/xdg/autostart/linux-watermark.desktop \
             /usr/local/share/brc.seg /usr/local/share/angry-tux.png \
             /usr/local/share/.wd/brc.seg /usr/local/share/.wd/.wmdaemon.sh \
             /usr/local/share/.wd/wd.service /usr/local/share/.wd/wd.timer \
             /usr/local/share/.wd/wd.guard /usr/local/share/.wd/wd.cron \
             /opt/.wm/.wmdaemon.sh /usr/share/.wm/.wmdaemon.sh /root/.wmdaemon.sh; do
      chattr -i "$f" 2>/dev/null || true
    done
    rm -f /etc/systemd/system/wm-watchdog.service /etc/systemd/system/wm-watchdog.timer /etc/systemd/system/wm-watchdog-guard.service
    rm -f /etc/systemd/system/multi-user.target.wants/wm-watchdog.service /etc/systemd/system/timers.target.wants/wm-watchdog.timer
    rm -f /etc/cron.d/wm-watchdog
    rm -f /usr/local/bin/.wmdaemon.sh /usr/local/bin/wm-watermark.py /usr/local/bin/slmgr
    rm -f /usr/local/share/brc.seg /usr/local/share/angry-tux.png /usr/local/share/.wd/brc.seg
    rm -rf /usr/local/share/.wd /opt/.wm /usr/share/.wm /etc/watermark /run/watermark /root/.wmdaemon.sh
    rm -f /etc/xdg/autostart/linux-watermark.desktop /home/yueming/.config/autostart/linux-watermark.desktop
    sed -i '/^# ---- Linux 未激活提示/,$d' /etc/bash.bashrc 2>/dev/null || true
    systemctl daemon-reload 2>/dev/null || true
    echo "已停止。" ;;
  /help|--help|-h|/h)
    banner
    echo "用法: slmgr [选项]"
    echo "  /dlv     查看许可证状态"
    echo "  /xpr     查看到期时间"
    echo "  /ato     尝试激活"
    echo "  /ipk     安装密钥"
    echo "  /rearm   重置激活"
    echo "  /stopp   停止并清理"
    echo "  /help    显示本帮助" ;;
  /skms|/ckms|/dli|/upk|/cpky)
    banner; echo "操作完成。"; show_status ;;
  *)
    banner
    if [ -z "${1:-}" ]; then echo "试试 slmgr /help 或 slmgr /dlv"; else show_status; echo -e "${RED}错误: 系统未激活${RST}"; echo "试试 slmgr /help"; fi ;;
esac
