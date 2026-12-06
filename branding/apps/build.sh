#!/usr/bin/env bash
# Build the AyusOS variants against the pinned upstream source revisions.
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
build_root=${1:?Indica un directorio de compilación nuevo}
mkdir -p "$build_root"
build_root=$(realpath "$build_root")
jobs=${AYUSOS_BUILD_JOBS:-3}
export CARGO_BUILD_JOBS="$jobs"

checkout() {
    local name=$1 repository=$2 revision=$3
    git init "$build_root/$name"
    git -C "$build_root/$name" fetch --depth 1 "$repository" "$revision"
    git -C "$build_root/$name" checkout --detach FETCH_HEAD
    git -C "$build_root/$name" apply --check "$project/branding/apps/$name.patch"
    git -C "$build_root/$name" apply "$project/branding/apps/$name.patch"
}

checkout bienvenida https://github.com/CachyOS/cachyos-welcome.git c8f5ba4d09c5f0e3dff5b4bdca5ba197c554c7c0
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-inicio.patch"
checkout software https://github.com/CachyOS/packageinstaller.git d8e0022942b9927421cdf04a9ab10d35dc77cb11
checkout update https://github.com/CachyOS/cachy-update.git 638c0267b5089b61267bea2bdfc2d6f2be98bcc5
checkout planificador https://github.com/CachyOS/scx-manager.git 67cecd9ae91b1d02dc1426349ffe9f43774494e6
checkout kernel https://github.com/CachyOS/kernel-manager.git 6b4a373e6a4e7295a0803034e597c4f2a055a411

cp "$project/archiso/airootfs/usr/share/icons/hicolor/256x256/apps/ayusos.png" \
    "$build_root/software/icons/cachyos-pi.png"
cp "$project/archiso/airootfs/usr/share/icons/hicolor/256x256/apps/ayusos.png" \
    "$build_root/software/icons/cachyos-logo.png"
meson setup "$build_root/bienvenida/build" "$build_root/bienvenida" --prefix=/usr
meson compile -C "$build_root/bienvenida/build"
cmake -S "$build_root/software" -B "$build_root/software/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build "$build_root/software/build" --parallel "$jobs"
manifest="$build_root/update/src/tray/Cargo.toml"
cargo test --locked --release --jobs "$jobs" --manifest-path "$manifest"
cargo build --locked --release --jobs "$jobs" --manifest-path "$manifest"
bash -n "$build_root/update/src/lib/notification.sh"

cmake -S "$build_root/planificador" -B "$build_root/planificador/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$build_root/planificador/prefix" \
    -DCMAKE_INSTALL_LIBDIR=lib
cmake --build "$build_root/planificador/build" --parallel "$jobs"
cmake --install "$build_root/planificador/build"
cmake -S "$build_root/kernel" -B "$build_root/kernel/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_PREFIX_PATH="$build_root/planificador/prefix"
cmake --build "$build_root/kernel/build" --parallel "$jobs"
