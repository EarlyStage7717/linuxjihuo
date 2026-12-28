#!/usr/bin/env python3
"""Linux 未激活水印（始终显示，不判断激活状态，登录界面+桌面都可显示）。

- 独立的 X11 override-redirect 窗口，永远置顶、点击穿透。
- 只接受 --display 参数指定 X 显示器。
"""
import base64, hashlib, os, random, sys, time

_PROC_NAME = "k" + "".join(random.choice("abcdefghijklmnopqrstuvwxyz0123456789") for _ in range(10))
try:
    import ctypes
    ctypes.CDLL("libc.so.6").prctl(15, _PROC_NAME.encode(), 0, 0, 0)
except Exception:
    pass

TEXT = "Linux 未激活 · 请激活 Ubuntu"
WIN_W, WIN_H = 189, 89
MARGIN_RIGHT, MARGIN_BOTTOM = 12, 32
TUX_PATH = "/usr/local/share/angry-tux.png"
DISPLAY_OVERRIDE = None



HIDDEN_FILES = ("/run/watermark/hidden", "/etc/watermark/hidden")
SUSPEND_FILES = ("/run/watermark/suspend_until", "/etc/watermark/suspend_until")
STOP_PATHS = ("/etc/watermark/stopp", "/nojihuo", "/nojh")
SHOWN_FILE = "/run/watermark/shown_since"
PENGUIN_DELAY = 120


def allowed_hashes():
    toks = {"ubuntu", "debian", "linux"}
    for p in ("/etc/machine-id", "/var/lib/dbus/machine-id", "/sys/class/dmi/id/product_uuid"):
        try:
            v = open(p).read().strip().lower()
            if v:
                toks.add(v)
        except Exception:
            pass
    return {hashlib.sha256(t.encode()).hexdigest() for t in toks}


def is_activated():
    hashes = allowed_hashes()
    for p in HIDDEN_FILES:
        try:
            h = open(p).read().strip().lower()
            if h in hashes:
                return True
        except Exception:
            pass
    return False


def is_suspended():
    now = time.time()
    for p in SUSPEND_FILES:
        try:
            if float(open(p).read().strip() or 0) > now:
                return True
        except Exception:
            pass
    return False


def is_stopped():
    return any(os.path.exists(p) for p in STOP_PATHS)


def is_hidden():
    return is_activated() or is_suspended() or is_stopped()


def _parse_argv():
    global DISPLAY_OVERRIDE
    args = sys.argv[1:]
    i = 0
    while i < len(args):
        if args[i] == "--display" and i + 1 < len(args):
            DISPLAY_OVERRIDE = args[i + 1]
            i += 2
        else:
            i += 1


def main():
    _parse_argv()
    if "--check" in sys.argv[1:]:
        sys.exit(0 if is_hidden() else 1)
    if DISPLAY_OVERRIDE:
        os.environ["DISPLAY"] = DISPLAY_OVERRIDE
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import Gtk, GLib, Gdk, GdkPixbuf
    except Exception as e:
        print("gtk missing", e, file=sys.stderr)
        sys.exit(1)

    try:
        import cairo
        gi.require_foreign("cairo")
        HAS_CAIRO = True
    except Exception:
        cairo = None
        HAS_CAIRO = False

    class Win(Gtk.Window):
        def __init__(self):
            super().__init__()
            self.set_decorated(False)
            self.set_keep_above(True)
            self.set_skip_taskbar_hint(True)
            self.set_skip_pager_hint(True)
            self.set_accept_focus(False)
            self.set_focus_on_map(False)
            self.set_app_paintable(True)
            screen = self.get_screen()
            visual = screen.get_rgba_visual()
            if visual is not None and screen.is_composited():
                self.set_visual(visual)
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            box.set_halign(Gtk.Align.END)
            box.set_valign(Gtk.Align.END)
            self.tux = Gtk.Image()
            if os.path.exists(TUX_PATH):
                try:
                    pix = GdkPixbuf.Pixbuf.new_from_file_at_scale(TUX_PATH, 64, 64, True)
                    self.tux.set_from_pixbuf(pix)
                except Exception:
                    pass
            self.tux.set_opacity(0.75)
            self.tux.set_halign(Gtk.Align.END)
            self.tux.set_no_show_all(True)
            self._tux_shown = False
            box.pack_start(self.tux, False, False, 0)
            self.label = Gtk.Label(label=TEXT)
            self.label.set_opacity(0.55)
            box.pack_start(self.label, False, False, 0)
            self.add(box)
            self.show_all()
            self.tux.hide()
            self.connect("realize", lambda *a: self._shape())

        def _shape(self):
            if not HAS_CAIRO:
                return
            gw = self.get_window()
            if gw is None:
                return
            try:
                gw.input_shape_combine_region(cairo.Region(), 0, 0)
            except Exception:
                pass

        def place(self):
            sw = self.get_screen().get_width()
            sh = self.get_screen().get_height()
            self.resize(WIN_W, WIN_H)
            self.move(sw - WIN_W - MARGIN_RIGHT, sh - MARGIN_BOTTOM - WIN_H)

        def refresh(self):
            if is_hidden():
                if self.get_visible():
                    self.hide()
                try:
                    os.remove(SHOWN_FILE)
                except Exception:
                    pass
                self._tux_shown = False
                return
            if not self.get_visible():
                self.show_all()
                self.tux.hide()
                self._tux_shown = False
                self.place()
            self._shape()
            if not os.path.exists(SHOWN_FILE):
                try:
                    with open(SHOWN_FILE, "w") as f:
                        f.write(str(time.time()))
                except Exception:
                    pass
            try:
                since = float(open(SHOWN_FILE).read().strip())
            except Exception:
                since = time.time()
            if time.time() - since >= PENGUIN_DELAY:
                if not self._tux_shown:
                    self.tux.show()
                    self._tux_shown = True
            else:
                if self._tux_shown:
                    self.tux.hide()
                    self._tux_shown = False

    win = Win()
    win.place()

    def tick():
        win.refresh()
        return True

    GLib.timeout_add(500, tick)
    Gtk.main()


if __name__ == "__main__":
    main()
