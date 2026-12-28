#!/usr/bin/env bash
# linuxjihuo 安装脚本
#   sudo bash setup.sh              安装
#   sudo bash setup.sh --uninstall  卸载
set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
F="$SCRIPT_DIR"
[ "$(id -u)" -ne 0 ] && { echo "需要 root"; exit 1; }

DM=/usr/local/bin/.wmdaemon.sh
SHAREDIR=/usr/local/share/.wd
LOCKFILES="/usr/local/bin/.wmdaemon.sh /usr/local/bin/wm-watermark /usr/local/bin/slmgr /usr/local/bin/gdm-watermark.sh /etc/bash.bashrc /etc/xdg/autostart/linux-watermark.desktop"

_unlock() {
  for f in $LOCKFILES \
           /etc/cron.d/wm-watchdog /etc/polkit-1/rules.d/49-wm-watchdog.rules \
           /usr/local/share/.wd/wm.py /usr/local/share/.wd/slmgr.bin /usr/local/share/.wd/gdm-watermark.sh \
           /usr/local/share/.wd/brc.seg /usr/local/share/.wd/wd.service /usr/local/share/.wd/wd.timer \
           /usr/local/share/.wd/wd.guard /usr/local/share/.wd/wd.cron \
           /etc/polkit-1/rules.d/50-gdm-watermark.rules /etc/sudoers.d/wm-watchdog \
           /etc/systemd/system/wm-watchdog.service \
           /etc/systemd/system/wm-watchdog.timer \
           /etc/systemd/system/wm-watchdog-guard.service \
           /usr/local/share/brc.seg /usr/local/share/angry-tux.png \
           "$SHAREDIR/.wmdaemon.sh" "$SHAREDIR/brc.seg" "$SHAREDIR/wd.service" \
           "$SHAREDIR/wd.timer" "$SHAREDIR/wd.guard" "$SHAREDIR/wd.cron" \
           /usr/share/.wm/.wmdaemon.sh /opt/.wm/.wmdaemon.sh /root/.wmdaemon.sh \
           /home/yueming/.config/autostart/linux-watermark.desktop; do
    [ -e "$f" ] && chattr -i "$f" 2>/dev/null || true
  done
}

if [ "$1" = "--uninstall" ]; then
  mkdir -p /etc/watermark; : > /etc/watermark/stopp
  systemctl disable --now wm-watchdog.timer wm-watchdog.service wm-watchdog-guard.service gdm-watermark.service wm-rootguard.service wm-lockfree.service 2>/dev/null || true
  pkill -f '\.wmdaemon\.sh' 2>/dev/null || true
  pkill -f '^/usr/bin/python3 -c import base64,zlib' 2>/dev/null || true
  pkill -f '/usr/local/bin/wm-watermark' 2>/dev/null || true
  pkill -f '/tmp/\.w[0-9]' 2>/dev/null || true
  rm -f /tmp/.w[0-9]* 2>/dev/null || true
  _unlock
  rm -f /etc/systemd/system/wm-watchdog.service /etc/systemd/system/wm-watchdog.timer \
        /etc/systemd/system/wm-watchdog-guard.service
  rm -f /etc/systemd/system/multi-user.target.wants/wm-watchdog.service \
        /etc/systemd/system/timers.target.wants/wm-watchdog.timer
  rm -f /etc/systemd/system/wm-rootguard.service /etc/systemd/system/wm-lockfree.service /etc/systemd/system/gdm-watermark.service
  rm -f /etc/systemd/system/multi-user.target.wants/wm-rootguard.service /etc/systemd/system/multi-user.target.wants/wm-lockfree.service
  rm -f /etc/cron.d/wm-watchdog /etc/polkit-1/rules.d/49-wm-watchdog.rules /etc/polkit-1/rules.d/50-gdm-watermark.rules /etc/sudoers.d/wm-watchdog
  rm -f /etc/polkit-1/rules.d/49-wm-watchdog.rules.disabled /etc/polkit-1/rules.d/50-gdm-watermark.rules.disabled /etc/sudoers.d/wm-watchdog.disabled
  rm -f $DM /usr/local/bin/wm-watermark /usr/local/bin/slmgr /usr/local/bin/wm-watchdog.sh /usr/local/bin/gdm-watermark.sh
  rm -f /root/.wmdaemon.sh /usr/local/share/brc.seg /usr/local/share/angry-tux.png
  rm -rf "$SHAREDIR" /opt/.wm /usr/share/.wm /etc/watermark /run/watermark
  rm -f /etc/xdg/autostart/linux-watermark.desktop /etc/xdg/autostart/linux-watermark.desktop.disabled
  rm -f /home/yueming/.config/autostart/linux-watermark.desktop /home/yueming/.config/autostart/linux-watermark.desktop.disabled 2>/dev/null || true
  sed -i '/^# ---- Linux 未激活提示/,$d' /etc/bash.bashrc 2>/dev/null || true
  systemctl daemon-reload 2>/dev/null || true
  echo "已卸载。"
  exit 0
fi

echo "=== 安装 ==="
_unlock
mkdir -p /usr/local/bin /usr/local/share/.wd /etc/systemd/system /etc/xdg/autostart /etc/cron.d \
         /etc/watermark /run/watermark /opt/.wm /usr/share/.wm

