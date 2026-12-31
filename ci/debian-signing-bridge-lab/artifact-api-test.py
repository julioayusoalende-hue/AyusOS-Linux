#!/usr/bin/env python3
"""Read-only actual GitHub artifact API test. No real signing or publication."""
import os,tempfile
from pathlib import Path
import verify_artifact as v
import json
a=v.guard.approval(Path(__file__).with_name('approval.synthetic-artifact.json'))
token=os.environ['GITHUB_TOKEN']
run=v.get_json(token,f"/repos/{a['repository']}/actions/runs/{a['run_id']}")
artifact=v.get_json(token,f"/repos/{a['repository']}/actions/artifacts/{a['artifact_id']}")
size=v.validate_metadata(a,run,artifact)
print('ACTUAL_GITHUB_IMMUTABLE_METADATA_PASS')
try: v.validate_metadata({**a,'artifact_digest':'sha256:'+'1'*64},run,artifact)
except ValueError: print('ACTUAL_GITHUB_WRONG_DIGEST_REJECTED_PASS')
else: raise SystemExit('wrong digest accepted')
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'archive.zip'
 v.download(a,token,p,size)
 v.check_zip(a,p,Path(d)/'verified')
print('ACTUAL_GITHUB_AUTHENTICATED_DOWNLOAD_EXACT_ZIP_PASS')
