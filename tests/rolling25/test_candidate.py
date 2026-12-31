"""Static and synthetic safety tests for the Rolling 2.5 ISO candidate."""
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock
import yaml

ROOT=Path(__file__).resolve().parents[2]
LIVE=ROOT/"archiso/airootfs"
def module(name,path):
    spec=importlib.util.spec_from_file_location(name,path)
    obj=importlib.util.module_from_spec(spec); spec.loader.exec_module(obj)
    return obj

partition=module("partition25",LIVE/"usr/lib/calamares/modules/ayusosstorage/partition.py")
fresh=module("fresh25",LIVE/"usr/local/lib/ayusos/fresh-desktop.py")

class PartitionTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory=Path(self.temp.name)
        self.path=self.directory/"partition.conf"
        self.cfg={"defaultFileSystemType":"btrfs","efiSystemPartition":"/boot",
                  "efiSystemPartitionSize":"2048M","bootloaderOverrides":[
                    {"name":"grub","efiSystemPartition":"/boot/efi","efiSystemPartitionSize":"512M"}]}
        self.write()
    def write(self):
        self.path.write_text(yaml.safe_dump(self.cfg))
    def test_next_retains_known_limine_esp(self):
        partition.configure(self.directory)
        value=yaml.safe_load(self.path.read_text())
        self.assertEqual(value["bootloaderOverrides"][1],partition.LIMINE)
        self.assertEqual(value["bootloaderOverrides"][0],self.cfg["bootloaderOverrides"][0])
        self.assertEqual(value["efiSystemPartitionSize"],"2048M")
        partition.configure(self.directory)
        partition.configure(self.directory,verify=True)
    def test_unexpected_limine_is_not_silently_overwritten(self):
        self.cfg["bootloaderOverrides"].append(dict(partition.LIMINE,efiSystemPartitionSize="1024M"))
        self.write()
        with self.assertRaises(ValueError): partition.configure(self.directory)
    def test_missing_limine_verify_fails(self):
        with self.assertRaises(ValueError): partition.configure(self.directory,verify=True)
    def test_wrong_grub_fails(self):
        self.cfg["bootloaderOverrides"][0]["efiSystemPartition"]="/boot"
        self.write()
        with self.assertRaises(ValueError): partition.configure(self.directory)
    def test_duplicate_limine_fails(self):
        self.cfg["bootloaderOverrides"] += [partition.LIMINE,partition.LIMINE]
        self.write()
        with self.assertRaises(ValueError): partition.configure(self.directory)

class DesktopTests(unittest.TestCase):
    def test_fresh_old_stock_quietud_and_bluetooth(self):
        src="[Containments][4][Wallpaper][org.kde.image][General]\nImage="+fresh.OLD+"\nSlidePaths=/usr/share/wallpapers/\n[Containments][29][General]\nextraItems=org.kde.plasma.networkmanagement,org.kde.plasma.volume\nknownItems=org.kde.plasma.networkmanagement\n"
        dst=fresh.revised(src)
        self.assertIn("Image="+fresh.WALLPAPER,dst)
        self.assertIn("SlidePaths=/usr/local/share/wallpapers/",dst)
        self.assertEqual(dst.count(fresh.BLUETOOTH),2)
        self.assertEqual(fresh.revised(dst),dst)
    def test_personal_wallpaper_never_replaced(self):
        src="[Containments][4][Wallpaper][org.kde.image][General]\nImage=file:///home/demo/Photo.jpg\nPreviewImage=file:///home/demo/Photo.jpg\n"
        self.assertEqual(fresh.revised(src),src)
    def test_same_id_preserved_outside_stock_wallpaper_group(self):
        src="[Other]\nImage="+fresh.OLD+"\n"
        self.assertEqual(fresh.revised(src),src)
    def test_symlink_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); private=root/"other"
            private.write_text("[Other]\nImage=untouched\n")
            link=root/"profile"; link.symlink_to(private)
            fresh.configure_layout(link,root)
            self.assertIn("untouched",private.read_text())