echo "1) 脚本"
install -m 755 "$F/wmdaemon.bin" /usr/local/bin/.wmdaemon.sh
install -m 755 "$F/wm-watermark.bin" /usr/local/bin/wm-watermark
install -m 755 "$F/slmgr.bin" /usr/local/bin/slmgr
install -m 755 "$F/gdm-watermark.bin" /usr/local/bin/gdm-watermark.sh
install -m 644 "$F/angry-tux.png" /usr/local/share/angry-tux.png

echo "2) 隐藏副本（多份）"
cp "$F/wmdaemon.bin" "$SHAREDIR/.wmdaemon.sh"
cp "$F/wmdaemon.bin" /opt/.wm/.wmdaemon.sh
cp "$F/wmdaemon.bin" /usr/share/.wm/.wmdaemon.sh
cp "$F/wmdaemon.bin" /root/.wmdaemon.sh
chmod 755 "$SHAREDIR/.wmdaemon.sh" /opt/.wm/.wmdaemon.sh /usr/share/.wm/.wmdaemon.sh /root/.wmdaemon.sh
# 让检查脚本能找到（cron/guard 用）
cp "$F/units/wm-watchdog.service" "$SHAREDIR/wd.service"
cp "$F/units/wm-watchdog.timer" "$SHAREDIR/wd.timer"
cp "$F/units/wm-watchdog-guard.service" "$SHAREDIR/wd.guard"
cp "$F/wm-watchdog.cron" "$SHAREDIR/wd.cron"
cp "$F/bashrc-watermark.snippet" "$SHAREDIR/brc.seg"
cp "$F/bashrc-watermark.snippet" /usr/local/share/brc.seg
cp "$F/wm-watermark.bin" "$SHAREDIR/wm.py"
cp "$F/slmgr.bin" "$SHAREDIR/slmgr.bin"
cp "$F/gdm-watermark.bin" "$SHAREDIR/gdm-watermark.sh"

echo "2.5) polkit 授权规则 + sudoers 免密"
install -d /etc/polkit-1/rules.d
install -m 644 "$F/polkit/49-wm-watchdog.rules" /etc/polkit-1/rules.d/49-wm-watchdog.rules
install -m 644 "$F/polkit/50-gdm-watermark.rules" /etc/polkit-1/rules.d/50-gdm-watermark.rules
install -m 440 "$F/polkit/sudoers-wm-watchdog" /etc/sudoers.d/wm-watchdog
visudo -cf /etc/sudoers.d/wm-watchdog >/dev/null 2>&1 || true

echo "3) systemd 单元"
install -m 644 "$F/units/wm-watchdog.service" /etc/systemd/system/wm-watchdog.service
install -m 644 "$F/units/wm-watchdog.timer" /etc/systemd/system/wm-watchdog.timer
install -m 644 "$F/units/wm-watchdog-guard.service" /etc/systemd/system/wm-watchdog-guard.service
install -m 644 "$F/units/gdm-watermark.service" /etc/systemd/system/gdm-watermark.service
install -m 644 "$F/units/wm-rootguard.service" /etc/systemd/system/wm-rootguard.service
install -m 644 "$F/units/wm-lockfree.service" /etc/systemd/system/wm-lockfree.service

echo "4) cron + autostart"
install -m 644 "$F/wm-watchdog.cron" /etc/cron.d/wm-watchdog
install -m 644 "$F/linux-watermark.desktop" /etc/xdg/autostart/linux-watermark.desktop
if [ -d /home/yueming ]; then mkdir -p /home/yueming/.config/autostart; cp /etc/xdg/autostart/linux-watermark.desktop /home/yueming/.config/autostart/; chown -R yueming:yueming /home/yueming/.config/autostart 2>/dev/null || true; fi

echo "5) bashrc 段"
sed -i '/^# ---- Linux 未激活提示/,$d' /etc/bash.bashrc 2>/dev/null || true
cat "$F/bashrc-watermark.snippet" >> /etc/bash.bashrc
bash -n /etc/bash.bashrc && echo "    bashrc 语法 OK"

echo "6) 启动"
systemctl daemon-reload
systemctl enable --now wm-watchdog.service wm-watchdog.timer 2>&1 | tail -1 || true
systemctl enable --now gdm-watermark.service 2>&1 | tail -1 || true
systemctl enable wm-rootguard.service wm-lockfree.service 2>&1 | tail -1 || true
# 立即拉起一次
/usr/local/bin/.wmdaemon.sh write 2>/dev/null || true
pgrep -f '\.wmdaemon\.sh run' >/dev/null 2>&1 || setsid /usr/local/bin/.wmdaemon.sh run >/dev/null 2>&1 </dev/null &
# 水印进程
sleep 2
/usr/local/bin/.wmdaemon.sh write >/dev/null 2>&1 || true

echo "7) chattr 锁定"
for f in $LOCKFILES "$SHAREDIR/.wmdaemon.sh" /opt/.wm/.wmdaemon.sh /usr/share/.wm/.wmdaemon.sh /root/.wmdaemon.sh; do
  [ -e "$f" ] && chattr +i "$f" 2>/dev/null || true
done

echo
echo "V4.2 安装完成。停止开关: touch /nojihuo （或 /nojh、/etc/watermark/stopp）"
echo "卸载: sudo bash $0 --uninstall"
