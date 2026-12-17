import unittest
from unittest.mock import patch
import tempfile
from pathlib import Path
import appearance as a

class AppearanceTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.layout=self.root/a.LAYOUT
        self.layout.write_text('[Containments][9]\nplugin=org.kde.panel\n[Containments][23]\nplugin=org.kde.plasma.folder\nwallpaperplugin=custom\n[Containments][23][Applets][50]\nplugin=clock\n')
        scheme=self.root/'palette'
        scheme.write_text('[Colors:Window]\nBackgroundNormal=12,23,34\n')
        for p in (patch.multiple(a,CFG=self.root,STATE=self.root/'state',COLORS=scheme,PANEL=a.BASE/'launchers.ini'),
                  patch.object(a,'missing',return_value=[]),patch.object(a.os,'getuid',return_value=1000),
                  patch.object(a.sp,'run')):
            p.start()
            self.addCleanup(p.stop)
        svc=patch.object(a,'service')
        self.service=svc.start()
        self.addCleanup(svc.stop)

    def test_panel(self):
        a.execute(['apply','panel'])
        text=self.layout.read_text()
        for line in ['plugin=clock','wallpaperplugin=custom','AppletOrder=74;75;76;77;78;88;89',
                     'SystrayContainmentId=79','[Containments][79]','org.mozilla.Thunderbird.desktop']:
            self.assertIn(line,text)
        a.execute(['undo'])
        self.assertEqual(a.panels(a.sections(self.layout.read_text())),{'9'})

    def test_wallpaper(self):
        a.execute(['apply','wallpaper'])
        self.assertIn(a.IMAGE.as_uri(),self.layout.read_text())
        self.assertIn('plugin=org.kde.panel',self.layout.read_text())
        self.assertFalse((self.root/a.SHELL).exists())
        a.execute(['undo'])
        self.assertIn('wallpaperplugin=custom',self.layout.read_text())

    def test_theme(self):
        config=self.root/'kdeglobals'
        config.write_text('[General]\nfont=Previous\n')
        before=self.layout.read_bytes()
        a.execute(['apply','theme'])
        self.assertEqual(a.latest().stat().st_mode & 0o777,0o600)
        self.assertIn(a.FONT,config.read_text())
        config.write_text(config.read_text()+'\n[Custom]\nKeep=yes\n')
        a.execute(['undo'])
        self.assertIn('font=Previous',config.read_text())
        self.assertIn('Keep=yes',config.read_text())
        self.assertEqual(before,self.layout.read_bytes())

    def test_symlink(self):
        (self.root/'kwinrc').symlink_to(self.layout)
        with self.assertRaises(ValueError):
            a.execute(['apply','theme'])
        self.assertFalse(a.latest())

    def test_failure(self):
        before=self.layout.read_bytes()
        self.service.side_effect=[None,None,OSError('start'),None]
        with self.assertRaises(OSError):
            a.execute(['apply','panel'])
        self.assertEqual(before,self.layout.read_bytes())
        self.assertFalse(a.latest())
        self.service.assert_called_with('start')

    def test_invalid(self):
        for args in [['apply'],['apply','../x'],['undo']]:
            with self.assertRaises(ValueError):
                a.execute(args)

    def test_conflict(self):
        a.execute(['apply','panel'])
        self.layout.write_text(self.layout.read_text()+'[Containments][23][Applets][9]\nplugin=new\n')
        a.execute(['undo'])
        result=a.sections(self.layout.read_text())
        self.assertEqual(a.panels(result),{'59'})
        self.assertEqual(a.plugin(result,'Containments][23][Applets][9'),'new')

    def test_nested_tray(self):
        old={'Containments][4][Applets][8][Applets][9':['plugin=clock'],
             'Containments][4][Applets][8][General':['AppletOrder=9;10','SystrayContainmentId=12','size=32'],
             'PlasmaViews][Panel 4][Defaults':['thickness=44']}
        moved=a.relocate(old,60)
        self.assertIn('Containments][64][Applets][68][Applets][69',moved)
        self.assertEqual(moved['Containments][64][Applets][68][General'],
                         ['AppletOrder=69;70','SystrayContainmentId=72','size=32'])
        self.assertEqual(moved['PlasmaViews][Panel 64][Defaults'],['thickness=44'])

if __name__=='__main__':
    unittest.main()
