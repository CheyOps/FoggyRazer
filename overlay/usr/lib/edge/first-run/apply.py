#!/usr/bin/env python3
"""Steam, Desktop Mode and game settings for the Razer Edge. Needs no PC:
  apply.py --wait           edge-first-run.service: at start, after the first Steam sign-in, and when a game is installed
  apply.py --before-steam   sm8550-patch-steamui, as the user: files that Steam overwrites while it runs
  apply.py                  once, now
Each setting is made once and then left to the user; ~/.local/share/foggy-cliff/set remembers which (delete a
file there to have it set again). Keeps a .edge-backup of every file it edits."""
import glob, os, re, shutil, subprocess, sys, time
sys.path.insert(0, "/usr/lib/edge")
HERE = os.path.dirname(os.path.abspath(__file__)); S = "/home/steamos/.local/share/Steam"
LAUNCH = {246070: "/usr/lib/edge/pad32 %command%",      # Hack 'n' Slash: controller
          2067050: "-dx11"}                             # Squirrel with a Gun: DX12 crashes
FLAGS = ("SteamController_XBoxSupport", "SteamController_GenericGamepadSupport")

HOME = "/home/steamos"; MARKS = HOME + "/.local/share/foggy-cliff/set"

def own(path):
    st = os.stat(HOME); os.chown(path, st.st_uid, st.st_gid)

def once(name, step, *args):
    """Run a step until it says it is done. Returns whether it is."""
    mark = f"{MARKS}/{name}"
    if os.path.exists(mark):
        return True
    if not step(*args):
        return False
    for d in (os.path.dirname(MARKS), MARKS):
        if not os.path.isdir(d):
            os.makedirs(d); own(d)
    open(mark, "w").close(); own(mark)
    return True

def say(text):
    """For a step's last line: done."""
    print(text, flush=True); return True

def signed_in():
    return glob.glob(f"{S}/userdata/[1-9]*/config/localconfig.vdf")

def save(path, text):
    if os.path.exists(path) and not os.path.exists(path + ".edge-backup"):
        shutil.copy2(path, path + ".edge-backup")
    st = os.stat(path if os.path.exists(path) else os.path.dirname(path))
    with open(path, "w", newline="") as f:
        f.write(text)
    os.chown(path, st.st_uid, st.st_gid)

def read(path):
    with open(path, newline="") as f:
        return f.read()

def engine(old, new):
    """Replace or add the [SystemSettings] section."""
    old = re.sub(r"(?ms)^\[SystemSettings\].*?(?=^\[|\Z)", "", old).rstrip()
    return old + "\r\n" + "\r\n".join(new.replace("\r", "").split("\n"))

def flags(text):
    for f in FLAGS:
        if f'"{f}"' in text:
            text = re.sub(rf'("{f}"\s+)"\d+"', r'\1"1"', text)
        else:                       # top level of localconfig: right after the first brace
            i = text.index("{") + 1
            text = text[:i] + f'\n\t"{f}"\t\t"1"' + text[i:]
    return text

def layout(text):
    if "edge_desktop_generic.vdf" in text:
        return text
    entry = '\t"413080"\n\t{\n\t\t"template"\t\t"edge_desktop_generic.vdf"\n\t}\n'
    text = re.sub(r'\t"413080"\n\t\{.*?\n\t\}\n', "", text, flags=re.S)
    i = text.index("{\n") + 2
    return text[:i] + entry + text[i:]

def desktop_colours():
    """Foggy Cliff's colour scheme, unless the user picked something other than the stock one."""
    cfg = "/home/steamos/.config/kdeglobals"; now = ""
    for f in (cfg, "/home/steamos/.config/kdedefaults/kdeglobals"):
        m = re.search(r"(?m)^ColorScheme=(.*)$", re.split(r"(?m)^\[General\]$", read(f))[-1]) if os.path.exists(f) else None
        now = now or (m[1] if m else "")
    env = ["sudo", "-u", "steamos", "env", "HOME=/home/steamos", "XDG_RUNTIME_DIR=/run/user/1000", "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus", "QT_QPA_PLATFORM=offscreen"]
    if now in ("", "Vapor", "VGUI", "FoggyCliff"):      # the stock panel style has its own blue; this one follows the colours
        rc = "/home/steamos/.config/plasmarc"
        if not os.path.exists(rc) or "[Theme]" not in read(rc):
            subprocess.run(env + ["kwriteconfig6", "--file", "plasmarc", "--group", "Theme", "--key", "name", "default"])
    if now == "FoggyCliff":
        return say("Desktop Mode: colours already set")
    if now not in ("", "Vapor", "VGUI"):
        return say(f"Desktop Mode: colours left alone, you chose {now}")
    if os.path.exists(cfg) and not os.path.exists(cfg + ".edge-backup"):
        shutil.copy2(cfg, cfg + ".edge-backup")
    r = subprocess.run(env + ["plasma-apply-colorscheme", "FoggyCliff"], capture_output=True, text=True)
    print("Desktop Mode: colours", "set" if r.returncode == 0 else "NOT set: " + r.stderr[-200:])
    return r.returncode == 0

