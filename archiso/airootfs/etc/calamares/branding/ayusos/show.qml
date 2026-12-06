import QtQuick
import calamares.slideshow 1.0

Presentation {
    id: tour
    loopSlides: true
    property bool playing: false

    function onActivate() {
        currentSlide = 0;
        playing = true;
    }

    function onLeave() {
        playing = false;
    }

    Timer {
        id: advance
        interval: 9500
        repeat: true
        running: tour.activatedInCalamares && tour.playing
        onTriggered: tour.goToNextSlide()
    }

    TourSlide {
        heading: "Welcome to AyusOS"
        headingEs: "Te damos la bienvenida"
        description: "A desktop that evolves with continuous updates. Explore what you can do while AyusOS installs."
        descriptionEs: "Un escritorio que evoluciona con actualizaciones continuas. Descubre sus funciones mientras se instala AyusOS."
        artwork: "logo.png"
    }

    TourSlide {
        heading: "Make Plasma yours"
        headingEs: "Personaliza Plasma"
        description: "Arrange panels and widgets, switch between virtual desktops and choose an AyusOS wallpaper, including designs with light and dark variants."
        descriptionEs: "Organiza paneles y widgets, cambia entre escritorios virtuales y elige un fondo de AyusOS, con diseños en variantes clara y oscura."
        artwork: "tour/plasma.jpg"
        desktopPreview: true
    }

    TourSlide {
        heading: "Find your apps"
        headingEs: "Encuentra tus aplicaciones"
        description: "AyusOS Software brings package browsing, installation and removal together in one place."
        descriptionEs: "Explora, instala y elimina aplicaciones y paquetes desde AyusOS Software."
        artwork: "tour/ayusos-software.png"
    }

    TourSlide {
        heading: "Keep AyusOS up to date"
        headingEs: "Mantén AyusOS al día"
        description: "AyusOS Update alerts you from the system tray when updates are available."
        descriptionEs: "AyusOS Update te avisa desde la bandeja del sistema cuando hay actualizaciones disponibles."
        artwork: "tour/ayusos-update.png"
    }

    TourSlide {
        heading: "Find your way after setup"
        headingEs: "Empieza con AyusOS"
        description: "Open AyusOS Welcome to find documentation, support and shortcuts to system tools."
        descriptionEs: "Abre AyusOS Bienvenida para encontrar documentación, ayuda y accesos a las herramientas del sistema."
        artwork: "tour/ayusos-bienvenida.png"
    }
}
