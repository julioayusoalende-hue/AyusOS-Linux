#!/bin/bash
# Only exact signed stable packages. Requires a final companion-verified lock.
set -Eeuo pipefail
test "${GITHUB_ACTIONS:-}" = true
test "${GITHUB_REF:-}" = refs/heads/ci/rolling-25-stable-verified
pub=${1:?official AyusOS public key}
lock=${2:?verified inventory lock}
out=${3:?output directory}
test "$(gpg --batch --with-colons --show-keys "$pub" | awk -F: '$1=="fpr"&&!n++{print $10}')" = 6CE1E4751A400903E43BE89C57F5D9D9BB75A13D
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$out"
gpg --batch --dearmor <"$pub" >"$tmp/key.gpg"
python3 - "$lock" "$tmp" <<'PY'
import json,re,sys
from pathlib import Path
d=json.load(open(sys.argv[1])); out=Path(sys.argv[2])
assert d["state"]=="approved_for_stable_preparation" and d["software"]=="0.1.4","Companion 0.1.4+CC13 pending; no build"
assert re.fullmatch(r"[a-f0-9]{40}",d["repo_pin"])
assert set(d["packages"])=={"ayusos-apps","ayusos-branding","ayusos-control-center","ayusos-icons","limine-editor","limine-snapper-sync"}
assert d["packages"]["ayusos-control-center"]["version"].startswith("1.0.0-13.")
assert re.fullmatch(r"0\.1\.1-1(?:\.[0-9]+)?",d["packages"]["ayusos-icons"]["version"])
assert d["packages"]["ayusos-branding"]["version"]=="2026.12.30.113-1.528639532580001"
assert d["repo_pin"]=="66d1c2e53e9cd8251a3db5c287ffa9223ce24382"
assert d["packages"]["ayusos-apps"]["version"]=="2026.12.31.1-1.529521103080001"
assert d["software_source"]=="e817aa7bf669f0c7bf3220997da8e0dea7e279b9"
assert d["software_helper_sha256"]=="18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d"
assert d["canonical_source"]=="ef0838f809348d2cfc4db02d640d8ea016aff1ea" and d["public_verification_run"]==52977305977
for k in ("db_sha256","files_sha256","db_sig_sha256","files_sig_sha256","input_lock_sha256"): assert re.fullmatch(r"[a-f0-9]{64}",d[k])
rows=[]
sigs=[d["db_sig_sha256"]+"  ayusos.db.sig",d["files_sig_sha256"]+"  ayusos.files.sig",d["input_lock_sha256"]+"  input.lock"]
for name,p in d["packages"].items():
    assert re.fullmatch(r"[a-zA-Z0-9._+-]+\.pkg\.tar\.zst",p["filename"])
    assert re.fullmatch(r"[a-f0-9]{64}",p["sha256"]) and re.fullmatch(r"[a-f0-9]{64}",p["sig_sha256"])
    sigs.append(p["sig_sha256"]+"  "+p["filename"]+".sig")
    assert re.fullmatch(r"[a-zA-Z0-9._+:-]+",p["version"])
    rows.append("|".join((name,p["version"],p["filename"],p["sha256"])))
(out/"pin").write_text(d["repo_pin"]+"\n")
(out/"index-shas").write_text(d["db_sha256"]+"  ayusos.db\n"+d["files_sha256"]+"  ayusos.files\n")
(out/"packages").write_text("\n".join(sorted(rows))+"\n")
(out/"sig-shas").write_text("\n".join(sorted(sigs))+"\n")
PY
pin=$(cat "$tmp/pin")
fetch() {
    local file=$1
    [[ "$file" =~ ^[A-Za-z0-9._+-]+$ ]]
    if curl -fsSL --retry 2 --connect-timeout 10 --proto '=https' --proto-redir '=https' "https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Rolling/$pin/x86_64/$file" -o "$out/$file"; then
        return
    fi
    if [[ ! -d "$tmp/git" ]]; then
        git init -q "$tmp/git"
        git -C "$tmp/git" remote add origin https://github.com/julioayusoalende-hue/AyusOS-Rolling.git
        git -C "$tmp/git" config remote.origin.promisor true
        git -C "$tmp/git" config remote.origin.partialclonefilter blob:none
        git -C "$tmp/git" fetch --filter=blob:none --depth 1 origin "$pin"
        test "$(git -C "$tmp/git" rev-parse FETCH_HEAD)" = "$pin"
    fi
    git -C "$tmp/git" cat-file blob "$pin:x86_64/$file" >"$out/$file"
}
for file in ayusos.db ayusos.files; do
    fetch "$file"
    fetch "$file.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$file.sig" "$out/$file"
done
(cd "$out"; sha256sum -c "$tmp/index-shas")
# Before accepting the index, verify it enumerates exactly the six locked
# package names/files/versions/hashes; no missing or unexpected entries.
bsdtar -xOf "$out/ayusos.db" '*/desc' >"$tmp/descs"
python3 - "$tmp/descs" "$tmp/packages" <<'PY'
import sys,re
from pathlib import Path
s=Path(sys.argv[1]).read_text()
entries=[]
for section in re.split(r"(?m)(?=^%FILENAME%$)",s):
    if not section.strip():continue
    values=dict(re.findall(r"(?m)^%([A-Z0-9]+)%\n([^\n]+)",section))
    entries.append("|".join(values[k] for k in ("NAME","VERSION","FILENAME","SHA256SUM")))
assert sorted(entries)==Path(sys.argv[2]).read_text().splitlines(),entries
PY
while IFS='|' read -r name version filename sha; do
    fetch "$filename"
    fetch "$filename.sig"
    gpgv --keyring "$tmp/key.gpg" "$out/$filename.sig" "$out/$filename"
    test "$(pacman -Qp "$out/$filename")" = "$name $version"
    printf '%s  %s\n' "$sha" "$out/$filename" | sha256sum --strict -c
done <"$tmp/packages"
# The package's actual compiled Software identity and companion dependency.
bsdtar -xOf "$out"/ayusos-apps-*.pkg.tar.zst usr/share/ayusos-software/build/version.tsv | grep -Fx 'ayusos-software|0.1.4'
bsdtar -xOf "$out"/ayusos-apps-*.pkg.tar.zst .PKGINFO | grep -Fx 'depend = ayusos-control-center>=1.0.0-13'
bsdtar -xOf "$out"/ayusos-apps-*.pkg.tar.zst usr/lib/ayusos/software-commit | sha256sum | grep -Fx '18c2d20d6e56b0a7f0d017fc15adb767dd23c4b5d78e3560e5201ae48803e14d  -'
fetch input.lock
(cd "$out"; sha256sum --strict -c "$tmp/sig-shas")
grep -Fx 'ef0838f809348d2cfc4db02d640d8ea016aff1ea' "$out/input.lock"
grep -Fx 'software|cachyos-packageinstaller|2.1.0-1|https://github.com/julioayusoalende-hue/AyusOS-Software.git|e817aa7bf669f0c7bf3220997da8e0dea7e279b9' "$out/input.lock"
diff -u branding/apps/upstream.tsv <(sed -n '3,6p' "$out/input.lock")
echo VERIFIED_HTTP416_HELPER_OFFICIAL_PACKAGE_PASS
cp "$tmp/packages" "$out/inventory.tsv"
echo VERIFIED_LOCKED_SIX_OFFICIAL_PACKAGES
