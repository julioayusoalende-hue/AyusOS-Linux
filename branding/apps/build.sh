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
    [[ $(git -C "$build_root/$name" rev-parse HEAD) == "$revision" ]]
    if [[ $name == software ]]; then
        [[ $repository == https://github.com/julioayusoalende-hue/AyusOS-Software.git ]]
        test -f "$build_root/software/packaging/version.tsv"
        return
    fi
    local patch="$project/branding/apps/$name.patch"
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

bash "$project/branding/apps/labels.sh" "$build_root"
meson setup "$build_root/bienvenida/build" "$build_root/bienvenida" --prefix=/usr
meson compile -C "$build_root/bienvenida/build"
cmake -S "$build_root/software" -B "$build_root/software/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX:PATH=/usr -DCMAKE_INSTALL_LIBDIR:PATH=lib -DBUILD_TESTING=ON
cmake --build "$build_root/software/build" --parallel "$jobs"
QT_QPA_PLATFORM=offscreen ctest --test-dir "$build_root/software/build" --output-on-failure --no-tests=error
bash "$build_root/software/packaging/stage.sh" "$build_root/software/build" "$build_root/software/stage"
cmake -S "$build_root/planificador" -B "$build_root/planificador/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$build_root/planificador/prefix" \
    -DCMAKE_INSTALL_LIBDIR=lib
cmake --build "$build_root/planificador/build" --parallel "$jobs"
cmake --install "$build_root/planificador/build"
cmake -S "$build_root/kernel" -B "$build_root/kernel/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_PREFIX_PATH="$build_root/planificador/prefix"
cmake --build "$build_root/kernel/build" --parallel "$jobs"
