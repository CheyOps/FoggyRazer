#!/usr/bin/env python3
"""Mark slot B as a confirmed ("successful") boot, once, using nicole-slot's checked GPT writer.
Usage: confirm-slot-b.py NICOLE_SLOT DEVICE_OR_IMAGE [--write]. Without --write it only prints the plan."""
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("ns", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("ns", l)); sys.dont_write_bytecode = True; l.exec_module(m)
dev = sys.argv[2]; m.durum(dev)
d = m.durumlar(dev)["b"]
if not d["etkin"] or d["açılamaz"]: sys.exit("slot B is not the active, bootable slot; not touching it")
r = m.yaz_plan(dev, {"boot_b": {"başarılı": 1, "deneme": 7}}, "--write" not in sys.argv)
m.durum(dev); sys.exit(r)
