---
name: release-stocks
description: >-
  Test a candidate commit live in Omarchy shell and release a new version of
  virasak.stocks (US Stocks) through the develop -> main pipeline. Use when
  asked to install a branch/commit to test, bump manifest.json version, open or
  merge a release PR from develop to main, tag vX.Y.Z, publish a GitHub Release,
  or update the installed plugin back to main.
---

# release-stocks

Project-local release and live-testing runbook for `virasak.stocks` ("US Stocks"), an Omarchy `bar-widget` plugin.

## Branching Model

- `main` is the **release branch** and remains GitHub's default branch. `omarchy plugin add` clones the default branch and `omarchy plugin update` runs `git fetch --quiet origin HEAD && git merge --ff-only FETCH_HEAD`, so keeping `main` strictly for released commits ensures standard users only ever receive releases. `main` is protected by a GitHub Repository Ruleset requiring a merge-commit PR from `develop` passing the `require-develop-source` check (no deletions, no force-pushes, no direct pushes). Never merge unverified feature PRs directly into `main` and never rewrite or force-push `main`.
- `develop` is the **integration branch**. Target all feature, bugfix, refactor, and chore PRs at `develop`.
- `~/.config/omarchy/plugins/virasak.stocks` is the **live installed checkout** tracking `main`, while development often happens in linked git worktrees. Because Git forbids checking out the same branch in two worktrees simultaneously, use detached HEAD when testing `develop` or a feature commit live.

## Pre-Release Live Testing

1. Confirm `~/.config/omarchy/plugins/virasak.stocks` has a clean working tree:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks status --short --untracked-files=all
   ```

2. Check out `origin/develop` or a candidate feature commit `<sha>` as a detached HEAD so `main` and any worktree branch remain untouched:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks fetch origin develop
   git -C ~/.config/omarchy/plugins/virasak.stocks checkout --detach origin/develop
   ```

   Replace `origin/develop` with `<sha>` when testing a specific commit.

3. Validate and reload the running Omarchy shell plugin:

   ```bash
   omarchy plugin validate ~/.config/omarchy/plugins/virasak.stocks && \
     omarchy-shell shell reloadPlugins
   ```

4. Verify the plugin stays enabled and inspect recent shell logs for errors (filtering out normal hot-reload spam):

   ```bash
   omarchy plugin list | grep virasak.stocks
   journalctl --user --since "30 seconds ago" --no-pager \
     | grep -iE 'virasak\.stocks|quickshell|omarchy-shell' \
     | grep -v 'Local plugin changed: virasak.stocks' || true
   ```

