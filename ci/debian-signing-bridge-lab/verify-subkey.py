#!/usr/bin/env python3
"""Synthetic lab verifier; requires explicit trusted primary + signing subkey."""
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

def check(gpgv, ring, primary, subkey, release, signature):
    assert re.fullmatch(r"[A-F0-9]{40}",primary) and re.fullmatch(r"[A-F0-9]{40}",subkey)
    assert primary != subkey
    with tempfile.TemporaryDirectory() as home:
        import os
        env={**os.environ,"GNUPGHOME":home,"LC_ALL":"C"}
        raw=subprocess.check_output(["gpg","--batch","--show-keys","--with-colons",ring],env=env,text=True)
        records=[]; current=None
        for line in raw.splitlines():
            f=line.split(":")
            if f[0] in ("pub","sub"):
                current={"kind":f[0],"validity":f[1],"expiry":int(f[6] or 0),"caps":f[11]}; records.append(current)
            elif f[0]=="fpr" and current is not None and "fingerprint" not in current:
                current["fingerprint"]=f[9]
        assert len(records)==2,records
        assert [x["fingerprint"] for x in records if x["kind"]=="pub"]==[primary],records
        signing=[x for x in records if x.get("fingerprint")==subkey and x["kind"]=="sub"]
        assert len(signing)==1 and "s" in signing[0]["caps"].lower(),records
        for item in [records[0],signing[0]]:
            assert item["validity"] not in ("r","e","d","i") and item["expiry"]>int(time.time()),item
        proc=subprocess.run([gpgv,"--status-fd","1","--keyring",ring,signature,release],env=env,text=True,capture_output=True)
        print(proc.stdout,proc.stderr)
        assert proc.returncode==0
        lines=[l.split() for l in proc.stdout.splitlines() if l.startswith("[GNUPG:] VALIDSIG ")]
        assert len(lines)==1 and lines[0][2]==subkey and lines[0][-1]==primary,lines
        assert not re.search(r"^\[GNUPG:\] (BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|KEYEXPIRED|SIGEXPIRED|NO_PUBKEY)\b",proc.stdout,re.M)
    print("STRICT_CURRENT_SUBKEY_SIGNATURE_PASS")

if __name__=="__main__":
    check(*sys.argv[1:])
