"""load-demo: copy the fictional demo student in, never over a student's own files."""

from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import ROOT, for_each_impl, make_repo, run  # noqa: E402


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
        (self.repo / "applications" / "README.md").write_text("One folder per cycle.", encoding="utf-8")
        (self.repo / "style" / "README.md").write_text("How you write.", encoding="utf-8")
        (self.repo / "style" / "exemplars" / ".gitkeep").write_text("", encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    # A tracker built from Gmail exists before any CV is added, so profile/ and inbox/ alone are not enough.

    def test_refuses_when_tracker_exists(self) -> None:
        tracker = self.repo / "applications" / "2027" / "tracker.md"
        tracker.parent.mkdir(parents=True)
        tracker.write_text("my real tracker", encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: applications/ already has files", r.stderr)
        self.assertEqual(tracker.read_text(encoding="utf-8"), "my real tracker")
        self.assertFalse((self.repo / "profile" / "profile.md").exists())
        self.assertIn("not set (run /start)", (self.repo / "CLAUDE.md").read_text(encoding="utf-8"))

    def test_refuses_when_style_has_files(self) -> None:
        (self.repo / "style" / "exemplars" / "mine.md").write_text("my own writing", encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: style/ already has files", r.stderr)

    def test_refuses_when_setup_has_started(self) -> None:
        claude = self.repo / "CLAUDE.md"
        text = claude.read_text(encoding="utf-8")
        claude.write_text(text.replace("**Gmail:** `not set (run /start)`", "**Gmail:** `connected (sam@example.com)`"),
                          encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: setup has already started", r.stderr)
        self.assertIn("**Gmail:** `connected (sam@example.com)`", claude.read_text(encoding="utf-8"))
        self.assertFalse((self.repo / "profile" / "profile.md").exists())
        self.assertFalse((self.repo / "applications" / "2027").exists())

    def test_second_load_refuses(self) -> None:
        self.assertEqual(self.load().returncode, 0)
        before = (self.repo / "CLAUDE.md").read_text(encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: the demo student is already loaded", r.stderr)
        self.assertEqual((self.repo / "CLAUDE.md").read_text(encoding="utf-8"), before)

    # orgs/ and prep/ are copied too, so research done before /start must also stop the demo.

    def test_refuses_when_orgs_or_prep_have_files(self) -> None:
        for relative in ("orgs/acme.md", "prep/questions/acme.md", "prep/responses/acme-interview.md"):
            with self.subTest(relative=relative):
                repo = make_repo(self)
                path = repo / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("my own research", encoding="utf-8")
                r = run(self.impl, "load-demo", cwd=repo)
                self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
                self.assertIn(f"refusing: {relative.split('/')[0]}/ already has files", r.stderr)
                self.assertEqual(path.read_text(encoding="utf-8"), "my own research")
                self.assertFalse((repo / "profile" / "profile.md").exists())

    def test_refuses_when_registry_has_rows(self) -> None:
        registry = self.repo / "orgs" / "_registry.md"
        registry.parent.mkdir(exist_ok=True)
        text = (ROOT / "orgs" / "_registry.md").read_text(encoding="utf-8") + "| `acme` | Acme | employer | finance | |\n"
        registry.write_text(text, encoding="utf-8")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: orgs/ already has files", r.stderr)
        self.assertEqual(registry.read_text(encoding="utf-8"), text)

    def test_refuses_when_registry_has_a_hand_typed_row(self) -> None:
        for row in ("| acme | Acme Ltd | employer | finance | |", "  | `acme` | Acme Ltd | employer | finance | |"):
            with self.subTest(row=row):
                repo = make_repo(self)
                registry = repo / "orgs" / "_registry.md"
                registry.parent.mkdir(exist_ok=True)
                text = (ROOT / "orgs" / "_registry.md").read_text(encoding="utf-8") + row + "\n"
                registry.write_text(text, encoding="utf-8")
                r = run(self.impl, "load-demo", cwd=repo)
                self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
                self.assertIn("refusing: orgs/ already has files", r.stderr)
                self.assertEqual(registry.read_text(encoding="utf-8"), text)

    def test_the_templates_own_empty_folders_do_not_count(self) -> None:
        # A fresh install: the registry with no rows, and the placeholder files the template ships.
        for folder in ("orgs", "prep", "applications", "style", "profile", "inbox"):
            shutil.copytree(ROOT / folder, self.repo / folder, dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns("*.docx", "*.pdf", "2027", "20*"))
        if any((self.repo / "inbox").glob("*.docx")):
            self.skipTest("the developer's own inbox has files")
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("arup", (self.repo / "orgs" / "_registry.md").read_text(encoding="utf-8"))

    def test_symlinked_inbox_is_not_a_way_round(self) -> None:
        real = self.repo.parent / "real inbox"
        real.mkdir()
        (real / "cv.docx").write_bytes(b"mine")
        shutil.rmtree(self.repo / "inbox")
        try:
            os.symlink(real, self.repo / "inbox", target_is_directory=True)
        except (OSError, NotImplementedError):
            self.skipTest("symlinks are not available here")
        r = self.load()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("refusing: inbox/ already has files", r.stderr)
        self.assertEqual((real / "cv.docx").read_bytes(), b"mine")
        self.assertEqual(sorted(p.name for p in real.iterdir()), ["cv.docx"])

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
        self.assertIn("install a fresh copy", r.stdout)

    def test_crlf_claude_md(self) -> None:
        claude = self.repo / "CLAUDE.md"
        claude.write_bytes(claude.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n"))
        r = self.load()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        claude_md = claude.read_bytes().decode("utf-8").replace("\r\n", "\n")
        self.assertIn("**Active cycle:** `2027`", claude_md)
        self.assertNotIn("not set (run /start)", claude_md)


for_each_impl(LoadDemo)
