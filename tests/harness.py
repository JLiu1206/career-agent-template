"""Developer-only test harness: runs each script's bash and PowerShell versions.

Students never run this. Run the suite with:

    python3 -m unittest discover -s tests -v
    PWSH=/path/to/pwsh python3 -m unittest discover -s tests -v   # also test the .ps1 versions
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PWSH = os.environ.get("PWSH", "")
IMPLS: list[str] = ["sh"] + (["ps"] if PWSH and shutil.which(PWSH) else [])


def run(impl: str, script: str, *args: str, cwd: Path, env: dict | None = None) -> subprocess.CompletedProcess[str]:
    """Run scripts/<script>.sh (impl 'sh') or scripts/<script>.ps1 (impl 'ps') from the repo that holds cwd's scripts."""
    repo_scripts = _scripts_dir_for(cwd)
    if impl == "sh":
        command = ["bash", str(repo_scripts / f"{script}.sh"), *args]
    elif impl == "ps":
        command = [PWSH, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(repo_scripts / f"{script}.ps1"), *args]
    else:
        raise ValueError(f"unknown impl {impl!r}")
    return subprocess.run(command, cwd=str(cwd), text=True, capture_output=True, check=False, env=env,
                          encoding="utf-8", errors="replace", timeout=120)


def _scripts_dir_for(cwd: Path) -> Path:
    """The scripts/ folder of the temporary repo containing cwd, else the real repo's."""
    for folder in [Path(cwd), *Path(cwd).parents]:
        if (folder / "scripts").is_dir() and (folder / "CLAUDE.md").is_file():
            return folder / "scripts"
    # cwd is outside any repo copy (for example the parent of one): use the repo copy just below it, if unique.
    below = [p for p in Path(cwd).glob("*/scripts") if (p.parent / "CLAUDE.md").is_file()]
    if len(below) == 1:
        return below[0]
    return ROOT / "scripts"


def make_repo(case: unittest.TestCase | None = None) -> Path:
    """A temporary copy of the repo's scripts/, CLAUDE.md and examples/, under a folder whose name has a space."""
    temporary = tempfile.mkdtemp()
    if case is not None:
        case.addCleanup(shutil.rmtree, temporary, True)
    repo = Path(temporary) / "with space" / "repo"
    repo.mkdir(parents=True)
    shutil.copytree(ROOT / "scripts", repo / "scripts", ignore=shutil.ignore_patterns("__pycache__", "*.py"))
    shutil.copy2(ROOT / "CLAUDE.md", repo / "CLAUDE.md")
    if (ROOT / "examples").is_dir():
        shutil.copytree(ROOT / "examples", repo / "examples")
    for name in ("applications", "style/exemplars", "profile", "inbox"):
        (repo / name).mkdir(parents=True, exist_ok=True)
    return repo


def for_each_impl(base: type) -> None:
    """Define <Base>Sh and <Base>Ps TestCase classes in the caller's module; Ps is skipped without PWSH."""
    caller = sys._getframe(1).f_globals
    for impl, suffix in (("sh", "Sh"), ("ps", "Ps")):
        attrs = {"impl": impl, "__module__": caller["__name__"]}
        cls = type(f"{base.__name__}{suffix}", (base, unittest.TestCase), attrs)
        if impl not in IMPLS:
            cls = unittest.skip("PWSH not set: PowerShell versions not tested")(cls)
        caller[cls.__name__] = cls


def write_docx(path: Path, text: str, *, header_text: str | None = None, core_xml: str | None = None) -> None:
    ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
    document = (
        f'<?xml version="1.0" encoding="UTF-8"?><w:document {ns}>'
        f"<w:body><w:p><w:r><w:t>{text}</w:t></w:r></w:p></w:body></w:document>"
    )
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr("word/document.xml", document)
        if header_text is not None:
            archive.writestr(
                "word/header1.xml",
                f'<?xml version="1.0" encoding="UTF-8"?><w:hdr {ns}><w:p><w:r><w:t>{header_text}</w:t></w:r></w:p></w:hdr>',
            )
        if core_xml is not None:
            archive.writestr("docProps/core.xml", core_xml)


def write_pdf(path: Path, text: str, *, info: str | None = None) -> None:
    """Write the smallest valid text PDF; `info` is an optional Info dictionary body, e.g. "/CreationDate (D:2025...)"."""
    stream = f"BT\n/F1 12 Tf\n72 720 Td\n({text}) Tj\nET\n".encode("latin-1")
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        b"<< /Length " + str(len(stream)).encode("ascii") + b" >>\nstream\n" + stream + b"endstream",
    ]
    if info is not None:
        objects.append(b"<< " + info.encode("latin-1") + b" >>")
    content = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for number, obj in enumerate(objects, start=1):
        offsets.append(len(content))
        content.extend(f"{number} 0 obj\n".encode("ascii"))
        content.extend(obj)
        content.extend(b"\nendobj\n")
    xref = len(content)
    content.extend(f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode("ascii"))
    content.extend(b"".join(f"{offset:010d} 00000 n \n".encode("ascii") for offset in offsets[1:]))
    trailer_info = f" /Info {len(objects)} 0 R" if info is not None else ""
    content.extend(f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R{trailer_info} >>\nstartxref\n{xref}\n%%EOF\n".encode("ascii"))
    path.write_bytes(content)
