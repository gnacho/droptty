---
type: Guide
title: Releasing
description: How Release Please cuts a release from conventional commits, and how the package reaches GitHub.
status: draft
---

# Releasing

Releases are cut by Release Please from the commit history. Nobody edits a
version by hand, and the changelog only when the draft is wrong: see
[Fixing the notes by hand](#fixing-the-notes-by-hand).

## The flow

1. Commits on `main` follow Conventional Commits; the commit-msg hook
   enforces it. `feat` and `fix` commits appear in the changelog and drive
   the version, `feat` bumping the minor and `fix` the patch while the
   project is below 1.0.
2. On every push to `main`, Release Please opens or updates a pull request
   titled `chore(main): release X.Y.Z`. It bumps `version-name` in
   `src/metadata.json`, updates `CHANGELOG.md` and the manifest.
3. Merging that pull request creates the tag `vX.Y.Z` and the GitHub
   release with generated notes.
4. The same workflow run then calls the release workflow: it checks out
   the tag, runs `make check`, verifies the tag against `version-name`,
   packs the extension, attaches the zip to the GitHub release and attests
   where it was built. The fork is not uploaded to extensions.gnome.org.

Calling the release workflow from the Release Please run is deliberate. A
tag created with the workflow token does not trigger other workflows, so
the alternative would be a personal access token in the repository.

## Merging a pull request

Merge with a merge commit and an empty body, from the branch of the pull
request:

```sh
gh pr merge --merge --body ""
```

GitHub puts the title of the pull request in the body of a merge commit.
Release Please reads that body as one more commit, and the change is listed
twice. The repository setting cannot leave the body empty and keep the usual
title, so the body is emptied on each merge.

## Files Release Please owns

- `.release-please-manifest.json`: the last released version. Until a tag
  exists Release Please treats the project as unreleased and uses
  `initial-version` from the config, `0.1.0`, which is the `version-name`
  the metadata already carries.
- `release-please-config.json`: the strategy and the extra file to bump,
  which is `version-name` in `src/metadata.json`.
- `CHANGELOG.md` and `version.txt`: written by the release pull request.

Never add a `version` field to `src/metadata.json`. extensions.gnome.org
assigns it, and a shipped value makes GNOME Shell upgrade or downgrade the
extension on its own. `make check` refuses a metadata file that carries one.

## Before merging a release pull request

- `make check` and `make test/headless` pass locally on `main`. The
  headless harness needs a GPU render node, so it does not run in CI.
- `make test/container` passes on `main` too. It is the same harness on
  GNOME Shell 50 and Ghostty 1.3, the oldest the readme lists. See
  [On the oldest GNOME Shell and Ghostty](testing.md#on-the-oldest-gnome-shell-and-ghostty).
- `shell-version` lists stable releases plus at most one development
  release.
- The notes in the pull request say what the release brings, each change
  once. If they do not, fix them by hand.

## Fixing the notes by hand

Do it right before merging, and push nothing to `main` in between. On every
push to `main` Release Please writes the release branch and the description
of the pull request again, and what was fixed is gone.

1. On the release branch, `release-please--branches--main`, commit the
   corrected `CHANGELOG.md` on top of the commit Release Please made. CI
   does not run on what the workflow pushes. It does on this push, so the
   pull request gets its first run.
2. Put the same text in the description of the pull request. The notes of
   the GitHub release are taken from there, not from `CHANGELOG.md`. Leave
   the two `---` lines where they are, and the `## [X.Y.Z]` heading first
   between them: Release Please looks for both.

## After a release

Once the release workflow has attached the zip, try the update against it:

```sh
make test/release TAG=vX.Y.Z
```

An older copy updates itself to the release in a headless shell, with
GitHub on the other end. See
[Against a published release](testing.md#against-a-published-release).

The test leaves the zip it downloaded in `build/release/download/`. Check
the attestation on it, with `gh` logged in:

```sh
gh attestation verify build/release/download/*.zip \
  --repo gnacho/droptty \
  --signer-workflow gnacho/droptty/.github/workflows/release.yml
```

## One-time repository setup

Allow GitHub Actions to create pull requests, under Settings, Actions,
General, Workflow permissions. Release Please needs it.
