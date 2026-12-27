# Nixpkgs pin updates — cache-first procedure

Goal: bump nixpkgs-family pins in nixcfg (and, through it, eru) with
maximum substitution from cache.nixos.org and minimum from-source
builds on hosts. Applies until a private build/cache server exists.

## Why pins miss the cache

Two distinct failure modes, both hit during the 26.11 rollout:

1. **Branch HEAD ahead of the channel.** Flake inputs point at
   branches (`nixos-26.11`, `nixpkgs-unstable`). The branch moves
   immediately; the corresponding channel
   (`https://channels.nixos.org/...`) advances later, and only what
   hydra has BUILT for the channel is on cache.nixos.org. Pinning
   branch HEAD means building whatever hydra hasn't finished.

2. **Channel advanced, binaries not backfilled.** Channels advance
   when the release jobset EVALUATES successfully; heavy jobs
   (stirling-pdf — Java/gradle; opensearch — bundled JDK;
   collabora-online) keep filling the cache for days afterwards.
   Even a lock sitting exactly at the channel rev can 404 on
   narinfos. Probing is the only reliable check.

## The channel rev is one curl away

```
curl -sI https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz | grep -i '^link:'
# -> releases.nixos.org/nixos/26.11/nixos-26.11.<N>.<rev>/...
#    <rev> = the channel's current git rev, <N> = release counter
```

Same pattern for `nixos-unstable` and `nixos-26.11-small`.

## Procedure (nixcfg)

1. **Refresh the lock:**
   ```
   nix flake update nixpkgs nixpkgs-unstable home-manager nix-darwin
   ```
   (follows move; only these move the module surface — see
   flake.nix input comments for who follows whom.)

2. **Compare lock rev to channel rev.**
   ```
   jq -r '.nodes."nixpkgs".locked.rev' flake.lock      # locked rev
   curl -sI https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz \
     | grep -io 'rev=[0-9a-f]*'                        # channel rev
   ```
   - Equal → good, continue.
   - Lock ahead → either wait (hours-days) for the channel to
     catch up, or accept that the delta builds from source.
     Prefer waiting for full-host deploys; the gap is usually
     closed within a day or two of a release cut.

3. **Probe the cache for the heavy hitters** (see eru
   `task nix:cache-probe` — orca carries the fleet's heavyweight
   closure). A 404 on a heavy package means a from-source build on
   the deploy host: check orca has the RAM/disk headroom, or wait
   out the hydra backfill. Java/JDK packages are multi-hour,
   multi-GB builds — they are the ones that hurt.

4. **Rebuild workstations/darwin first**, servers last. Darwin
   hosts substitute nearly everything; a server switch that builds
   locally also warms nothing for the others (different systems).
   Servers with the biggest custom surface (orca) go last and
   ideally right after a cache probe passes.

5. **After the fleet is switched**, keep the lock put. Do not
   casually `nix flake update` between host deploys — every lock
   move re-rolls the substitution set for every unswitched host.

## Procedure (eru)

eru's hosts evaluate against **nixcfg's** nixpkgs pin
(`nixcfg/nixpkgs` follows), so eru itself has exactly one rule:

- Bump the `nixcfg` input only after nixcfg's lock has passed steps
  2-3 above. Never bump nixcfg and expect eru to be the test.

eru's own `nixpkgs` (devshell/Terranix-only) follows the same
channel-rev check against `nixos-unstable`.

## Overrides that bust the cache regardless

Any `overrideAttrs`/`override` on a stable package rehashes it and
forces a local rebuild of it (and everything downstream). Known
cases and their escape hatches:

| Override | Status |
| --- | --- |
| home-assistant `packageOverrides` (pylitterbot) | still required while HA builds from the nixcfg unstable pin; moving HA to the 26.11 stable pin drops it (fastmcp decoupled there) |
| caddy `withPlugins` vendorHash | inherent (custom plugin set); re-pinned per caddy bump per appgrid.nix procedure |
| vips 8.18.7 overrideAttrs (jami-web) | removed with 26.11 (pin ships 8.19.0) |

Rule of thumb: search both repos for `overrideAttrs` before blaming
the pin when a package builds from source.

## When a private cache server lands

Replace step 3's probe with pushing orca's locally-built paths to
the private cache on every switch; the channel-rev discipline
(steps 1-2) stays — substituting from our cache is strictly
cheaper than building, and upstream hits are free.
