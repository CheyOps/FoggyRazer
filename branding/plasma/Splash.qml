// Desktop Mode's start screen: the same picture the Edge starts with.
import QtQuick

Rectangle {
    color: "#06050F"
    property int stage

    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: "images/scene.jpg"
    }
}
