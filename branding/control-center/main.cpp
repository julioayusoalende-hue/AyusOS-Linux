#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QProcess>
#include <QStorageInfo>
#include <QTimer>
#include <QFileInfo>
#include <QIcon>
#include <QQuickImageProvider>

class ThemeIcons : public QQuickImageProvider {
public:
    ThemeIcons() : QQuickImageProvider(Pixmap) {}
    QPixmap requestPixmap(const QString &name, QSize *size, const QSize &requested) override {
        auto icon = QIcon::fromTheme(name, QIcon(":/control.svg"));
        auto pixmap = icon.pixmap(requested.isValid() ? requested : QSize(64,64));
        if (size) *size = pixmap.size();
        return pixmap;
    }
};
#include <QLocale>
#include <sys/sysinfo.h>

struct Tool {
    QString name, detail, icon, group, executable;
    QStringList args{};
    QString requiresFile{};
};
const QString wrapper = "/usr/local/bin/ayusos-app";
Tool systemMonitor() {
    if (!QFileInfo("/usr/bin/plasma-systemmonitor").isExecutable())
        return {"Monitor del sistema","Ver procesos con btop en Ghostty","utilities-system-monitor",
                "Sistema","/usr/bin/ghostty",{"-e","/usr/bin/btop"},"/usr/bin/btop"};
    return {"Monitor del sistema","Ver procesos y consumo de recursos","utilities-system-monitor","Sistema","/usr/bin/plasma-systemmonitor"};
}
const QList<Tool> tools = {
    {"Software","Instalar y quitar aplicaciones","ayusos-software","Aplicaciones",wrapper,{"software"},"/usr/bin/cachyos-pi"},
    {"Actualizaciones","Abrir AyusOS Update en Ghostty","ayusos-update","Aplicaciones","/usr/bin/ghostty",{"-e",wrapper,"update"},"/usr/bin/arch-update"},
    {"Bienvenida","Primeros pasos y utilidades","ayusos-bienvenida","Aplicaciones",wrapper,{"bienvenida"},"/usr/bin/cachyos-hello"},
    {"Limine Editor","Configurar el menú de arranque","limine-editor","Sistema","/usr/bin/limine-editor"},
    {"Núcleos","Gestionar versiones de Linux","ayusos-kernel","Sistema",wrapper,{"kernel"},"/usr/bin/cachyos-kernel-manager"},
    {"Planificador","Ajustar el rendimiento de la CPU","ayusos-planificador","Sistema",wrapper,{"planificador"},"/usr/bin/scx-manager"},
    {"Discos","Consultar unidades y particiones","drive-removable-media","Sistema","/usr/bin/gnome-disks"},
    systemMonitor(),
    {"Información del equipo","Consultar hardware y dispositivos","computer","Sistema","/usr/bin/kinfocenter"},
    {"Preferencias","Personalizar KDE Plasma","systemsettings","Escritorio","/usr/bin/systemsettings"},
    {"Tema global","Elegir o recuperar el tema AyusOS","preferences-desktop-theme","Escritorio","/usr/bin/kcmshell6",{"kcm_lookandfeel"}},
    {"Fondos de pantalla","Cambiar la imagen del escritorio","preferences-desktop-wallpaper","Escritorio","/usr/bin/kcmshell6",{"kcm_wallpaper"}}
};

class Center : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString repo READ repo NOTIFY changed)
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)
    Q_PROPERTY(QStringList stats READ stats NOTIFY changed)
    QString status = "Comprobando…";
    QProcess check;
