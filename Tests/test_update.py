import os
import plistlib
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class UpdateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Relay update ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.scripts = self.root / "scripts"
        self.scripts.mkdir()
        shutil.copy(ROOT / "scripts/update.sh", self.scripts)
        self.user = self.root / "User Applications"
        self.system = self.root / "System Applications"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.env = dict(os.environ, PATH=f"{self.bin}:{os.environ['PATH']}")
        self.stub(self.bin / "pgrep", 'exit "${RELAY_RUNNING:-1}"')
        self.stub(self.bin / "mv", 'if [[ "$1" == */new.app && "${RELAY_FAIL_MOVE:-}" == yes ]]; then exit 77; fi\nexec /bin/mv "$@"')
        self.stub(
            self.scripts / "build.sh",
            '[[ "$CODE_SIGN_IDENTITY" == "-" ]] || exit 76\n'
            '[[ "${RELAY_FAIL_BUILD:-}" != yes ]] || exit 78\n'
            '/usr/bin/ditto fixture.app "$RELAY_OUTPUT_APP"',
        )
        self.bundle(self.root / "fixture.app", "2")
        self.state = self.root / "user-data"
        self.state.write_text("settings and models")

    def stub(self, path, body):
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o755)

    def bundle(self, path, version, identifier="local.miles.Relay"):
        contents = path / "Contents"
        (contents / "MacOS").mkdir(parents=True)
        shutil.copy("/usr/bin/true", contents / "MacOS/Relay")
        (contents / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": identifier, "CFBundleExecutable": "Relay",
            "CFBundlePackageType": "APPL", "CFBundleVersion": version,
        }))
        subprocess.run(["codesign", "--force", "--sign", "-", path], check=True,
                       capture_output=True)
        return path

    def run_update(self, **overrides):
        return subprocess.run(
            ["bash", self.scripts / "update.sh", self.user, self.system],
            env=self.env | overrides, capture_output=True, text=True,
        )

    def version(self, app):
        return plistlib.loads((app / "Contents/Info.plist").read_bytes())["CFBundleVersion"]

    def test_updates_each_location_in_place(self):
        for folder in [self.user, self.system]:
            with self.subTest(folder=folder):
                app = self.bundle(folder / "Relay.app", "1")
                result = self.run_update()
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.version(app), "2")
                self.assertEqual(self.state.read_text(), "settings and models")
                self.assertEqual(list(folder.iterdir()), [app])
                self.assertFalse((self.root / "dist").exists())
                shutil.rmtree(app)

    def test_refuses_missing_duplicate_running_and_wrong_bundle(self):
        result = self.run_update()
        self.assertIn("not installed", result.stderr)
        first = self.bundle(self.user / "Relay.app", "1")
        second = self.bundle(self.system / "Relay.app", "1")
        self.assertIn("two Relay installs", self.run_update().stderr)
        self.assertEqual((self.version(first), self.version(second)), ("1", "1"))
        shutil.rmtree(second)
        self.assertIn("Quit Relay", self.run_update(RELAY_RUNNING="0").stderr)
        self.bundle(second, "1", "local.other.App")
        shutil.rmtree(first)
        self.assertIn("Unexpected app", self.run_update().stderr)
        self.assertEqual(self.version(second), "1")

    def test_preserves_previous_if_build_or_swap_fails(self):
        app = self.bundle(self.user / "Relay.app", "1")
        for fault in ["RELAY_FAIL_BUILD", "RELAY_FAIL_MOVE"]:
            with self.subTest(fault=fault):
                self.assertNotEqual(self.run_update(**{fault: "yes"}).returncode, 0)
                self.assertEqual(self.version(app), "1")
                self.assertEqual(list(self.user.iterdir()), [app])
