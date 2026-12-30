#!/bin/bash
# Called over loopback HTTP by the disposable KVM harness only.
set -euo pipefail
base=http://10.0.2.2:8765
logfile=$(mktemp)
work=$(mktemp -d)
exec 3>&1
exec >"$logfile" 2>&1
finish() {
    rc=$?
    trap - EXIT
    echo "AYUS_TEST_EXIT=$rc"
    curl -fsS --retry 3 -X POST --data-binary @"$logfile" "$base/health/$rc" || true
    echo "AYUS_TEST_EXIT=$rc" >&3
    rm -rf -- "$work"
    exit "$rc"
}
trap finish EXIT
curl -fsS "$base/health-guest.sh" -o "$work/guest.sh"
curl -fsS "$base/candidate.deb" -o "$work/candidate.deb"
bash "$work/guest.sh" "$work/candidate.deb"
