#!/bin/bash
set -euo pipefail
qt=$(pkg-config --variable=libexecdir Qt6Core)
"$qt/moc" main.cpp -o main.moc
"$qt/rcc" resources.qrc -o resources.cpp
g++ -std=c++17 -fPIC -O2 -Wall -Wextra main.cpp resources.cpp $(pkg-config --cflags --libs Qt6Quick Qt6Widgets) -o ayusos-control-center
