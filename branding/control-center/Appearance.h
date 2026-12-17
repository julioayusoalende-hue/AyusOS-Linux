#pragma once
#include <QObject>
#include <QProcess>
#include <QJsonDocument>
#include <QVariantMap>

class Appearance : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    QProcess job;
    QVariantMap result;
    bool running = false;
public:
    Appearance() {
        connect(&job, &QProcess::finished, this, [this](int code, QProcess::ExitStatus exit) {
            auto reply = QJsonDocument::fromJson(job.readAllStandardOutput()).toVariant().toMap();
            if (exit == QProcess::NormalExit && !code && reply.contains("ready"))
                result = reply;
            else {
                auto error = QString::fromUtf8(job.readAllStandardError()).trimmed();
                result["note"] = error.isEmpty() ? tr("No se pudo completar la operación.") : error;
            }
            running = false;
            emit changed();
        });
        connect(&job, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) {
                running = false;
                result["note"] = tr("No se pudo iniciar Python.");
                emit changed();
            }
        });
    }
    bool busy() const { return running; }
    QVariantMap data() const { return result; }
    Q_INVOKABLE void request(QString op, bool theme, bool panel, bool wallpaper) {
        if (running || (op!="apply" && op!="undo" && op!="status")) return;
        QStringList args{"-I","/usr/lib/ayusos-control-center/appearance.py",op};
        if (op=="apply") {
            if (!theme && !panel && !wallpaper) return;
            if (theme) args<<"theme";
            if (panel) args<<"panel";
            if (wallpaper) args<<"wallpaper";
        }
        running = true;
        emit changed();
        job.start("/usr/bin/python3",args);
    }
signals:
    void changed();
};
