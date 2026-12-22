#pragma once
#include <QObject>
#include <QProcess>
#include <QJsonDocument>
#include <QJsonObject>
#include <QFileInfo>

class Snapshots : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    QProcess job;
    QVariantMap state;
    bool running=false;
    const QString helper="/usr/lib/ayusos-control-center/snapshots.py";
    void finish(QString message) {
        running=false;
        state["note"]=message;
        emit changed();
    }
public:
    Snapshots(){
        connect(&job,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
            if(e==QProcess::FailedToStart) finish("No se pudo iniciar el asistente.");
        });
        connect(&job,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            auto out=job.readAllStandardOutput();
            auto err=QString::fromUtf8(job.readAllStandardError()).trimmed();
            if(code || exit!=QProcess::NormalExit){
                finish(code==126 || code==127 ? "Autorización cancelada o denegada." :
                       "No se pudo completar la operación. "+err.left(380));
                return;
            }
            auto response=QJsonDocument::fromJson(out).object().toVariantMap();
            state.insert(response);
            finish(response.value("note","Respuesta no válida.").toString());
        });
    }
    QVariantMap data() const { return state; }
    bool busy() const { return running; }
    Q_INVOKABLE void request(QString op, QString arg){
        if(running) return;
        if(op=="assistant"){
            if(!state.value("assistant").toBool()) return;
            if(!QProcess::startDetached("/usr/bin/btrfs-assistant",QStringList{}))
                finish("No se pudo abrir el asistente de Btrfs.");
            return;
        }
        if(op=="restore"){
            if(!state.value("restore").toBool()) return;
            bool launched=QProcess::startDetached("/usr/bin/limine-snapper-restore",QStringList{});
            finish(launched ? "Asistente iniciado. Comprueba el resultado en su ventana." :
                              "No se pudo abrir Limine.");
            return;
        }
        QStringList args{helper,op};
        if(op=="status") state.clear();
        else {
            if(!state.value("ready").toBool()) return;
            if(op=="create" || op=="extract") args.append(arg);
            else if(op!="list") return;
        }
        running=true;
        state["note"]=op=="status" ? "Comprobando el sistema…" : "Esperando autorización o respuesta de Snapper…";
        emit changed();
        if(op=="status") job.start("/usr/bin/python3",{"-I",helper,op});
        else job.start("/usr/bin/pkexec",args);
    }
signals:
    void changed();
};
