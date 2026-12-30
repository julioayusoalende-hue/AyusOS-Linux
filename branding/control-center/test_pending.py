import unittest
from unittest.mock import Mock, patch
import pending as p


class TestPending(unittest.TestCase):
    def test_scope(self):
        self.assertEqual(len(p.TARGETS),6)
        self.assertNotIn('/etc/shadow.pacnew',p.TARGETS)
        self.assertNotIn('/etc/pacman.conf.pacsave',p.TARGETS)

    def test_stale(self):
        f=Mock()
        f.secure_dir.return_value=4
        with patch.object(p,'snapshot'),patch.object(p,'fingerprint',return_value='changed'),patch.object(p.os,'close'):
            with self.assertRaisesRegex(ValueError,'cambiado'):
                p.keep(dict(files=f),'/etc/pacman.conf.pacnew','old',{},0)
        f.save_copy.assert_not_called()

    def test_no_merge(self):
        f=Mock()
        f.read_file.return_value=(b'list',0)
        f.parse.return_value=(['a'],set())
        f.merge.return_value=b'new'
        with self.assertRaisesRegex(ValueError,'nuevos'):
            p.mirror_policy(f,'mirrorlist',b'list',b'list')

    def test_wrong_origin(self):
        f=Mock()
        f.parse.return_value=([],set())
        f.merge.return_value=b'other'
        f.backup_md5.return_value='0'*32
        with self.assertRaisesRegex(ValueError,'paquete instalado'):
            p.mirror_policy(f,'mirrorlist',b'other',b'other')
        f.query.assert_not_called()



class RepairTests(unittest.TestCase):
    a='https://a.org/$arch/$repo'
    b='https://b.org/$arch/$repo'
    c='https://custom.org/$arch/$repo'
    def policy(self,active,disabled):
        f=Mock()
        f.parse.side_effect=[(active,set()),([self.b],disabled)]
        import re
        f.DIRECTIVE=re.compile(r'(?P<comment># )?Server = (?P<url>.*)')
        return f

    def test_retired_and_custom(self):
        f=self.policy([self.a,self.c],{self.a})
        data=f'Server = {self.a}\n# local\nServer = {self.c}\n'.encode()
        result=p.repair.mirrors(f,data,b'',None,lambda url:True)
        self.assertEqual(result,b'# '+data+f'Server = {self.b}\n'.encode())

    def test_offline(self):
        with self.assertRaisesRegex(ValueError,'conexión'):
            p.repair.mirrors(self.policy([self.a],{self.a}),b'',b'',None,lambda url:False)

    def test_deadline_before_second_server(self):
        f=self.policy([self.a],{self.a})
        f.parse.side_effect=[([self.a],set()),([self.b,self.c],{self.a})]
        probe=Mock(return_value=False)
        clock=Mock()
        clock.monotonic.side_effect=[0,0,36]
        with patch.dict(p.repair.mirrors.__globals__,time=clock):
            with self.assertRaisesRegex(ValueError,'conexión'):
                p.repair.mirrors(f,b'',b'',None,probe)
        probe.assert_called_once_with(self.b)

    def test_probe_success_after_deadline_is_not_accepted(self):
        probe=Mock(return_value=True)
        clock=Mock()
        clock.monotonic.side_effect=[0,0,36]
        with patch.dict(p.repair.mirrors.__globals__,time=clock):
            with self.assertRaisesRegex(ValueError,'conexión'):
                p.repair.mirrors(self.policy([self.a],{self.a}),b'',b'',None,probe)
        probe.assert_called_once_with(self.b)

    def test_no_official(self):
        f=self.policy([],set())
        f.parse.side_effect=[([],set()),([],{self.a})]
        with self.assertRaisesRegex(ValueError,'activos'):
            p.repair.mirrors(f,b'',b'',None,lambda url:True)

    def test_preserve_policy(self):
        local=b'[options]\nSigLevel = Required\nParallelDownloads = 2\n[ayusos]\n'
        vendor=b'[options]\nCheckSpace\nParallelDownloads = 5\nSigLevel = Optional\n'
        self.assertEqual(p.repair.pacman(local,vendor,None),local.replace(b'SigLevel',b'CheckSpace\nSigLevel'))
        self.assertIn(b'ParallelDownloads = 5',p.repair.pacman(local,vendor,local))
        self.assertIn(b'ParallelDownloads = 2',p.repair.pacman(local,vendor,vendor))

    def test_corrupt(self):
        f=Mock()
        f.query.return_value="pacman 1-1"
        with patch.dict(p.repair.prepare.__globals__,template=lambda *a:b'signed'):
            with self.assertRaisesRegex(ValueError,'difiere'):
                p.repair.prepare(dict(files=f),'pacman.conf',(b'',None,b'other',None,None),None)

