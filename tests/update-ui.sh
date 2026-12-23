#!/bin/bash
# Non-root, offscreen integration. Pass an integrated src directory.
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp -r "$project/branding/control-center" "$tmp/cc"
cp -r "$1/lib" "$tmp/lib"
cp "$1/arch-update.sh" "$tmp/arch-update"
export HOME=$tmp XDG_STATE_HOME="$tmp/state custom" ARCH_UPDATE_LIBDIR=$tmp/lib
export PATH="$tmp:$PATH" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
sed "s|upstream=/usr/bin/arch-update$|upstream=$tmp/arch-update|" "$project/archiso/airootfs/usr/local/bin/ayusos-app" > "$tmp/wrapper"
printf '#!/bin/bash\nshift\nexec "$@"\n' > "$tmp/ghostty"
printf '#!/bin/bash\nexit 0\n' > "$tmp/pacman"
printf '#!/bin/bash\necho /etc/prueba.pacnew\n' > "$tmp/pacdiff"
chmod +x "$tmp"/{arch-update,wrapper,ghostty,pacman,pacdiff}
sed -i "s|/usr/bin/pacdiff|$tmp/pacdiff|" "$tmp/lib/review.py"
cd "$tmp/cc"
sed -i "s|/usr/bin/ghostty|$tmp/ghostty|g;s|/usr/local/bin/ayusos-app|$tmp/wrapper|" main.cpp
# Exercise the real click handlers, read backend and polling timer.
sed -i 's/C.Button { text: "Comprobar"; onClicked: failure/C.Button { id: checkReview; text: "Comprobar"; onClicked: failure/; /model: \["AyusOS Doctor"/i\                id: modules
/function testFilters() {/a\        modules.itemAt(5).clicked()\n        if (!reviews.paths.join("").includes("Aún no")) return\n        checkReview.clicked()\n        passed = true\n        return
' Main.qml
sed -i 's/            app.quit();/            QTimer::singleShot(3500,\&app,[\&,w]{ app.exit(w->property("reviewResult").toString()=="\/etc\/prueba.pacnew" ? 0 : 9); });/' main.cpp
sed -i '/property bool passed/a\    property string reviewResult: reviews.paths.join("")' Main.qml
bash build.sh
timeout 15 ./ayusos-control-center --self-test
grep -q prueba "$XDG_STATE_HOME/arch-update/pendientes.json"
