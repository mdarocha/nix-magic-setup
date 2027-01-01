# nix-magic-setup
[![GitHub Actions Marketplace](https://img.shields.io/badge/Marketplace-nix--magic--setup-blue?logo=github)](https://github.com/marketplace/actions/nix-magic-setup)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

One action to install Nix, cache builds, and automate common flake workflows in GitHub Actions.

Managing Nix in GitHub Actions means wiring together multiple separate actions, getting cache
config right, and re-doing it for every new repo. nix-magic-setup bundles all of that into a
single drop-in action.

## Features

- Installs Nix using [cachix/install-nix-action](https://github.com/cachix/install-nix-action), or Determinate Nix with [DeterminateSystems/determinate-nix-action](https://github.com/DeterminateSystems/determinate-nix-action)
- Caches derivations with [nix-community/cache-nix-action](https://github.com/nix-community/cache-nix-action) or, optionally, [hestia](https://github.com/Mic92/hestia), and caches `~/.cache/nix` (fetcher, tarball, and eval caches) with [actions/cache](https://github.com/actions/cache)
- Reports in the job summary where each store path came from, and which cache was restored and saved
- If setup, pulls from and pushes to a [Cachix](https://www.cachix.org) cache with [cachix/cachix-action](https://github.com/cachix/cachix-action)
- Automatically loads `.envrc` via direnv
- Frees runner disk space using [wimpysworld/nothing-but-nix](https://github.com/wimpysworld/nothing-but-nix)
- Applies `nixConfig` from `flake.nix` (e.g. `extra-substituters`, `extra-trusted-public-keys`) to `NIX_CONFIG`
- Configures [devenv](https://devenv.sh) binary caches automatically when detected
- Lets you run only some of these steps, or skip some

## Usage

```yaml
name: CI
on:
  pull_request:
  push:
    branches: [main]

permissions:
  contents: read
  actions: write # lets the cache prune stale entries

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: mdarocha/nix-magic-setup@v2.3.0
      - run: nix flake check
```

## Options

| Input | Description | Default |
| --- | --- | --- |
| `token` | GitHub authentication token | `${{ github.token }}` |
| `free-up-all-storage` | Reclaim more runner disk space by removing pre-installed toolchains (Ubuntu runners). See [Freeing runner storage](#freeing-runner-storage) | `false` |
| `cache-action` | Nix binary cache backend: `cache-nix-action` or `hestia` | `cache-nix-action` |
| `hestia-gc` | `only` to run just `hestia gc` in this job, `true` to run it after this job on the default branch; set it in exactly one job. See [hestia garbage collection](#hestia-garbage-collection) | `false` |
| `max-cached-store-size` | Max Nix store size cache-nix-action saves, e.g. `8G`; `auto` sizes it from free disk space. See [Cache size](#cache-size) | `auto` |
| `steps` | Newline- or comma-separated steps to run; all if empty. See [Selecting steps](#selecting-steps) | all |
| `skip` | Newline- or comma-separated steps not to run | none |
| `nix-distribution` | Nix to install: `nix` or `determinate`. See [Nix distribution](#nix-distribution) | `nix` |
| `determinate-online-features` | `true` to log in to FlakeHub and send telemetry when installing Determinate Nix. See [Determinate online features](#determinate-online-features) | `false` |
| `cachix-name` | Cachix cache to pull from and push to. See [Cachix](#cachix) | none |
| `cachix-auth-token` | Cachix auth token from a GitHub secret, needed to push or to read a private cache | none |
| `cachix-skip-push` | `true` to only pull from the Cachix cache, `false` to push from every branch | push only from the default branch |

### Selecting steps

The action runs these steps in order:

| Step | What it does |
| --- | --- |
| `free-up-storage` | Frees runner disk space with nothing-but-nix |
| `install-nix` | Installs Nix |
| `nix-config` | Applies `nixConfig` from `flake.nix` and devenv's binary caches |
| `eval-cache` | Caches `~/.cache/nix` (fetcher, tarball, and evaluation caches) keyed on `flake.lock` |
| `cache` | Sets up the cache backend, the cache stats and, for hestia, gc |
| `cachix` | Sets up the Cachix cache, if `cachix-name` is set |
| `direnv` | Loads `.envrc` |

`steps` limits the run to the listed steps. `skip` removes steps from it. Both take newlines, commas or spaces between the names; an unknown name fails the job.

```yaml
# Only install Nix
- uses: mdarocha/nix-magic-setup@v2.3.0
  with:
    steps: install-nix

# Everything except direnv and the disk cleanup
- uses: mdarocha/nix-magic-setup@v2.3.0
  with:
    skip: |
      direnv
      free-up-storage
```

The steps don't check each other: `steps: cache` without `install-nix` is fine on a runner that already has Nix. The storage sizing runs when either `free-up-storage` or `cache` does, since both use it.

### Nix distribution

- `nix-distribution: nix` (default): upstream Nix, installed with [cachix/install-nix-action](https://github.com/cachix/install-nix-action).
- `nix-distribution: determinate`: [Determinate Nix](https://docs.determinate.systems/determinate-nix/), installed with [DeterminateSystems/determinate-nix-action](https://github.com/DeterminateSystems/determinate-nix-action).

Determinate Nix differs from upstream in some defaults:

- It adds `install.determinate.systems` to `substituters` and FlakeHub's signing keys to `trusted-public-keys`.
- Flakes are always enabled, and `lazy-trees` and `eval-cores = 0` (all cores) are set. Evaluation can be faster and use more memory.

#### Determinate online features

By default, the action installs Determinate Nix with its installer directly and turns off:

- Telemetry, install diagnostics and crash reports.
- The FlakeHub login. In jobs with `id-token: write`, Determinate's own action always logs in, and without a FlakeHub subscription every build then warns about `HTTP error 401` from `cache.flakehub.com`.
- FlakeHub's nixpkgs. `nixpkgs#…` and `<nixpkgs>` come from the `nixpkgs-unstable` channel, as in upstream Nix.

Nix itself is still downloaded from `install.determinate.systems`.

Set `determinate-online-features: true` to install with [determinate-nix-action](https://github.com/DeterminateSystems/determinate-nix-action) and keep all of these on, for example to use FlakeHub Cache or private flakes. It also adds Determinate's build summary and hash mismatch annotations to the job.

### Freeing runner storage

GitHub-hosted runners have limited disk space. The action runs [nothing-but-nix](https://github.com/wimpysworld/nothing-but-nix) before installing Nix.

- `free-up-all-storage: false` (default): safe cleanup that reclaims unallocated space without removing software.
- `free-up-all-storage: true`: also deletes the pre-installed Rust, GHC, Android, .NET and Swift toolchains and the tool cache in the background, about 30 GB on Ubuntu runners. Docker and apt packages stay.

nothing-but-nix turns nearly all free disk space into the Nix volume. Before it runs, the action measures the runner and decides how much to leave on `/` for files outside the Nix store:

- Room for the job's own files: the size of the checked-out workspace, at least 2 GB.
- With `cache-nix-action`, room for the cache archive it downloads and later writes to `/`: half of `max-cached-store-size`, or the largest cache already saved if that's bigger, up to 10 GB (GitHub doesn't save larger archives). hestia needs none.
- At most half the free space, so the Nix volume always gets the rest.

With the defaults, a runner with a 145 GB disk (about 88 GB free) keeps 6 GB on `/` and gets an 80 GB Nix volume; one with a 72 GB disk (about 13 GB free) keeps 2.5 GB and gets 10.5 GB. If `/mnt` is a separate filesystem, the action keeps nothing-but-nix's default 1 GB there.

### Cache backend

- `cache-action: cache-nix-action` (default): saves the Nix store with [cache-nix-action](https://github.com/nix-community/cache-nix-action), one GitHub Actions cache entry per key.
- `cache-action: hestia`: uses [hestia](https://github.com/Mic92/hestia), a binary cache that stores build results as deduplicated packs in the GitHub Actions cache. It uploads less after a nixpkgs bump, makes fewer GitHub API calls, and rebuilds evicted paths instead of failing the job. The drawback is that it needs periodic garbage collection, best done in a weekly job (see [hestia garbage collection](#hestia-garbage-collection)).

### Cache size

With `cache-nix-action`, the store is garbage-collected down to `max-cached-store-size` (`nix store gc --max`) before saving. The limit applies to the uncompressed store; the saved archive is compressed, usually 2 to 4 times smaller. hestia ignores this input: it uploads only what the job built.

- `auto` (default): an eighth of the free disk space before nothing-but-nix runs, between `1G` and `8G`.
- A fixed size such as `6G` or `512M`.
- `""`: no GC, the whole store is saved.

The input is part of the cache key, so changing it starts a new cache.

### hestia garbage collection

hestia never evicts old entries, so the default branch's cache grows until it hits GitHub's 10 GB per-repository limit. Set `hestia-gc` in one job to prune it with `hestia gc`.

A weekly job is the better choice for most repositories, because builds never wait for gc. With `hestia-gc: only`, the job runs nothing else, so it needs no checkout and no other inputs, and it fails if gc does:

```yaml
name: Prune Nix cache
on:
  schedule:
    - cron: "0 3 * * 1" # Mondays
  workflow_dispatch:

permissions:
  actions: write # lets hestia gc delete stale cache entries

concurrency:
  group: hestia-gc

jobs:
  gc:
    runs-on: ubuntu-latest
    timeout-minutes: 15
    steps:
      - uses: mdarocha/nix-magic-setup@v2.3.0
        with:
          hestia-gc: only
```

Run it daily if your builds store several GB a week. Once hestia's index of the cache outgrows 256 MB, gc fails until the old index entries are deleted by hand ([Mic92/hestia#192](https://github.com/Mic92/hestia/issues/192)).

To avoid a second workflow, set `hestia-gc: true` in a build job instead. gc then runs after every build on the default branch, which can add 1 to 3 minutes with a cache of a few GB:

```yaml
- uses: mdarocha/nix-magic-setup@v2.3.0
  with:
    cache-action: hestia
    hestia-gc: true
```

In both cases:

- gc only runs on the default branch. On other branches and pull requests it's skipped with a warning: their caches go away with the branch.
- Overlapping gc runs break the cache, so every hestia job checks `.github/workflows`. It logs a warning if no job sets `hestia-gc`, or if more than one does; with more than one, `hestia-gc: true` doesn't run gc.
- gc needs `actions: write`. Without it, the cache isn't pruned.

Don't also copy hestia's scheduled [`gc.yml`](https://github.com/Mic92/hestia/blob/main/.github/workflows/gc.yml): the action doesn't know about it, so the two can overlap.

### Cachix

Set `cachix-name` to use a [Cachix](https://www.cachix.org) cache next to the GitHub Actions one:

```yaml
- uses: mdarocha/nix-magic-setup@v2.3.0
  with:
    cachix-name: my-cache
    cachix-auth-token: ${{ secrets.CACHIX_AUTH_TOKEN }}
```

Jobs on the default branch push the paths they build. Pull requests and other branches only pull, and so does every job if the secret isn't set. The token is never used for pull requests from forks.

Store the token as a [GitHub secret](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets) and pass it with `cachix-auth-token`.

Cachix doesn't store paths that its upstream caches already have. `cache.nixos.org` is one by default; add other Cachix caches in the cache's settings on [app.cachix.org](https://app.cachix.org), as the action can't set them.

### Cache stats

The job summary shows how many store paths came from the GitHub Actions cache, were substituted from binary caches, or were built locally, and lists the built ones. With `cache-nix-action` it also shows which cache was restored, whether a new one was saved, and how its size changed. Sizes come from the GitHub Actions cache API.

### Permissions

- `contents: read`: required to clone the repository.
- `actions: write`: lets `cache-nix-action` purge old entries and `hestia gc` delete stale ones. hestia also uses it to detect evicted entries upfront, the cache stats to read cache sizes, and the disk sizing to find the largest saved cache. Without it, caching still works but the cache is never pruned.

## Roadmap

- Comment on PRs with [nix-diff](https://github.com/Gabriella439/nix-diff)
- Show build times in the job summary