class StandaloneMirrorTests(unittest.TestCase):
    name='cachyos-v3-mirrorlist'
    current=b'# Server = https://mirror.cachyos.org/repo/$arch_v3/$repo\nServer = https://cdn77.cachyos.org/repo/$arch_v3/$repo\n'
    geo='https://download.cachyos.org/repo/$arch_v3/$repo'
    primary='https://cdn77.cachyos.org/repo/x86_64_v3/cachyos-v3'
    fallback='https://download.cachyos.org/repo/x86_64_v3/cachyos-v3'
    main=b'[options]\nArchitecture = x86_64\n[ayusos]\nServer = https://private.example/repo\n[cachyos-v3]\nInclude = /etc/pacman.d/cachyos-v3-mirrorlist\n'
    config=['[options]\nArchitecture = x86_64\n[ayusos]\nServer = https://private.example/repo\n[cachyos-v3]\nServer = '+primary+'\nSigLevel = Required\n','ayusos\ncachyos-v3\n']

    def setUp(self):
        import runpy
        from pathlib import Path
        from types import SimpleNamespace
        self.files=SimpleNamespace(**runpy.run_path(str(Path(__file__).resolve().parents[1]/'packages/reconcile-mirrors.py'))) if (Path(__file__).resolve().parents[1]/'packages/reconcile-mirrors.py').exists() else None
        # makepkg runs from srcdir so retain a strict parser fixture for the isolated build.
        if self.files is None:
            import re
            directive=re.compile(r'^\s*(?P<comment>#+\s*)?Server\s*=\s*(?P<url>\S+)\s*$')
            def parse(data):
                active=[]; disabled=set()
                for line in data.decode().splitlines():
                    m=directive.fullmatch(line)
                    if m and m['comment']:
                        disabled.add(m['url'])
                    elif m:
                        if m['url'] not in active: active.append(m['url'])
                    elif line and not line.startswith('#'):
                        raise ValueError('custom')
                return active,disabled
            self.files=SimpleNamespace(parse=parse,DIRECTIVE=directive)

    def test_exact_cdn_and_explicit_disabled_choice(self):
        self.assertEqual(p.repair.fallback_policy(self.files,self.name,self.current),[self.geo])
        result=p.repair.mirror_candidate(self.current,self.geo)
        self.assertTrue(result.startswith(self.current)); self.assertIn(('Server = '+self.geo).encode(),result)
        for extra in (b'Server = https://private.example/$arch_v3/$repo\n', self.current.splitlines()[-1]+b'\n',('# Server = '+self.geo+'\n').encode()):
            with self.assertRaises(ValueError):
                p.repair.fallback_policy(self.files,self.name,self.current+extra)

    def test_only_targeted_server_added(self):
        expected,repos=p.repair.effective_fallback(self.name,self.config,self.main,self.geo)
        self.assertEqual(repos,['cachyos-v3'])
        self.assertEqual(expected,[self.config[0].replace('Server = '+self.primary+'\n','Server = '+self.primary+'\nServer = '+self.fallback+'\n'),self.config[1]])

    def test_private_and_cache_server_unchanged(self):
        for addition in ('Server = https://private.example/other\n','CacheServer = https://cache.example/other\n'):
            bad=[self.config[0]+addition,self.config[1]]
            with self.assertRaises(ValueError):
                p.repair.effective_fallback(self.name,bad,self.main,self.geo)
        with self.assertRaises(ValueError):
            p.repair.effective_fallback(self.name,self.config,self.main.replace(b'[cachyos-v3]',b'[private]'),self.geo)

    def test_official_probe_failure_never_selects(self):
        with patch.dict(p.repair.select_fallback.__globals__,probe_signed_sample=Mock(side_effect=ValueError('bad signature'))):
            with self.assertRaisesRegex(ValueError,'ninguna alternativa'):
                p.repair.select_fallback(self.name,self.main,self.config,[self.geo],None)

    def test_probe_success(self):
        probe=Mock()
        with patch.dict(p.repair.select_fallback.__globals__,probe_signed_sample=probe):
            selected,_=p.repair.select_fallback(self.name,self.main,self.config,[self.geo],None)
        self.assertEqual(selected,self.geo)
        self.assertEqual(probe.call_args.args[1:3],(self.fallback,'cachyos-v3'))

    def test_stale_no_probe_or_write(self):
        snap=(self.current,0,self.main,self.config,[self.geo],'token')
        probe=Mock()
        with patch.dict(p.repair.fallback_apply.__globals__,fallback_snapshot=Mock(return_value=snap),select_fallback=probe):
            with self.assertRaisesRegex(ValueError,'cambió'):
                p.repair.fallback_apply({'files':self.files},0,self.name,'stale',{}, {})
        probe.assert_not_called()

    def test_multiple_repositories_require_all_probes(self):
        main=self.main+b'[cachyos-extra-v3]\nInclude = /etc/pacman.d/'+self.name.encode()+b'\n'
        cfg=[self.config[0]+'[cachyos-extra-v3]\nServer = https://cdn77.cachyos.org/repo/x86_64_v3/cachyos-extra-v3\n', self.config[1]+'cachyos-extra-v3\n']
        probe=Mock(side_effect=[None,ValueError('bad signature')])
        with patch.dict(p.repair.select_fallback.__globals__,probe_signed_sample=probe):
            with self.assertRaisesRegex(ValueError,'ninguna alternativa'):
                p.repair.select_fallback(self.name,main,cfg,[self.geo],None)
        self.assertEqual(probe.call_count,2)

    def test_freshness_stale_or_older_local(self):
        from pathlib import Path
        from time import time
        now=int(time())
        for times in ([now-8*86400],[now-3600,now]):
            with patch.dict(p.repair.validate_index_time.__globals__,signature=Mock(side_effect=times),trusted_file=Mock()),patch.object(Path,'exists',return_value=True):
                with self.assertRaises(ValueError):
                    p.repair.validate_index_time(Path('index'),Path('sig'),'cachyos-v3')
        with patch.dict(p.repair.validate_index_time.__globals__,signature=Mock(side_effect=[now,now-3600]),trusted_file=Mock()),patch.object(Path,'exists',return_value=True):
            p.repair.validate_index_time(Path('index'),Path('sig'),'cachyos-v3')

    def test_sample_wrong_digest_not_accepted(self):
        from pathlib import Path
        from tempfile import TemporaryDirectory
        import time
        with TemporaryDirectory() as tmp:
            folder=Path(tmp); filename='signed-1-1-any.pkg.tar.zst'
            meta=('%FILENAME%\n'+filename+'\n\n%CSIZE%\n4\n\n%SHA256SUM%\n'+'0'*64+'\n\n%PGPSIG%\nabc\n').encode()
            def download(url,path): path.write_bytes(b'evil')
            signer=Mock()
            with patch.dict(p.repair.probe_signed_sample.__globals__,download=download,validate_index_time=Mock(),run=Mock(side_effect=[b'pkg-1/desc\n',meta]),signature=signer):
                with self.assertRaisesRegex(ValueError,'no coincide'):
                    p.repair.probe_signed_sample(folder,self.fallback,'cachyos-v3',time.monotonic()+80)
            signer.assert_not_called()

    def test_root_cancel_does_not_open_or_probe_files(self):
        import io
        mod={'runtime_check':Mock(),'files':Mock()}; restart={'idle':Mock()}
        with patch.object(p.os,'geteuid',return_value=0),patch.object(p.runpy,'run_path',return_value={}),patch.object(p.sys,'stdin',io.StringIO('no\n')),patch.object(p.sys,'stdout',io.StringIO()):
            with self.assertRaisesRegex(ValueError,'Cancelado'):
                p.fallback_main(mod,restart,['--fallback',self.name+':'+'0'*64])
        mod['files'].secure_dir.assert_not_called(); restart['idle'].assert_not_called()

    def test_commented_canonical_only_explicitly_enabled(self):
        canonical='https://mirror.cachyos.org/repo/$arch_v3/$repo'
        self.assertNotIn(canonical,p.repair.fallback_policy(self.files,self.name,self.current))
        self.assertEqual(p.repair.fallback_policy(self.files,self.name,self.current,True),[canonical])
        candidate=p.repair.mirror_candidate(self.current,canonical)
        self.assertTrue(candidate.startswith(self.current));self.assertIn(('Server = '+canonical).encode(),candidate)
        with self.assertRaises(ValueError):
            p.repair.fallback_policy(self.files,self.name,self.current.splitlines()[-1]+b'\n',True)
        with self.assertRaises(ValueError):
            p.repair.fallback_policy(self.files,self.name,self.current+b'Server = https://private.example/$arch_v3/$repo\n',True)

if __name__=="__main__":
    unittest.main()
