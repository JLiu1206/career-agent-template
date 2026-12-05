# Tests (developers only)

Students never need anything here. These tests check the scripts in
`scripts/` and the repo's settings, skills and agents.

Every script exists twice, as `.sh` for Mac and Linux and as `.ps1` for
Windows PowerShell 5.1. One suite runs both versions through
`tests/harness.py`.

Run it with Python 3 from the repo root:

```
python3 -m unittest discover -s tests -v
```

That runs the `.sh` versions and skips the `.ps1` ones. To test the
PowerShell versions too, point `PWSH` at a PowerShell 7 executable:

```
PWSH=/path/to/pwsh python3 -m unittest discover -s tests -v
```

`tests/reference/check_reuse_reference.py` is the original Python reuse
checker. `test_reuse.test_matches_reference` compares both script versions
with it on 40 generated cases.
