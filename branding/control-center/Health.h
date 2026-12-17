#pragma once
#include <QObject>
#include <QProcess>
#include <QJsonDocument>
#include <QFileDialog>
#include <QSaveFile>
#include <QStandardPaths>

class Health : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QVariantList rows READ rows NOTIFY changed)
    Q_PROPERTY(QString note READ note NOTIFY changed)
    Q_PROPERTY(bool canSync READ canSync CONSTANT)
    QProcess job;
    QVariantList list;
    QString msg;
    QByteArray report;
    bool running=false;
public:
    Health() {
        connect(&job,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            auto obj=QJsonDocument::fromJson(job.readAllStandardOutput()).toVariant().toMap();
            running=false;
            if(!code && exit==QProcess::NormalExit && !obj.value("report").toString().isEmpty()){
                list=obj.value("rows").toList();
                report=obj.value("report").toString().toUtf8();
            }
            msg=list.isEmpty() ? "No se pudo completar el diagnóstico." : "Selecciona un apartado para ver los detalles.";
            emit changed();
        });
        connect(&job,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
            if(e!=QProcess::FailedToStart) return;
            running=false;
            msg="No se pudo iniciar Python.";
            emit changed();
        });
    }
    bool busy() const { return running; }
    QString note() const { return msg; }
    QVariantList rows() const { return list; }
    bool canSync() const {
        return !QFileInfo::exists("/run/archiso/bootmnt") && QFileInfo("/usr/bin/ghostty").isExecutable()
            && QFileInfo("/usr/bin/sudo").isExecutable();
    }
    Q_INVOKABLE void scan(){
        if(running) return;
        running=true;
        list.clear();
        report.clear();
        msg="Comprobando el equipo sin modificarlo…";
        emit changed();
        job.start("/usr/bin/python3",{"-I","/usr/lib/ayusos-control-center/health.py"});
    }
    Q_INVOKABLE void syncPackages(){
        if(running || !canSync()) return;
        if(QFileInfo::exists("/var/lib/pacman/db.lck"))
            msg="Pacman tiene un bloqueo. Espera a que termine.";
        else if(QProcess::startDetached("/usr/bin/ghostty",{"--wait-after-command=true","-e","/usr/bin/sudo","/usr/bin/pacman","-Syyu"}))
            msg="Revisa la operación en Ghostty. Cuando termine, vuelve a analizar.";
        else msg="No se pudo iniciar Ghostty.";
        emit changed();
    }
    Q_INVOKABLE void save(){
        if(report.isEmpty()) return;
        auto name=QFileDialog::getSaveFileName(nullptr,"Guardar informe",
            QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)+"/AyusOS.txt","Texto (*.txt)");
        if(name.isEmpty()) return;
        QSaveFile file(name);
        msg=file.open(QIODevice::WriteOnly) && file.write(report)==report.size() && file.commit()
            ? "Informe guardado en "+name : "No se pudo guardar el informe.";
        emit changed();
    }
signals:
    void changed();
};
