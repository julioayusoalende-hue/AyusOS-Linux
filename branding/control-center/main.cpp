#include <QDateTime>
#include <QJsonArray>
#include <QStandardPaths>
#include <QFile>
#include "Health.h"
#include "Appearance.h"
#include "Maintenance.h"
#include "Snapshots.h"
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QProcess>
#include <QStorageInfo>
#include <QTimer>
#include <QJsonDocument>
#include <QJsonObject>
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
    {"Actualizaciones","Ver las actualizaciones en AyusOS Software","ayusos-update","Aplicaciones","/usr/bin/cachyos-pi",{"--updates"},"/usr/bin/cachyos-pi"},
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
    Q_PROPERTY(QString report READ report NOTIFY diagnosticsChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY diagnosticsChanged)
    Q_PROPERTY(bool repairable READ repairable NOTIFY diagnosticsChanged)
    QProcess diagnostic;
    QString details;
    bool fix=false, running=false, restoring=false;
    const QString helper="/usr/lib/ayusos-control-center/repos.py";
    QString status = "Comprobando…";
    QProcess check;
    Q_PROPERTY(QVariantMap configuration READ configuration NOTIFY reviewChanged)
    Q_PROPERTY(bool reviewing READ reviewing NOTIFY reviewChanged)
    QProcess review;
    QVariantMap config;
    bool working=false;
    void reportConfig(QString note) {
        working=false;
        config["note"]=note;
        emit reviewChanged();
    }
