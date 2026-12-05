# Security review — 2026-12-05

## Scope
Targeted source review of Android widget broadcasts, the APK update flow, FileProvider paths, and the Android Gradle dependency path. This is not a penetration test or a complete application security certification.

## Changes proposed in the Android hardening PR
- Exported AppWidgetProvider receivers now declare only `APPWIDGET_UPDATE`, which is required for launcher/system widget hosting.
- State-changing widget buttons target a dedicated `exported=false` receiver through immutable PendingIntents.
- Widget index values are clamped and counters saturate at `Int.MAX_VALUE`.
- Update metadata is fetched only from the fixed HTTPS raw GitHub path for this repository.
- Release page and APK URLs are validated in Dart and revalidated in native Android before opening/downloading.
- FileProvider is restricted to the app-specific Download directory used for the update APK.
- The Flutter GL AAR lookup no longer contains a developer-specific absolute Windows path.
- Pull-request CI runs Flutter analysis, tests, and an Android debug build.

## Important unresolved release controls
1. **Release signing:** `release` currently uses the debug signing configuration. Do not change it until the existing production signing key and credentials are located and backed up. A different signing certificate can prevent in-place upgrades.
2. **APK digest:** Add a SHA-256 digest to `version.json` for each release and verify the downloaded APK before opening the installer. HTTPS and Android package-signature checks are useful controls but do not replace a pinned artifact digest.
3. **Archive extraction:** The asset ZIP download path has a separate draft PR with path, compressed-size, entry-count, and expanded-size checks. Consider bounded streaming extraction and adversarial ZIP-bomb tests.
4. **Dependency review:** Review direct and transitive packages, licenses, abandoned packages, and Android native AAR provenance. Do not auto-upgrade the 3D stack without compatibility tests.
5. **Secrets:** Repeat secret scanning with a dedicated scanner and repository history coverage. Targeted text searches are not a substitute for secret scanning.
6. **Device validation:** Test widget placement, resize modes, button PendingIntents, update download, cancellation, and install/upgrade behavior on supported Android versions and launchers.

## Merge policy
Keep these changes in an isolated pull request. Merge only after CI passes, a device smoke test succeeds, and the production signing strategy is confirmed. No release APK should be published from this security branch.
