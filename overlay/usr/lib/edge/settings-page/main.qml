import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root
    property var d: null
    property string problem: ""
    property int waiting: 0
    readonly property var modes: ["quiet", "balanced", "fast"]
    readonly property var s: d ? d.status : null
    readonly property var i: d ? d.device : null

    function ask(q) { waiting++; kcm.ask(JSON.stringify(q)) }
    function set(key, value) { ask({op: "set", key: key, value: value}) }
    function show(v) { return v === null || v === undefined ? "?" : v }
    function power() {
        if (s.full) return "full"
        if (!s.plugged) return "on battery, using " + Math.abs(s.battery_w) + " W"
        if (s.battery_w < 0) return "charger gives " + s.charger_w + " W, but the Edge uses more"
        return "charging, " + s.charger_w + " W from the charger"
    }
    function uptime(m) { return m < 60 ? m + " min" : Math.floor(m / 60) + " h " + m % 60 + " min" }

    Connections {
        target: kcm
        function onAnswered(reply) {
            root.waiting--
            let r = null
            try { r = JSON.parse(reply) } catch (e) { }
            root.problem = r && r.ok ? "" : (r && r.error) || "The settings service does not answer."
            if (r && r.ok && root.waiting === 0) root.d = r     // else a newer request is on its way
        }
    }
    Component.onCompleted: ask({op: "get"})
    Timer { interval: 5000; repeat: true; running: root.visible && Qt.application.state === Qt.ApplicationActive; onTriggered: if (root.waiting === 0) root.ask({op: "get"}) }

    header: Kirigami.InlineMessage { visible: root.problem !== ""; text: root.problem; type: Kirigami.MessageType.Error }

    Kirigami.FormLayout {
        QQC2.ComboBox {
            Kirigami.FormData.label: "Speed and fan:"
            enabled: root.d !== null
            model: ["Quiet", "Balanced", "Fast"]
            currentIndex: root.d ? root.modes.indexOf(root.d.settings.mode) : -1
            onActivated: (index) => {
                root.set("mode", root.modes[index])
                currentIndex = Qt.binding(() => root.d ? root.modes.indexOf(root.d.settings.mode) : -1)
            }
        }
        QQC2.Label { text: "Heat limits apply in every mode"; font: Kirigami.Theme.smallFont; opacity: 0.7 }
        QQC2.Switch {
            Kirigami.FormData.label: "Volume buttons:"
            text: "Hold both to open the menu"
            enabled: root.d !== null
            checked: root.d ? root.d.settings.menu_buttons : false
            onToggled: {
                root.set("menu_buttons", checked)
                checked = Qt.binding(() => root.d ? root.d.settings.menu_buttons : false)
            }
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Status" }
        Value { Kirigami.FormData.label: "Battery:"; text: root.s ? root.show(root.s.percent) + " %, " + root.power() : "…" }
        Value { Kirigami.FormData.label: "Temperature:"; text: root.s ? "battery " + root.show(root.s.battery_c) + " °C, chip " + root.show(root.s.chip_c) + " °C" : "…" }
        Value { Kirigami.FormData.label: "Fan:"; text: root.s ? root.show(root.s.fan_percent) + " %" : "…" }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Device" }
        Value { Kirigami.FormData.label: "Processor:"; text: root.i ? root.i.cpu_load + " % busy, fastest core at " + root.show(root.i.cpu_ghz) + " GHz" : "…" }
        Value { Kirigami.FormData.label: "Graphics:"; text: root.i ? root.show(root.i.gpu_mhz) + " MHz" : "…" }
        Value { Kirigami.FormData.label: "Memory:"; text: root.i ? root.i.mem_used + " of " + root.i.mem_total + " GB used" : "…" }
        Value { Kirigami.FormData.label: "Swap:"; text: root.i ? root.i.swap_used + " of " + root.i.swap_total + " GB used" : "…" }
        Value { Kirigami.FormData.label: "Storage:"; text: root.i ? root.i.disk_free + " of " + root.i.disk_total + " GB free" : "…" }
        Value { Kirigami.FormData.label: "Running for:"; text: root.i ? root.uptime(root.i.uptime_min) : "…" }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Game Mode" }
        Value { text: "Its own sleep and frame rate settings are in the quick menu there: plug icon, Foggy Cliff Control." }
    }

    component Value: QQC2.Label { wrapMode: Text.Wrap; Layout.fillWidth: true; Layout.maximumWidth: Kirigami.Units.gridUnit * 22 }
}
