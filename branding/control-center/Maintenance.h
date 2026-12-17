#pragma once
#include <QObject>
#include <QProcess>
#include <QJsonDocument>
#include <QJsonObject>

class Maintenance : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    QProcess job;
    QVariantMap state;
    bool running=false;
    const QString helper="/usr/lib/ayusos-control-center/maintenance.py";
    void finish(QString message){
        running=false;
        state["note"]=message;
        emit changed();
    }
public:
    Maintenance(){
        connect(&job,&QProcess::errorOccurred,this,[this](QProcess::ProcessError e){
            if(e==QProcess::FailedToStart) finish("No se pudo iniciar el asistente.");
        });
        connect(&job,&QProcess::finished,this,[this](int code,QProcess::ExitStatus exit){
            auto out=job.readAllStandardOutput();
            auto err=QString::fromUtf8(job.readAllStandardError()).trimmed();
            if(code || exit!=QProcess::NormalExit){
                finish(code==126 || code==127 ? "Autorización cancelada o denegada." :
                       "Operación interrumpida. "+err.left(380));
                return;
            }
            state=QJsonDocument::fromJson(out).object().toVariantMap();
            finish(state.value("note","Respuesta no válida.").toString());
            emit completed();
        });
    }
    QVariantMap data() const { return state; }
    bool busy() const { return running; }
    Q_INVOKABLE void request(bool clean){
        auto token=state.value("token").toString();
        if(running || (clean && token.isEmpty())) return;
        state.clear();
        running=true;
        state["note"]=clean ? "Esperando autorización o limpieza…" : "Analizando la caché…";
        emit changed();
        if(clean) job.start("/usr/bin/pkexec",{helper,"clean",token});
        else job.start("/usr/bin/python3",{"-I",helper,"scan"});
    }
signals:
    void changed();
    void completed();
};
