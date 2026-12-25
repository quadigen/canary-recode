import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import zipfile

MODULE = Path(__file__).resolve().parents[1] / "tools" / "package_partial_release.py"
spec = importlib.util.spec_from_file_location("partial_release", MODULE)
partial_release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(partial_release)


class PartialReleaseTests(unittest.TestCase):
    def test_partial_linux_without_windows(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            linux = root / "artifacts" / "linux_x86-64"
            linux.mkdir(parents=True)
            for name in ("kinemium", "kinemium-server-linux-x86_64",
                         "kinemium-client-linux-x86_64", "libSDL3.so", "libprotobuf.so.32"):
                (linux / name).write_bytes(name.encode())
            windows = root / "artifacts" / "windows_x86-64"
            windows.mkdir()
            (windows / "kinemium.exe").write_bytes(b"broken")
            packages = partial_release.package(root / "artifacts", root / "dist", "a" * 40, "master")
            self.assertEqual(len(packages), 3)
            self.assertTrue(all("-linux-x86_64.zip" in p.name for p in packages))
            with zipfile.ZipFile(root / "dist" / "kinemium-linux-x86_64.zip") as archive:
                self.assertIn("kinemium", archive.namelist())
                self.assertIn("libSDL3.so", archive.namelist())
                self.assertIn("libprotobuf.so.32", archive.namelist())
            self.assertIn("linux_x86-64", (root / "dist" / "notes.md").read_text())
            self.assertNotIn("windows_x86-64", (root / "dist" / "notes.md").read_text())

    def test_windows_editor_asset_name_has_no_exe_suffix(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            windows = root / "artifacts" / "windows_x86-64"
            windows.mkdir(parents=True)
            for name in ("kinemium.exe", "kinemium-server-windows-x86_64.exe",
                         "kinemium-client-windows-x86_64.exe", "SDL3.dll"):
                (windows / name).write_bytes(name.encode())
            packages = partial_release.package(root / "artifacts", root / "dist", "a" * 40, "master")
            self.assertEqual({p.name for p in packages}, {
                "kinemium-windows-x86_64.zip",
                "kinemium-server-windows-x86_64.exe.zip",
                "kinemium-client-windows-x86_64.exe.zip",
            })
            with zipfile.ZipFile(root / "dist" / "kinemium-windows-x86_64.zip") as archive:
                self.assertIn("kinemium.exe", archive.namelist())
                self.assertIn("SDL3.dll", archive.namelist())

    def test_linux_packages_are_released(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            packages = root / "artifacts" / "linux_x86-64-packages"
            packages.mkdir(parents=True)
            names = {"kinemium-linux-x86_64.AppImage", "kinemium-linux-x86_64.flatpak"}
            for name in names:
                (packages / name).write_bytes(name.encode())
            produced = partial_release.package(root / "artifacts", root / "dist", "a" * 40, "master")
            self.assertEqual({p.name for p in produced}, names)
            notes = (root / "dist" / "notes.md").read_text()
            self.assertIn("Linux x86_64 AppImage", notes)
            self.assertIn("Linux x86_64 Flatpak", notes)

    def test_empty_artifacts_create_no_release(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            src = root / "artifacts"
            src.mkdir()
            self.assertEqual(partial_release.package(src, root / "dist", "a" * 40, "master"), [])
            self.assertFalse(list((root / "dist").glob("*.zip")))


if __name__ == "__main__":
    unittest.main()
