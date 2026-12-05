import QtQuick
import QtQuick.Layouts
import calamares.slideshow 1.0

Slide {
    id: slide

    required property string heading
    required property string headingEs
    required property string description
    required property string descriptionEs
    required property url artwork
    property bool desktopPreview: false
    readonly property bool spanish: Qt.locale().name.startsWith("es")
    readonly property bool compact: width < 600
    readonly property int inset: Math.max(12, Math.min(42, width * 0.045))

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: "#0d2118"
        border.color: "#264c39"
    }

    GridLayout {
        anchors.fill: parent
        anchors.margins: slide.inset
        columns: slide.compact ? 1 : 2
        columnSpacing: slide.inset
        rowSpacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: slide.compact ? slide.width : slide.width * 0.43
            Layout.alignment: Qt.AlignVCenter
            spacing: Math.max(8, slide.inset * 0.45)

            Text {
                Layout.fillWidth: true
                color: "#71efab"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                text: "AYUSOS ROLLING RELEASE"
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                color: "#f0fff6"
                font.pixelSize: Math.max(22, Math.min(40, slide.width * 0.042))
                font.weight: Font.Bold
                text: slide.spanish ? slide.headingEs : slide.heading
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                color: "#c5e1d3"
                font.pixelSize: Math.max(15, Math.min(20, slide.width * 0.024))
                text: slide.spanish ? slide.descriptionEs : slide.description
                wrapMode: Text.Wrap
            }
        }

        Image {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: slide.compact ? slide.width : slide.width * 0.48
            Layout.preferredHeight: slide.compact ? slide.height * 0.45 : slide.height
            Layout.maximumWidth: slide.desktopPreview ? Infinity : 192
            Layout.maximumHeight: slide.desktopPreview ? Infinity : 192
            Layout.alignment: Qt.AlignCenter
            fillMode: Image.PreserveAspectFit
            source: slide.artwork
        }
    }
}