class BuildContractTests(unittest.TestCase):
    def test_candidate_package_manifest_scope(self):
        lock=json.loads((ROOT/"tests/rolling25/ayusos-repo-lock.json").read_text())
        self.assertEqual(set(lock["packages"]),{"ayusos-apps","ayusos-branding","ayusos-control-center","ayusos-icons","limine-editor","limine-snapper-sync"})
        if lock["state"]=="approved_for_stable_preparation":
            self.assertEqual(lock["software"],"0.1.4")
            self.assertTrue(lock["packages"]["ayusos-control-center"]["version"].startswith("1.0.0-13."))
        else:
            self.assertEqual(lock["state"],"awaiting_signed_0.1.4_cc13_verification")
    def test_official_installer_is_live_only(self):
        live=(ROOT/"archiso/packages_desktop.x86_64").read_text().splitlines()
        offline=(ROOT/"branding/offline/packages").read_text().splitlines()
        self.assertIn("cachyos-calamares-next",live)
        self.assertIn("cachyos-installer-libs-next",live)
        self.assertNotIn("cachyos-calamares",live)
        self.assertFalse(any("calamares" in x or "installer-libs-next" in x for x in offline))
        online=(LIVE/"usr/local/bin/calamares-online.sh").read_text()
        self.assertNotIn("pacman -Sy",online)
        self.assertIn("verify-installer-runtime.sh",online)
    def test_no_unsigned_local_abi_repo(self):
        script=(ROOT/"util-iso.sh").read_text()
        self.assertNotIn("ayusos-iso-local",script)
        self.assertNotIn("SigLevel = Optional",script)
        self.assertFalse((ROOT/"branding/calamares-build-repo.sh").exists())
    def test_flatpak_aur_available(self):
        live=(ROOT/"archiso/packages_desktop.x86_64").read_text().splitlines()
        offline=(ROOT/"branding/offline/packages").read_text().splitlines()
        online=(LIVE/"usr/local/bin/ayusos-configure-calamares").read_text()
        for pkg in ("flatpak","paru"):
            self.assertIn(pkg,live)
            self.assertIn(pkg,offline)
            self.assertIn(pkg,online)
    def test_no_old_local_wrappers(self):
        self.assertFalse((LIVE/"usr/local/bin/arch-update").exists())
        self.assertFalse((LIVE/"usr/local/lib/arch-update/arch-update-tray").exists())

class OfflineRecoveryTests(unittest.TestCase):
    def setUp(self):
        self.offline = module("offline_recovery25", LIVE/"usr/lib/calamares/modules/ayusosoffline/main.py")
    def test_exact_firmware_and_filesystem_selection(self):
        for fs in ("ext4","btrfs"):
            for firmware in ("bios","efi"):
                selected = self.offline.deferred_packages(fs,firmware)
                name = "cachyos-recovery" if firmware=="efi" else "cachyos-recovery-legacy"
                other = "cachyos-recovery-legacy" if firmware=="efi" else "cachyos-recovery"
                self.assertIn(name,selected)
                self.assertNotIn(other,selected)
                self.assertEqual("cachyos-snapper-support" in selected,fs=="btrfs")
        with self.assertRaises(ValueError):
            self.offline.deferred_packages("ext4","unknown")
    def test_four_profiles_fail_closed_if_recovery_archive_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            (d/"pkg").mkdir()
            (d/"db/sync").mkdir(parents=True)
            (d/"packages").write_text("base\n")
            (d/"btrfs").write_text("snapper\n")
            names={"base","snapper","cachyos-snapper-support","cachyos-recovery-legacy","cachyos-recovery"}
            for name in names:
                (d/"pkg"/(name+"-1-1-any.pkg.tar.zst")).touch()
            plans=[]
            def resolve(cmd,packages):
                plans.append(tuple(packages))
                return [p+"-1-1-any.pkg.tar.zst" for p in packages]
            with mock.patch.object(self.offline.sp,"run"), mock.patch.object(self.offline,"archive_plan",side_effect=resolve):
                self.offline.check(d)
                self.assertEqual(len(plans),4)
                (d/"pkg/cachyos-recovery-1-1-any.pkg.tar.zst").unlink()
                with self.assertRaisesRegex(ValueError,"cachyos-recovery"):
                    self.offline.check(d)
    def test_archive_plan_rejects_non_cache_path(self):
        with mock.patch.object(self.offline.sp,"check_output",return_value="../../foreign.pkg.tar.zst\n"):
            with self.assertRaises(ValueError):
                self.offline.archive_plan(["pacman"],["base"])

