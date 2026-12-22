#pragma once
#include <QObject>
#include <QDir>
#include <QFileInfo>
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
    Q_PROPERTY(QStringList backups READ backups NOTIFY changed)
    Q_PROPERTY(bool scheduled READ scheduled NOTIFY changed)
    QProcess job, task;
    QVariantList list;
    QString msg;
    QByteArray report;
    bool running=false;
public:
    Health() {
        connect(&task,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            running=false;
            bool ok=!code && exit==QProcess::NormalExit;
            msg=QString::fromUtf8(ok ? task.readAllStandardOutput() : task.readAllStandardError()).trimmed().left(450);
            if(msg.isEmpty()) msg=ok ? "Preferencia guardada." : "Operación cancelada o fallida.";
            emit changed();
        });
        connect(&task,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
            if(e!=QProcess::FailedToStart) return;
            running=false;
            msg="No se pudo iniciar la operación.";
            emit changed();
        });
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
    QStringList backups() const {
        QDir dir(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)+"/ayusos/backups");
        return dir.entryList({"*.json"},QDir::Files|QDir::NoSymLinks,QDir::Name|QDir::Reversed);
    }
    bool scheduled() const {
        return QFileInfo::exists("/etc/systemd/system/timers.target.wants/ayusos-maintenance.timer");
    }
    Q_INVOKABLE void perform(QString mode,QString name){
        if(running) return;
        if(mode=="save" || mode=="restore"){
            QStringList args={"-I","/usr/lib/ayusos-control-center/desktop_backup.py",mode};
            if(mode=="restore"){
                if(!backups().contains(name)) return;
                args<<name;
            }
            running=true;
            msg="Procesando preferencias…";
            task.start("/usr/bin/python3",args);
        }else if(!canSync()) return;
        else if(mode=="enable" || mode=="disable"){
            running=true;
            msg="Esperando autorización…";
            task.start("/usr/bin/pkexec",{"/usr/bin/systemctl",mode,"--now","ayusos-maintenance.timer"});
        }else if(QStringList{"check","sync","kernel","repair","migrate"}.contains(mode)){
            msg=QProcess::startDetached("/usr/bin/ghostty",{"--wait-after-command=true","-e",
                "/usr/lib/ayusos-control-center/doctor.py",mode})
                ? "Revisa el resultado en Ghostty y vuelve a analizar." : "No se pudo iniciar Ghostty.";
        }else return;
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
