"""Offline integrity, ownership and fail-closed tests for tool installation."""

import hashlib
import io
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from Scripts import install_swiftlint


def archive_with(binary: bytes) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        archive.writestr("swiftlint", binary)
    return buffer.getvalue()


class SwiftLintInstallationTests(unittest.TestCase):
    def test_archive_and_binary_checksums_both_have_to_match(self) -> None:
        payload = b"synthetic tool, never executed"
        archive = archive_with(payload)
        with patch.object(install_swiftlint, "ARCHIVE_SHA256", hashlib.sha256(archive).hexdigest()):
            with self.assertRaisesRegex(ValueError, "binary checksum"):
                install_swiftlint.verified_binary(archive)
            with patch.object(install_swiftlint, "BINARY_SHA256", hashlib.sha256(payload).hexdigest()):
                self.assertEqual(install_swiftlint.verified_binary(archive), payload)
        with self.assertRaisesRegex(ValueError, "archive checksum"):
            install_swiftlint.verified_binary(archive + b"tampered")

    def test_cached_tool_must_match_and_unknown_files_are_not_replaced(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            tool = root / "swiftlint"
            payload = b"synthetic cached tool"
            tool.write_bytes(payload)
            tool.chmod(0o755)
            with self.assertRaisesRegex(ValueError, "Refusing"):
                install_swiftlint.install(root)
            self.assertEqual(tool.read_bytes(), payload)
            with patch.object(install_swiftlint, "BINARY_SHA256", hashlib.sha256(payload).hexdigest()):
                with patch.object(install_swiftlint.urllib.request, "urlopen") as download:
                    self.assertEqual(install_swiftlint.install(root), tool)
                    download.assert_not_called()

    def test_symlink_destination_is_rejected_without_touching_its_target(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            target = root / "target"
            target.mkdir()
            link = root / "link"
            link.symlink_to(target, target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "symbolic-link"):
                install_swiftlint.install(link)
            self.assertEqual(list(target.iterdir()), [])

    def test_symlink_binary_is_rejected_even_when_target_checksum_matches(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            payload = b"synthetic tool outside the tool directory"
            target = root / "target"
            target.write_bytes(payload)
            destination = root / "tools"
            destination.mkdir()
            (destination / "swiftlint").symlink_to(target)
            with patch.object(install_swiftlint, "BINARY_SHA256", hashlib.sha256(payload).hexdigest()):
                with self.assertRaisesRegex(ValueError, "symbolic link"):
                    install_swiftlint.install(destination)
            self.assertEqual(target.read_bytes(), payload)


if __name__ == "__main__":
    unittest.main()