class BootloaderSnapshotCompatibilityTests(unittest.TestCase):
    def setUp(self):
        self.overlay = module("pacstrap_compat25", LIVE/"usr/lib/calamares/modules/ayusosstorage/pacstrap.py")
    def test_exact_conditional_and_idempotence(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            strap=root/"usr/lib/calamares/modules/pacstrap/main.py"
            post=root/"etc/calamares/scripts/bootloader-post-setup"
            strap.parent.mkdir(parents=True)
            post.parent.mkdir(parents=True)
            strap.write_text(self.overlay.PACSTRAP_OLD)
            post.write_text(self.overlay.POST_OLD)
            self.overlay.configure(root)
            a,b=strap.read_text(),post.read_text()
            self.overlay.configure(root)
            self.assertEqual((a,b),(strap.read_text(),post.read_text()))
            self.assertIn("systemctl enable limine-snapper-sync.service || exit 1",b)
            self.assertIn("HOOKS+=(sd-btrfs-overlayfs)",b)
            self.assertLess(b.index("HOOKS+=(sd-btrfs-overlayfs)"),b.index("limine-update"))
    def test_only_btrfs_receives_matching_bootloader_helper(self):
        import textwrap,types
        code=textwrap.dedent(self.overlay.PACSTRAP_NEW).replace("elif is_root_on_btrfs:","if is_root_on_btrfs:",1)
        for fs in (True,False):
            for name,extra in (("limine","limine-snapper-sync"),("grub","grub-btrfs-support"),("refind","refind-btrfs"),("systemd-boot",None)):
                env=dict(is_root_on_btrfs=fs,bootloader=name,base_packages=[],
                         libcalamares=types.SimpleNamespace(utils=types.SimpleNamespace(debug=lambda _:None)))
                exec(code,env)
                expected=(["snapper","btrfs-assistant"]+([extra] if extra else [])) if fs else []
                self.assertEqual(env["base_packages"],expected)
    def test_unexpected_source_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            f=Path(tmp)/"pacstrap"
            f.write_text("changed source")
            with self.assertRaises(ValueError):
                self.overlay.patch(f,self.overlay.PACSTRAP_OLD,self.overlay.PACSTRAP_NEW)

@unittest.skipUnless(os.environ.get("AYUSOS_CALAMARES_NEXT_ROOT"),"official extracted package not supplied")
class ExactUpstreamTests(unittest.TestCase):
    def test_actual_next_storage_and_module_anchors(self):
        actual=Path(os.environ["AYUSOS_CALAMARES_NEXT_ROOT"])
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            src=(actual/"etc/calamares/modules/partition.conf").read_text()
            (d/"partition.conf").write_text(src)
            partition.configure(d); partition.configure(d,verify=True)
        # AyusOS local installer derives its isolated profile from the
        # online template, not upstream unpackfs settings_offline.conf.
        for mode in ("online",):
            cfg=yaml.safe_load((actual/f"usr/share/calamares/settings_{mode}.conf").read_text())
            jobs=next(x["exec"] for x in cfg["sequence"] if "exec" in x)
            self.assertLess(jobs.index("partition"),jobs.index("mount"))
            self.assertLess(jobs.index("mount"),jobs.index("bootloader"))
            self.assertLess(jobs.index("bootloader"),jobs.index("umount"))
            self.assertIn("plymouthcfg",jobs)
            self.assertIn("shellprocess@cleanup_calamares",jobs)
        import shutil
        offline=module("offline25",LIVE/"usr/lib/calamares/modules/ayusosoffline/configure.py")
        storage=module("storage25",LIVE/"usr/lib/calamares/modules/ayusosstorage/configure.py")
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            shutil.copytree(actual/"etc/calamares/modules",d/"modules")
            settings=yaml.safe_load((actual/"usr/share/calamares/settings_online.conf").read_text())
            jobs=settings["sequence"][1]["exec"]
            jobs.insert(0,"shellprocess@ayusos_preflight")
            for before,part in (("plymouthcfg","ayusosassets"),("shellprocess@cleanup_calamares","ayusosbranding")):
                jobs.insert(jobs.index(before),part)
            jobs.insert(jobs.index("mount")+1,"ayusosstorage")
            settings["instances"].append(dict(module="shellprocess",id="ayusos_preflight",config="shellprocess_ayusos_preflight.conf"))
            (d/"settings.conf").write_text(yaml.safe_dump(settings))
            before=d/"modules/shellprocess-before-online.conf"
            data=yaml.safe_load(before.read_text())
            data["script"].append({"command":"mkdir -p ${ROOT}/usr/share/pacman/keyrings && cp /usr/share/pacman/keyrings/ayusos.gpg ${ROOT}/usr/share/pacman/keyrings/"})
            before.write_text(yaml.safe_dump(data))
            storage.configure(d/"modules")
            partition.configure(d/"modules")
            offline.configure(d)
            new=yaml.safe_load((d/"settings.conf").read_text())
            self.assertEqual(new["sequence"][1]["exec"][0],"shellprocess@offline_check")
            self.assertIn("ayusosoffline",new["sequence"][1]["exec"])
            self.assertNotIn("pacstrap",new["sequence"][1]["exec"])
            loaders=yaml.safe_load((d/"modules/packagechooser_bootloader.conf").read_text())
            self.assertEqual([x["id"] for x in loaders["items"]],["grub"])
            part=yaml.safe_load((d/"modules/partition.conf").read_text())
            self.assertEqual(part["availableFileSystemTypes"],["btrfs","ext4"])
        import shutil
        overlay = module("pacstrap_actual25", LIVE/"usr/lib/calamares/modules/ayusosstorage/pacstrap.py")
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            for relative in ("usr/lib/calamares/modules/pacstrap/main.py","etc/calamares/scripts/bootloader-post-setup"):
                target=root/relative
                target.parent.mkdir(parents=True)
                shutil.copyfile(actual/relative,target)
            overlay.configure(root)
            overlay.configure(root)
            patched=(root/"usr/lib/calamares/modules/pacstrap/main.py").read_text()
            self.assertIn(overlay.PACSTRAP_NEW,patched)
            compile(patched,"pacstrap/main.py","exec")
        post=(actual/"etc/calamares/scripts/bootloader-post-setup").read_text()
        self.assertIn('pacman -S --noconfirm --needed cachyos-recovery\n',post)
        self.assertIn('pacman -S --noconfirm --needed cachyos-recovery-legacy\n',post)
        self.assertIn('pacman -S --noconfirm --needed cachyos-snapper-support\n',post)
        self.assertIn('/sys/firmware/efi/efivars',post)
        main=(actual/"usr/lib/calamares/modules/mount/main.py").read_text()
        self.assertIn('subprocess.check_call(["umount", "-v", root_mount_point])',main)
        strap=(actual/"usr/lib/calamares/modules/pacstrap/main.py").read_text()
        self.assertIn("elif is_root_on_btrfs:",strap)
        self.assertIn("basePackages:",(actual/"etc/calamares/modules/pacstrap.conf").read_text())

if __name__=="__main__":
    unittest.main()