def title_spacing():
    """Room at both ends of title bars, so the rounded screen corners cover no buttons."""
    cfg = "/home/steamos/.config/kwinrc"
    if os.path.exists(cfg) and "ButtonsOnRight=" in read(cfg):
        return say("Desktop Mode: title bar buttons already set")
    if os.path.exists(cfg) and not os.path.exists(cfg + ".edge-backup"):
        shutil.copy2(cfg, cfg + ".edge-backup")
    env = ["sudo", "-u", "steamos", "env", "HOME=/home/steamos", "XDG_RUNTIME_DIR=/run/user/1000", "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"]
    for side, keys in (("Left", "_MSE"), ("Right", "HIAX_")):      # the stock buttons plus "_", a spacer
        subprocess.run(env + ["kwriteconfig6", "--file", "kwinrc", "--group", "org.kde.kdecoration2", "--key", "ButtonsOn" + side, keys])
    subprocess.run(env + ["qdbus6", "org.kde.KWin", "/KWin", "reconfigure"], capture_output=True)      # fails harmlessly in Game Mode
    return say("Desktop Mode: title bar buttons moved in from the corners")

def full_screen():
    """Steam takes the Edge's screen for an external one and draws at 1920x1080 at most, with black bars at the sides,
    unless its own setting "Enable Native Resolution on External Displays" is on."""
    try:
        import steamjs
        name = "settingsStore.clientSettings.gamescope_native_external_res_in_steam"
        if steamjs.run(name) is True:
            return say("Steam: full screen already set")
        steamjs.run('SteamClient.Settings.SetSetting("wKEKAQ==");1')        # field 21016 = true
        steamjs.run("SteamClient.System.DisplayManager.SetGamescopeInternalResolution(2400,1080);1")
        time.sleep(1)
        return steamjs.run(name) is True and say("Steam: full screen set")
    except Exception as e:
        print(f"Steam: needs Game Mode to set the full screen ({e})")

def idle_sleep():
    """While charging Steam keeps the screen on for an hour, with a screensaver: sleep after 10 minutes instead.
    Only changes Steam's own defaults, so times you picked stay."""
    try:
        import base64, steamjs
        now = steamjs.run("(c=>[c.system_idle_suspend_ac_sec,c.system_idle_screensaver_ac_sec])(settingsStore.clientSettings)")
        def varint(n):
            out = b""
            while n > 127:
                out += bytes([n & 127 | 128]); n >>= 7
            return out + bytes([n])
        msg = b"".join(varint(field << 3) + varint(new) for value, field, old, new in ((now[0], 24004, 3600, 600), (now[1], 24009, 300, 0)) if value == old)
        if not msg:
            return say("Steam: sleep times already set")
        steamjs.run(f'SteamClient.Settings.SetSetting("{base64.b64encode(msg).decode()}");1')
        return say("Steam: sleeps after 10 minutes while charging")
    except Exception as e:
        print(f"Steam: needs Game Mode to set the sleep times ({e})")

def frame_rate():
    """At 144 light games drop to about 70 fps (each frame just misses its turn); at 120 they hold 120."""
    try:
        import json, socket
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(45); s.connect("/run/edge-control.sock")
            s.sendall(b'{"op": "set", "key": "frame_rate", "value": 120}\n')
            r = json.loads(s.makefile().readline())
        if not r["ok"]:
            raise RuntimeError(r["error"])
        return say("Steam: 120 fps in games" + ("" if r["steam"] else ", from the next time in Game Mode"))
    except Exception as e:
        print(f"Steam: frame rate not set ({e})")

