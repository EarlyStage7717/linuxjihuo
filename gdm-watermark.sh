#!/bin/bash
# 登录界面（GDM）未激活水印：root 常驻监控，在 GDM greeter 的 X 显示上运行水印。
set -u
WM=/usr/local/bin/wm-watermark
SVC=/run/watermark
LOCK=/run/.gdm-watermark.lock

# 有 gdm 用户（greeter）的 gnome-shell 或 gdm-x-session 就可能登录界面
in_login_screen() {
  # 1) 最可靠：seat0 的 ActiveSession 的 Class 是 greeter → 登录界面
  local as cls
  as=$(loginctl show-seat seat0 -p ActiveSession --value 2>/dev/null | head -1)
  if [ -n "$as" ]; then
    cls=$(loginctl show-session "$as" -p Class --value 2>/dev/null | head -1)
    if [ "$cls" = "greeter" ]; then
      return 0
    fi
    if [ "$cls" = "user" ]; then
      return 1
    fi
  fi
  # 2) 兜底：有 gdm 用户的 greeter 进程，且没有非 greeter 的桌面会话
  if pgrep -u gdm -f 'gnome-shell|gdm|greeter' >/dev/null 2>&1; then
    if ! pgrep -af 'gnome-session-binary' 2>/dev/null | grep -v '/usr/share/gdm/greeter' | grep -q .; then
      return 0
    fi
  fi
  return 1
}

display_of_greeter() {
  # 输出 "display xauthority"（greeter 的显示和 Xauthority）
  local pid d a
  for pid in $(pgrep -u gdm -f 'gnome-shell|Xorg' 2>/dev/null; pgrep -f 'gnome-shell' 2>/dev/null); do
    d=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^DISPLAY=//p' | head -1)
    a=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^XAUTHORITY=//p' | head -1)
    if [ -n "$d" ]; then
      [ -n "$a" ] || a="/run/user/120/gdm/Xauthority"
      echo "$d $a"
      return 0
    fi
  done
  # 兜底：X11 socket + gdm Xauthority
  for s in /tmp/.X11-unix/X*; do
    [ -S "$s" ] || continue
    echo ":${s##*X} /run/user/120/gdm/Xauthority"
    return 0
  done
  return 1
}

stop_screen_wm() {
  local pids p cl
  pids=$(pgrep -f "wm-watermark --display" 2>/dev/null || true)
  for p in $pids; do
    [ "$p" = "$$" ] && continue
    cl=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null) || continue
    case "$cl" in
      *gdm-watermark*) continue ;;
    esac
    kill "$p" 2>/dev/null || true
  done
}

start_screen_wm() {
  local d a p cl has
  read -r d a <<< "$(display_of_greeter)" || return 0
  [ -n "$d" ] || return 0
  # 该显示是否已有水印 python 进程（按 DISPLAY 环境匹配）
  has=0
  for p in $(pgrep -f '^/usr/bin/python3 -c import base64,zlib' 2>/dev/null); do
    if tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -qx "DISPLAY=$d"; then
      has=1; break
    fi
  done
  [ "$has" = "1" ] && return 0
  XAUTHORITY="$a" DISPLAY="$d" setsid "$WM" --display "$d" --login >/dev/null 2>&1 </dev/null 9>&- &
}

daemon() {
  exec 9>"$LOCK" || true
  flock -n 9 2>/dev/null || exit 0
  mkdir -p "$SVC" 2>/dev/null || true
  while :; do
    if [ -f /etc/watermark/stopp ] || [ -e /nojihuo ] || [ -e /nojh ]; then
      stop_screen_wm
      sleep 3
      continue
    fi
    if in_login_screen; then
      start_screen_wm
    else
      stop_screen_wm
    fi
    sleep 3
  done
}

case "${1:-daemon}" in
  daemon) daemon ;;
  stop) stop_screen_wm ;;
  once)
    if in_login_screen; then start_screen_wm; echo "started on $(display_of_greeter)"; else echo "not login screen"; fi ;;
  *) echo "usage: $0 daemon|stop|once"; exit 2 ;;
esac
