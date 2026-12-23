---
name: release-stocks
description: >-
  Test a candidate commit live in Omarchy shell and release a new version of
  virasak.stocks (US Stocks). Use when asked to install a branch/commit to test,
  bump manifest.json version, merge a release PR, tag vX.Y.Z, publish a GitHub
  Release, or update the installed plugin back to main.
---

# release-stocks

Project-local release and live-testing runbook for `virasak.stocks` ("US Stocks"), an Omarchy `bar-widget` plugin.

The live installed checkout is `~/.config/omarchy/plugins/virasak.stocks` (tracking `main`), while feature and release work often happens in linked git worktrees. Because Git forbids checking out the same branch in two worktrees simultaneously, use detached HEAD when testing a worktree branch live.

## Pre-Release Live Testing

1. Confirm `~/.config/omarchy/plugins/virasak.stocks` has a clean working tree:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks status --short --untracked-files=all
   ```

2. Check out the candidate commit as a detached HEAD so `main` and the worktree branch remain untouched:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks checkout --detach <sha>
   ```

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

## Release Procedure

1. **Inspect current version, tags, releases, and open PRs**:

   ```bash
   grep '"version"' manifest.json
   git tag -l --sort=-v:refname
   gh release list
   gh pr list --state open
   ```

   `manifest.json` (`"version"`) is the only version field in the repository. Confirm the target semver (`MAJOR.MINOR.PATCH`) and whether to bump on the open PR or on `main` if the user has not specified.

2. **Bump `manifest.json` and run checks**:
   - Update `"version": "X.Y.Z"` in `manifest.json`.
   - Run the full check suite and confirm exit 0:

     ```bash
     ./scripts/check.sh
     ```

   - If runtime behavior changed and has not already been verified, also run the relevant isolated scenarios via [verify-stocks](../verify-stocks/SKILL.md) (`.agents/skills/verify-stocks/scripts/verify-stocks.sh drive <scenario>`).

3. **Commit, push, and merge the PR into `main`**:

   ```bash
   git add manifest.json
   git commit -m "Bump version to X.Y.Z"
   git push
   gh pr merge <num> --merge
   ```

   Do not pass `--delete-branch` when the branch is checked out in the current worktree; local branch deletion fails. If `gh pr merge` hits a transient network reset, check server state before retrying:

   ```bash
   gh pr view <num> --json state,mergeCommit,headRefOid
   ```

4. **Update the live plugin checkout back to `main`**:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks checkout main && \
     git -C ~/.config/omarchy/plugins/virasak.stocks pull --ff-only origin main && \
     grep '"version"' ~/.config/omarchy/plugins/virasak.stocks/manifest.json
   ```

   Confirm `"version"` matches `X.Y.Z`. Never leave `~/.config/omarchy/plugins/virasak.stocks` in detached HEAD after a release.

5. **Tag `vX.Y.Z` on `main` and publish the GitHub Release**:

   ```bash
   git -C ~/.config/omarchy/plugins/virasak.stocks tag -a vX.Y.Z -m "Release vX.Y.Z" main && \
     git -C ~/.config/omarchy/plugins/virasak.stocks push origin vX.Y.Z
   ```

   Publish release notes summarizing merged PRs and linking the compare range (`<prev-ref>...vX.Y.Z`):

   ```bash
   gh release create vX.Y.Z --title "vX.Y.Z" --notes-file - <<'EOF'
   ## What's Changed

   - **<Summary> (#<pr>)**: <Concise change description>.

   ## Full Changelog

   https://github.com/virasak/omarchy-plugin-stocks/compare/<prev-ref>...vX.Y.Z
   EOF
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

- Do not place symlinks inside the plugin repository; `omarchy plugin validate` rejects them outside `.git`.
- Do not modify `~/.local/state/omarchy/settings/stocks.json`.
- Do not edit anything under `/usr/share/omarchy/`.
- Do not pass `--delete-branch` to `gh pr merge` when a worktree holds that branch.
- Do not leave `~/.config/omarchy/plugins/virasak.stocks` on a detached HEAD after releasing.
