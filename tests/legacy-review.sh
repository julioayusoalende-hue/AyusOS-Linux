#!/usr/bin/env bash
set -euo pipefail
root=${1:-/}
lib="$root/usr/share/arch-update/lib"
test -L "$lib/review.py"
test -f "$lib/review.py"
test "$lib/review.py" -ef "$root/usr/lib/ayusos/software-review.py"
test ! -e "$lib/check_updates.sh"
test ! -e "$lib/automatic.sh"
test "$root/usr/lib/arch-update/arch-update-tray" -ef "$root/usr/bin/ayusos-software-tray"
echo REVIEW_COMPAT_ONLY
for step in orphan_packages flatpak_unused_packages packages_cache pacnew_files kernel_reboot restart_services; do
    test "$lib/$step.sh" -ef "$lib/transition.sh"
done
bash -n "$lib/transition.sh"
