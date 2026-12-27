#!/usr/bin/env python3
"""Add memory and L3 cache clock scaling to an Edge DTB: mem-scale.py IN.dtb OUT.dtb {monitors|full}

monitors: the two bandwidth monitors and the L3 provider. full: also per-CPU speed tables that ask for
L3 and memory clocks. Addresses, interrupts and steps are from Razer's stock DTB (LahainaP v2.1);
layout follows mainline kodiak.dtsi. The firmware picks the voltages, as on stock."""
import subprocess, sys
src, dst, mode = sys.argv[1:4]
get = lambda path, prop: subprocess.check_output(["fdtget", "-t", "u", src, path, prop], text=True).split()
soc = subprocess.check_output(["fdtget", "-l", src, "/soc@0"], text=True).split()
def ph(prefix):
    n = [s for s in soc if s.startswith(prefix)]
    assert len(n) == 1, (prefix, n)
    return "/soc@0/" + n[0]
gem, mc = get(ph("interconnect@9100000"), "phandle")[0], get(ph("interconnect@1580000"), "phandle")[0]
clk = get(ph("cpufreq@18591000"), "clocks")           # xo, gpll0: same two clocks the L3 block uses
assert len(clk) == 4
DDR = [200, 451, 547, 681, 768, 1017, 1555, 1708, 2092, 2736, 3196]   # MHz, LPDDR5 set
LLC = [150, 300, 466, 600, 806, 933, 1000]
tbl = lambda mhz, mul: "".join(f"opp-{i} {{ opp-peak-kBps = <{m * mul}>; }};\n" for i, m in enumerate(mhz))
out = f"""
&{{/soc@0}} {{
  pmu@9091000 {{ compatible = "qcom,sc7280-llcc-bwmon"; reg = <0 0x09091000 0 0x1000>;
    interrupts = <0 81 4>; interconnects = <{mc} 0 3 {mc} 1 3>; operating-points-v2 = <&edge_ddr>;
    edge_ddr: opp-table {{ compatible = "operating-points-v2"; {tbl(DDR, 4000)} }}; }};
  pmu@90b6400 {{ compatible = "qcom,sc7280-cpu-bwmon", "qcom,sdm845-bwmon"; reg = <0 0x090b6400 0 0x600>;
    interrupts = <0 581 4>; interconnects = <{gem} 2 3 {gem} 14 3>; operating-points-v2 = <&edge_llc>;
    edge_llc: opp-table {{ compatible = "operating-points-v2"; {tbl(LLC, 16000)} }}; }};
  edge_l3: interconnect@18590000 {{ compatible = "qcom,sm8350-epss-l3", "qcom,epss-l3";
    reg = <0 0x18590000 0 0x1000>; clocks = <{' '.join(clk)}>; clock-names = "xo", "alternate";
    #interconnect-cells = <1>; }};
}};
"""
# CPU kHz list read from the running device; then stock's kHz -> memory MHz and kHz -> L3 kHz steps.
LITTLE = [300000,403200,499200,595200,691200,806400,902400,998400,1094400,1209600,1305600,1401600,1497600,1612800,1708800,1804800]
MID = [710400,844800,960000,1075200,1209600,1324800,1440000,1555200,1670400,1766400,1881600,1996800,2112000,2227200,2342400,2419200]
BIG = [844800,960000,1075200,1190400,1305600,1420800,1555200,1670400,1785600,1900800,2035200,2150400,2265600,2380800,2496000,2592000,2688000,2764800,2841600,2918400,2995200]
def words(s): v = [int(x, 16) for x in s.split()]; return list(zip(v[::2], v[1::2]))
L3L = words("493e0 11e1a300 62700 18085800 79e00 1dc13000 a8c00 249f0000 c4e00 2a57d800 dc500 34a49000 10b300 3a5d6800 127500 3ef14800 13ec00 44aa2000 156300 4a62f800 16da00 4ef6d800 189c00 54afb000 1a1300 5a688800 1b8a00 5efc6800")
L3B = words("493e0 11e1a300 ad700 1dc13000 ea600 249f0000 127500 34a49000 15f900 3ef14800 1af400 4a62f800 203a00 4ef6d800 24ea00 5a688800 2b5c00 5efc6800")
DL = [(300000, 200), (806400, 451), (1209600, 547), (1497600, 768)]
DB = [(300000, 200), (710400, 451), (844800, 547), (1075200, 768), (1881600, 1555), (2592000, 2092), (2841600, 3196)]
step = lambda t, f: [v for k, v in t if k <= f][-1]
if mode == "full":
    for name, cpus, freqs, l3, ddr in (("l", "0 100 200 300", LITTLE, L3L, DL), ("m", "400 500 600", MID, L3B, DB), ("b", "700", BIG, L3B, DB)):
        opps = "".join(f"opp-{f*1000} {{ opp-hz = /bits/ 64 <{f*1000}>; opp-peak-kBps = <{step(ddr, f)*4000} {step(l3, f)//1000*32}>; }};\n" for f in freqs)
        out += f'&{{/}} {{ edge_cpu_{name}: opp-table-cpu-{name} {{ compatible = "operating-points-v2"; opp-shared;\n{opps} }}; }};\n'
        for c in cpus.split():
            out += f"&{{/cpus/cpu@{c}}} {{ operating-points-v2 = <&edge_cpu_{name}>; interconnects = <{gem} 2 3 {mc} 1 3>, <&edge_l3 0 &edge_l3 1>; }};\n"
else:
    assert mode == "monitors"
base = subprocess.check_output(["dtc", "-q", "-I", "dtb", "-O", "dts", src], text=True)
subprocess.run(["dtc", "-q", "-I", "dts", "-O", "dtb", "-o", dst], input=base + out, text=True, check=True)
