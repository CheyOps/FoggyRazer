// Foggy Cliff Control: the panel in Game Mode's quick menu. Hand-written, no build step.
const manifest = { name: "Foggy Cliff Control" };
const connect = window.__DECKY_SECRET_INTERNALS_DO_NOT_USE_OR_YOU_WILL_BE_FIRED_deckyLoaderAPIInit;
if (!connect) throw new Error("Decky's API is missing");
let api;
try { api = connect.connect(2, manifest.name); } catch (e) { api = connect.connect(1, manifest.name); }
const get = api.callable("get"), set = api.callable("set");
const { useEffect, useRef, useState } = window.SP_REACT, { jsx } = window.SP_JSX, DFL = window.DFL;

const opts = (list) => list.map(([data, label]) => ({ data, label }));
const TIMES = opts([[300, "5 min"], [600, "10 min"], [900, "15 min"], [1800, "30 min"], [3600, "1 hour"], [0, "Never"]]);
const SAVER = opts([[0, "Off"], [300, "5 min"], [600, "10 min"], [900, "15 min"], [1800, "30 min"]]);
const RATES = opts([30, 60, 90, 120, 144].map((r) => [r, `${r} fps`]));
const MODES = opts([["quiet", "Quiet"], ["balanced", "Balanced"], ["fast", "Fast"]]);
const row = (child, key) => jsx(DFL.PanelSectionRow, { children: child }, key);
const section = (title, rows) => jsx(DFL.PanelSection, { title, children: rows }, title);

function power(s) {
    if (s.full) return "Full";
    if (!s.plugged) return `On battery, using ${Math.abs(s.battery_w)} W`;
    if (s.battery_w < 0) return `Charger gives ${s.charger_w} W, but the Edge uses more: draining`;
    return `Charging: ${s.charger_w} W from the charger, ${s.battery_w} W into the battery`;
}

const uptime = (m) => (m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${m % 60} min`);

function Content() {
    const [d, setD] = useState(null), [err, setErr] = useState(""), busy = useRef(0);
    const take = (r) => { if (r && r.ok) { setD(r); setErr(""); } else setErr((r && r.error) || "No answer"); };
    const load = async () => { if (busy.current) return; const r = await get(); if (!busy.current) take(r); };
    useEffect(() => { load(); const t = setInterval(load, 5000); return () => clearInterval(t); }, []);
    const change = async (key, value) => {
        busy.current++;
        setD((o) => ({ ...o, settings: { ...o.settings, [key]: value } }));
        let r;
        try { r = await set(key, value); } finally { busy.current--; }
        take(r);
        if (!r || !r.ok) load();
    };
    if (!d) return section("", [row(err || "Loading…", "l")]);
    const v = d.settings, s = d.status, i = d.device;
    const pick = (key, label, list, description) => row(jsx(DFL.DropdownItem, {
        label, description, rgOptions: list, selectedOption: v[key], onChange: (o) => change(key, o.data) }), key);
    const toggle = (key, label, description) => row(jsx(DFL.ToggleField, {
        label, description, checked: !!v[key], onChange: (on) => change(key, on) }), key);
    const info = (label, text) => row(jsx(DFL.Field, { label, description: text, focusable: true }), label);
    return jsx("div", { children: [
        err ? section("Problem", [row(err, "e")]) : null,
        section("Status", [
            info(`Battery ${s.percent ?? "?"} %`, power(s)),
            info("Temperature", `Battery ${s.battery_c ?? "?"} °C · chip ${s.chip_c ?? "?"} °C · fan ${s.fan_percent ?? "?"} %`),
        ]),
        section("Speed and fan", [pick("mode", "Mode", MODES, "Heat limits apply in every mode")]),
        section("Screen", [
            pick("frame_rate", "Frame rate in games", RATES, "At most. The screen's refresh rate follows; less saves battery"),
            toggle("full_screen", "Use the whole screen", "Off: 1920x1080 with bars at the sides"),
        ]),
        section("Sleep when idle", [
            pick("sleep_battery", "On battery", TIMES), pick("sleep_charging", "While charging", TIMES),
            pick("saver_battery", "Screensaver on battery", SAVER), pick("saver_charging", "Screensaver while charging", SAVER),
        ]),
        section("Device", [
            info("Processor", `${i.cpu_load} % busy, fastest core at ${i.cpu_ghz ?? "?"} GHz`),
            info("Graphics", `${i.gpu_mhz ?? "?"} MHz`),
            info("Memory", `${i.mem_used} of ${i.mem_total} GB used, swap ${i.swap_used} of ${i.swap_total} GB`),
            info("Storage", `${i.disk_free} of ${i.disk_total} GB free`),
            info("Running for", uptime(i.uptime_min)),
        ]),
        section("Buttons", [toggle("menu_buttons", "Volume buttons open the menu", "Hold both for half a second, also in games")]),
    ] });
}

// Settings made in Desktop Mode wait for Steam: this file loads each time Game Mode starts, so hand them over now.
(async () => {
    for (let i = 0; i < 30; i++) {
        const r = await get().catch(() => null);
        if (r && r.steam && !r.waiting.length) return;
        await new Promise((done) => setTimeout(done, 5000));
    }
})();

export default () => ({
    name: manifest.name,
    content: jsx(Content, {}),
    icon: jsx("svg", { viewBox: "0 0 24 24", width: "1em", height: "1em", fill: "currentColor",
        children: jsx("path", { d: "M2 20h20L15 6l-4 7-2-3zM3 8h7v1.6H3zM1 4.500h8v1.600H1z" }) }),
    onDismount() {},
});
