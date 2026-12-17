#include <QFont>
#include <QString>
#include <cstdio>

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    const auto description = QString::fromUtf8(argv[1]);
    for (const auto family : {"Noto Sans", "Noto Sans Mono"}) {
        QFont font;
        auto spec = description;
        spec.replace("Noto Sans",family);
        if (!font.fromString(spec) || font.pointSize() != 11 ||
            font.weight() != QFont::Normal || font.family() != family) return 2;
    }
    printf("Qt %s OK\n",qVersion());
    return 0;
}
