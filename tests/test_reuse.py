"""check-reuse: block 8-word runs copied from earlier applications or past writing."""

from __future__ import annotations

import random
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import for_each_impl, make_repo, run, write_docx, write_pdf  # noqa: E402

REFERENCE = Path(__file__).resolve().parent / "reference" / "check_reuse_reference.py"
FICTIONAL_PROFILE = (
    "---\n"
    'name: "Sam Rivers"\n'
    'address: "12 Example Road, London, SW7 2AZ"\n'
    "fictional: true\n"
    "---\n\n# Profile\n"
)
CLEAR_DRAFT = "A clear draft with enough ordinary words to check safely."
PHRASE = "I built a model to analyse the market dynamics"


def grams(stdout: str) -> set[str]:
    return set(re.findall(r"(?m)^  '([^']*)'$", stdout))


class Reuse:
    impl = "sh"

    def setUp(self) -> None:
        self.repo = make_repo(self)
        self.org_dir = self.repo / "applications" / "2027" / "some-org"
        self.org_dir.mkdir(parents=True)

    def run_paths(self, draft: Path, *roots: Path, profile: Path | None = None):
        args = [str(draft)]
        for root in roots or (self.repo / "applications",):
            args += ["--root", str(root)]
        args += ["--profile", str(profile if profile is not None else self.repo / "no-profile.md")]
        return run(self.impl, "check-reuse", *args, cwd=self.repo)

    def run_check(self, draft_text: str, prior_text: str | None = None, *, draft_in_root: bool = False,
                  profile_text: str | None = None):
        draft = (self.org_dir / "draft.md") if draft_in_root else (self.repo / "draft.md")
        draft.write_text(draft_text, encoding="utf-8")
        if prior_text is not None:
            (self.org_dir / "prior.md").write_text(prior_text, encoding="utf-8")
        profile = None
        if profile_text is not None:
            profile = self.repo / "profile" / "profile.md"
            profile.write_text(profile_text, encoding="utf-8")
        return self.run_paths(draft, profile=profile)

    def write_draft(self, text: str = CLEAR_DRAFT) -> Path:
        draft = self.repo / "draft.md"
        draft.write_text(text, encoding="utf-8")
        return draft

    # Ported from the Python suite.

    def test_copied_eight_gram_blocks(self) -> None:
        r = self.run_check(PHRASE + " for this role.", "Earlier, " + PHRASE + " under pressure.")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("BLOCK", r.stdout)
        self.assertIn("  'i built a model to analyse the market'", r.stdout)

    def test_case_and_punctuation_are_normalized(self) -> None:
        r = self.run_check("I BUILT, a model: to analyse the market dynamics!",
                           "I built a model to analyse the market dynamics yesterday.")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_meaningful_uk_text_is_not_treated_as_boilerplate(self) -> None:
        phrase = "I want to work on UK rail projects every day"
        r = self.run_check(phrase, "Earlier, " + phrase + " with my team.")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_mixed_contact_and_substantive_prose_still_blocks(self) -> None:
        phrase = "I built a robust model for bridge load analysis under pressure"
        r = self.run_check("email@example.com " + phrase, "LinkedIn: https://linkedin.com/in/someone " + phrase)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_draft_under_root_is_excluded_from_its_own_comparison(self) -> None:
        r = self.run_check("one two three four five six seven eight", draft_in_root=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_unrelated_draft_is_clear(self) -> None:
        r = self.run_check("I studied heat exchanger fouling through plant data.",
                           "My software project improved transcription latency under load.")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("CLEAR", r.stdout)

    def test_metadata_files_are_not_compared(self) -> None:
        draft = self.write_draft(PHRASE)
        (self.org_dir.parent / "tracker.md").write_text(PHRASE, encoding="utf-8")
        (self.org_dir.parent / "story-usage.jsonl").write_text(PHRASE, encoding="utf-8")
        (self.org_dir.parent / "README.md").write_text(PHRASE, encoding="utf-8")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_mail_log_not_compared(self) -> None:
        draft = self.write_draft(PHRASE)
        (self.org_dir.parent / "mail-log.jsonl").write_text('{"subject": "' + PHRASE + '"}\n', encoding="utf-8")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_docx_artifact_is_scanned(self) -> None:
        draft = self.write_draft(PHRASE)
        write_docx(self.org_dir / "prior.docx", PHRASE)
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_docx_header_text_is_scanned(self) -> None:
        draft = self.write_draft(PHRASE)
        write_docx(self.org_dir / "prior.docx", "unrelated body text", header_text=PHRASE)
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_empty_docx_fails_closed(self) -> None:
        draft = self.write_draft()
        write_docx(self.org_dir / "empty.docx", "")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("no extractable text", r.stderr)
        self.assertNotIn("CLEAR", r.stdout)

    def test_corrupt_supported_artifact_fails_closed(self) -> None:
        draft = self.write_draft()
        (self.org_dir / "corrupt.docx").write_bytes(b"not a docx")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertNotIn("CLEAR", r.stdout)

    def test_profile_header_and_signoff_do_not_block(self) -> None:
        header = "Sam Rivers\n12 Example Road\nLondon SW7 2AZ\nsam.rivers@example.ac.uk\n"
        r = self.run_check(
            header + "Dear Hiring Manager,\nI enjoy designing bridges.\nKind regards,\nSam Rivers\n",
            header + "Dear Hiring Manager,\nI enjoy building robots.\nKind regards,\nSam Rivers\n",
            profile_text=FICTIONAL_PROFILE,
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("CLEAR", r.stdout)

    def test_profile_header_with_substantive_shared_run_blocks(self) -> None:
        header = "Sam Rivers\n12 Example Road\nLondon SW7 2AZ\n"
        phrase = "I designed a footbridge model that cut steel use by a third"
        r = self.run_check(header + phrase, header + "Earlier, " + phrase + ".", profile_text=FICTIONAL_PROFILE)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_substantive_identity_line_still_blocks(self) -> None:
        phrase = "Sam Rivers developed a robust model for bridge load analysis"
        r = self.run_check(phrase, "Earlier, " + phrase + " under pressure.", profile_text=FICTIONAL_PROFILE)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_multiple_roots_are_scanned(self) -> None:
        exemplars = self.repo / "style" / "exemplars"
        phrase = "I rewrote the bearing checks so they ran overnight"
        draft = self.write_draft(phrase)
        (exemplars / "2025-11-01__cover-letter__internship__x.md").write_text(
            "---\ntype: cover-letter\n---\n" + phrase, encoding="utf-8")
        r = self.run_paths(draft, exemplars, self.repo / "applications")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_default_roots_include_exemplars(self) -> None:
        phrase = "I rewrote the bearing checks so they ran overnight"
        (self.repo / "style" / "exemplars" / "old.md").write_text(phrase, encoding="utf-8")
        (self.repo / "style" / "exemplars" / ".gitkeep").write_text("", encoding="utf-8")
        draft = self.write_draft(phrase)
        r = run(self.impl, "check-reuse", str(draft), cwd=self.repo)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_ds_store_ignored(self) -> None:
        draft = self.write_draft()
        (self.org_dir / ".DS_Store").write_bytes(b"\x00\x00\x00\x01Bud1\x00\xff")
        (self.org_dir / "._prior.md").write_bytes(b"\x00\x05\x16\x07")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_curly_quotes_and_accents_normalise(self) -> None:
        accented = "my naïve first model of the plant was wrong"
        r = self.run_check(accented, "Earlier, " + accented + " again.")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        curly = self.run_check("I don’t think the first plant model was quite right",
                               "Back then I don't think the first plant model was quite right either.")
        self.assertEqual(curly.returncode, 1, curly.stdout + curly.stderr)

    # Each boilerplate rule has a test that fails when the rule is removed.

    def test_contact_labels_do_not_block(self) -> None:
        labels = ("Email: sam.rivers@example.ac.uk\nPhone: +44 20 7946 0958\nMobile: 07700 900123\n"
                  "Telephone: 020 7946 0000\nLinkedIn: linkedin.com/in/sam\nE-mail: other@example.com\n"
                  "Tel: 01234 567890\n")
        r = self.run_check(labels + "I enjoy designing bridges.\n", labels + "I enjoy building robots.\n")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_name_line_does_not_block(self) -> None:
        opener = "Sam Rivers\nDear Hiring Manager, I am writing\n"
        r = self.run_check(opener + "to join your graduate scheme.\n", opener + "about the summer placement.\n",
                           profile_text=FICTIONAL_PROFILE)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_postcode_line_does_not_block(self) -> None:
        header = "Flat 3, 40 Other Street, Leeds LS1 4AP\n"
        r = self.run_check(header + "I enjoy designing bridges.\n", header + "I enjoy building robots.\n")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_old_mac_line_endings_split_lines(self) -> None:
        phrase = "I enjoy designing bridges every single day at work"
        draft = self.write_draft(phrase + ".\n")
        (self.org_dir / "prior.md").write_bytes(("Flat 3, 40 Other Street, Leeds LS1 4AP\r" + phrase + ".\r").encode())
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    # Deliberate change: PDFs and other unsupported files are warned about, not blocking.

    def test_pdf_is_warned_not_blocking(self) -> None:
        draft = self.write_draft(PHRASE)
        write_pdf(self.org_dir / "prior.pdf", PHRASE)
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("WARN skipped:", r.stdout)
        self.assertIn("prior.pdf", r.stdout)

    def test_unsupported_file_warned(self) -> None:
        draft = self.write_draft()
        (self.org_dir / "screenshot.png").write_bytes(b"\x89PNG\r\n\x1a\n")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("WARN skipped:", r.stdout)
        self.assertIn("screenshot.png", r.stdout)

    def test_warning_does_not_hide_a_block(self) -> None:
        draft = self.write_draft(PHRASE)
        (self.org_dir / "prior.md").write_text("Earlier, " + PHRASE, encoding="utf-8")
        (self.org_dir / "screenshot.png").write_bytes(b"\x89PNG")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("screenshot.png", r.stdout)

    def test_unsupported_draft_type_exits_2(self) -> None:
        draft = self.repo / "draft.png"
        draft.write_bytes(b"\x89PNG")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)

    # Review focus: awkward names, Notepad files.

    def test_awkward_filenames_block(self) -> None:
        draft = self.write_draft(PHRASE)
        (self.org_dir / "Lettre – Société (v2).md").write_text("Earlier, " + PHRASE, encoding="utf-8")
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("Lettre – Société (v2).md", r.stdout)

    def test_crlf_bom_equivalent(self) -> None:
        draft = self.write_draft("Intro line\n" + PHRASE + "\n")
        (self.org_dir / "prior.md").write_bytes(("﻿Earlier,\r\n" + PHRASE + "\r\n").encode("utf-8"))
        r = self.run_paths(draft)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_crlf_bom_profile_still_strips_header(self) -> None:
        header = "Sam Rivers\n12 Example Road\nLondon SW7 2AZ\n"
        profile = self.repo / "profile" / "profile.md"
        profile.write_bytes(("﻿" + FICTIONAL_PROFILE).replace("\n", "\r\n").encode("utf-8"))
        draft = self.write_draft(header + "I enjoy designing bridges every single day.\n")
        (self.org_dir / "prior.md").write_text(header + "I enjoy building robots.\n", encoding="utf-8")
        r = self.run_paths(draft, profile=profile)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    # Same answers as the Python reference on 40 generated cases.

    def test_matches_reference(self) -> None:
        rng = random.Random(20261205)
        shared = [
            PHRASE,
            "we cut the plant's energy use by a fifth over two summers",
            "Leading the society’s outreach taught me to explain ideas — simply",
            "I designed a footbridge model that cut steel use by a third",
            "my naïve first model of the café queue was badly wrong",
        ]
        noise = [
            "Sam Rivers", "12 Example Road", "London SW7 2AZ", "sam.rivers@example.ac.uk",
            "Phone: +44 (0)20 7946 0958", "https://example.com/portfolio", "www.example.org/me",
            "Dear Hiring Manager,", "Kind regards,", "Yours sincerely,", "Best regards, Sam",
            "Dated 2025-10-01 in London.", "• Built dashboards in Python", "I enjoy designing bridges.",
            "The team “won” the regional final – narrowly.", "LinkedIn: linkedin.com/in/sam",
            "Apply by 30/11/2026 at 17:00.", "Ref: 00-1234-5678 9", "SAM RIVERS", "Rivers Sam",
        ]
        mismatches = []
        for case in range(40):
            def pick(k: int) -> list[str]:
                return [rng.choice(noise) for _ in range(k)]
            draft_lines = pick(rng.randint(1, 4))
            prior_lines = pick(rng.randint(1, 4))
            if rng.random() < 0.6:
                phrase = rng.choice(shared)
                draft_lines.insert(rng.randint(0, len(draft_lines)), phrase)
                variant = phrase.upper() if rng.random() < 0.3 else phrase.replace("’", "'")
                prior_lines.insert(rng.randint(0, len(prior_lines)), "Earlier, " + variant + ".")
            draft_text = "\n".join(draft_lines) + "\n"
            prior_text = "\n".join(prior_lines) + "\n"
            use_profile = rng.random() < 0.5
            case_dir = self.repo / f"case{case}"
            (case_dir / "applications").mkdir(parents=True)
            draft = case_dir / "draft.md"
            draft.write_text(draft_text, encoding="utf-8")
            (case_dir / "applications" / "prior.md").write_text(prior_text, encoding="utf-8")
            profile = case_dir / "profile.md"
            if use_profile:
                profile.write_text(FICTIONAL_PROFILE, encoding="utf-8")
            args = [str(draft), "--root", str(case_dir / "applications"), "--profile", str(profile)]
            ours = run(self.impl, "check-reuse", *args, cwd=self.repo)
            ref = subprocess.run([sys.executable, str(REFERENCE), *args], text=True, capture_output=True,
                                 check=False, encoding="utf-8")
            if ours.returncode != ref.returncode or grams(ours.stdout) != grams(ref.stdout):
                mismatches.append((case, ref.returncode, ours.returncode, grams(ref.stdout) ^ grams(ours.stdout),
                                   draft_text, prior_text, use_profile))
        self.assertEqual(mismatches, [])


for_each_impl(Reuse)