public:
    QVariantMap configuration() const {return config;}
    bool reviewing() const {return working;}
    Q_INVOKABLE void reviewConfig(QString path={},QString token={}) {
        if(working) return;
        working=true;
        config.clear();
        config["note"]=path.isEmpty() || path=="--mirrors" ? "Comprobando…" : "Esperando autorización y verificando las copias…";
        emit reviewChanged();
        review.disconnect(this);
        connect(&review,&QProcess::errorOccurred,this,[this](QProcess::ProcessError error){
            if(error==QProcess::FailedToStart) reportConfig("No se pudo iniciar la revisión.");
        });
        connect(&review,&QProcess::finished,this,[this](int code,QProcess::ExitStatus status){
            auto data=QJsonDocument::fromJson(review.readAllStandardOutput()).object();
            const auto error=QString::fromUtf8(review.readAllStandardError()).trimmed();
            if(status!=QProcess::NormalExit || code || !data.value("rows").isArray()) {
                reportConfig(error.isEmpty() ? "Revisión sin confirmar. Pulsa Comprobar." : error.left(480));
                return;
            }
            config=data.toVariantMap();
            reportConfig(data.value("note").toString());
        });
        QStringList args={"-I","/usr/lib/ayusos-control-center/pending.py"};
        if(!path.isEmpty()) args << path << token;
        review.start("/usr/bin/python3",args);
    }
    Q_INVOKABLE bool openSoftware() const {
        return QProcess::startDetached("/usr/bin/cachyos-pi",{"--updates"});
    }
    QString report() const { return details; }
    bool busy() const { return running; }
    bool repairable() const { return fix; }
    Q_INVOKABLE void diagnose(bool online=false) {
        if (running) return;
        running=true;
        restoring=fix=false;
        details=online ? "Verificando índices y firmas…" : "Leyendo Pacman…";
        emit diagnosticsChanged();
        diagnostic.start("/usr/bin/python3",{"-I",helper,online?"online":"local"});
    }
    Q_INVOKABLE void restore() {
        if (!fix || running) return;
        running=restoring=true;
        fix=false;
        details="Esperando autorización…";
        emit diagnosticsChanged();
        diagnostic.start("/usr/bin/pkexec",{helper,"restore"});
    }
    Center() {
        connect(&diagnostic,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            running=false;
            auto out=diagnostic.readAllStandardOutput();
            auto err=QString::fromUtf8(diagnostic.readAllStandardError()).trimmed();
            if (code || exit!=QProcess::NormalExit)
                details=(code==126 || code==127) ? "Autorización cancelada o denegada." : "No se pudo completar la operación. "+err.left(400);
            else if(restoring) {
                details=QString::fromUtf8(out).trimmed();
                refresh();
            } else {
                auto obj=QJsonDocument::fromJson(out).object();
                details=obj["report"].toString("Respuesta no válida.");
                fix=obj["repair"].toBool();
            }
            emit diagnosticsChanged();
        });
        connect(&diagnostic,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
            if(e!=QProcess::FailedToStart) return;
            running=false;
            details="No se pudo abrir la herramienta de diagnóstico o autorización.";
            emit diagnosticsChanged();
        });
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
    void reviewChanged();
    void changed();
    void diagnosticsChanged();
};
int main(int argc,char **argv){
    QApplication app(argc,argv);
    if(QIcon::themeName().isEmpty() || app.platformName()=="offscreen") QIcon::setThemeName("breeze");
    QIcon::setFallbackThemeName("breeze");
    app.setDesktopFileName("org.ayusos.controlcenter");
    app.setApplicationName("AyusOS Control Center");
    app.setWindowIcon(QIcon(":/control.svg"));
    if (app.arguments().contains("--check-launchers")) {
        bool ok = tools.size() == 12;
        for (const auto &tool : tools) {
            const bool found = Center::available(tool);
            qInfo() << tool.name << tool.executable << found;
            ok = ok && found;
        }
        return ok ? 0 : 1;
    }
    Center center;
    Snapshots snapshots;
    Maintenance maintenance;
    Appearance appearance;
    Health health;
    QObject::connect(&maintenance,&Maintenance::completed,&center,&Center::refresh);
    QQmlApplicationEngine engine;
    engine.addImageProvider("theme",new ThemeIcons);
    engine.rootContext()->setContextProperty("backend",&center);
    engine.rootContext()->setContextProperty("snapshots",&snapshots);
    engine.rootContext()->setContextProperty("maintenance",&maintenance);
    engine.rootContext()->setContextProperty("appearance",&appearance);
    engine.rootContext()->setContextProperty("health",&health);
    engine.load(QUrl("qrc:/Main.qml"));
    if(engine.rootObjects().isEmpty()) return 1;
    // Fixed unprivileged deep link: open the read-only preview only.
    // The existing guided repair still requires explicit authorization.
    const bool mirrorLink=app.arguments().contains("--repair-official-mirrors");
    if(mirrorLink) {
        const auto argc=app.arguments().size();
        if(argc!=2 && !(argc==3 && app.arguments().contains("--self-test"))) return 1;
        QTimer::singleShot(0,&app,[&]{
            if(!QMetaObject::invokeMethod(engine.rootObjects().first(),"openMirrorRepair")) app.exit(1);
        });
    }
    if(app.arguments().contains("--self-test")){
        QTimer::singleShot(1000,&app,[&]{
            auto w=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
            if(w && qEnvironmentVariableIsSet("AYUSOS_PREVIEW")) w->grabWindow().save(qEnvironmentVariable("AYUSOS_PREVIEW"));
            if(!w || center.launch(-1) || center.launch(tools.size()) ||
                center.items().size()!=12 || center.repo()=="Comprobando…") return app.exit(2);
            if(mirrorLink) {
                if(!w->property("mirrorRepairOpen").toBool()) return app.exit(5);
                qInfo()<<"AYUSOS_MIRROR_DEEP_LINK_PREVIEW_PASS";
                return app.quit();
            }
            if(!QMetaObject::invokeMethod(w,"testFilters")) return app.exit(3);
            if(!w->property("passed").toBool()) return app.exit(4);
            qInfo()<<center.stats()<<center.repo();
            app.quit();
        });
    }
    return app.exec();
}
#include "main.moc"
