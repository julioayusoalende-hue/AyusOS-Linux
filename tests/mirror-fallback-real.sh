#!/bin/bash
# Disposable CachyOS container only. Never run on an installed workstation.
set -euo pipefail
test -f /.dockerenv
[[ $EUID = 0 ]]
sed -i '/^\[options\]/a DisableSandboxNetwork' /etc/pacman.conf
pacman -Syu --noconfirm --needed python gnupg curl pacman-contrib cachyos-v3-mirrorlist
pacman -Qoq /etc/pacman.d/cachyos-v3-mirrorlist | grep -Fx cachyos-v3-mirrorlist
pacman -Q | sort >/tmp/packages.before
cat >/etc/pacman.conf <<'CONF'
[options]
Architecture = x86_64
SigLevel = Required DatabaseOptional
[cachyos-v3]
Include = /etc/pacman.d/cachyos-v3-mirrorlist
CONF
rm -f /etc/pacman.d/cachyos-v3-mirrorlist.pacnew
printf '%s\n' '# Lab sole official CDN' 'Server = https://cdn77.cachyos.org/repo/$arch_v3/$repo' >/etc/pacman.d/cachyos-v3-mirrorlist
chmod 644 /etc/pacman.conf /etc/pacman.d/cachyos-v3-mirrorlist
# Use real file, config, signature, and Pacman transaction helpers. Container
# has no systemd session; only service-idle is supplied by the lab.
python3 -B - <<'PY'
import os,runpy,hashlib,subprocess
from pathlib import Path
from unittest.mock import patch,Mock
from types import SimpleNamespace
project=Path('/src')
r=SimpleNamespace(**runpy.run_path(str(project/'branding/control-center/repair.py')))
mod=runpy.run_path(str(project/'branding/packages/resolve-config.py'))
m=runpy.run_path(str(project/'branding/control-center/maintenance.py'))
f=mod['files']; name='cachyos-v3-mirrorlist'; path=Path('/etc/pacman.d')/name
main=Path('/etc/pacman.conf'); before_main=main.read_bytes(); before=path.read_bytes()
restart={'idle':lambda:None}; fd=f.secure_dir(path.parent)
try:
    mod['runtime_check'](False)
    rows=r.fallback_preview(mod)
    row,=[row for row in rows if row['name']==name]; token=row['token']
    print('REAL_STANDALONE_NO_PACNEW_PREVIEW_PASS',flush=True)
    # Stale/invalid ticket cannot even probe. Simulated outage never writes.
    for wrong in ('0'*64,):
        probe=Mock()
        with patch.dict(r.fallback_apply.__globals__,select_fallback=probe):
            try:r.fallback_apply(mod,fd,name,wrong,m,restart)
            except ValueError:pass
            else:raise AssertionError('stale accepted')
        probe.assert_not_called()
    with patch.dict(r.select_fallback.__globals__,probe_signed_sample=Mock(side_effect=ValueError('offline'))):
        try:r.fallback_apply(mod,fd,name,token,m,restart)
        except ValueError:pass
        else:raise AssertionError('offline accepted')
    assert path.read_bytes()==before and main.read_bytes()==before_main
    assert not Path('/var/lib/pacman/db.lck').exists()
    print('REAL_STALE_OFFLINE_NO_WRITE_PASS',flush=True)
    choice=r.fallback_apply(mod,fd,name,token,m,restart)
    print('REAL_VERIFIED_OFFICIAL_MIRROR_APPLIED',choice,flush=True)
    current=path.read_bytes(); assert current==r.mirror_candidate(before,choice)
    assert main.read_bytes()==before_main
    archive=Path('/var/lib/ayusos/config-revisions')/(name+'.anterior-'+hashlib.sha256(before).hexdigest())
    assert archive.read_bytes()==before and archive.stat().st_mode&0o777==0o600 and archive.stat().st_uid==0
    assert all(row['name']!=name for row in r.fallback_preview(mod)); assert not Path('/var/lib/pacman/db.lck').exists()
    print('REAL_ROOT_BACKUP_AND_NOOP_AFTER_APPLY_PASS',flush=True)
    # Preserve private/ranked lists and pending revisions without probing.
    path.write_bytes(before+b'Server = https://private.invalid/repo/$arch_v3/$repo\n')
    assert all(row['name']!=name for row in r.fallback_preview(mod))
    path.write_bytes(before); pending=Path(str(path)+'.pacnew'); pending.write_bytes(before)
    assert all(row['name']!=name for row in r.fallback_preview(mod)); pending.unlink()
    print('REAL_PRIVATE_RANKED_AND_PACNEW_PRESERVED_PASS',flush=True)
    # Real lock and root atomic backup/rollback, using the previously verified
    # choice and exact effective policy rather than repeating network requests.
    snap=r.fallback_snapshot(mod,fd,name); expected,_=r.effective_fallback(name,snap[3],snap[2],choice)
    valid=mod['validate_pacman']
    def inject(config):
        if config==main and path.read_bytes()==current:raise ValueError('forced failure after write')
        return valid(config)
    mod['validate_pacman']=inject
    with patch.dict(r.fallback_apply.__globals__,select_fallback=Mock(return_value=(choice,expected))):
        try:r.fallback_apply(mod,fd,name,snap[-1],m,restart)
        except ValueError as exc:assert 'forced failure' in str(exc),exc
        else:raise AssertionError('postwrite validation accepted')
    assert path.read_bytes()==before and main.read_bytes()==before_main
    assert not Path('/var/lib/pacman/db.lck').exists()
    print('REAL_POSTWRITE_ROLLBACK_AND_LOCK_PASS',flush=True)
    mod['validate_pacman']=valid
    # Reproduce the user's exact two-line list. A previously commented
    # canonical mirror is excluded from default repair. A separate explicit
    # opt-in token allows only that vendor host, without removing the comment.
    exact=b'# Server = https://mirror.cachyos.org/repo/$arch_v3/$repo\nServer = https://cdn77.cachyos.org/repo/$arch_v3/$repo\n'
    path.write_bytes(exact)
    ordinary,explicit=sorted((row for row in r.fallback_preview(mod) if row['name']==name),key=lambda row:row['commented'])
    assert not ordinary['commented'] and explicit['commented'] and ordinary['token']!=explicit['token']
    assert r.fallback_policy(f,name,exact)==['https://download.cachyos.org/repo/$arch_v3/$repo']
    with patch.dict(r.select_fallback.__globals__,probe_signed_sample=Mock(side_effect=ValueError('offline'))):
        try:r.fallback_apply(mod,fd,name,ordinary['token'],m,restart)
        except ValueError:pass
        else:raise AssertionError('ordinary failure enabled disabled mirror')
    assert path.read_bytes()==exact
    print('REAL_EXACT_USER_LIST_DEFAULT_PRESERVES_COMMENTED_PASS',flush=True)
    import tempfile,time
    with tempfile.TemporaryDirectory() as tmp:
        try:r.probe_signed_sample(Path(tmp),'https://download.cachyos.org/repo/x86_64_v3/cachyos-v3','cachyos-v3',time.monotonic()+80)
        except (ValueError,OSError,subprocess.SubprocessError) as exc:
            print('REAL_PREFERRED_GEO_UNAVAILABLE',str(exc),flush=True)
        else:print('REAL_PREFERRED_GEO_VERIFIED_PASS',flush=True)
    choice=r.fallback_apply(mod,fd,name,explicit['token'],m,restart,True)
    assert choice=='https://mirror.cachyos.org/repo/$arch_v3/$repo'
    assert path.read_bytes()==r.mirror_candidate(exact,choice) and path.read_bytes().startswith(exact)
    archive=Path('/var/lib/ayusos/config-revisions')/(name+'.anterior-'+hashlib.sha256(exact).hexdigest())
    assert archive.read_bytes()==exact and main.read_bytes()==before_main
    assert all(row['name']!=name for row in r.fallback_preview(mod))
    print('REAL_EXACT_USER_LIST_EXPLICIT_CANONICAL_VERIFIED_PASS',flush=True)
finally:
    os.close(fd)
PY
pacman -Q | sort >/tmp/packages.after
cmp /tmp/packages.before /tmp/packages.after
echo 'REAL_PACKAGE_INVENTORY_UNCHANGED_PASS'
