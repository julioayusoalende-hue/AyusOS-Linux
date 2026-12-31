#!/usr/bin/env python3
"""Native Debian APT gate against a reviewed pinned installed-status fixture.
No installations; no unauthenticated repositories or changes outside tmp."""
import hashlib,json,os,re,shutil,subprocess,sys,tempfile,urllib.request
from pathlib import Path
import importlib.util
spec=importlib.util.spec_from_file_location('guard',Path(__file__).with_name('guard-approved.py'))
g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
def req(ok,msg):g.req(ok,msg)
def main():
 approval,fixture,archive,ring,signed,mode=map(str,sys.argv[1:])
 a=g.approval(Path(approval));fixture=Path(fixture);archive=Path(archive);ring=Path(ring);signed=Path(signed)
 req(mode in ('local','public'),'mode')
 policy=json.loads(g.read_regular(fixture/'apt-plan.json'))
 req(set(policy)=={'schema','baseline_status_sha256','target_version','changes'} and policy['schema']==1,'fixture schema')
 req(g.digest(g.read_regular(fixture/'status'))==policy['baseline_status_sha256'],'status mismatch')
 req(re.fullmatch(r'[0-9][A-Za-z0-9.+:~_-]{0,80}',policy['target_version']),'target version')
 expected=policy['changes'];req(type(expected) is dict and 'ayusos-release' in expected,'expected changes')
 for name,pair in expected.items():
  req(re.fullmatch(r'[a-z0-9][a-z0-9+.-]*',name) and type(pair) is list and len(pair)==2,'expected change')
  old,new=pair
  req(type(old) is str and type(new) is str and new,'version type')
  if old:req(subprocess.run(['dpkg','--compare-versions',new,'gt',old]).returncode==0,'downgrade/reinstall not allowed')
 req(expected['ayusos-release'][1]==policy['target_version'],'target not in approved changes')
 with tempfile.TemporaryDirectory() as temp:
  d=Path(temp);d.chmod(0o755)
  (d/'empty').mkdir();(d/'lists/partial').mkdir(parents=True)
  (d/'downloads').mkdir(mode=0o777)
  shutil.copyfile(ring,d/'ring.gpg');shutil.copyfile(fixture/'status',d/'status')
  uri='https://raw.githubusercontent.com/julioayusoalende-hue/AyusOS-Linux/refs/heads/apt-stable-v4/'
  if mode=='local':
   (d/'repo').mkdir()
   for f in archive.iterdir():shutil.copyfile(f,d/'repo'/f.name)
   for n in ('InRelease','Release.gpg'):shutil.copyfile(signed/n,d/'repo'/n)
   uri='file:'+str(d/'repo')+'/'
  if mode=='public':
   for name in ('InRelease','Release.gpg','Release','Packages','Packages.gz'):
    expected_bytes=g.read_regular((signed if name in ('InRelease','Release.gpg') else archive)/name)
    with urllib.request.urlopen(uri+name,timeout=30) as resp:
     req(resp.url.startswith(uri),'public metadata redirect')
     actual=resp.read(len(expected_bytes)+1)
    req(actual==expected_bytes,'actual public metadata differs')
   print('EXACT_PUBLIC_SIGNED_METADATA_PASS')
  source=d/'source.sources';source.write_text(f'Types: deb\nURIs: {uri}\nSuites: ./\nSigned-By: {d}/ring.gpg\n')
  opts=['-o',f'Dir::Etc::sourcelist={source}','-o',f'Dir::Etc::sourceparts={d}/empty',
        '-o',f'Dir::State::status={d}/status','-o',f'Dir::State::lists={d}/lists',
        '-o','APT::Update::Error-Mode=any','-o','Acquire::AllowInsecureRepositories=false',
        '-o','Acquire::AllowDowngradeToInsecureRepositories=false','-o','APT::Get::AllowUnauthenticated=false',
        '-o','Acquire::Check-Valid-Until=true','-o','Acquire::Check-Date=true']
  env={**os.environ,'LC_ALL':'C'}
  def run(*cmd):return subprocess.check_output(['apt-get',*opts,*cmd],env=env,text=True,stderr=subprocess.STDOUT)
  print(run('update'))
  plan=run('-s','--no-remove','install','ayusos-release='+policy['target_version'])
  print(plan)
  req(not re.search(r'^(Remv|Purg) ',plan,re.M),'package removals')
  changes=re.findall(r'^Inst (\S+)(?: \[([^\]]+)\])? \((\S+)',plan,re.M)
  req(len(changes)==len(expected) and {n:[o,v] for n,o,v in changes}==expected,'unexpected package changes')
  for n,o,v in changes:
   subprocess.run(['apt-get',*opts,'download',n+'='+v],cwd=d/'downloads',env=env,check=True)
  got={}
  for f in (d/'downloads').glob('*.deb'):
   name=subprocess.check_output(['dpkg-deb','-f',str(f),'Package'],text=True).strip()
   version=subprocess.check_output(['dpkg-deb','-f',str(f),'Version'],text=True).strip()
   # Match exact named archive package (APT normalises epoch punctuation).
   matches=[]
   for n,h in a['files'].items():
    if not n.endswith('.deb') or not n.startswith(name+'_'):continue
    path=archive/n
    if subprocess.check_output(['dpkg-deb','-f',str(path),'Version'],text=True).strip()==version:matches.append(h)
   req(len(matches)==1 and g.digest(f.read_bytes())==matches[0],'download hash mismatch')
   got[name]=version
  req(got=={n:v for n,o,v in changes},'download set differs')
 print('NATIVE_APPROVED_APT_NO_REMOVALS_OR_DOWNGRADES_'+mode.upper()+'_PASS')
if __name__=='__main__':main()
