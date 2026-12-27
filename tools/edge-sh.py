#!/usr/bin/env python3
"""Run a command in the Edge's mini-system shell (telnet over the USB cable)."""
import socket, sys, time, re
cmd = sys.argv[1]; limit = float(sys.argv[2]) if len(sys.argv) > 2 else 20
s = socket.create_connection(("172.16.42.1", 23), timeout=8); s.settimeout(1)
def strip(b):
    return re.sub(rb"\xff[\xfb-\xfe].", b"", b)
time.sleep(0.4)
s.sendall(b"stty -echo 2>/dev/null; PS1=; touch /tmp/oturum; echo __B''EG__; " + cmd.encode() + b"; echo __E''ND__$?\n")
out = b""; t = time.time()
while time.time() - t < limit:
    try:
        d = s.recv(65536)
        if not d: break
        out += strip(d)
        if re.search(rb"__END__\d+", out): break
    except socket.timeout:
        pass
txt = out.decode(errors="replace").replace("\r", "")
m = re.search(r"__BEG__\n?(.*?)__END__(\d+)", txt, re.S)
print(m.group(1) if m else txt); sys.exit(int(m.group(2)) if m else 124)
