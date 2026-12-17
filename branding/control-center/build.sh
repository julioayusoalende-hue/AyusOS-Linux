#!/bin/bash
set -euo pipefail
qt=$(pkg-config --variable=libexecdir Qt6Core)
"$qt/moc" main.cpp -o main.moc
"$qt/moc" Snapshots.h -o moc_snapshots.cpp
"$qt/moc" Maintenance.h -o moc_maintenance.cpp
"$qt/moc" Appearance.h -o moc_appearance.cpp
"$qt/moc" Health.h -o moc_health.cpp
"$qt/rcc" resources.qrc -o resources.cpp
g++ -std=c++17 -fPIC -O2 -Wall -Wextra main.cpp moc_health.cpp moc_appearance.cpp moc_maintenance.cpp moc_snapshots.cpp resources.cpp $(pkg-config --cflags --libs Qt6Quick Qt6Widgets) -o ayusos-control-center
