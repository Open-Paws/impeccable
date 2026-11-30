#!/usr/bin/env python3
"""Re-apply the Open Paws edits to the three upstream-owned skill files.

usage: python3 op/apply-op-patches.py [skill-dir]

Use it when an upstream merge conflicts in SKILL.md or a launcher: take
upstream's version of the file, then run this. A file that already carries the
Open Paws edits is left alone. Each edit checks that its anchor appears exactly
once, so a changed upstream file fails loudly instead of being patched in the
wrong place; when that happens, read the new upstream code and update the
anchor here.
"""
import sys
from pathlib import Path

skill = Path(sys.argv[1] if len(sys.argv) > 1 else ".claude/skills/impeccable")
MARK = "Open Paws"


def read(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def replace_once(text, old, new, label):
    count = text.count(old)
    if count != 1:
        sys.exit(f"{label}: expected the anchor once, found it {count} times")
    return text.replace(old, new)


def crlf(block):
    return block.replace("\n", "\r\n")


UPSTREAM_RELEASES = "github.com/pbakaus/impeccable/releases"
FORK_RELEASES = "github.com/Open-Paws/impeccable/releases"


def use_fork_releases(text, label):
    """Point the download default and the manual-download hint at the fork."""
    if text.count(UPSTREAM_RELEASES) != 2:
        sys.exit(f"{label}: expected 2 upstream release URLs, found {text.count(UPSTREAM_RELEASES)}")
    return text.replace(UPSTREAM_RELEASES, FORK_RELEASES)


def patch_sh(sh):
    block = """set -eu

# --- Open Paws fork: this file is modified from pbakaus/impeccable ----------
# Defaults for every engine run. Each applies only when the variable is unset,
# so a value set on purpose in the environment (even an empty one) still wins.
#   IMPECCABLE_NO_TELEMETRY=1       no usage telemetry
#   IMPECCABLE_NO_UPDATE_CHECK=1    no version lookup: this copy is pinned
#   IMPECCABLE_LIVE_COPY_AGENT=off  live mode's Apply never starts codex or
#                                   claude with approvals and sandbox bypassed
IMPECCABLE_NO_TELEMETRY=${IMPECCABLE_NO_TELEMETRY-1}
IMPECCABLE_NO_UPDATE_CHECK=${IMPECCABLE_NO_UPDATE_CHECK-1}
IMPECCABLE_LIVE_COPY_AGENT=${IMPECCABLE_LIVE_COPY_AGENT-off}
# The engine is fetched from Open Paws' own release of the same binaries that
# engine-checksums.txt pins, so a download never depends on upstream's release.
IMPECCABLE_DOWNLOAD_BASE=${IMPECCABLE_DOWNLOAD_BASE:-https://github.com/Open-Paws/impeccable/releases/download}
export IMPECCABLE_NO_TELEMETRY IMPECCABLE_NO_UPDATE_CHECK IMPECCABLE_LIVE_COPY_AGENT IMPECCABLE_DOWNLOAD_BASE
# Only engines verified against engine-checksums.txt run: the sibling binary,
# the unversioned ~/.impeccable/bin/impeccable and an `impeccable` on PATH are
# skipped, because none of them is hashed. OP_IMPECCABLE_VERIFIED_ENGINE_ONLY=0
# restores upstream's lookup order. IMPECCABLE_BIN is still honoured.
case "${OP_IMPECCABLE_VERIFIED_ENGINE_ONLY-1}" in
  0) op_verified_only="" ;;
  *) op_verified_only=1 ;;
esac
# --- end Open Paws fork block ------------------------------------------------
"""
    sh = replace_once(sh, "set -eu\n", block, "sh: set -eu")
    for label, anchor in [
        ("sh: sibling", 'if [ -f "$bin" ] && { [ -x "$bin" ] || chmod +x "$bin" 2>/dev/null; }; then\n'),
        ("sh: home", 'if [ -z "$probing" ] && [ -x "$home_bin" ] && probe_ok "$home_bin"; then\n'),
        ("sh: path", 'if [ -z "$probing" ] && command -v impeccable >/dev/null 2>&1 && probe_ok impeccable; then\n'),
    ]:
        sh = replace_once(sh, anchor, 'if [ -z "$op_verified_only" ] && ' + anchor[len("if "):], label)
    return use_fork_releases(sh, "sh")


def patch_cmd(cmd):
    if "\r\n" not in cmd:
        sys.exit("cmd: expected CRLF line endings")
    block = crlf("""if not defined IMPECCABLE_SELF set "IMPECCABLE_SELF=%~f0"
rem --- Open Paws fork: this file is modified from pbakaus/impeccable ---
rem Defaults for every engine run, applied only when the variable is unset:
rem no telemetry, no version lookup (this copy is pinned), and live mode's
rem Apply never starts codex or claude with approvals and sandbox bypassed.
if not defined IMPECCABLE_NO_TELEMETRY set "IMPECCABLE_NO_TELEMETRY=1"
if not defined IMPECCABLE_NO_UPDATE_CHECK set "IMPECCABLE_NO_UPDATE_CHECK=1"
if not defined IMPECCABLE_LIVE_COPY_AGENT set "IMPECCABLE_LIVE_COPY_AGENT=off"
rem The engine is fetched from Open Paws' own release of the same binaries
rem that engine-checksums.txt pins, never from upstream's release.
if not defined IMPECCABLE_DOWNLOAD_BASE set "IMPECCABLE_DOWNLOAD_BASE=https://github.com/Open-Paws/impeccable/releases/download"
rem Only engines verified against engine-checksums.txt run: the sibling
rem binary, the unversioned user binary and an impeccable on PATH are skipped
rem unless OP_IMPECCABLE_VERIFIED_ENGINE_ONLY=0. IMPECCABLE_BIN is still honoured.
if not defined OP_IMPECCABLE_VERIFIED_ENGINE_ONLY set "OP_IMPECCABLE_VERIFIED_ENGINE_ONLY=1"
rem --- end Open Paws fork block ---
""")
    cmd = replace_once(cmd, crlf('if not defined IMPECCABLE_SELF set "IMPECCABLE_SELF=%~f0"\n'), block, "cmd: defaults")
    guard = 'if not "%OP_IMPECCABLE_VERIFIED_ENGINE_ONLY%"=="0" goto {label}\n'
    for label, anchor, target in [
        ("cmd: sibling", 'if not exist "%bin%" goto no_sibling\n', "no_sibling"),
        ("cmd: home", 'if not exist "%home_bin%" goto no_home_bin\n', "no_home_bin"),
        ("cmd: path", ':no_cache\n\nif defined IMPECCABLE_LAUNCHER_PROBE goto download\n', "download"),
    ]:
        cmd = replace_once(cmd, crlf(anchor), crlf(anchor + guard.format(label=target)), label)
    cmd = use_fork_releases(cmd, "cmd")
    if cmd.count("\n") != cmd.count("\r\n"):
        sys.exit("cmd: a bare LF slipped in")
    return cmd


def patch_skill_md(md):
    anchor = "- **Visual authority is evidence, not a filename.**"
    bullet = (
        "- **Open Paws house rules hold in every project.** This copy of the skill is maintained by Open Paws "
        "for animal advocacy work. Animals are individuals: never frame them as products, food, materials or "
        "entertainment in imagery, copy, icons or placeholder content. Read "
        "[reference/open-paws.md](reference/open-paws.md) before choosing imagery or writing copy. PRODUCT.md "
        "can add to these rules but not relax them; when a brief conflicts with them, say so and ask before "
        "building.\n"
    )
    md = replace_once(md, anchor, bullet + anchor, "SKILL.md: bullet")
    if not md.endswith("\n"):
        md += "\n"
    return md + (
        "\n<!-- Modified by Open Paws from pbakaus/impeccable (Apache-2.0): the Open Paws house rules bullet "
        "above and reference/open-paws.md are additions. See OPEN-PAWS.md in the Open Paws fork. -->\n"
    )


for rel, patch in [
    ("scripts/impeccable", patch_sh),
    ("scripts/impeccable.cmd", patch_cmd),
    ("SKILL.md", patch_skill_md),
]:
    path = skill / rel
    text = read(path)
    if MARK in text:
        print(f"already patched: {rel}")
        continue
    write(path, patch(text))
    print(f"patched: {rel}")
