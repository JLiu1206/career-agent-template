"""extract-docs: text and dates from the documents in inbox/."""

from __future__ import annotations

import csv
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from harness import for_each_impl, make_repo, run, write_docx, write_pdf  # noqa: E402

CORE = (
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
    'xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
    '<dcterms:created xsi:type="dcterms:W3CDTF">2025-10-01T10:00:00Z</dcterms:created>'
    '<dcterms:modified xsi:type="dcterms:W3CDTF">2025-10-03T09:30:00Z</dcterms:modified>'
    "</cp:coreProperties>"
)
COLUMNS = ["file", "text_file", "sha256", "size_bytes", "created", "modified", "date_source", "words", "status"]


class Extract:
    impl = "sh"

    def setUp(self) -> None:
        self.repo = make_repo(self)
        self.inbox = self.repo / "inbox"
        self.out = self.repo / ".setup"

    def extract(self):
        r = run(self.impl, "extract-docs", "inbox", "--out", ".setup", cwd=self.repo)
        manifest = self.out / "manifest.tsv"
        entries = {}
        if manifest.exists():
            with manifest.open(encoding="utf-8", newline="") as handle:
                reader = csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)
                self.assertEqual(reader.fieldnames, COLUMNS)
                entries = {row["file"]: row for row in reader}
        return r, entries

    def test_docx_core_dates_extracted(self) -> None:
        write_docx(self.inbox / "letter.docx", "I want to build better bridges", core_xml=CORE)
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        entry = entries["letter.docx"]
        self.assertEqual(entry["status"], "ok")
        self.assertEqual(entry["date_source"], "docx-core")
        self.assertEqual(entry["created"], "2025-10-01T10:00:00Z")
        self.assertEqual(entry["modified"], "2025-10-03T09:30:00Z")
        self.assertEqual(entry["words"], "6")
        self.assertEqual(len(entry["sha256"]), 64)
        self.assertIn("better bridges", (self.out / entry["text_file"]).read_text(encoding="utf-8"))

    def test_txt_and_md_read(self) -> None:
        (self.inbox / "notes.md").write_text("Why I chose engineering, in five words.", encoding="utf-8")
        (self.inbox / "README.md").write_text("Drop your CV here.", encoding="utf-8")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(entries["notes.md"]["status"], "ok")
        self.assertEqual(entries["notes.md"]["date_source"], "file-mtime")
        self.assertRegex(entries["notes.md"]["created"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
        self.assertNotIn("README.md", entries)

    def test_pdf_needs_read_tool(self) -> None:
        write_pdf(self.inbox / "cv.pdf", "Sam Rivers curriculum vitae")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(entries["cv.pdf"]["status"], "needs-read-tool")
        self.assertEqual(entries["cv.pdf"]["text_file"], "")

    def test_pdf_creation_date(self) -> None:
        write_pdf(self.inbox / "cv.pdf", "Sam Rivers curriculum vitae", info="/CreationDate (D:20250301120000Z)")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(entries["cv.pdf"]["date_source"], "pdf-info")
        self.assertTrue(entries["cv.pdf"]["created"].startswith("2025-03-01"), entries["cv.pdf"])

    def test_unsupported_file_listed(self) -> None:
        (self.inbox / "photo.jpg").write_bytes(b"\xff\xd8\xff")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(entries["photo.jpg"]["status"], "unsupported")

    def test_pages_file_hint(self) -> None:
        (self.inbox / "Old letter.pages").write_bytes(b"PK\x03\x04")
        r, entries = self.extract()
        self.assertEqual(entries["Old letter.pages"]["status"], "unsupported")
        self.assertIn("export it as .docx or .pdf", r.stdout)

    def test_empty_inbox_exits_2(self) -> None:
        (self.inbox / "README.md").write_text("Drop your CV here.", encoding="utf-8")
        (self.inbox / ".DS_Store").write_bytes(b"\x00")
        (self.inbox / "~$letter.docx").write_bytes(b"lock")
        r, _ = self.extract()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("inbox", r.stderr)

    def test_awkward_filenames(self) -> None:
        names = ["Sam's CV (final).docx", "Lettre – Société.docx", "A & B answer.md"]
        write_docx(self.inbox / names[0], "Sam Rivers studies civil engineering")
        write_docx(self.inbox / names[1], "Je veux construire des ponts")
        (self.inbox / names[2]).write_text("Why this firm, briefly.", encoding="utf-8")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for name in names:
            self.assertEqual(entries[name]["status"], "ok", entries.get(name))
            self.assertTrue((self.out / entries[name]["text_file"]).is_file())

    def test_text_name_clash(self) -> None:
        write_docx(self.inbox / "cv.docx", "docx version of the cv")
        (self.inbox / "cv.txt").write_text("text version of the cv", encoding="utf-8")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotEqual(entries["cv.docx"]["text_file"], entries["cv.txt"]["text_file"])

    def test_text_name_clash_ignores_case(self) -> None:
        # Mac and Windows disks ignore case, so CV.txt and cv.txt would be one file.
        write_docx(self.inbox / "CV.docx", "docx version of the cv")
        (self.inbox / "cv.txt").write_text("text version of the cv", encoding="utf-8")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        first, second = entries["CV.docx"]["text_file"], entries["cv.txt"]["text_file"]
        self.assertNotEqual(first.lower(), second.lower())
        self.assertIn("docx version", (self.out / first).read_text(encoding="utf-8"))
        self.assertIn("text version", (self.out / second).read_text(encoding="utf-8"))

    def test_unreadable_files_are_listed_not_fatal(self) -> None:
        if hasattr(os, "geteuid") and os.geteuid() == 0:
            self.skipTest("root can read every file")
        write_docx(self.inbox / "cv.docx", "Sam Rivers studies civil engineering")
        locked = [self.inbox / "locked.docx", self.inbox / "locked notes.md"]
        write_docx(locked[0], "cannot open me")
        locked[1].write_text("cannot open me either", encoding="utf-8")
        for path in locked:
            path.chmod(0)
            self.addCleanup(path.chmod, 0o644)
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for path in locked:
            self.assertEqual(entries[path.name]["status"], "unreadable", entries.get(path.name))
            self.assertEqual(entries[path.name]["text_file"], "")
        self.assertEqual(entries["cv.docx"]["status"], "ok")
        self.assertIn("close it", r.stdout)

    def test_out_without_a_value_is_a_usage_error(self) -> None:
        (self.inbox / "notes.md").write_text("Why I chose engineering.", encoding="utf-8")
        r = run(self.impl, "extract-docs", "inbox", "--out", cwd=self.repo)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("usage", r.stderr)

    def test_corrupt_docx_needs_read_tool(self) -> None:
        (self.inbox / "broken.docx").write_bytes(b"not a zip")
        r, entries = self.extract()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(entries["broken.docx"]["status"], "needs-read-tool")

    def test_docx_entities_runs_and_tabs(self) -> None:
        import zipfile
        ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
        body = ('<w:p><w:r><w:t>R&amp;D at Hal</w:t></w:r><w:r><w:t xml:space="preserve">den </w:t></w:r>'
                '<w:r><w:tab/><w:t>caf&#233; &#x2013; &lt;bridges&gt;</w:t></w:r></w:p>'
                '<w:p><w:r><w:delText>deleted words</w:delText><w:t>Second paragraph</w:t></w:r></w:p>')
        with zipfile.ZipFile(self.inbox / "runs.docx", "w") as archive:
            archive.writestr("word/document.xml", f'<?xml version="1.0"?><w:document {ns}><w:body>{body}</w:body></w:document>')
        r, entries = self.extract()
        text = (self.out / entries["runs.docx"]["text_file"]).read_text(encoding="utf-8")
        self.assertIn("R&D at Halden  café – <bridges>", text)
        self.assertIn("\nSecond paragraph", text)
        self.assertNotIn("deleted words", text)


for_each_impl(Extract)