def desktop_sleep():
    """Desktop Mode never slept by itself: 15 minutes on battery, 10 while charging, like Game Mode. Change it in
    System Settings, Energy Saving. The screen still does not switch off alone: Zaviya found it may not come back from that."""
    env = ["sudo", "-u", "steamos", "env", "HOME=/home/steamos", "XDG_RUNTIME_DIR=/run/user/1000", "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"]
    for profile, seconds in (("AC", 600), ("Battery", 900), ("LowBattery", 300)):
        for key, value in (("AutoSuspendAction", 1), ("AutoSuspendIdleTimeoutSec", seconds)):
            subprocess.run(env + ["kwriteconfig6", "--file", "powerdevilrc", "--group", profile, "--group", "SuspendAndShutdown", "--key", key, str(value)], check=True)
    subprocess.run(env + ["systemctl", "--user", "try-restart", "plasma-powerdevil"], capture_output=True)     # a config reload alone is not enough; does nothing in Game Mode
    return say("Desktop Mode: sleeps after 15 minutes on battery, 10 while charging")

def chromium_camera():
    """Chromium only finds the Edge's camera through PipeWire, which is off by default."""
    app = "/home/steamos/.var/app/org.chromium.Chromium"; f = f"{app}/config/chromium-flags.conf"
    if not os.path.isdir(f"{app}/config"):
        return print("Chromium: not installed or never started, nothing to set")
    old = read(f) if os.path.exists(f) else ""
    if "WebRtcPipeWireCamera" in old:
        return say("Chromium: camera already set")
    if "--enable-features" in old:
        return say("Chromium: add WebRtcPipeWireCamera to your own --enable-features line for the camera")
    save(f, old + ("\n" if old and not old.endswith("\n") else "") + "--enable-features=WebRtcPipeWireCamera\n")
    return say("Chromium: camera set")

def launch_option(app, opt):
    if any(f'"{opt}"' in read(p) for p in signed_in()):
        return say(f"{app}: launch option already set")
    try:
        import json, steamjs
        steamjs.run(f"SteamClient.Apps.SetAppLaunchOptions({app},{json.dumps(opt)});1")
        return say(f"{app}: launch option set")
    except Exception as e:
        print(f"{app}: needs Game Mode to set the launch option ({e})")

def squirrel():
    ini = f"{S}/steamapps/compatdata/2067050/pfx/drive_c/users/steamuser/AppData/Local/SquirrelGun/Saved/Config/Windows/Engine.ini"
    if not os.path.exists(ini):
        return False            # the game makes this file at its first start
    save(ini, engine(read(ini), read(f"{HERE}/squirrel-engine.ini")))
    return say("Squirrel: low graphics set")

def edit_all(what, paths, change):
    for p in paths:
        old = read(p); new = change(old)
        if new != old:
            save(p, new)
    return bool(paths) and say(f"Desktop Mode: {what} set")

def before_steam():
    """Controller support in Desktop Mode. Steam keeps these files in memory, so only while it is not running."""
    t, src = f"{S}/controller_base/templates", f"{S}/controller_base/desktop_xboxone.vdf"
    if os.path.isdir(t) and os.path.exists(src) and not os.path.exists(f"{t}/edge_desktop_generic.vdf"):
        # Steam has a desktop layout for Xbox pads only: the same one, for pads like the Kishi
        save(f"{t}/edge_desktop_generic.vdf", read(src).replace("controller_xboxone", "controller_generic").replace('"Desktop Configuration"', '"Razer Edge desktop"'))
        print("Desktop Mode: controller layout added")
    once("controller", edit_all, "controller support", signed_in(), flags)
    once("controller-layout", edit_all, "controller layout", glob.glob(f"{S}/steamapps/common/Steam Controller Configs/*/config/configset_controller_generic.vdf"), layout)

def settings():
    """Returns whether everything that does not depend on a game or app is done."""
    ok = [once("desktop-colours", desktop_colours), once("title-bars", title_spacing), once("desktop-sleep", desktop_sleep)]
    once("chromium-camera", chromium_camera)
    if not signed_in():
        return False
    ok += [once("full-screen", full_screen), once("sleep-times", idle_sleep), once("frame-rate", frame_rate)]
    ok += [once(f"launch-{app}", launch_option, app, opt) for app, opt in LAUNCH.items() if os.path.exists(f"{S}/steamapps/appmanifest_{app}.acf")]
    once("squirrel-graphics", squirrel)
    return all(ok)

def main():
    if "--before-steam" in sys.argv:
        return before_steam()
    if "--wait" not in sys.argv:
        ok = settings()
        if subprocess.run(["pgrep", "-x", "steam"], capture_output=True).returncode:
            before_steam()
        return print("all set" if ok else "not everything could be set yet")
    # edge-first-run.path starts this again when someone signs in or a game is installed
    for _ in range(40 if signed_in() else 3):
        if settings():
            break
        time.sleep(15)
    time.sleep(20)              # a download changes that folder all the time

if __name__ == "__main__":
    main()
