#!/usr/bin/env python3
"""Run one shell command on the Edge's USB serial debug shell. Usage: acm.py 'cmd' [seconds]"""
import glob, os, select, sys, termios, time, tty
fd = os.open(sorted(glob.glob("/dev/ttyACM*"))[-1], os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
tty.setraw(fd); termios.tcflush(fd, termios.TCIOFLUSH)
os.write(fd, b"\nstty -echo 2>/dev/null; echo __B''EG__; " + sys.argv[1].encode() + b"; echo __E''ND__\n")
out = b""; end = time.time() + float(sys.argv[2] if len(sys.argv) > 2 else 10)
while time.time() < end and b"__END__" not in out:
    if select.select([fd], [], [], 0.5)[0]:
        try: out += os.read(fd, 65536)
        except BlockingIOError: pass
print(out.decode(errors="replace").split("__BEG__")[-1].replace("__END__", "").strip())
