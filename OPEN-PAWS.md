# Open Paws fork of impeccable

This is Open Paws' reviewed copy of [pbakaus/impeccable](https://github.com/pbakaus/impeccable), a design skill for coding agents. Projects do not install impeccable from npm or the plugin marketplace. They copy the skill folder from a release tag of this repository and commit it, so every project runs a version someone here has read.

## Branches and tags

| Ref | What it is |
|---|---|
| `upstream` | An untouched mirror of upstream `main`. Never commit to it. |
| `op` | The reviewed upstream code plus the Open Paws changes below. |
| `op-v1`, `op-v2`, ... | Release tags on `op`. The only thing projects consume. |

## What Open Paws changed

Everything is confined to `.claude/skills/impeccable/` (the folder projects copy) and `op/`.

| Change | Where | Why |
|---|---|---|
| Telemetry off by default | both launchers set `IMPECCABLE_NO_TELEMETRY=1` | No usage data leaves the machine. |
| Update check off by default | both launchers set `IMPECCABLE_NO_UPDATE_CHECK=1` | The copy is pinned on purpose; one fewer network call. |
| Live mode's Apply cannot start an agent | both launchers set `IMPECCABLE_LIVE_COPY_AGENT=off` | Upstream's default starts `codex` or `claude` with approvals and sandboxing bypassed, with page content in the prompt. That is a prompt-injection path to credentials. |
| Engine downloaded from this fork | both launchers default `IMPECCABLE_DOWNLOAD_BASE` to this repository's releases | The binaries are copied here once and pinned by checksum, so a download does not depend on upstream's release staying available or unchanged. |
| Only checksum-verified engines run | both launchers skip the sibling binary, `~/.impeccable/bin/impeccable` and `impeccable` on PATH | Upstream runs those after a version handshake only. Here the engine is always the release whose SHA-256 is in `scripts/engine-checksums.txt` at the tag. |
| Open Paws house rules | a bullet in `SKILL.md`, and `reference/open-paws.md` | Animals are never framed as products or food; evidence of suffering is never decoration; content stays accessible to advocates. |
| Local engine state ignored | `.claude/skills/impeccable/.gitignore` | Keeps files the engine writes out of project commits. |

Each default applies only when the variable is unset, so a developer can still override one on purpose. `OP_IMPECCABLE_VERIFIED_ENGINE_ONLY=0` restores upstream's engine lookup order.

The edits are made to the generated copy in `.claude/skills/impeccable/`, not to upstream's source in `skill/`. Rebuilding from source would mean running upstream's build tooling; editing the copy projects receive keeps the change small enough to read in one diff.

## What is not changed, and still worth knowing

- **The engine is a downloaded binary, built by upstream.** On first use the launcher fetches `impeccable-<os>-<arch>` for the pinned engine version from this repository's `engine-v<version>` release into `~/.impeccable/bin/<version>/`, and refuses it unless its SHA-256 matches `scripts/engine-checksums.txt`. The binaries in that release are unchanged copies of upstream's, put there by `op/mirror-engine-release.sh`. The checksum proves a binary is the one upstream published. It does not prove it was built from the source in this repository.
- **Design directions still come from impeccable.style.** New-surface work asks `api.impeccable.style` for a "roll" of visual directions, and the response enters the agent's context. With telemetry off the request still happens, marked so the server records nothing. To block it, set `IMPECCABLE_API_URL=http://127.0.0.1:9/api` in the project's environment; the skill then falls back to a reduced local seed.
- **No hook and no subagents are installed.** The sync script copies the skill only. `/impeccable hooks on` would add a hook that runs on every edit; leave it off unless the team decides otherwise.
- **`IMPECCABLE_BIN` is honoured.** Whoever controls a developer's environment can point the launcher at any binary. That is upstream behaviour and is kept for offline setups.

## Installing into a project

The easiest way is the `install-impeccable` skill in `op/skills/`. Copy that folder into `~/.claude/skills/` once, restart Claude Code, and then ask Claude to "install impeccable in this project" (or type `/install-impeccable`). It picks the newest release, runs the script below and reports what changed.

The script can also be run directly:

```bash
op/skills/install-impeccable/scripts/sync-impeccable.sh latest /path/to/project
```

Pass a tag such as `op-v1` in place of `latest` to install a specific release. The script clones only the skill folder at that tag, verifies the tag's signature, replaces the project's `.claude/skills/impeccable`, and writes `.op-version` with the tag and commit. Review the diff and commit it in the project, then restart Claude Code and run `/impeccable init`.

It stops if the tag is not signed by a key the machine trusts (`--allow-unsigned` to install anyway) or if the project's copy has uncommitted changes (`--force` to replace it).

When writing a project's `PRODUCT.md` during `/impeccable init`, add any project-specific rules there. The Open Paws house rules apply without being repeated.

## Taking an upstream update

1. Fetch upstream and move the mirror branch:

   ```bash
   git fetch upstream
   git branch -f upstream upstream/main
   ```

2. Read what changed in the skill since the last release:

   ```bash
   git diff op-v1 upstream -- .claude/skills/impeccable
   ```

   Look for new network endpoints, new environment variables, changes to either launcher, a bumped `scripts/VERSION` (a new engine binary) and new commands that run things. If the engine version changed, read the matching diff under `crates/` for the same.

3. Merge into `op`:

   ```bash
   git switch op
   git merge upstream
   ```

   If `SKILL.md` or a launcher conflicts, take upstream's version of that file and re-apply the Open Paws edits:

   ```bash
   git checkout upstream -- .claude/skills/impeccable/SKILL.md
   python3 op/apply-op-patches.py
   ```

   The script fails loudly when upstream moved a line it anchors on. Read the new code and update the anchor.

4. If `scripts/VERSION` changed, copy the new engine binaries into a release on this fork. The script checks each one against `engine-checksums.txt` first:

   ```bash
   op/mirror-engine-release.sh
   ```

5. Tag and push:

   ```bash
   git tag -s op-v2 -m "impeccable skill <version>, reviewed <date>"
   git push origin op upstream op-v2
   ```

6. Roll it out project by project with the sync script, one pull request each.

## Licence

Upstream is Apache-2.0. `LICENSE` and `NOTICE.md` are kept unchanged, the sync script copies both into each project's skill folder, and every modified file carries a notice that Open Paws changed it.
