"""check-env: reports OS, folder, tools and whether the claude CLI is on PATH."""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import for_each_impl, make_repo, run  # noqa: E402


class CheckEnv:
    impl = "sh"

    def setUp(self) -> None:
        self.repo = make_repo(self)

    def test_ok_in_root(self) -> None:
        r = run(self.impl, "check-env", cwd=self.repo)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("ROOT: ok", r.stdout)
        self.assertRegex(r.stdout, r"(?m)^OS: (mac|linux|windows)\s*$")
        self.assertRegex(r.stdout, r"(?m)^TOOLS: ok\s*$")
        self.assertRegex(r.stdout, r"(?m)^CLAUDE_CLI: (present|absent)\s*$")
        self.assertTrue(r.stdout.strip().endswith("ENV: OK"), r.stdout)

    def test_wrong_folder(self) -> None:
        r = run(self.impl, "check-env", cwd=self.repo.parent)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("ROOT: wrong-folder", r.stdout)
        self.assertIn("ENV: PROBLEM", r.stdout)

    def test_lines_in_order(self) -> None:
        r = run(self.impl, "check-env", cwd=self.repo)
        keys = [line.split(":", 1)[0] for line in r.stdout.strip().splitlines()]
        self.assertEqual(keys, ["OS", "ROOT", "TOOLS", "CLAUDE_CLI", "ENV"], r.stdout)


for_each_impl(CheckEnv)
