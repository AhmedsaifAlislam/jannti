# Foundation Hardening — Execution Plan

**Target branch:** `hardening/foundation-data-integrity`  
**Baseline:** `main` at `6899de1c02b40fcd39f57ab7c21e3a837fd5d3c2`  
**Production release:** `v1.0.5` remains unchanged.

This document tracks reliability and security work separately from product roadmap features. Do not merge this branch until CI passes and the release/update signing strategy is reviewed.

## Findings confirmed from source

| ID | Area | Finding | Severity | Status |
|---|---|---|---|---|
| F-01 | Reward buffer | Pending rewards were appended to the cached list and then appended again during flush/read | Critical | Fixed in branch |
| F-02 | Reward buffer | Pending rewards were cleared before the persistent write succeeded | Critical | Fixed in branch |
| F-03 | Counter buffer | Pending counter values were removed before persistence succeeded | High | Fixed in branch |
| F-04 | Widget reconciliation | Random IDs and marker-first writes could duplicate or lose widget-created rewards after interruption | High | Fixed in branch |
| F-05 | Model archive | ZIP entries were extracted using untrusted names without traversal or size checks | High | Fixed in branch |
| F-06 | Model archive | A partial extraction could leave a mixed/incomplete active model directory | High | Fixed in branch using staging and directory swap |
| F-07 | Android release | Release build currently signs with the debug signing config | High | Open — requires owner-managed production keystore |
| F-08 | Android build portability | Gradle contained a developer-machine absolute Pub Cache path | High | Fixed in branch — resolves PUB_CACHE / Windows LOCALAPPDATA / user cache fallback |
| F-09 | Repository governance | `main` is unprotected and has no required status checks | High | Open — configure repository settings |
| F-10 | CI | No quality workflow was present in the repository | High | Added in branch |
| F-11 | Social proof | Community counter was generated from a configurable base plus synthetic time-varying drift; it was not a live active-user count | Medium | Fixed in branch — counter disabled until verified metrics exist |
| F-12 | Package identity | Android namespace/applicationId remain `com.example.jannti` | Medium | Open — changing it is a migration/release decision, not a casual refactor |
| F-13 | Storage engine | SharedPreferences stores the complete rewards JSON document | Medium | Open — evaluate SQLite/Drift migration with backward-compatible import |
| F-14 | Update trust | Remote version metadata and APK download flow lacked artifact verification and strict URL validation | High | Fixed in branch — trusted HTTPS release URL + SHA-256 checked natively before install |

## Changes made in this branch

### StorageService

- One canonical persisted reward cache; pending rewards are an overlay and never copied into the cache before commit.
- Flush snapshots pending data and only removes the exact committed batch after successful writes.
- New pending values arriving during an awaited write remain queued.
- Failed writes retain pending data for retry.
- A write-ahead journal replays the reward batch together with its counters and Widget reconciliation markers if the process stops between their separate SharedPreferences writes.
- Direct reward writes and counter writes no longer discard pending state before persistence.
- Widget reconciliation now uses deterministic reward IDs and persists rewards before advancing reconciliation markers.
- `clearAll()` clears both persistent and in-memory state.

### AssetDownloadService

- Reject non-200 responses and empty archives.
- Bound compressed bytes, extracted bytes, and archive entry count.
- Normalize ZIP path separators and reject absolute paths, traversal segments, drive-prefixed paths, and duplicate names.
- Extract into a staging directory and swap only after validation; restore the previous directory if the swap fails.
- Recover the previous model directory if the process stops between the backup and staging rename steps.
- Close the HTTP client on all exit paths.

### Android build portability

- Replaced the machine-specific Pub Cache path with environment-aware resolution. The release signing configuration is intentionally unchanged until the exact signing key used by v1.0.5 is safely available; changing it would break in-place upgrades.

### Quality gate

- Added CI for Flutter 3.50.2: dependency resolution, `flutter analyze`, `flutter test`, Web release build, and Android debug APK compilation.

### Community trust

- Disabled the synthetic active-user chip in the service and remote config. It must remain disabled until a real, privacy-respecting metric source is implemented.

## Required verification before merge

- [ ] CI green on this branch, including Android Kotlin compilation.
- [ ] Storage tests pass, including repeated flush and widget reconciliation retry scenarios.
- [ ] Add a failure-injection test for failed SharedPreferences writes (requires an injectable persistence adapter).
- [ ] Test archive traversal, duplicate paths, oversized payloads, corrupt ZIPs, and interrupted staging on Android.
- [ ] Verify the existing `models-v1` archive layout matches the required marker `tier1/palm_seedling.glb`.
- [ ] Test native SHA-256 verification against the real release APK and a deliberately corrupted APK.
- [ ] Review Android package identity and production signing.
- [ ] Establish production signing outside the repository; never commit keystore material.
- [ ] Configure branch protection and require the CI job before merge.
- [ ] Confirm current users' stored reward and widget data survive an upgrade from v1.0.5.

## Non-goals for this hardening pass

- No changes to 3D geometry, camera, river, model tiers, audio mixing, typography, or user-facing navigation.
- No changes to published releases, release tags, or the `models-v1` asset.
- No broad architecture rewrite or destructive storage migration.
