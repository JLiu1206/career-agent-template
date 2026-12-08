"""check-profile-staleness: is the CV still the one the profile was built from?"""

from __future__ import annotations

import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import for_each_impl, make_repo, run  # noqa: E402


class Staleness:
    impl = "sh"

    def setUp(self) -> None:
        self.repo = make_repo(self)

    def write_manifest(self, source: Path | str, digest: str, size: int, *, crlf_bom: bool = False,
                       omit: str | None = None) -> Path:
        fields = {"source_path": f'"{source}"', "sha256": f'"{digest}"', "size_bytes": str(size)}
        if omit:
            fields.pop(omit)
        lines = ["---", *(f"{k}: {v}" for k, v in fields.items()), "---", ""]
        manifest = self.repo / "profile" / "current-cv.md"
        if crlf_bom:
            manifest.write_bytes(("﻿" + "\r\n".join(lines)).encode("utf-8"))
        else:
            manifest.write_text("\n".join(lines), encoding="utf-8")
        return manifest

    def check(self, manifest: Path):
        return run(self.impl, "check-profile-staleness", "--manifest", str(manifest), cwd=self.repo)

    def test_current_cv_passes(self) -> None:
        source = self.repo / "inbox" / "cv.pdf"
        source.write_bytes(b"current CV bytes")
        manifest = self.write_manifest(source, hashlib.sha256(source.read_bytes()).hexdigest(), source.stat().st_size)
        r = self.check(manifest)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("CURRENT", r.stdout)

    def test_changed_cv_is_stale(self) -> None:
        source = self.repo / "inbox" / "cv.pdf"
        source.write_bytes(b"old CV")
        manifest = self.write_manifest(source, hashlib.sha256(source.read_bytes()).hexdigest(), source.stat().st_size)
        source.write_bytes(b"new CV with different content")
        r = self.check(manifest)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("STALE", r.stdout)
        self.assertIn("sha256", r.stdout)

    def test_relative_source_path_resolves_from_repo_root(self) -> None:
        source = self.repo / "inbox" / "Sam's CV (final).docx"
        source.write_bytes(b"demo CV bytes")
        manifest = self.write_manifest("inbox/Sam's CV (final).docx", hashlib.sha256(source.read_bytes()).hexdigest(),
                                       source.stat().st_size)
        r = self.check(manifest)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("CURRENT", r.stdout)

    def test_missing_cv_is_stale(self) -> None:
        manifest = self.write_manifest("inbox/gone.pdf", "0" * 64, 10)
        r = self.check(manifest)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("STALE: CV source is missing", r.stdout)

    def test_crlf_bom_manifest(self) -> None:
        source = self.repo / "inbox" / "cv.pdf"
        source.write_bytes(b"current CV bytes")
        manifest = self.write_manifest("inbox/cv.pdf", hashlib.sha256(source.read_bytes()).hexdigest(),
                                       source.stat().st_size, crlf_bom=True)
        r = self.check(manifest)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("CURRENT", r.stdout)

    def test_missing_fields_invalid(self) -> None:
        source = self.repo / "inbox" / "cv.pdf"
        source.write_bytes(b"current CV bytes")
        manifest = self.write_manifest("inbox/cv.pdf", "x", source.stat().st_size, omit="sha256")
        r = self.check(manifest)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("INVALID", r.stdout)

    def test_manifest_flag_without_a_value_is_a_usage_error(self) -> None:
        r = run(self.impl, "check-profile-staleness", "--manifest", cwd=self.repo)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("usage", r.stdout + r.stderr)

    def test_default_manifest_location(self) -> None:
        source = self.repo / "inbox" / "cv.pdf"
        source.write_bytes(b"current CV bytes")
        self.write_manifest("inbox/cv.pdf", hashlib.sha256(source.read_bytes()).hexdigest(), source.stat().st_size)
        r = run(self.impl, "check-profile-staleness", cwd=self.repo)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


for_each_impl(Staleness)
