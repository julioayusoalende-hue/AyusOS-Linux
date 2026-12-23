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
    local patch="$project/branding/apps/$name.patch"
    if [[ $name == update ]] && grep -Fq '"Arch-Update".into()' "$build_root/$name/src/tray/src/tray.rs"; then
        patch="$project/branding/apps/update-4.7.patch"
    fi
    if [[ $name == software && -f $build_root/$name/themes/classic.json ]]; then
        patch="$project/branding/apps/software-2.1.patch"
    fi
    git -C "$build_root/$name" apply --check "$patch"
    git -C "$build_root/$name" apply "$patch"
}

manifest=${AYUSOS_UPSTREAM_MANIFEST:-$project/branding/apps/upstream.tsv}
while IFS='|' read -r name package version source revision; do
    checkout "$name" "$source" "$revision" </dev/null
done < "$manifest"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-inicio.patch"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-icono.patch"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-canal-iso.patch"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-channel-check.patch"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-seguridad.patch"
git -C "$build_root/bienvenida" apply "$project/branding/apps/bienvenida-secciones.patch"
git -C "$build_root/software" apply "$project/branding/apps/software-icono.patch"

bash "$project/branding/apps/labels.sh" "$build_root"
icons="$project/archiso/airootfs/usr/local/share/icons/AyusOS/128x128/apps"
cp "$icons/ayusos-software.png" \
    "$build_root/software/icons/cachyos-pi.png"
cp "$icons/ayusos-software.png" \
    "$build_root/software/icons/cachyos-logo.png"
cp "$icons/ayusos-kernel.png" "$build_root/software/icons/cachyos-kernel.png"
meson setup "$build_root/bienvenida/build" "$build_root/bienvenida" --prefix=/usr
meson compile -C "$build_root/bienvenida/build"
cmake -S "$build_root/software" -B "$build_root/software/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build "$build_root/software/build" --parallel "$jobs"
python3 "$project/branding/apps/ayus-update/integrate.py" "$build_root/update/src"
manifest="$build_root/update/src/tray/Cargo.toml"
cargo test --locked --release --jobs "$jobs" --manifest-path "$manifest"
cargo build --locked --release --jobs "$jobs" --manifest-path "$manifest"
bash "$project/tests/ayus-update.sh"
for script in "$build_root/update/src/"{arch-update.sh,lib/*.sh}; do bash -n "$script"; done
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
