import os
import signal
import subprocess
import sys
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import maintenance as m

def pkg(v,arch='any'):
    return f'ejemplo-cc-{v}-1-{arch}.pkg.tar.zst'

class Tests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d=Path(tmp.name)
        self.fd=os.open(tmp.name,os.O_DIRECTORY)
        self.addCleanup(os.close,self.fd)
        lock=patch.object(m,'LOCK',self.d/'db.lck')
        lock.start()
        self.addCleanup(lock.stop)
        for v in [1,2,3,4,10]:
            (self.d/pkg(v)).write_bytes(b'test')
            (self.d/(pkg(v)+'.sig')).touch()

    def files(self):
        return m.candidates(self.fd,{})[0]

    def test_numeric(self):
        self.assertEqual(set(self.files()),{pkg(i)+suffix for i in (1,2) for suffix in ('','.sig')})

    def test_installed(self):
        self.assertNotIn(pkg(1),m.candidates(self.fd,{'ejemplo-cc':'1-1'})[0])

    def test_arch(self):
        (self.d/pkg(1,'x86_64')).touch()
        self.assertNotIn(pkg(1,'x86_64'),self.files())

    def test_links(self):
        os.link(self.d/pkg(1),self.d/'extra')
        (self.d/pkg(2)).unlink()
        (self.d/pkg(2)).symlink_to('extra')
        self.assertFalse(self.files())

    def test_locked(self):
        files=self.files()
        m.LOCK.touch()
        with self.assertRaises(ValueError):
            m.cleanup(self.fd,files,m.digest(files))
        self.assertTrue((self.d/pkg(1)).exists())

    def test_changed(self):
        token=m.digest(self.files())
        (self.d/pkg(1)).write_bytes(b'changed')
        with self.assertRaises(ValueError):
            m.cleanup(self.fd,self.files(),token)
        self.assertEqual(len(self.files()),4)

    def test_cleanup(self):
        files=self.files()
        extra=self.d/(pkg(1)+'.part')
        extra.touch()
        m.cleanup(self.fd,files,m.digest(files))
        self.assertTrue(extra.exists())
        self.assertEqual(len(list(self.d.iterdir())),7)
        self.assertFalse(self.files())

    def test_competing_timer(self):
        with m.transaction():
            with self.assertRaises(ValueError):
                with m.transaction():
                    self.fail()
            with self.assertRaises(FileExistsError):
                m.LOCK.touch(exist_ok=False)
        self.assertFalse(m.LOCK.exists())

    def test_replaced_lock(self):
        with self.assertRaises(ValueError):
            with m.transaction():
                m.LOCK.unlink()
                m.LOCK.write_text("external")
        self.assertEqual(m.LOCK.read_text(),"external")

    def test_shutdown(self):
        script = """
import os, signal, sys, time
import maintenance as m
m.LOCK = m.Path(sys.argv[1])
sig = int(sys.argv[2])
phase = sys.argv[3]
real_open, real_check = os.open, m.check_lock
def acquire(*args):
    fd = real_open(*args)
    if phase == 'create':
        os.kill(os.getpid(), sig)
    return fd
def check(fd):
    real_check(fd)
    if phase == 'release':
        os.kill(os.getpid(), sig)
os.open, m.check_lock = acquire, check
with m.transaction():
    if phase == 'body':
        print('ready', flush=True)
        time.sleep(30)
    elif phase == 'replace':
        m.LOCK.unlink()
        m.LOCK.write_text('external')
        os.kill(os.getpid(), sig)
"""
        for sig in (signal.SIGTERM, signal.SIGINT):
            for phase in ('body', 'create', 'release', 'replace'):
                with self.subTest(sig=sig, phase=phase):
                    path = self.d / (phase + str(sig))
                    with subprocess.Popen(
                        [sys.executable, '-B', '-c', script, str(path), str(sig), phase],
                        cwd=Path(m.__file__).parent, stdout=subprocess.PIPE,
                        stderr=subprocess.PIPE, text=True
                    ) as child:
                        try:
                            if phase == 'body':
                                self.assertEqual(child.stdout.readline(), 'ready\n')
                                child.send_signal(sig)
                            _, err = child.communicate(timeout=5)
                        finally:
                            if child.poll() is None:
                                child.kill()
                        if phase == 'replace':
                            self.assertEqual(path.read_text(), 'external')
                            self.assertIn('Ha cambiado el bloqueo', err)
                        else:
                            self.assertIn(child.returncode, (-sig, 128+sig), err)
                            self.assertFalse(path.exists())

    def test_permission(self):
        with patch.object(m.os,'geteuid',return_value=1000), self.assertRaises(ValueError):
            m.execute(['clean','anything'])

unittest.main()
