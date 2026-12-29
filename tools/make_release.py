"""Build the release zip (the form you hand to other server owners).
配布用の zip を作る(他のサーバー管理者に渡す形)。

Usage / 使い方: python -I -X utf8 tools/make_release.py
- Output / 出力: work/kakuge-<version>.zip (the folder inside is kakuge/). <version> comes from fxmanifest.lua.
- Included / 入れるもの: fxmanifest.lua, config.lua, client/, server/, shared/, web/, stream/, README*.md, LICENSE, CHANGELOG.md
- Not included / 入れないもの: tools/, dev/ (debug), work/, .git
- It stops when / 中止する場合: a file listed in fxmanifest.lua is missing / CHANGELOG has no section for this version / the version in README differs /
  a file in stream/ is missing or empty / the dev files are still loaded / a personal-looking string is found.
"""
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NAME = "kakuge"
manifest = (ROOT / "fxmanifest.lua").read_text(encoding="utf-8")
version = re.search(r"^version\s+'([^']+)'", manifest, re.M).group(1)

TOP_FILES = ["fxmanifest.lua", "config.lua", "README.md", "README.ja.md", "LICENSE", "CHANGELOG.md"]
DIRS = ["client", "server", "shared", "web", "stream"]

include = [f for f in TOP_FILES if (ROOT / f).is_file()]
for d in DIRS:
    include += [str(p.relative_to(ROOT)).replace("\\", "/") for p in sorted((ROOT / d).rglob("*")) if p.is_file()]

problems = []

# files listed in fxmanifest.lua
body = re.sub(r"--[^\n]*", "", manifest)
listed = [s for s in re.findall(r"'([^']+)'", body) if "/" in s or s.endswith((".lua", ".html"))]
for s in listed:
    if s.startswith(("@", "/")) or "://" in s or " " in s:
        continue
    if s not in include:
        problems.append(f"listed in fxmanifest.lua but not in the release: {s}")

# the built animations: the name in shared/clips.lua and the file must match
name = re.search(r"ClipDict = '([^']+)'", (ROOT / "shared/clips.lua").read_text(encoding="utf-8")).group(1)
clips = [p.name for p in (ROOT / "stream").iterdir()]
if clips != [f"{name}.ycd"]:
    problems.append(f"stream/ must hold only {name}.ycd: {clips}")

if any(s.startswith("dev/") for s in listed):
    problems.append("dev files are still loaded in fxmanifest.lua")

# CHANGELOG / README versions
changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8") if (ROOT / "CHANGELOG.md").is_file() else ""
if f"## [{version}]" not in changelog:
    problems.append(f'CHANGELOG.md has no "## [{version}]" section')
for readme in ("README.md", "README.ja.md"):
    m = re.search(r"\(v(\d+\.\d+\.\d+)\)", (ROOT / readme).read_text(encoding="utf-8"))
    if m and m.group(1) != version:
        problems.append(f"{readme}: version v{m.group(1)} differs from fxmanifest.lua ({version})")

# personal-looking strings (e-mail addresses, user folders, passwords, keys)
pat = re.compile(r"[\w.+-]+@[\w-]+\.[\w.]+|[A-Za-z]:[\\/]+Users|password\s*=\s*['\"][^'\"]{3,}|cfx[k]_|license_?key", re.I)
for rel in include:
    if rel.endswith(".ycd"):
        continue
    for m in pat.finditer((ROOT / rel).read_text(encoding="utf-8", errors="ignore")):
        problems.append(f"personal-looking string in {rel}: {m.group(0)[:30]}")

if problems:
    sys.exit("Stopped:\n  " + "\n  ".join(problems))

out_dir = ROOT / "work"
out_dir.mkdir(exist_ok=True)
out = out_dir / f"{NAME}-{version}.zip"
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for rel in include:
        z.write(ROOT / rel, f"{NAME}/{rel}")

total = sum((ROOT / r).stat().st_size for r in include)
print(f"written: {out}  {out.stat().st_size / 1e3:.0f} KB ({total / 1e3:.0f} KB unpacked, {len(include)} files)")
