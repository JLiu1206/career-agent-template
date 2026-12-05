"""load-demo: copy the fictional demo student in, never over a student's own files."""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import for_each_impl, make_repo, run  # noqa: E402


class LoadDemo:
    impl = "sh"

    def setUp(self) -> None:
        self.repo = make_repo(self)

    def load(self):
        return run(self.impl, "load-demo", cwd=self.repo)

    def test_refuses_when_profile_has_files(self) -> None:
        (self.repo / "profile" / "profile.md").write_text("my real profile", encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: profile/ already has files", r.stderr)
        self.assertEqual((self.repo / "profile" / "profile.md").read_text(encoding="utf-8"), "my real profile")
        self.assertFalse((self.repo / "orgs" / "_registry.md").exists())

    def test_refuses_when_inbox_has_files(self) -> None:
        (self.repo / "inbox" / "my-cv.pdf").write_bytes(b"mine")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: inbox/ already has files", r.stderr)
        self.assertFalse((self.repo / "inbox" / "cv.docx").exists())

    def test_placeholders_do_not_count(self) -> None:
        (self.repo / "inbox" / "README.md").write_text("Put your CV here.", encoding="utf-8")
        (self.repo / "profile" / ".gitkeep").write_text("", encoding="utf-8")
        (self.repo / "inbox" / ".DS_Store").write_bytes(b"\x00")
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_copies_and_sets_state(self) -> None:
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue((self.repo / "profile" / "profile.md").exists())
        self.assertTrue((self.repo / "inbox" / "cv.docx").exists())
        self.assertTrue((self.repo / "applications" / "2027" / "tracker.md").exists())
        self.assertIn("arup", (self.repo / "orgs" / "_registry.md").read_text(encoding="utf-8"))
        claude_md = (self.repo / "CLAUDE.md").read_text(encoding="utf-8")
        self.assertIn("**Active cycle:** `2027`", claude_md)
        self.assertIn("**Gmail:** `skipped (demo student)`", claude_md)
        scope = (self.repo / "examples" / "demo-student" / "scope.txt").read_text(encoding="utf-8").strip()
        self.assertIn("## What counts as an application\n\n" + scope + "\n\n", claude_md)
        self.assertNotIn("not set (run /start)", claude_md)
        self.assertIn("Loaded the demo student (fictional). Active cycle: 2027.", r.stdout)
        self.assertIn("/apply", r.stdout)

    def test_crlf_claude_md(self) -> None:
        claude = self.repo / "CLAUDE.md"
        claude.write_bytes(claude.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        claude_md = claude.read_bytes().decode("utf-8").replace("\r\n", "\n")
        self.assertIn("**Active cycle:** `2027`", claude_md)
        self.assertNotIn("not set (run /start)", claude_md)


for_each_impl(LoadDemo)
