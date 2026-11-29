# Wim as a fork

Wim is a fork of [Search](https://github.com/driceroland/Search) by Office
Commun, and it stays one. It isn't on its way upstream: the Vim keys, the
name and the release channel are Wim's own, and nothing here is opened as a
pull request to driceroland/Search. Search's changes keep coming in the
other direction, by merging upstream.

A fix that belongs in Search itself, one that has nothing to do with Wim,
can still go to Search as a pull request of its own, written against
upstream's main, never as a branch of this repository.

## Taking in Search's changes

```bash
git fetch upstream
git switch -c upstream-merge main
git merge upstream/main
# build, test, then a pull request into main as usual
```

`upstream` is `https://github.com/driceroland/Search.git`. A merge, never a
rebase: main's history is what dmuko/Wim already has, and the merge commits
say which Search Wim is on.

What keeps merges easy, and what to keep that way:

- **The code stays Search's.** `Sources/Search`, the `Search` SwiftPM
  targets and internal identifiers keep their names. What people see is
  named in `Sources/Search/Brand.swift`; Office Commun's services are off
  through `Brand.upstreamServices`, not by taking their code out.
- **Wim's own files are new files.** This one, `WIM-CHANGELOG.md`,
  `release.sh`, `docs/VIM.md`, the Vim sources and tests. Upstream never
  touches them.
- **Search's files stay Search's where they can.** `VERSION`,
  `CHANGELOG.md`, `NOTES.md`, `ROADMAP.md`, `tap.sh` and `publish.sh` are
  left as upstream writes them: Wim's changes go in `WIM-CHANGELOG.md`, its
  releases through `release.sh`.

Where a merge does stop, it is almost always in a file the rename touched:
`build.sh`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, the Info.plist
sentences and the places that say "Wim" instead of "Search". Keep Search's
change and Wim's name.

## Versions

A Wim version is the Search version it is built on (`VERSION`, as merged)
with a fourth number for Wim's releases on top of it: 1.0.22.1 is the first
Wim on Search 1.0.22, 1.0.22.2 the next, and after a merge that brings
Search 1.0.23, the next is 1.0.23.1. The app shows that number in About and
Settings; Search's What's New cards stay keyed to Search's own versions.

Tags are `wim-<version>`, apart from Search's `v<version>` tags that come
along with upstream.

## Releasing

Wim has no update feed of its own. It ships as a Homebrew cask in
[dmuko/homebrew-tap](https://github.com/dmuko/homebrew-tap), beside dmucode:

```bash
brew install --cask dmuko/tap/wim
brew upgrade --cask wim
```

To release:

1. In `WIM-CHANGELOG.md`, rename **Unreleased** to the version and the day
   (`## 1.0.22.2 — 2026-12-03`) and start a new, empty **Unreleased** over
   it. Merge that into main.
2. On main, up to date with GitHub: `./release.sh`.

It builds the Apple Silicon app with the Developer ID, notarises and
staples the disk image, tags `wim-<version>`, makes the GitHub release with
`Wim-<version>.dmg` and the changelog's section as its notes, and writes the
cask. `./release.sh tap` writes the cask again for the latest release, if
that last step failed. The script's header says what it needs once.

Not in Wim's builds for now: passkeys and Sync with iCloud. Both need
entitlements that only open with a provisioning profile for
`com.dmuko.wim`, which build.sh embeds when `Search.provisionprofile` is
next to it. Without one, it signs the app without them.
