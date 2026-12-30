#include <QApplication>
#include <QIcon>
#include <QImage>
#include <QDebug>

// Actual Qt icon lookup in the built Live root. The default stays the
// existing Papirus Teal-derived theme, not the optional AyusOS Icons.
int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    QIcon::setThemeSearchPaths({"/usr/local/share/icons", "/usr/share/icons"});
    QIcon::setThemeName("AyusOS");
    for (const QString &name : QStringList{"network-wireless", "network-wired", "bluetooth",
                                           "audio-volume-high", "ayusos-software"}) {
        for (int size : {22, 24, 32}) {
            QImage img = QIcon::fromTheme(name).pixmap(size, size).toImage();
            if (img.isNull()) {
                qCritical() << "Missing actual tray icon" << name << size;
                return 1;
            }
        }
        qInfo() << name << "RESOLVED";
    }
    qInfo() << "ROLLING25_PAPIRUS_TRAY_ICON_RESOLUTION_PASS";
    return 0;
}
