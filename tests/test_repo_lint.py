"""Repo-wide checks: the shipped settings, and files that must work with nothing but Claude."""

from __future__ import annotations

import json
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GMAIL = "mcp__claude_ai_Gmail__"
GMAIL_READ = {"search_threads", "get_thread", "get_message", "list_labels"}
GMAIL_WRITE = {
    "send_message", "reply", "forward", "create_draft", "update_draft", "get_draft", "list_drafts",
    "trash_message", "trash_thread", "untrash_message", "untrash_thread", "mark_message_spam",
    "mark_thread_spam", "unmark_message_spam", "unmark_thread_spam", "label_message", "label_thread",
    "unlabel_message", "unlabel_thread", "update_message_labels", "create_label", "update_label",
    "apply_sensitive_message_label", "apply_sensitive_thread_label", "download_gmail_attachment",
}
BINARY_SUFFIXES = {".docx", ".pdf", ".png", ".jpg", ".jpeg", ".gif", ".zip"}


def shipped_text_files() -> list[Path]:
    names = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
    files = []
    for name in names.decode("utf-8").split("\0"):
        if not name or name.startswith("tests/") or name == "LICENSE":
            continue
        path = ROOT / name
        if path.suffix.lower() in BINARY_SUFFIXES or not path.is_file():
            continue
        files.append(path)
    return files


