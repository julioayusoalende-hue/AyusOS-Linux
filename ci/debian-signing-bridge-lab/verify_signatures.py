#!/usr/bin/env python3
"""Independent verifier for the exact approved archive and public signatures."""
import hashlib,importlib.util,os,re,subprocess,sys,tempfile
from pathlib import Path
def module(name,file):
 s=importlib.util.spec_from_file_location(name,Path(__file__).with_name(file));m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m
guard=module("guard","guard-approved.py");v=module("strict","verify-subkey.py")
a=guard.approval(Path(sys.argv[1]));archive,ring,signed=map(Path,sys.argv[2:])
guard.check_archive(a,archive);guard.check_release(a,signed/'Release',ring)
assert set(x.name for x in signed.iterdir())=={'Release','InRelease','Release.gpg','PUBLIC-SHA256SUMS'}
public=guard.read_regular(signed/'PUBLIC-SHA256SUMS').decode()
expected=''.join(f'{guard.digest(guard.read_regular(signed/f))}  {f}\n' for f in ('Release','InRelease','Release.gpg'))
assert public==expected
primary,subkey=a['primary_fingerprint'],a['subkey_fingerprint']
v.check('/usr/bin/gpgv',str(ring.resolve()),primary,subkey,str((signed/'Release').resolve()),str((signed/'Release.gpg').resolve()))
with tempfile.TemporaryDirectory() as d:
 env={**os.environ,'GNUPGHOME':d,'LC_ALL':'C'}
 clear=Path(d)/'clear'
 proc=subprocess.run(['/usr/bin/gpgv','--status-fd','1','--keyring',str(ring.resolve()),'--output',str(clear),str((signed/'InRelease').resolve())],env=env,capture_output=True,text=True)
 assert proc.returncode==0
 valid=[x.split() for x in proc.stdout.splitlines() if x.startswith('[GNUPG:] VALIDSIG ')]
 assert len(valid)==1 and valid[0][2]==subkey and valid[0][-1]==primary
 assert not re.search(r'^\[GNUPG:\] (BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|KEYEXPIRED|SIGEXPIRED|NO_PUBKEY)\b',proc.stdout,re.M)
 orig=guard.read_regular(archive/'Release')
 assert clear.read_bytes() in (orig,orig+b'\n')
print('INDEPENDENT_APPROVED_SUBKEY_BOTH_SIGNATURES_PASS')
