"""Offline package and helper tests. No installed models or third-party imports."""
import hashlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from Resources import local_translate as models


class ModelTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir=".")
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name) / "en_he"
        self.folder.mkdir()
        (self.folder / "previous").write_bytes(b"working")
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w") as package:
            package.writestr("pkg/metadata.json", '{"from_code":"en","to_code":"he"}')
            package.writestr("pkg/model/model.bin", b"new")
            package.writestr("pkg/model/../../outside", b"unsafe")
        self.data = archive.getvalue()

    def install(self, data, pair="en_he", algorithm="sha256"):
        checksum = hashlib.new(algorithm, self.data).hexdigest()
        response = io.BytesIO(data)
        response.url = f"https://argos-net.com/v1/translate-{pair}-1_5.argosmodel"
        with patch.dict(models.PACKAGES, {pair: ("1_5", len(self.data), checksum)}), \
                patch("urllib.request.urlopen", return_value=response):
            return models.main(["install", pair, self.folder.parent])

    def assert_unchanged(self):
        self.assertEqual(list(self.folder.parent.iterdir()), [self.folder])
        self.assertEqual((self.folder / "previous").read_bytes(), b"working")

    def test_preserve_bpe_codes_for_validation_and_install(self):
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w") as package:
            package.writestr("pkg/metadata.json", '{"from_code":"en","to_code":"he"}')
            package.writestr("pkg/bpe.model", "#version: 0.2\na b\n")
            package.writestr("pkg/model/model.bin", b"new")
        self.data = archive.getvalue()
        with patch.object(models, "load", side_effect=lambda root: self.assertTrue(
            (root / "bpe.model").is_file()
        )):
            self.assertEqual(self.install(self.data), 0)
        self.assertTrue((self.folder / "bpe.model").is_file())

    def test_reject_altered_truncated_and_oversized_before_extraction(self):
        with patch.object(models, "load") as load:
            for algorithm in ("md5", "sha256"):
                for data in (b"!" + self.data[1:], self.data[:-1], self.data + b"!"):
                    self.assertEqual(self.install(data, algorithm=algorithm), 65)
                    self.assert_unchanged()
            load.assert_not_called()

    def test_reject_wrong_direction_before_loading(self):
        with patch.object(models, "load") as load:
            self.assertEqual(self.install(self.data, "he_en"), 65)
            load.assert_not_called()
        self.assert_unchanged()

    def test_load_failure_preserves_old_model(self):
        with patch.object(models, "load", side_effect=RuntimeError):
            self.assertEqual(self.install(self.data), 70)
        self.assert_unchanged()

    def test_failed_swap_preserves_old_model(self):
        with patch.object(models, "load"), patch("ctypes.CDLL") as libc:
            libc.return_value.renamex_np.return_value = -1
            self.assertEqual(self.install(self.data), 73)
        self.assert_unchanged()

    def test_replace_with_validated_files_only(self):
        with patch.object(models, "load") as load:
            self.assertEqual(self.install(self.data), 0)
            load.assert_called_once()
        self.assertEqual((self.folder / "model/model.bin").read_bytes(), b"new")
        self.assertFalse((self.folder / "previous").exists())
        self.assertEqual(list(self.folder.parent.iterdir()), [self.folder])

    def test_no_network_for_translation_or_unknown_pair(self):
        with patch("urllib.request.urlopen") as request, patch("sys.stdin", io.StringIO("Hello")), \
                patch.object(models, "load", side_effect=FileNotFoundError):
            self.assertEqual(models.main(["translate", "en_he", self.folder.parent]), 66)
            self.assertEqual(models.main(["install", "../other", self.folder.parent]), 64)
            request.assert_not_called()