5. Switch back to `main` when finished testing (or let the release procedure below advance `main`):

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks checkout main && \
     omarchy-shell shell reloadPlugins
   ```

Never modify `~/.local/state/omarchy/settings/stocks.json` during testing.

## Release Procedure (`develop` -> `main`, `vX.Y.Z`)

1. **Inspect current version, tags, releases, open PRs, and unreleased commits**:

   ```bash
   git fetch origin main develop
   grep '"version"' manifest.json
   git tag -l --sort=-v:refname
   gh release list
   gh pr list --state open
   git log --oneline origin/main..origin/develop
   ```

   `manifest.json` (`"version"`) is the only version field in the repository (Omarchy treats it as metadata and strictly validates `schemaVersion == 1`). Confirm the target semver (`MAJOR.MINOR.PATCH`) if the user has not specified.

2. **Bump `manifest.json` on `develop` and run checks**:
   - Update `"version": "X.Y.Z"` in `manifest.json` on `develop` (or on a `release/vX.Y.Z` branch merged into `develop`).
   - Run the full check suite and confirm exit 0:

     ```bash
     ./scripts/check.sh
     ```

   - If runtime behavior changed and has not already been verified, also run the relevant isolated scenarios via [verify-stocks](../verify-stocks/SKILL.md) (`.agents/skills/verify-stocks/scripts/verify-stocks.sh drive <scenario>`) and perform a detached-HEAD live check above.
   - Commit and push the bump to `origin/develop`:

     ```bash
     git add manifest.json
     git commit -m "Bump version to X.Y.Z"
     git push origin develop
     ```

3. **Open and merge the release PR (`develop` -> `main`)**:

   ```bash
   gh pr create --base main --head develop --title "Release vX.Y.Z" --body-file - <<'EOF'
   ## Release vX.Y.Z

   - **<Summary> (#<pr>)**: <Concise change description>.

   ## Verification

   - `./scripts/check.sh` exited 0.
   EOF
   gh pr checks <num> --watch
   gh pr merge <num> --merge
   ```

   Always use `--merge` (never `--squash` and never `--delete-branch`): `develop` is a permanent branch and preserving merge ancestry prevents drift between `develop` and `main`. If `gh pr merge` hits a transient network reset, check server state before retrying:

   ```bash
   gh pr view <num> --json state,mergeCommit,headRefOid
   ```

4. **Sync `develop` back with `main`'s merge commit**:

   ```bash
   git fetch origin main develop
   git push origin origin/main:refs/heads/develop
   ```

   If `develop` has moved ahead and cannot fast-forward, merge `origin/main` into `develop` instead of force-pushing.

5. **Confirm automated release publishing and update the live checkout to `main`**:

   Merging `develop` -> `main` with a bumped `manifest.json` version automatically triggers `.github/workflows/release.yml` (`Release`) to run `node test.js`, create annotated tag `vX.Y.Z`, and publish the GitHub Release with generated notes. Non-release merges to `main` (where the `vX.Y.Z` tag and release already exist) skip cleanly.

   Wait for the workflow run to finish and confirm the release:

   ```bash
   gh run list --workflow release.yml --limit 5
   gh release view vX.Y.Z --json tagName,url
   ```

   To preview or manually re-run the workflow, trigger it via `workflow_dispatch` (pass `-f dry_run=true` to preview without creating a tag or release):

   ```bash
   gh workflow run release.yml --ref main -f dry_run=true
   gh workflow run release.yml --ref main
   ```

   Then update the live checkout to `main` and confirm `"version"` and the exact tag match `vX.Y.Z`:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks checkout main && \
     git -C ~/.config/omarchy/plugins/virasak.stocks pull --ff-only origin main && \
     grep '"version"' ~/.config/omarchy/plugins/virasak.stocks/manifest.json && \
     git -C ~/.config/omarchy/plugins/virasak.stocks describe --tags --exact-match
   ```

6. **Validate, reload, and verify the live release**:

   ```bash
   omarchy plugin validate ~/.config/omarchy/plugins/virasak.stocks && \
     omarchy-shell shell reloadPlugins && \
     git -C ~/.config/omarchy/plugins/virasak.stocks status -sb && \
     git -C ~/.config/omarchy/plugins/virasak.stocks describe --tags --exact-match && \
     gh release view vX.Y.Z --json tagName,url && \
     journalctl --user --since "30 seconds ago" --no-pager \
       | grep -iE 'virasak\.stocks|quickshell|omarchy-shell' \
       | grep -v 'Local plugin changed: virasak.stocks' || true
   ```

   Confirm:
   - `git status -sb` prints `## main...origin/main`.
   - `git describe --tags --exact-match` prints `vX.Y.Z`.
   - `gh release view` returns the live release URL.
   - `journalctl --user` reports no errors or warnings for `virasak.stocks`.

## Guardrails

- Do not merge non-release PRs directly into `main`; route them through `develop`.
- Do not force-push or rewrite history on `main` (breaks `omarchy plugin update`'s `git merge --ff-only FETCH_HEAD`).
- Do not pass `--delete-branch` to `gh pr merge` on `develop` -> `main` release PRs or when a worktree holds the source branch.
- Do not use `--squash` when merging `develop` -> `main` (preserves branch ancestry).
- Do not place symlinks inside the plugin repository; `omarchy plugin validate` rejects them outside `.git`.
- Do not modify `~/.local/state/omarchy/settings/stocks.json`.
- Do not edit anything under `/usr/share/omarchy/`.
- Do not leave `~/.config/omarchy/plugins/virasak.stocks` on a detached HEAD after releasing.
