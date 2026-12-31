#!/bin/bash
# Compare exact source identity plus Archiso's two documented image metadata lines.
set -Eeuo pipefail
template=${1:?template}
actual=${2:?actual os-release}
name=${3:?image name}
version=${4:?image version}
test "$name" = ayusos-rolling-2.5
[[ "$version" =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}$ ]]
test -f "$template"
test -f "$actual"
grep -Fxq 'VERSION_ID="2.5"' "$template"
if grep -Eq '^(IMAGE_ID|IMAGE_VERSION)=' "$template"; then echo 'Unexpected image metadata in source template'; exit 1; fi
echo "RELEASE_IDENTITY_INPUTS"
sha256sum "$template" "$actual"
grep -E '^(NAME|PRETTY_NAME|ID|VERSION_ID|BUILD_ID|IMAGE_ID|IMAGE_VERSION)=' "$actual"
cmp <(cat "$template"; printf 'IMAGE_ID=%s\nIMAGE_VERSION=%s\n' "$name" "$version") "$actual"
echo STABLE_RELEASE_EXACT_ARCHISO_METADATA_PASS
