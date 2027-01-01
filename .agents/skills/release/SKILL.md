---
name: release
description: "Release a new version of nix-magic-setup (git tag, GitHub release, Marketplace). Optional argument: the semver bump, major, minor or bugfix. Without it, the skill picks one from the changes."
argument-hint: "[major|minor|bugfix]"
disable-model-invocation: true
---

# Release nix-magic-setup

Optional argument, the semver bump:

- `major` (X.0.0): breaks workflows that use the action
- `minor` (x.Y.0): adds something
- `bugfix` (x.y.Z, semver's patch): only fixes, dependency bumps or docs

A release is a GitHub release `vX.Y.Z` on a commit of `main`. The repo has no changelog file, no version file, no CI and no moving `v2` tag. Releases are immutable: a published tag can't be moved or its name reused, though the title and notes can still be edited.

## 1. What changed

```bash
git fetch origin --tags
last=$(gh release view --json tagName -q .tagName)
sha=$(git rev-parse origin/main)
git status -sb; git log --oneline origin/main..HEAD
git log --oneline "$last..$sha"
git diff --stat "$last" "$sha" -- . ':!.github' ':!.agents'
```

Only `origin/main` gets released. Tell the user about uncommitted or unpushed work, and push it only if they ask.

There is nothing to release if the last command prints nothing. Say so, name `$last`, list open PRs (`gh pr list`) that would change that, and stop. If only `README.md` changed, nothing that consumers run has changed, so ask before releasing.

## 2. Pick the bump

Read the whole diff, not the commit subjects:

```bash
git diff "$last" "$sha" -- action.yml scripts
git diff "$last" "$sha" -- action.yml | grep -E '^[-+] .*uses:'
```

For each changed `uses:` pin, read the upstream notes of every version after the old one up to the new one (`gh release list -R owner/repo`, `gh release view TAG -R owner/repo`). A breaking change can sit in an intermediate version.

Judge as a workflow pinned to `$last` that moves to the new version. The highest level wins:

- `major`: an input or step removed or renamed, fewer accepted values, or a changed default or behavior that can break a workflow that worked. This includes a newly required permission and an upstream bump that drops a runner platform.
- `minor`: a new input, value, step or feature, even one that runs by default, when existing workflows keep working.
- `bugfix`: fixes, dependency bumps, docs.

Some changes are borderline: behavior most workflows won't notice, or a changed default that fixes a failure. Name each one and say which way you decided.

With an argument, compare it with your result. If they differ, stop, show the commits and diff lines that decide it, and ask. Without one, state the bump and why. Then set `new=vX.Y.Z`, counting from `$last`.

## 3. README version

The usage examples pin a full version, and the tagged commit should point at itself. This was missed in most releases, including v2.4.0.

```bash
git show "$sha:README.md" | grep -o 'nix-magic-setup@v[0-9.]*' | sort | uniq -c
```

If any differ from `$new`, change them on a branch from `origin/main` and open a PR:

```bash
sed -i -E "s|(mdarocha/nix-magic-setup@)v[0-9]+\.[0-9]+\.[0-9]+|\1$new|g" README.md
```

Release after it's merged, with `sha` read again. Push to `main` directly only if the user asks.

## 4. Release notes

Write them to a temporary file and set `notes` to its path. Describe the net diff since `$last` for someone using the action: something added and removed again in between doesn't appear. One bullet per change: features, then behavior changes, fixes, and dependency bumps (final versions only, grouped, with any effect on users). Leave out internal refactors. Check the style against `gh release view "$last"`.

```markdown
## What's Changed
* New `some-input` input ...
* Fix ...
* Bump `owner/action` to vX.Y.Z.

**Full Changelog**: https://github.com/mdarocha/nix-magic-setup/compare/<last>...<new>
```

A major release starts with `## Breaking Changes`: what broke and what to write instead, with a YAML example if it helps (`gh release view v2.0.0`; use a full version there, as `@v2` doesn't exist).

## 5. Publish

Publishing is visible to everyone, including Marketplace users, and can't be undone. Do it only if the user asked for a release in this conversation; asking what the next version would be is not that.

Show the version, commit and notes and wait for a yes if any of these apply:

- the argument differs from your result
- the result is `major` and they didn't ask for `major`
- a borderline change would give a different bump
- a new feature or fix has never run on a GitHub runner (to try one, pin a consumer workflow to its commit SHA)

Otherwise publish. `gh` creates the lightweight tag, so don't run `git tag`. `--target` takes the full SHA.

```bash
git fetch origin && [ "$(git rev-parse origin/main)" = "$sha" ] &&
  gh release create "$new" --target "$sha" --title "$new" --latest --notes-file "$notes"
```

If `main` moved, go back to step 1.

## 6. Verify

```bash
gh release view "$new" --json targetCommitish,isDraft,isPrerelease,isImmutable,url
gh release list --limit 2
git fetch origin --tags && git cat-file -t "$new" && git rev-parse "$new"
gh release verify "$new"
```

Expect `$new` marked Latest, neither draft nor prerelease, immutable, and a `commit` tag at `$sha`. Then check that https://github.com/marketplace/actions/nix-magic-setup shows `$new` as Latest; no web step is needed to publish there.

## Consumers

Bump them only if asked; their Dependabot opens the PRs otherwise. Find them with `gh search code 'mdarocha/nix-magic-setup@' --owner mdarocha`. In each repo, change the `uses:` refs, run `gh actions-lock` and commit `.github/workflows/actions.lock` with them.
