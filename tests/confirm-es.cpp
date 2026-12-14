#include <QCoreApplication>
#include <QTranslator>
#include <QDebug>
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    QTranslator es;
    if (argc != 2 || !es.load(QString::fromLocal8Bit(argv[1]))) return 1;
    auto back = es.translate("Calamares::ViewManager", "Go &Back", "@button");
    qInfo() << back;
    return back == QStringLiteral("← &Regresar") ? 0 : 1;
}
