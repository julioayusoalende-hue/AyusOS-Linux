import QtQuick
import calamares.slideshow 1.0

Presentation {
    id: presentation

    function onActivate() {
        currentSlide = 0
    }

    Timer {
        interval: 8000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    component TourSlide: Slide {
        id: tour

        required property string heading
        required property string explanation
        required property string wallpaper

        Rectangle {
            anchors.fill: parent
            color: "#251436"

            Image {
                anchors.fill: parent
                source: "/usr/share/backgrounds/ayusos/" + tour.wallpaper
                sourceSize.width: 1000
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }

            Rectangle {
                anchors.fill: parent
                color: "#b31b1029"
            }

            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 540)
                spacing: 14

                Text {
                    width: parent.width
                    text: tour.heading
                    color: "#ffffff"
                    font.family: "Ubuntu Sans"
                    font.pixelSize: 27
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: tour.explanation
                    color: "#ffe0c5"
                    font.family: "Ubuntu Sans"
                    font.pixelSize: 18
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    TourSlide {
        heading: qsTr("Bienvenido a AyusOS Linux")
        explanation: qsTr("AyusOS reúne Ubuntu 26.04 LTS y un escritorio GNOME en español.")
        wallpaper: "emblema-ubuntu-oscuro.jpg"
    }

    TourSlide {
        heading: qsTr("Encuentra tus aplicaciones")
        explanation: qsTr("Abre AiO Debian GUI para instalar aplicaciones de Flathub y paquetes APT.")
        wallpaper: "guadarrama-claro.jpg"
    }

    TourSlide {
        heading: qsTr("Mantén el sistema al día")
        explanation: qsTr("Usa AiO Debian GUI para actualizar el sistema y gestionar tus aplicaciones.")
        wallpaper: "matrix-oscuro.jpg"
    }

    TourSlide {
        heading: qsTr("Personaliza el escritorio")
        explanation: qsTr("En Configuración → Apariencia puedes alternar entre el emblema de Ubuntu y los fondos clásicos de AyusOS.")
        wallpaper: "seda-granate-claro.jpg"
    }
}