public:
    Center() {
        connect(&check,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            if (code || exit!=QProcess::NormalExit) status="No verificable";
            else status=check.readAllStandardOutput().split('\n').contains("ayusos")
                ? "Configurado" : "Sin configurar";
            emit changed();
        });
        connect(&check,&QProcess::errorOccurred,this,[this]{
            status="No verificable"; emit changed();
        });
        refresh();
    }
    QString repo() const { return status; }
    Q_INVOKABLE void refresh() {
        if(check.state()!=QProcess::NotRunning) return;
        status="Comprobando…";
        emit changed();
        check.start("/usr/bin/pacman-conf",{"--repo-list"});
    }
    static bool available(const Tool &t) {
        if (t.executable=="/usr/bin/kcmshell6" &&
            !QFileInfo::exists("/usr/lib/qt6/plugins/plasma/kcms/systemsettings/" + t.args.first() + ".so"))
            return false;
        return QFileInfo(t.executable).isExecutable()
            && (t.requiresFile.isEmpty() || QFileInfo(t.requiresFile).isExecutable())
            && (!t.args.contains(wrapper) || QFileInfo(wrapper).isExecutable());
    }
    QVariantList items() const {
        QVariantList result;
        for (const auto &t: tools) {
            QString icon = "image://theme/" + t.icon;
            if (!QIcon::hasThemeIcon(t.icon)) {
                static const QStringList defaults = {
                    "apps/48/system-software-install", "status/24/system-software-update",
                    "actions/32/help-about", "devices/64/drive-harddisk", "devices/64/cpu",
                    "preferences/32/preferences-system-performance", "preferences/32/drive-removable-media",
                    "apps/48/utilities-system-monitor", "devices/64/computer", "apps/48/systemsettings",
                    "preferences/32/preferences-desktop-theme", "preferences/32/preferences-desktop-wallpaper"
                };
                auto path = "/usr/share/icons/breeze/" + defaults.value(result.size()) + ".svg";
                if (QFileInfo::exists(path)) icon = QUrl::fromLocalFile(path).toString();
            }
            result.append(QVariantMap{{"name",t.name},{"detail",t.detail},{"group",t.group},
                {"icon",icon},{"available",available(t)},{"idx",result.size()}});
        }
        return result;
    }
    QStringList stats() const {
        QStorageInfo disk("/");
        struct sysinfo info{};
        auto fmt=[](qint64 n){return QLocale(QLocale::Spanish).formattedDataSize(n,1);};
        return {QSysInfo::kernelVersion(),sysinfo(&info)==0?fmt(qint64(info.totalram)*info.mem_unit):"—",
            disk.isReady()?fmt(disk.bytesAvailable()):"—"};
    }
    Q_INVOKABLE bool launch(int index) {
        if(index<0 || index>=tools.size()) return false;
        const auto &t=tools.at(index);
        return available(t) && QProcess::startDetached(t.executable,t.args);
    }
signals:
    void changed();
};
int main(int argc,char **argv){
    QApplication app(argc,argv);
    if(QIcon::themeName().isEmpty() || app.platformName()=="offscreen") QIcon::setThemeName("breeze");
    QIcon::setFallbackThemeName("breeze");
    app.setDesktopFileName("org.ayusos.controlcenter");
    app.setApplicationName("AyusOS Control Center");
    app.setWindowIcon(QIcon(":/control.svg"));
    Center center;
    QQmlApplicationEngine engine;
    engine.addImageProvider("theme",new ThemeIcons);
    engine.rootContext()->setContextProperty("backend",&center);
    engine.load(QUrl("qrc:/Main.qml"));
    if(engine.rootObjects().isEmpty()) return 1;
    if(app.arguments().contains("--self-test")){
        QTimer::singleShot(1000,&app,[&]{
            auto w=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
            if(w && qEnvironmentVariableIsSet("AYUSOS_PREVIEW")) w->grabWindow().save(qEnvironmentVariable("AYUSOS_PREVIEW"));
            if(!w || center.launch(-1) || center.launch(tools.size()) ||
                center.items().size()!=12 || center.repo()=="Comprobando…") return app.exit(2);
            if(!QMetaObject::invokeMethod(w,"testFilters")) return app.exit(3);
            if(!w->property("passed").toBool()) return app.exit(4);
            qInfo()<<center.stats()<<center.repo();
            app.quit();
        });
    }
    return app.exec();
}
#include "main.moc"
