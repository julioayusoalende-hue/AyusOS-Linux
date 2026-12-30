import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as K

C.ApplicationWindow {
    id: win
    visible: true
    width: Math.min(1100, Screen.desktopAvailableWidth - 40)
    height: Math.min(800, Screen.desktopAvailableHeight - 60)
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
    C.Dialog {
        id: reviews
        anchors.centerIn: parent
        width: Math.min(720,win.width-24)
        height: Math.min(595,win.height-24)
        modal: true
        title: mirrorsMode ? "Servidores oficiales" : "Configuración pendiente"
        property bool mirrorsMode: false
        standardButtons: mirrorsMode && backend.reviewing ? C.Dialog.NoButton : C.Dialog.Close
        closePolicy: mirrorsMode && backend.reviewing ? C.Popup.NoAutoClose : C.Popup.CloseOnEscape
        property var selected: ({})
        onOpened: { failure.visible=false; backend.reviewConfig(mirrorsMode ? "--mirrors" : "") }
        onClosed: mirrorsMode=false
        contentItem: ColumnLayout {
            spacing: 9
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: reviews.mirrorsMode ? "Añade una alternativa oficial solo si se verifica. No se modificarán tus preferencias ni se instalarán paquetes." : "Tu configuración sigue activa. Revisa cada propuesta o cierra para decidir más tarde."
            }
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: backend.configuration.note || ""
            }
            ListView {
                id: reviewList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                model: backend.configuration.rows || []
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: ColumnLayout {
                    required property var modelData
                    width: ListView.view.width-14
                    RowLayout {
                        Layout.fillWidth: true
                        C.Label {
                            Layout.fillWidth: true
                            text: modelData.path + (modelData.commented ? " · Habilitar servidor comentado" : "")
                            font.bold: true
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                        }
                        C.Button {
                            text: modelData.repair ? "Reparar…" : "Revisar"
                            visible: !!modelData.detail
                            Accessible.name: "Revisar "+modelData.path
                            onClicked: { reviews.selected=modelData; decision.open() }
                        }
                    }
                    C.Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: modelData.note
                        wrapMode: Text.Wrap
                    }
                }
            }
            C.Label { id: failure; visible: false; text: "No se pudo abrir AyusOS Software." }
            RowLayout {
                C.Button { text: "Comprobar"; enabled: !backend.reviewing; onClicked: backend.reviewConfig(reviews.mirrorsMode ? "--mirrors" : "") }
                C.Button { text: "Abrir AyusOS Software"; enabled: !backend.reviewing; onClicked: failure.visible = !backend.openSoftware() }
            }
        }
    }
    C.Dialog {
        id: decision
        anchors.centerIn: parent
        width: Math.min(680,win.width-24)
        height: Math.min(500,win.height-24)
        modal: true
        title: reviews.selected.fallback ? "Comprobar servidores oficiales" : "Revisar propuesta"
        readonly property bool canArchive: !!reviews.selected.token && !reviews.selected.fallback
        onOpened: { detailsToggle.checked=false; deferReview.forceActiveFocus() }
        contentItem: ColumnLayout {
            C.Label {
                Layout.fillWidth: true
                text: reviews.selected.path || ""
                font.bold: true
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
            }
            C.Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: (reviews.selected.note || "") + (reviews.selected.fallback ? "\n\nSolo se guardará el cambio si una alternativa oficial responde con firmas válidas. Si falla, tus servidores seguirán igual." : reviews.selected.token ?
                    "\n\nSi eliges Conservar y archivar se guardan ambas versiones y se retira la propuesta de la lista. Con esa opción no se aplican cambios. Si tienes dudas, elige Más tarde." :
                    "\n\nTu configuración sigue activa. No se ha podido validar el cambio. AyusOS volverá a comprobarlo en la próxima actualización.")
                wrapMode: Text.Wrap
            }
            C.Button {
                id: applyReview
                visible: !!reviews.selected.repair
                Layout.fillWidth: true
                highlighted: true
                enabled: !backend.reviewing
                text: reviews.selected.commented ? "Habilitar mirror.cachyos.org" : reviews.selected.fallback ? "Añadir alternativa verificada" : "Aplicar solución recomendada"
                onClicked: { decision.close(); if (reviews.selected.fallback) backend.reviewConfig(reviews.selected.commented ? "--fallback-commented" : "--fallback",reviews.selected.name+":"+reviews.selected.token); else backend.reviewConfig(reviews.selected.path,"repair-"+reviews.selected.token) }
            }
            C.Button { id: detailsToggle; checkable: true; text: checked ? "Ocultar detalles" : "Ver detalles" }
            Item { visible: !detailsToggle.checked; Layout.fillHeight: true }
            C.ScrollView {
                visible: detailsToggle.checked
                Layout.fillWidth: true
                Layout.fillHeight: true
                C.TextArea { readOnly: true; Accessible.name: detailsToggle.checked ? text : ""; textFormat: TextEdit.PlainText; text: reviews.selected.detail || "" }
            }
            RowLayout {
                C.Button { id: deferReview; text: "Más tarde"; onClicked: decision.close() }
                C.Button {
                    text: "Conservar y archivar"
                    visible: decision.canArchive
                    enabled: !backend.reviewing
                    onClicked: { decision.close(); backend.reviewConfig(reviews.selected.path,reviews.selected.token) }
                }
            }
        }
    }
    function openMirrorRepair() {
        if (backend.reviewing || backend.busy) return
        repos.close()
        reviews.mirrorsMode = true
        reviews.open()
    }
    readonly property bool mirrorRepairOpen: reviews.mirrorsMode && reviews.visible

    function testFilters() {
        category = 3
        if (filtered.length !== 3) return
        category = 0
        search.text = "nucleos"
        if (search.autoAccept || filtered.length !== 1 || filtered[0].idx !== 4) return
        search.text = "xyz987"
        if (filtered.length !== 0) return
        search.clear()
        if (filtered.length !== 12 || reviewList.count !== 0) return
        reviews.mirrorsMode = true
        if (reviews.title !== "Servidores oficiales") return
        reviews.selected = {fallback:true,commented:true,repair:true,token:"test",name:"cachyos-v3-mirrorlist"}
        if (decision.canArchive || applyReview.text !== "Habilitar mirror.cachyos.org") return
        reviews.selected = {fallback:true,repair:true,token:"test"}
        if (decision.canArchive || applyReview.text !== "Añadir alternativa verificada") return
        reviews.selected = {token:"test"}
        if (!decision.canArchive) return
        reviews.selected = ({})
        reviews.mirrorsMode = false
        passed = true
    }

    Shortcut { sequence: "Ctrl+D"; onActivated: diagnosis.open() }
    Shortcut { sequence: "Escape"; onActivated: search.clear() }
    onClosing: function(event) { if (health.busy || appearance.busy || maintenance.busy || snapshots.busy || backend.busy || (reviews.mirrorsMode && backend.reviewing)) event.accepted = false }
    C.Dialog {
        id: diagnosis
        anchors.centerIn: parent
        width: Math.min(780,win.width-22)
        height: Math.min(690,win.height-22)
        modal: true
        padding: 16
        title: "AyusOS Doctor · Estado del sistema"
        onOpened: health.scan()
        contentItem: ColumnLayout {
            spacing: 10
            C.Label {
                Layout.fillWidth: true
                text: health.note
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
            C.ProgressBar { Layout.fillWidth: true; indeterminate: true; visible: health.busy }
            ListView {
                id: findings
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 3
                model: health.rows
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: C.ItemDelegate {
                    required property var modelData
                    property bool expanded: false
                    width: findings.width-14
                    topPadding: 13
                    bottomPadding: 13
                    onClicked: expanded = !expanded
                    contentItem: ColumnLayout {
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                radius: 5; implicitWidth: 10; implicitHeight: 10
                                color: ({ok:"#19b581",warn:"#ea983c",unknown:"#939ba6",info:"#598adc"})[modelData.level]
                            }
                            C.Label { text: modelData.title; font.bold: true; Layout.preferredWidth: 140 }
                            C.Label {
                                Layout.fillWidth: true
                                text: modelData.summary
                                wrapMode: Text.Wrap
                                textFormat: Text.PlainText
                            }
                            C.Label {
                                visible: findings.width > 570
                                text: ({ok:"Correcto",info:"Información",warn:"Revisar",unknown:"Sin verificar"})[modelData.level]
                                font.bold: true
                            }
                            C.Label { text: expanded ? "−" : "+" }
                        }
                        C.Label {
                            visible: expanded
                            Layout.fillWidth: true
                            Layout.leftMargin: 16
                            text: modelData.detail || "Sin incidencias en esta comprobación."
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "El informe incluye solo el resumen. Omite nombres de servicios, listas de paquetes y rutas. Se guarda en tu equipo."
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                C.Button { text: "Analizar"; enabled: !health.busy; onClicked: health.scan() }
                C.Button { text: "Guardar informe…"; enabled: health.rows.length>0; onClicked: health.save() }
                C.Button { text: "Repositorios y firmas"; onClicked: repos.open() }
                C.Button { text: "Acciones de Doctor…"; visible: health.canSync; enabled: !health.busy; onClicked: actions.open() }
                C.Button { text: "Resincronizar…"; visible: health.canSync; enabled: !health.busy; onClicked: confirmSync.open() }
                C.Button { text: "Cerrar"; onClicked: diagnosis.close() }
            }
        }
    }
    C.Dialog {
        id: confirmSync
        anchors.centerIn: parent
        width: Math.min(480,win.width-40)
        modal: true
        title: "¿Resincronizar y actualizar el sistema?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            wrapMode: Text.Wrap
            text: "Ghostty ejecutará sudo pacman -Syyu. Se descargarán de nuevo todos los índices y se propondrá actualizar el sistema completo. Guarda tu trabajo y crea una instantánea antes de continuar. Si una firma falla, detén la operación y revisa el reloj, las claves y los servidores. No hay reversión automática."
        }
        onAccepted: health.perform("sync","")
    }
    C.Dialog {
        id: actions
        anchors.centerIn: parent
        width: Math.min(540,win.width-40)
        modal: true
        title: "AyusOS Doctor · Acciones"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: ColumnLayout {
            spacing: 12
            C.ComboBox {
                id: actionChoice
                Layout.fillWidth: true
                model: ["Comprobar antes de actualizar","Reparar paquetes de AyusOS","Completar la migración","Instalar un núcleo de respaldo"]
            }
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: [
                    "Comprueba la conexión, la firma del índice, el espacio y la base de Pacman. No modifica archivos.",
                    "Propone reinstalar los componentes de AyusOS con anomalías y recuperar los ausentes. Revisa los cambios locales antes de aceptar.",
                    "Añade componentes que falten, incluidos Snapper y Btrfs Assistant en Btrfs. Puede volver a instalar herramientas que retiraste.",
                    "Si solo tienes un núcleo, propone añadir Linux LTS o el núcleo normal si ya usas LTS. No elimina el núcleo actual. Comprueba el arranque alternativo después de reiniciar."
                ][actionChoice.currentIndex] + (actionChoice.currentIndex ? " Se abrirá Ghostty para revisar la actualización completa antes de confirmar en Pacman." : "")
            }
        }
        onAccepted: health.perform(["check","repair","migrate","kernel"][actionChoice.currentIndex],"")
    }
    C.Dialog {
        id: copies
        anchors.centerIn: parent
        width: Math.min(540,win.width-40)
        modal: true
        title: "Copias del escritorio"
        standardButtons: C.Dialog.Close
        contentItem: ColumnLayout {
            spacing: 10
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Guarda en este equipo el panel, los atajos y las preferencias de Plasma, KWin y Dolphin. No incluye los archivos de fondos ni de temas externos."
            }
            C.Button { text: "Crear copia"; enabled: !health.busy; onClicked: health.perform("save","") }
            C.ComboBox { id: copyChoice; Layout.fillWidth: true; model: health.backups; displayText: count ? currentText : "Aún no hay copias" }
            C.Button { text: "Restaurar selección…"; enabled: !health.busy && copyChoice.currentIndex>=0; onClicked: { confirmRestore.selected=copyChoice.currentText; confirmRestore.open() } }
            C.Label { Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; textFormat: Text.PlainText; text: health.note }
        }
    }
    C.Dialog {
        id: confirmRestore
        property string selected
        anchors.centerIn: parent
        width: Math.min(480,win.width-40)
        modal: true
        title: "¿Restaurar las preferencias?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label { wrapMode: Text.Wrap; textFormat: Text.PlainText; text: "Se recuperarán los archivos incluidos en "+confirmRestore.selected+". Se guardará una copia previa. Cierra las aplicaciones antes de continuar y vuelve a iniciar sesión al terminar." }
        onAccepted: health.perform("restore",selected)
    }
    C.Dialog {
        id: schedule
        anchors.centerIn: parent
        width: Math.min(520,win.width-40)
        modal: true
        title: "Mantenimiento semanal"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        onOpened: choice.currentIndex=maintenance.program
        contentItem: ColumnLayout {
            ColumnLayout {
                id: choice
                property int currentIndex: 0
                Layout.fillWidth: true
                Repeater {
                    model: ["Desactivada","Solo caché de Pacman","Limpieza completa"]
                    C.RadioButton {
                        required property int index
                        required property string modelData
                        text: modelData
                        checked: choice.currentIndex === index
                        onClicked: choice.currentIndex = index
                    }
                }
            }
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: choice.currentIndex===0 ? "Se detendrá la programación del equipo." :
                    "Cada domingo entre las 12:00 y las 12:30. Si el equipo está apagado, se intentará al arrancar. Se conservan las tres últimas versiones y la instalada." +
                    (choice.currentIndex===2 ? "\n\nAutorizas también retirar dependencias huérfanas y componentes Flatpak sin uso del sistema y de tu cuenta. Un script personal podría necesitar una dependencia. Solo se retirarán elementos con recuperación verificada. Se necesita tu sesión iniciada. No se reiniciará nada." : "")
            }
        }
        onAccepted: maintenance.combine(choice.currentIndex)
    }
    C.Dialog {
        id: combined
        anchors.centerIn: parent
        width: Math.min(560,win.width-32)
        height: Math.min(540,win.height-32)
        title: "Realizar mantenimiento"
        modal: true
        standardButtons: C.Dialog.Close
        onOpened: maintenance.combine(-1)
        contentItem: ColumnLayout {
            C.ProgressBar { Layout.fillWidth: true; indeterminate: true; visible: maintenance.busy }
            C.Label { textFormat: Text.PlainText; text: maintenance.data.note || ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
            C.Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap
                visible: listAll.count>0
                text: "Tamaño estimado: "+cleaning.sizeText(maintenance.data.size)+". Las copias de recuperación también ocupan espacio."
            }
            ListView {
                id: listAll
                Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                model: maintenance.data.scope===5 ? (maintenance.data.rows || []) : []
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: C.Label {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.label; textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
                }
            }
            C.Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap; visible: listAll.count>0
                text: "Se retirarán los elementos verificados. Los scripts personales pueden necesitar dependencias. Para elegir por separado, vuelve a Mantenimiento. No se borrarán aplicaciones Flatpak ni datos personales."
            }
            C.Button {
                text: "Confirmar limpieza"; highlighted: true
                visible: listAll.count>0; enabled: !maintenance.busy
                onClicked: maintenance.combine(-2)
            }
        }
    }
    C.Dialog {
        id: looks
        anchors.centerIn: parent
        width: Math.min(710,win.width-24)
        height: Math.min(650,win.height-24)
        padding: 18
        modal: true
        title: "Recuperar apariencia de AyusOS"
        closePolicy: appearance.busy ? C.Popup.NoAutoClose : C.Popup.CloseOnEscape
        onOpened: appearance.request("status",false,false,false)
        contentItem: ColumnLayout {
            C.Button { text: "Copias del escritorio…"; onClicked: copies.open() }
            spacing: 12
            C.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: parent.width
                    spacing: 8
                    C.CheckBox { id: skin; text: "Tema global"; checked: true; enabled: !appearance.busy }
                    C.Label {
                        Layout.fillWidth: true; Layout.leftMargin: 30; wrapMode: Text.Wrap
                        text: "Colores de AyusOS, iconos, cursor, Noto Sans a 11 puntos, sombras verdes y efecto Lámpara mágica."
                    }
                    C.CheckBox { id: bar; text: "Panel inferior"; enabled: !appearance.busy }
                    C.Label {
                        Layout.fillWidth: true; Layout.leftMargin: 30; wrapMode: Text.Wrap
                        text: "Sustituye todos tus paneles, sus widgets y accesos por un único panel de AyusOS. Conserva los widgets del escritorio."
                    }
                    C.CheckBox { id: backgroundChoice; text: "Fondo de pantalla"; enabled: !appearance.busy }
                    C.Label {
                        Layout.fillWidth: true; Layout.leftMargin: 30; wrapMode: Text.Wrap
                        text: "Aplica el fondo original a todos los escritorios compatibles."
                    }
                    C.Frame {
                        Layout.fillWidth: true; Layout.topMargin: 8
                        contentItem: ColumnLayout {
                            C.Label {
                                Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                text: appearance.busy ? "Procesando…" : appearance.data.note || ""
                            }
                            C.Label { visible: !!appearance.data.backup; text: "Última copia privada"; font.bold: true }
                            C.TextField {
                                Layout.fillWidth: true; visible: !!appearance.data.backup
                                readOnly: true; selectByMouse: true; text: appearance.data.backup || ""
                                onTextChanged: cursorPosition = 0
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                enabled: !appearance.busy
                C.Button {
                    text: "Deshacer"; icon.name: "edit-undo"; enabled: !!appearance.data.backup
                    onClicked: { confirmLook.undo = true; confirmLook.open() }
                }
                Item { Layout.fillWidth: true }
                C.Button { text: "Cerrar"; onClicked: looks.close() }
                C.Button {
                    text: "Restaurar"; highlighted: true
                    enabled: !!appearance.data.ready && (skin.checked || bar.checked || backgroundChoice.checked)
                    onClicked: { confirmLook.undo = false; confirmLook.open() }
                }
            }
        }
    }
    C.Dialog {
        id: confirmLook
        property bool undo: false
        anchors.centerIn: parent
        width: Math.min(460,win.width-48)
        modal: true
        title: undo ? "¿Recuperar la última copia?" : "¿Restaurar la selección?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            wrapMode: Text.Wrap
            text: (confirmLook.undo ? "Se reemplazarán los ajustes de la última operación, incluidos los cambios posteriores en esos apartados. " :
                (bar.checked ? "Se sustituirán todos los paneles y sus widgets. " : "")) +
                "Se guardará una copia privada antes de aplicar los cambios. El escritorio y el panel desaparecerán unos segundos mientras Plasma se reinicia."
        }
        onAccepted: appearance.request(undo ? "undo" : "apply",skin.checked,bar.checked,backgroundChoice.checked)
    }
    C.Dialog {
        id: maintMenu
        anchors.centerIn: parent
        width: Math.min(490,win.width-32)
        title: "Mantenimiento"
        modal: true
        standardButtons: C.Dialog.Close
        contentItem: ColumnLayout {
            spacing: 10
            C.Button { text: "Realizar mantenimiento"; highlighted: true; Layout.fillWidth: true; enabled: !maintenance.busy; onClicked: combined.open() }
            C.Button { text: "Programación semanal · "+["Desactivada","Solo caché","Completa"][maintenance.program]; visible: maintenance.installed; Layout.fillWidth: true; enabled: !maintenance.busy; onClicked: schedule.open() }
            C.Label { text: maintenance.data.note || ""; visible: maintenance.data.scope===6; Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
            C.Button { Layout.fillWidth: true; text: "Caché de Pacman"; enabled: !maintenance.busy; onClicked: cleaning.open() }
            Repeater {
                model: ["Dependencias huérfanas", "Flatpak del usuario", "Flatpak del sistema", "Servicios"]
                C.Button {
                    required property int index
                    required property string modelData
                    text: modelData
                    Layout.fillWidth: true
                    enabled: !maintenance.busy
                    onClicked: {
                        manualReview.mode=index
                        manualReview.title=modelData
                        manualReview.open()
                    }
                }
            }
            C.Label { text: "Comprueba tus puntos de recuperación en Instantáneas. No sustituyen una copia externa."; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
    }
    C.Dialog {
        id: manualReview
        property int mode: 0
        readonly property var rows: maintenance.data.scope===mode ? (maintenance.data.rows || []) : []
        readonly property bool service: mode===3
        anchors.centerIn: parent
        width: Math.min(640,win.width-32)
        height: Math.min(520,win.height-32)
        modal: true
        standardButtons: C.Dialog.Close
        onOpened: maintenance.review(mode)
        contentItem: ColumnLayout {
            C.Label {
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: manualReview.service ? "Servicios activos que puedes reiniciar por separado." :
                    manualReview.mode===0 ? "Pacman y AUR · Dependencias sin usuarios declarados. Si las usas directamente, consérvalas." :
                    "Componentes de ejecución sin uso según Flatpak. Se conservan los fijados y los datos de aplicaciones."
            }
            C.ProgressBar { Layout.fillWidth: true; indeterminate: true; visible: maintenance.busy }
            C.Label { textFormat: Text.PlainText; text: maintenance.data.note || ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
            C.Label { visible: !manualReview.service && manualReview.rows.length>0; text: manualReview.rows.length+(manualReview.rows.length===1 ? " elemento · " : " elementos · ")+cleaning.sizeText(maintenance.data.size)+" instalados. El espacio recuperado puede ser menor." }
            ListView {
                Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                model: manualReview.rows
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: C.Button {
                    required property int index
                    required property var modelData
                    Accessible.name: modelData.label
                    width: ListView.view.width
                    text: modelData.label
                    contentItem: RowLayout {
                        C.Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: modelData.label; elide: Text.ElideMiddle }
                        C.Label { visible: !manualReview.service; text: cleaning.sizeText(modelData.size) }
                        C.Label { text: manualReview.service ? "Reiniciar…" : "Retirar…" }
                    }
                    onClicked: { confirmResource.row=index; confirmResource.label=modelData.label; confirmResource.open() }
                }
            }
            C.Button {
                visible: manualReview.service && maintenance.data.reminders===true
                text: "Reinicios pendientes…"
                enabled: !maintenance.busy
                onClicked: maintenance.review(4)
            }
            C.Button { text: "Volver a analizar"; enabled: !maintenance.busy; onClicked: maintenance.review(manualReview.mode) }
        }
    }
    C.Dialog {
        id: confirmResource
        property int row: -1
        property string label
        anchors.centerIn: parent
        modal: true
        width: Math.min(490,win.width-40)
        title: manualReview.service ? "¿Reiniciar el servicio?" : "¿Retirar este elemento?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
            text: manualReview.title+" · "+confirmResource.label+"\n\n"+(manualReview.service ?
                "Se interrumpirá brevemente. Espera a que finalicen los trabajos activos." :
                "Solo se retirará este elemento. Para recuperarlo tendrás que reinstalarlo.")
        }
        onAccepted: maintenance.review(manualReview.mode,row)
    }
    C.Dialog {
        id: cleaning
        anchors.centerIn: parent
        width: Math.min(720,win.width-24)
        height: Math.min(580,win.height-24)
        padding: 18
        modal: true
        title: "Caché de Pacman"
        standardButtons: C.Dialog.Close
        onOpened: maintenance.request(false)
        readonly property var files: maintenance.data.scope===-1 ? (maintenance.data.rows || []) : []
        function sizeText(bytes) {
            if (bytes === undefined) return "—"
            return Qt.locale("es_ES").formattedDataSize(bytes,1)
        }
        contentItem: ColumnLayout {
            spacing: 12
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: summary.implicitHeight+28
                radius: 10
                gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#0c3934" }
                        GradientStop { position: 1; color: "#105747" }
                    }
                RowLayout {
                    id: summary
                    anchors.fill: parent
                    anchors.margins: 14
                    Repeater {
                        model: ["Caché de Pacman","Recuperable (est.)","Archivos"]
                        ColumnLayout {
                            required property int index
                            required property string modelData
                            Layout.fillWidth: true
                            C.Label { text: modelData; color: "#9bdaca"; font.pointSize: 10 }
                            C.Label {
                                text: index === 2 ? cleaning.files.length : cleaning.sizeText(index === 0 ? maintenance.data.total : maintenance.data.size)
                                font.bold: true
                                color: "#f3fffb"
                            }
                        }
                    }
                }
            }
            C.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Se conservan las tres versiones más recientes por paquete y arquitectura, además de la versión instalada. Solo se retiran archivos de la caché estándar y sus firmas."
            }
            C.ProgressBar { visible: maintenance.busy; Layout.fillWidth: true; indeterminate: true }
            C.Label {
                Layout.fillWidth: true
                text: maintenance.data.note || ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.bold: true
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                id: cacheList
                model: cleaning.files
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: C.ItemDelegate {
                    required property var modelData
                    width: cacheList.width-14
                    hoverEnabled: true
                    C.ToolTip.visible: hovered
                    C.ToolTip.text: modelData.name
                    contentItem: RowLayout {
                        C.Label { text: modelData.name; textFormat: Text.PlainText; Layout.fillWidth: true; elide: Text.ElideMiddle }
                        C.Label { text: cleaning.sizeText(modelData.size) }
                    }
                }
            }
            C.Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: health.note; visible: health.note.length>0; wrapMode: Text.Wrap }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                C.Button { visible: maintenance.installed; text: "Programación semanal…"; enabled: !health.busy && !maintenance.busy; onClicked: schedule.open() }
                C.Button { text: "Analizar de nuevo"; enabled: !maintenance.busy; onClicked: maintenance.request(false) }
                C.Button {
                    text: "Limpiar caché…"
                    enabled: !maintenance.busy && cleaning.files.length>0
                    onClicked: confirmClean.open()
                }
            }
        }
    }
    C.Dialog {
        id: confirmClean
        anchors.centerIn: parent
        width: Math.min(460,win.width-40)
        modal: true
        title: "¿Eliminar los archivos indicados?"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            wrapMode: Text.Wrap
            text: "Se eliminarán de forma permanente "+cleaning.files.length+" archivos de /var/cache/pacman/pkg. Espacio estimado de "+cleaning.sizeText(maintenance.data.size)+". Las versiones retiradas ya no estarán disponibles para reinstalarlas sin conexión. Se solicitará autorización."
        }
        onAccepted: maintenance.request(true)
    }
    C.Dialog {
        id: recovery
        padding: 18
        anchors.centerIn: parent
        width: Math.min(700,win.width-24)
        height: Math.min(630,win.height-24)
        modal: true
        title: "Instantáneas y recuperación"
        standardButtons: C.Dialog.Close
        closePolicy: snapshots.busy ? C.Popup.NoAutoClose : C.Popup.CloseOnEscape
        onOpened: snapshots.request("status","")
        readonly property bool ready: snapshots.data.ready === true
        contentItem: C.ScrollView {
            id: recoveryScroll
            contentWidth: availableWidth
            ColumnLayout {
                width: recoveryScroll.availableWidth-14
                spacing: 12
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: snapNote.implicitHeight+28
                    radius: 10
                    color: "#103e37"
                    C.Label {
                        id: snapNote
                        anchors.centerIn: parent
                        width: parent.width-28
                        color: "#d8fff2"
                        text: snapshots.data.note || "Comprobando…"
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                }
                C.ProgressBar { visible: snapshots.busy; Layout.fillWidth: true; indeterminate: true }
                C.Label {
                    visible: recovery.ready
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: snapshots.data.protection || ""
                }
                K.Heading { text: "Puntos de recuperación"; level: 3 }
                C.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "Las instantáneas de la raíz no incluyen otros subvolúmenes como /home si está separado. Guarda también una copia externa."
                }
                RowLayout {
                    Layout.fillWidth: true
                    C.TextField {
                        id: snapName
                        Layout.fillWidth: true
                        Layout.minimumWidth: 60
                        enabled: recovery.ready && !snapshots.busy
                        maximumLength: 80
                        placeholderText: "Antes de actualizar"
                        Accessible.name: "Descripción de la instantánea"
                    }
                    C.Button {
                        text: "Crear…"
                        enabled: recovery.ready && !snapshots.busy
                        onClicked: confirmSnapshot.ask("create",snapName.text.trim() || "Antes de actualizar")
                    }
                    C.Button {
                        text: "Ver lista"
                        enabled: recovery.ready && !snapshots.busy
                        onClicked: snapshots.request("list","")
                    }
                }
                ListView {
                    id: history
                    Layout.fillWidth: true
                    visible: snapshots.data.rows !== undefined
                    Layout.preferredHeight: Math.min(186,Math.max(48,count*62))
                    model: snapshots.data.rows || []
                    clip: true
                    C.ScrollBar.vertical: C.ScrollBar {}
                    C.Label { visible: !history.count; text: "Aún no hay instantáneas."; anchors.centerIn: parent }
                    delegate: C.ItemDelegate {
                        required property var modelData
                        width: history.width-12
                        height: 62
                        enabled: !snapshots.busy
                        contentItem: RowLayout {
                            ColumnLayout {
                                Layout.fillWidth: true
                                C.Label { text: (modelData.before ? "Antes de actualizar · " : "")+"#"+modelData.number+"   "+modelData.description; textFormat: Text.PlainText; Layout.fillWidth: true; elide: Text.ElideRight; font.bold: true }
                                C.Label { text: modelData.date; textFormat: Text.PlainText }
                            }
                            C.Label { text: "Extraer copia…" }
                        }
                        onClicked: confirmSnapshot.ask("extract",modelData.number)
                    }
                }
                K.Heading { text: "Restaurar el sistema"; level: 3 }
                C.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: snapshots.data.restore ? "Comprueba la versión arrancada y guarda tus cambios antes de continuar." :
                        "Guarda tus archivos antes de restaurar. Si usas Limine, arranca la instantánea desde Snapshots y vuelve aquí. Con Btrfs Assistant selecciona la instantánea en Snapper y revisa el destino antes de confirmar."
                }
                C.Button {
                    text: "Abrir Btrfs Assistant…"
                    visible: snapshots.data.assistant === true
                    enabled: !snapshots.busy
                    onClicked: snapshots.request("assistant","")
                }
                C.Button {
                    text: "Abrir asistente de Limine…"
                    visible: snapshots.data.restore === true
                    enabled: snapshots.data.restore === true && !snapshots.busy
                    onClicked: confirmSnapshot.ask("restore","")
                }
            }
        }
    }
    C.Dialog {
        id: confirmSnapshot
        anchors.centerIn: parent
        width: Math.min(460,win.width-40)
        modal: true
        property string action
        property string argument
        function ask(op,arg) { action=op; argument=arg; open() }
        title: action==="create" ? "Crear instantánea" : action==="extract" ? "Extraer copia" : "Recuperación del sistema"
        standardButtons: C.Dialog.Cancel | C.Dialog.Ok
        contentItem: C.Label {
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: confirmSnapshot.action==="create" ?
                "Se creará una instantánea manual de solo lectura con la descripción «"+confirmSnapshot.argument+"». Se conservará hasta que se elimine." :
                confirmSnapshot.action==="extract" ? "Se copiará la raíz de la instantánea en /ayusos-recovery/root-"+confirmSnapshot.argument+". Solo el administrador podrá acceder a la copia. Los archivos actuales se conservan." :
                "Se abrirá el asistente de Limine para restaurar el sistema desde la instantánea arrancada. La restauración puede sustituir cambios posteriores. Revisa las opciones antes de confirmar en el asistente."
        }
        onAccepted: snapshots.request(action,argument)
    }
    C.Dialog {
        id: repos
        anchors.centerIn: parent
        width: Math.min(710,win.width-24)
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
                C.Button { text: "Reparar servidores oficiales…"; enabled: !backend.busy && !backend.reviewing; onClicked: win.openMirrorRepair() }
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
            text: "Se guardará una copia de pacman.conf en /etc y se restaurará la inclusión oficial de AyusOS con prioridad sobre CachyOS. No se cambiarán las claves ni se instalarán paquetes. Se solicitará autorización."
        }
        onAccepted: backend.restore()
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: width < 600 || win.compact ? 12 : 24
        spacing: win.compact ? 10 : 16
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Image { source: "qrc:/control.svg"; sourceSize.width: 38; sourceSize.height: 38 }
            K.Heading { text: win.width < 690 ? "AyusOS" : "AyusOS Control Center"; level: 1; Layout.fillWidth: true; elide: Text.ElideRight }
            K.SearchField {
                id: search
                autoAccept: false
                Layout.preferredWidth: Math.min(350,win.width*0.42)
                Layout.minimumWidth: 130
                placeholderText: "Buscar herramientas…"
                onTextChanged: scroll.contentItem.contentY = 0
                onAccepted: {
                    if (text.trim() && filtered.length === 1 && filtered[0].available)
                        win.openTool(filtered[0])
                }
            }
            C.ToolButton {
                text: "Actualizar datos"
                icon.name: "view-refresh"
                display: C.AbstractButton.IconOnly
                C.ToolTip.visible: hovered
                C.ToolTip.text: text
                onClicked: backend.refresh()
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: win.width < 700 ? 3 : 6
            uniformCellWidths: true
            columnSpacing: 6
            Repeater {
                model: ["AyusOS Doctor","Apariencia","Mantenimiento","Instantáneas","Repositorios","Configuración pendiente"]
                C.AbstractButton {
                    id: moduleButton
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: modelData
                    hoverEnabled: true
                    implicitHeight: 40
                    contentItem: RowLayout {
                        spacing: 7
                        Item { Layout.fillWidth: true }
                        Image {
                            visible: win.width >= 880
                            source: "image://theme/" + ["utilities-system-monitor","preferences-desktop-theme","edit-clear-history","document-open-recent","security-high","document-preview"][moduleButton.index]
                            sourceSize: Qt.size(22,22)
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                        }
                        C.Label { text: moduleButton.text; elide: Text.ElideRight; Layout.minimumWidth: 0 }
                        Item { Layout.fillWidth: true }
                    }
                    onClicked: [diagnosis,looks,maintMenu,recovery,repos,reviews][index].open()
                    C.ToolTip.visible: hovered || visualFocus
                    C.ToolTip.text: text
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered || parent.down ? Qt.alpha("#19b581",0.17) : Qt.alpha(win.palette.windowText,0.055)
                        border.color: parent.visualFocus ? "#19b581" : "transparent"
                    }
                }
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
                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#0c3934" } GradientStop { position: 1; color: "#105747" } }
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
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Repeater {
                        model: categories
                        C.AbstractButton {
                            id: filterButton
                            hoverEnabled: true
                            padding: 8
                            contentItem: C.Label {
                                text: filterButton.text
                                horizontalAlignment: Text.AlignHCenter
                                font.bold: filterButton.checked
                            }
                            required property int index
                            required property string modelData
                            text: modelData
                            checked: index === category
                            onClicked: { category = index; scroll.contentItem.contentY = 0 }
                            background: Rectangle {
                                radius: 8
                                color: parent.checked ? Qt.alpha("#19b581",0.22) : parent.hovered ? Qt.alpha(win.palette.windowText,0.07) : "transparent"
                                border.color: parent.checked || parent.visualFocus ? "#19b581" : "transparent"
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    C.Label {
                        visible: win.width > 660
                        opacity: 0.8
                        text: filtered.length === 1 ? "1 herramienta" : filtered.length + " herramientas"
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
                            implicitHeight: Math.max(win.compact ? 78 : 92, labels.implicitHeight + 2 * padding)
                            padding: win.compact ? 9 : 12
                            text: modelData.name
                            Accessible.description: detail.text
                            hoverEnabled: true
                            enabled: modelData.available
                            palette.disabled.text: win.palette.active.text
                            palette.disabled.windowText: win.palette.active.windowText
                            opacity: enabled ? 1 : 0.72
                            background: Rectangle {
                                radius: 12
                                color: card.down ? card.palette.mid : card.hovered ? Qt.tint(card.palette.base,"#1419b581") : card.palette.base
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