class RepoLint(unittest.TestCase):
    def settings(self) -> dict:
        return json.loads((ROOT / ".claude" / "settings.json").read_text(encoding="utf-8"))

    def test_settings_valid_and_gmail_locked(self) -> None:
        s = self.settings()
        self.assertEqual(s["model"], "sonnet")
        self.assertEqual(s["permissions"]["defaultMode"], "acceptEdits")
        allowed = {t for t in s["permissions"]["allow"] if t.startswith(GMAIL)}
        self.assertEqual(allowed, {GMAIL + n for n in GMAIL_READ})
        denied = {t for t in s["permissions"]["deny"] if t.startswith(GMAIL)}
        self.assertEqual(denied, {GMAIL + n for n in GMAIL_WRITE})
        self.assertIn(GMAIL + "send_message", s["permissions"]["deny"])
        self.assertFalse(allowed & set(s["permissions"]["deny"]))
        self.assertFalse([t for t in s["permissions"]["deny"] if "*" in t], "a wildcard deny would also block the read tools")

    def test_settings_preapprove_setup_commands(self) -> None:
        allow = set(self.settings()["permissions"]["allow"])
        for rule in (
            "Bash(bash scripts/*)",
            "PowerShell(powershell -NoProfile -ExecutionPolicy Bypass -File scripts*)",
            "Bash(open https://claude.ai/customize/connectors)",
            "Bash(open inbox)",
            "PowerShell(Start-Process https://claude.ai/customize/connectors)",
            "PowerShell(explorer inbox)",
            "WebSearch",
            "WebFetch",
        ):
            self.assertIn(rule, allow)

    def test_settings_deny_calendar_and_drive_writes(self) -> None:
        deny = set(self.settings()["permissions"]["deny"])
        for tool in ("create_event", "update_event", "delete_event", "respond_to_event"):
            self.assertIn("mcp__claude_ai_Google_Calendar__" + tool, deny)
        for tool in ("create_file", "update_file", "copy_file", "trash_file", "share_file", "request_access"):
            self.assertIn("mcp__claude_ai_Google_Drive__" + tool, deny)

    def test_settings_preapprove_auth_check(self) -> None:
        allow = set(self.settings()["permissions"]["allow"])
        self.assertIn("Bash(claude auth status)", allow)
        self.assertIn("PowerShell(claude auth status)", allow)

    @unittest.expectedFailure  # Until Tasks 7-11 rewrite CLAUDE.md, the skills, agents and README.
    def test_no_python_in_shipped_files(self) -> None:
        pattern = re.compile(r"\bpython3?\b|\bpy\b|\.py\b|\bnpx\b|\bgit clone\b|pdftotext")
        offenders = []
        for path in shipped_text_files():
            text = path.read_text(encoding="utf-8", errors="replace")
            for number, line in enumerate(text.splitlines(), 1):
                if pattern.search(line):
                    offenders.append(f"{path.relative_to(ROOT)}:{number}: {line.strip()}")
        self.assertEqual(offenders, [])

    def test_claude_md_state_lines(self) -> None:
        t = (ROOT / "CLAUDE.md").read_text(encoding="utf-8")
        for line in ("**Active cycle:** `not set (run /start)`", "**Season start:** `not set (run /start)`",
                     "**Gmail:** `not set (run /start)`"):
            self.assertIn(line, t)
        self.assertIn("| org | role | role_type | deadline | stage | applied | documents | outcome | notes | updated | source |", t)
        self.assertIn("**Last Gmail sync:**", t)
        self.assertIn('"disposition"', t)
        self.assertNotIn("career-setup", t)
        self.assertNotIn("python", t.lower())
        self.assertLess(len(t.splitlines()), 250)

    def front_matter(self, path: Path) -> dict[str, str]:
        lines = path.read_text(encoding="utf-8").splitlines()
        self.assertEqual(lines[0], "---", f"{path} has no front matter")
        fields = {}
        for line in lines[1:]:
            if line == "---":
                return fields
            key, _, value = line.partition(":")
            fields[key.strip()] = value.strip()
        self.fail(f"{path} front matter is not closed")

    def test_mail_scanner_front_matter(self) -> None:
        fields = self.front_matter(ROOT / ".claude" / "agents" / "mail-scanner.md")
        self.assertEqual(fields["model"], "sonnet")
        tools = {t.strip() for t in fields["tools"].split(",")}
        self.assertEqual(tools, {GMAIL + n for n in GMAIL_READ} | {"Read"})
        sync = self.front_matter(ROOT / ".claude" / "skills" / "sync" / "SKILL.md")
        self.assertEqual(sync["name"], "sync")
        self.assertTrue(sync["description"])

    def test_start_skill(self) -> None:
        path = ROOT / ".claude" / "skills" / "start" / "SKILL.md"
        fields = self.front_matter(path)
        self.assertEqual(fields["name"], "start")
        self.assertTrue(fields["description"])
        text = path.read_text(encoding="utf-8")
        for needle in ("check-env", "/cd ", "claude auth status", "https://claude.ai/customize/connectors",
                       "/mcp reconnect claude.ai Gmail", "in:sent", "**Gmail:**", "**Season start:**",
                       "extract-docs", "manifest.tsv", "check-profile-staleness", ".claude/skills/sync/SKILL.md",
                       "update mode", "/apply"):
            self.assertIn(needle, text)
        for stage in range(8):
            self.assertIn(f"## Stage {stage}", text)
        self.assertFalse((ROOT / ".claude" / "skills" / "career-setup").exists())

    @unittest.expectedFailure  # Until Tasks 9 and 10 add /start, rework /apply and move the agents to Sonnet.
    def test_agents_and_skills_front_matter(self) -> None:
        for agent in sorted((ROOT / ".claude" / "agents").glob("*.md")):
            self.assertEqual(self.front_matter(agent).get("model"), "sonnet", agent.name)
        for skill in ("start", "sync", "apply", "voice-check"):
            fields = self.front_matter(ROOT / ".claude" / "skills" / skill / "SKILL.md")
            self.assertEqual(fields.get("name"), skill)
            self.assertTrue(fields.get("description"))
        self.assertFalse((ROOT / ".claude" / "skills" / "career-setup").exists())

    def test_scripts_come_in_pairs(self) -> None:
        scripts = ROOT / "scripts"
        sh = {p.stem for p in scripts.glob("*.sh")}
        ps = {p.stem for p in scripts.glob("*.ps1")}
        self.assertEqual(sh, ps)

    def test_ps1_files_start_with_exactly_one_bom(self) -> None:
        for path in sorted((ROOT / "scripts").glob("*.ps1")):
            data = path.read_bytes()
            self.assertTrue(data.startswith(b"\xef\xbb\xbf"), f"{path.name} has no UTF-8 BOM")
            self.assertFalse(data[3:].startswith(b"\xef\xbb\xbf"), f"{path.name} has two BOMs")

    def test_lib_ps1_writes_utf8_output(self) -> None:
        # Windows PowerShell 5.1 writes redirected output in the OEM code page,
        # which garbles accented file names before Claude reads them.
        text = (ROOT / "scripts" / "lib.ps1").read_text(encoding="utf-8-sig")
        self.assertRegex(text, r"\[Console\]::OutputEncoding\s*=\s*New-Object System\.Text\.UTF8Encoding\(\$false\)")


if __name__ == "__main__":
    unittest.main()
