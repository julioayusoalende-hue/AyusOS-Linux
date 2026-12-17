import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as K

C.ApplicationWindow {
    id: win
    visible: true
    width: Math.min(1030, Screen.desktopAvailableWidth - 40)
    height: Math.min(790, Screen.desktopAvailableHeight - 60)
    minimumWidth: 480
    minimumHeight: 420
    title: "AyusOS Control Center"
    color: palette.window
    readonly property bool compact: height < 770
    property int category: 0
    property bool passed: false
    readonly property var categories: ["Todo", "Aplicaciones", "Sistema", "Escritorio"]
    function normalize(value) {
        return value.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g,"")
    }
    readonly property var filtered: backend.items.filter(t =>
        (category === 0 || categories[category] === t.group)
        && normalize(t.name + " " + t.detail).includes(normalize(search.text.trim())))
    function openTool(tool) {
        warning.visible = !backend.launch(tool.idx)
        if (warning.visible) {
            warning.text = "No se pudo abrir " + tool.name + ". Comprueba la instalación."
            scroll.contentItem.contentY = 0
        }
    }
    function testFilters() {
        category = 3
        if (filtered.length !== 3) return
        category = 0
        search.text = "nucleos"
        if (search.autoAccept || filtered.length !== 1 || filtered[0].idx !== 4) return
        search.text = "xyz987"
        if (filtered.length !== 0) return
        search.clear()
        passed = filtered.length === 12
    }
    Shortcut { sequence: "Escape"; onActivated: search.clear() }
    C.Dialog {
        id: repos
        anchors.centerIn: parent
        width: Math.min(640,win.width-24)
        height: Math.min(530,win.height-24)
        modal: true
        title: "Repositorios y firmas"
        standardButtons: C.Dialog.Close
        onOpened: backend.diagnose(false)
        contentItem: ColumnLayout {
            spacing: 12
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "La consulta en línea descarga índices y firmas en una carpeta temporal. No instala paquetes."
            }
            C.ProgressBar { Layout.fillWidth: true; visible: backend.busy; indeterminate: true }
            C.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                C.TextArea {
                    text: backend.report
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                C.Button { text: "Revisar equipo"; enabled: !backend.busy; onClicked: backend.diagnose(false) }
                C.Button { text: "Verificar en línea"; enabled: !backend.busy; onClicked: backend.diagnose(true) }
                C.Button { text: "Restaurar AyusOS…"; enabled: backend.repairable && !backend.busy; onClicked: confirmFix.open() }
            }
        }
    }
    C.Dialog {
        id: confirmFix
        anchors.centerIn: parent
        width: Math.min(460,win.width-40)
        modal: true
        title: "¿Restaurar el repositorio de AyusOS?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            wrapMode: Text.Wrap
            text: "Se guardará una copia de pacman.conf en /etc y se repondrá el archivo o la línea de inclusión que falte. No se cambiarán las claves ni se instalarán paquetes. Se solicitará autorización."
        }
        onAccepted: backend.restore()
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: width < 600 || win.compact ? 12 : 24
        spacing: win.compact ? 10 : 16
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Image { source: "qrc:/control.svg"; sourceSize.width: 40; sourceSize.height: 40 }
            K.Heading { text: "AyusOS Control Center"; level: 1; Layout.fillWidth: true; elide: Text.ElideRight }
            C.ToolButton {
                text: "Repositorios"
                icon.name: "security-high"
                onClicked: repos.open()
            }
            C.ToolButton {
                icon.name: "view-refresh"
                text: "Actualizar datos"
                display: win.width < 700 ? C.AbstractButton.IconOnly : C.AbstractButton.TextBesideIcon
                C.ToolTip.visible: hovered
                C.ToolTip.text: text
                onClicked: backend.refresh()
            }
        }
        C.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
            ColumnLayout {
                width: scroll.availableWidth - 12
                spacing: win.compact ? 12 : 18
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: stats.implicitHeight + 36
                    color: "#103e37"
                    radius: 14
                    GridLayout {
                        id: stats
                        anchors.fill: parent
                        anchors.margins: 18
                        columns: width < 720 ? 2 : 4
                        rowSpacing: 14
                        columnSpacing: 16
                        uniformCellWidths: true
                        Repeater {
                            model: ["Núcleo Linux","Memoria RAM","Espacio libre en /","Repositorio AyusOS"]
                            ColumnLayout {
                                required property int index
                                required property string modelData
                                Layout.fillWidth: true
                                spacing: 5
                                C.Label { text: modelData; color: "#9bdaca"; Layout.fillWidth: true; elide: Text.ElideRight }
                                C.Label {
                                    Layout.fillWidth: true
                                    text: index === 3 ? backend.repo : backend.stats[index]
                                    color: index === 3 && text !== "Configurado" ? "#ffda8b" : "#f3fffb"
                                    font.bold: true
                                    elide: Text.ElideRight
                                    C.ToolTip.visible: valueHover.hovered
                                    C.ToolTip.text: index === 3 ? "Configuración local de Pacman. No comprueba la conexión." : text
                                    HoverHandler { id: valueHover }
                                }
                            }
                        }
                    }
                }
                K.SearchField {
                    id: search
                    autoAccept: false
                    onAccepted: {
                        if (text.trim() && filtered.length === 1 && filtered[0].available)
                            win.openTool(filtered[0])
                    }
                    Layout.fillWidth: true
                    placeholderText: "Buscar herramientas…"
                    onTextChanged: scroll.contentItem.contentY = 0
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: categories
                        C.Button {
                            required property int index
                            required property string modelData
                            text: modelData
                            highlighted: index === category
                            onClicked: { category = index; scroll.contentItem.contentY = 0 }
                        }
                    }
                }
                K.InlineMessage {
                    id: warning
                    Layout.fillWidth: true
                    visible: false
                    showCloseButton: true
                    type: K.MessageType.Warning
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: width > 880 ? 3 : width > 570 ? 2 : 1
                    uniformCellWidths: true
                    rowSpacing: win.compact ? 8 : 12
                    columnSpacing: 12
                    Repeater {
                        model: win.filtered
                        C.AbstractButton {
                            id: card
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            implicitHeight: Math.max(win.compact ? 80 : 100, labels.implicitHeight + 2 * padding)
                            padding: win.compact ? 9 : 14
                            text: modelData.name
                            Accessible.description: detail.text
                            hoverEnabled: true
                            enabled: modelData.available
                            palette.disabled.text: win.palette.active.text
                            palette.disabled.windowText: win.palette.active.windowText
                            opacity: enabled ? 1 : 0.72
                            background: Rectangle {
                                radius: 12
                                color: card.down ? card.palette.mid : card.palette.base
                                border.width: card.visualFocus ? 2 : 1
                                border.color: card.hovered || card.visualFocus ? "#18ae95" : Qt.alpha(card.palette.windowText,0.13)
                            }
                            contentItem: RowLayout {
                                spacing: 12
                                Image {
                                    source: card.modelData.icon
                                    sourceSize: Qt.size(64,64)
                                    Layout.maximumWidth: 32
                                    Layout.maximumHeight: 32
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                }
                                ColumnLayout {
                                    id: labels
                                    Layout.fillWidth: true
                                    spacing: 4
                                    C.Label { Layout.fillWidth: true; text: card.text; font.bold: true; wrapMode: Text.Wrap }
                                    C.Label {
                                        id: detail
                                        Layout.fillWidth: true
                                        text: card.enabled ? card.modelData.detail : "No disponible en este equipo"
                                        opacity: 0.8
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                            onClicked: win.openTool(modelData)
                        }
                    }
                }
                K.PlaceholderMessage {
                    Layout.alignment: Qt.AlignHCenter
                    visible: win.filtered.length === 0
                    text: "Sin resultados"
                    explanation: "Prueba otra palabra o categoría."
                    icon.name: "edit-find"
                }
            }
        }
    }
}
