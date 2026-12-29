"""Check the clean distribution, including every enclosing synthetic source."""
from pathlib import Path
import hashlib
import re
import sys

root = Path.cwd()
for name in ("README.md", "GUIDE.md", "CHANGELOG.md", "FIXTURES.md", "LICENSE", "offline.txt"):
    if not Path(name).is_file():
        sys.exit("missing " + name)
    for link in re.findall(r"\]\(([^)]+)\)", Path(name).read_text()):
        path = (root / link).resolve()
        if not path.is_relative_to(root) or not path.is_file():
            sys.exit("broken link " + link)
records = re.findall(r"^([0-9a-f]{64})  (\S+)$", Path("FIXTURES.md").read_text(), re.M)
expected = {path: digest for digest, path in records}
if not expected or len(records) != len(expected):
    sys.exit("empty or duplicate FIXTURES.md entries")
actual = {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in Path(".").rglob("*")
          if p.is_file() and str(p) not in ("FIXTURES.md", ".gitignore") and not (str(p) == ".github/workflows/ci.yml" and Path(".git").exists())
          and p.parts[0] not in {".git", ".stack-work", "dist", "dist-newstyle"}}
if actual != expected:
    sys.exit("changed, missing or unlisted " + str(sorted(
        p for p in actual.keys() | expected.keys() if actual.get(p) != expected.get(p))))
print("PASS guide links and source ledger")
