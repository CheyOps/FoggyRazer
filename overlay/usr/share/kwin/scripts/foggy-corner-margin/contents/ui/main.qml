// Foggy Cliff: maximized apps that draw their own title bar (VS Code, browsers) get a margin left and
// right, so the screen's rounded corners cover none of their buttons; the gaps are filled with the
// taskbar's colour. Windows with the system title bar have a spacer there instead and stay full width,
// except while they are behind such an app: then they tuck in too.
import QtQuick
import QtQuick.Window
import org.kde.kwin

Item {
    id: root
    readonly property int margin: 18
    property rect area: Qt.rect(0, 0, 0, 0)
    readonly property string fillName: "foggy-corner-fill"
    property var gaps: [false, false]     // fill shown: left, right

    SystemPalette { id: colours }

    // An Instantiator, because Qt does not show a Window that sits directly in an Item without a window
    Instantiator {
        model: 2
        delegate: Window {
            required property int index
            title: root.fillName + index
            flags: Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
            color: colours.window
            visible: root.gaps[index]
            x: root.stripX(index)
            y: root.area.y
            width: root.margin
            height: root.area.height
        }
    }

    function isFill(w) {
        return w.caption.startsWith(fillName);
    }
    function stripX(index) {
        return index === 0 ? area.x : area.x + area.width - margin;
    }
    // KWin draws the fills over everything: hide one when a menu, dialog or window reaches into its strip
    function stripFree(index) {
        const x = stripX(index);
        return !Workspace.stackingOrder.some(w => {
            const g = w.frameGeometry;
            return !isFill(w) && !w.dock && !w.desktopWindow && !w.hidden && !w.minimized && !maximized(w) &&
                g.x < x + margin && g.x + g.width > x && g.y < area.y + area.height && g.y + g.height > area.y;
        });
    }
    function maximized(w) {
        return w.normalWindow && !w.deleted && !w.fullScreen && !w.minimized && w.maximizeMode === 3;
    }
    function ownTitleBar(w) {
        return w.clientGeometry.y - w.frameGeometry.y < 1;
    }
    // KWin holds the active window at full width and shortens it while the keyboard is open.
    function keyboardOpen(w, a) {
        return w.active && w.frameGeometry.height < a.height - 1;
    }
    function setMargin(w, m) {
        const a = Workspace.clientArea(Workspace.MaximizeArea, w), g = w.frameGeometry;
        if (keyboardOpen(w, a))
            return;
        if (Math.abs(g.x - a.x - m) > 0.5 || Math.abs(g.width - a.width + 2 * m) > 0.5)
            w.frameGeometry = Qt.rect(a.x + m, g.y, a.width - 2 * m, g.height);
    }
    function fitAll() {
        const all = Workspace.stackingOrder.filter(maximized), top = all[all.length - 1];
        let show = false;
        if (top) {
            const tuck = ownTitleBar(top), a = Workspace.clientArea(Workspace.MaximizeArea, top);
            all.forEach(w => setMargin(w, tuck || ownTitleBar(w) ? margin : 0));
            show = tuck && !keyboardOpen(top, a);
            area = Qt.rect(a.x, a.y, a.width, a.height);
        }
        gaps = [show && stripFree(0), show && stripFree(1)];
    }

    // KWin resizes windows itself when the keyboard opens or closes; go after it, not in between.
    Timer { id: settle; interval: 120; onTriggered: root.fitAll() }

    function watch(w) {
        if (!w.normalWindow || isFill(w))
            return;
        w.frameGeometryChanged.connect(settle.restart);
        w.maximizedChanged.connect(settle.restart);
        w.minimizedChanged.connect(settle.restart);
    }
    Connections {
        target: Workspace
        function onWindowAdded(w) {
            if (root.isFill(w))
                return;
            root.watch(w);
            root.fitAll();          // at once, so a menu is not covered even briefly
            settle.restart();
        }
        function onWindowActivated() { settle.restart(); }
        function onWindowRemoved(w) { if (!root.isFill(w)) settle.restart(); }
    }
    Component.onCompleted: { Workspace.stackingOrder.forEach(watch); fitAll(); }
}
