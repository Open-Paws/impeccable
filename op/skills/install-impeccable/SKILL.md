---
name: install-impeccable
description: Install or update the Open Paws build of the impeccable design skill in a project, from a release tag of github.com/Open-Paws/impeccable. Use this whenever the user asks to install, add, set up, get, pull in, update or upgrade impeccable (or "the Open Paws design skill", "our design skill") in a project or repo, asks which impeccable version a project has or whether a newer one exists, or is about to run `npx impeccable install` or add impeccable from the plugin marketplace.
argument-hint: "[tag, e.g. op-v2; default latest] [project path; default this project]"
---

# Install impeccable from the Open Paws fork

Open Paws projects use a reviewed copy of the impeccable design skill, not the public one. The copy lives in `github.com/Open-Paws/impeccable` and differs from upstream in ways that matter for safety: telemetry is off, live mode cannot start an unsandboxed agent, the engine is downloaded from Open Paws' own release and checked against pinned checksums, and the Open Paws rules on how animals are shown and written about are built in.

Installing means copying that skill folder, at one release tag, into the project's `.claude/skills/impeccable` and committing it. Every version change is then a diff someone can review in a pull request.

For this reason, do not install impeccable with `npx impeccable install`, `npx impeccable update` or the plugin marketplace, even if the user's wording points that way. Those fetch the public build, which has none of the changes above, and the plugin route also installs hooks and updates itself. Say so in a sentence and use this skill.

## Steps

The work is done by `scripts/sync-impeccable.sh` in this skill's folder. Run it with its full path.

1. **Find the project.** Default to the root of the git repository the session is in (`git rev-parse --show-toplevel`). If the session is not in a git repository, or the user named a different project, confirm the folder before installing.

2. **Read what is installed.** If `<project>/.claude/skills/impeccable/.op-version` exists, it names the installed tag and commit. If the folder exists without that file, it came from somewhere else (most likely the public build); tell the user it will be replaced by the Open Paws build.

3. **Pick the version.** `scripts/sync-impeccable.sh --list` prints the release tags, newest first. Use the one the user named, otherwise the newest. If the newest is already installed, say so and stop. If the list is empty (exit 5), there is no release yet: say that and stop; do not install from a branch, because a branch moves and the copy would no longer be a known, reviewed version.

4. **Install.**

   ```bash
   <skill-dir>/scripts/sync-impeccable.sh <tag> <project>
   ```

   The script refuses in two cases, and each is the user's call:

   - **Exit 3, the tag's signature was not verified.** The tag is unsigned, or signed with a key this machine does not trust. Explain that the signature is what proves the tag was not moved to different code after review, then ask whether to install anyway. On yes, rerun with `--allow-unsigned`.
   - **Exit 4, the project's copy has uncommitted changes.** Show them (`git -C <project> status --short -- .claude/skills/impeccable`) and ask whether to discard them. On yes, rerun with `--force`. Local edits to the copy are usually a mistake, since the next update overwrites them, but they may be something the user meant to keep.

5. **Report.** Give the user:

   - the tag now installed and the one it replaced
   - what changed, from `git -C <project> status --short -- .claude/skills/impeccable` (for an update, also `git -C <project> diff --stat -- .claude/skills/impeccable`)
   - what is left for them: review and commit the folder, then restart Claude Code so the skill loads

   Leave the commit to the user unless they asked for it. On a first install, add that `/impeccable init` sets up the project's `PRODUCT.md`, and that the first command downloads the engine binary (about 25 MB) from the Open Paws release and verifies it.

## Questions about the installed version

To answer "which version do we have" or "is there an update", read `.op-version` and compare with `--list`. Nothing needs installing for that.

## Other repositories

`OP_IMPECCABLE_REPO` points the script at a different repository, such as a local clone when working offline. Use it only when the user asks.
