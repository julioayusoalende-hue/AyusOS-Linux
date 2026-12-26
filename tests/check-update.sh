#!/usr/bin/env bash
set -euo pipefail
root=${1:-}
timer="$root/usr/lib/systemd/user/arch-update.timer"
tmpdir=$(mktemp -d)
trap 'rm -rf -- "$tmpdir"' EXIT
export tmpdir name=arch-update LANGUAGE=es_ES LANG=C XDG_DATA_HOME="$tmpdir"
mkdir "$tmpdir/applications"
touch "$tmpdir/applications/arch-update.desktop"
cat > "$tmpdir/notify-send" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$tmpdir/args"
printf '25\nclose\n'
STUB
chmod +x "$tmpdir/notify-send"
export PATH="$tmpdir:$PATH"
hook="$root/etc/pacman.d/hooks/cachyos-reboot-required.hook"
reboot="$root/usr/share/libalpm/scripts/ayusos-reboot-required"
grep -Fxq 'Exec = /usr/share/libalpm/scripts/ayusos-reboot-required' "$hook"
grep -Fxq 'NeedsTargets' "$hook"
test -x "$reboot"
printf '#!/bin/sh\necho testuser\n' > "$tmpdir/users"
cat > "$tmpdir/busctl" <<'STUB'
#!/usr/bin/env bash
if [[ " $* " == *" call "* ]]; then
    printf '%s\n' "$@" >> "$tmpdir/reboot-args"
fi
STUB
chmod +x "$tmpdir/users" "$tmpdir/busctl"
printf 'systemd\nmesa\n' | "$reboot"
test "$(grep -Fxc 'AyusOS Update' "$tmpdir/reboot-args")" = 1
grep -Fxq 'ayusos-update' "$tmpdir/reboot-args"
grep -Fxq 'Se recomienda reiniciar' "$tmpdir/reboot-args"
! grep -Fiq cachyos "$tmpdir/reboot-args" || exit 1
: > "$tmpdir/reboot-args"
LANGUAGE=en_US "$reboot" <<< mesa
grep -Fxq 'Reboot recommended!' "$tmpdir/reboot-args"
grep -Fxq 'AyusOS Update' "$tmpdir/reboot-args"
