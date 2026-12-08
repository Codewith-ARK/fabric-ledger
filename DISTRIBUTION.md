# Fabric Ledger RC3 distribution guide

## One-time setup (no Flutter required locally)

1. Merge this ZIP into your existing repository root, including `.github`, `tools`, `branding`, `docs`, `web` and `pubspec.yaml`. Keep independent fixes and native runners. Do not publish private source just to host downloads: private repositories restrict release access to authorized users. This bundle deliberately does not change repository visibility.
2. Optional for testing builds; required for stable releases: create or recover your Android signing key. If you already have the key used to sign prior releases, reuse it. Otherwise install a JDK (or use a trusted machine with `keytool`) and run:

   ```powershell
   keytool -genkeypair -v -keystore fabric-ledger-release.jks -storetype JKS -keyalg RSA -keysize 3072 -validity 10000 -alias fabric-ledger
   ```

   Choose a strong password and publisher details you actually control. Keep an encrypted offline backup. Never commit this file or paste private key material into a chat. To encode it for GitHub's repository secrets on Windows:

   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\fabric-ledger-release.jks).Path)) | Set-Clipboard
   ```

   GitHub > repository Settings > Secrets and variables > Actions > New repository secret. Add all four:
   - `ANDROID_KEYSTORE_BASE64`: clipboard value, then clear clipboard.
   - `ANDROID_KEYSTORE_PASSWORD`: keystore password.
   - `ANDROID_KEY_PASSWORD`: key password (may be the same).
   - `ANDROID_KEY_ALIAS`: `fabric-ledger` or the existing key's alias.

   With no secrets, main/master and prerelease tags publish a clearly labeled debug-signed testing APK. Stable version tags require all four secrets; partially configured secrets fail the Android job. Pull requests and manual feature-branch runs use debug signing and produce testing artifacts only. Debug keys may change between runners, so updates may require a different signing identity. Back up and verify data before any uninstall.
3. In Actions, run **Fabric Ledger builds** on the default branch. Ensure the repository/organization permits the workflow's job-scoped `contents: write`. A successful build publishes a `dev-<run-id>-<attempt>` prerelease with the APK, Windows ZIP, web ZIP and SHA-256 manifest. Artifacts remain available in Actions for 14 days; Releases are retained until removed by a maintainer. Download from the repository's Releases section; no need to dig through logs. Only public repository releases are publicly downloadable.
4. Optional public project site: if the repository is already public and you intend the source and bundles to be public, choose Settings > Pages > Build and deployment > Source: GitHub Actions. Add repository Actions variable `ENABLE_PUBLIC_PAGES=true`, then run the workflow again. The site is deployed to the standard project URL `https://OWNER.github.io/REPOSITORY/` (not an account-root site or custom domain). It lists stable and current development assets and launches the current main/master web build at `/REPOSITORY/app/`. Configure branch protection for the `github-pages` environment as appropriate. A private source/public distribution split requires a separate repository and scoped publication credentials; not configured here.
5. For a versioned release, change the version in `pubspec.yaml`, commit, then push a matching tag (e.g. `v2.0.0-rc.3` for the current package). Prerelease versions remain prereleases. For a stable release use a version such as `2.0.0+N` and tag `v2.0.0` after validation. Stable direct links use `/releases/latest/download/ASSET`. Existing release tags are not overwritten. Android build numbers are based on the workflow run number; ensure it is greater than the installed app's versionCode before distributing updates (if the workflow has been recreated, adjust accordingly).

## Identity, signing and warnings

Native runner generation is conditional; the metadata script then sets the Android display label, rejects cleartext traffic by default, replaces default icons where expected, and applies Windows product/description/company metadata and icon. Existing Android applicationId is intentionally preserved (the default generated runner uses `com.example.fabric_ledger`). This is a compatibility choice, not a registered publisher identity. Confirm the ID from your actual current runner before deciding whether to migrate to a unique registered ID. A package ID change creates a separate Android app and separate data store.

Previously installed APKs may be signed by the ephemeral Flutter debug key. If the new signature differs, Android cannot install it as an update. Export and verify a portable JSON backup first. Recover the original signing key if possible; otherwise install the new signed app only after making a verified external backup and restore it. Uninstalling deletes local app data. When all four secrets are configured on the main branch or a version tag, the APK is signed using your provided key. Otherwise permitted testing builds use the Flutter debug key. Both modes are verified with apksigner before upload. This establishes a consistent certificate identity, not a Google verification guarantee. Android developer verification rolls out globally during 2027; review https://developer.android.com/developer-verification and register the app through the appropriate account. Limited distribution may suit noncommercial testing but not unrestricted commercial distribution.

Windows output is a portable ZIP, not an MSI installer. Extract all files and keep DLLs/data next to the EXE. Windows binaries remain unsigned in this package: meaningful Authenticode signing requires a real trusted signing service/certificate controlled by you, not a made-up certificate or a version-resource field. For production use, sign all distributed executable binaries with a trusted code-signing provider and timestamp signatures before packaging, then verify them. See https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options . The Windows metadata name is a product label, not a verified legal publisher. Even trusted signatures do not guarantee immediate SmartScreen reputation. Do not disable SmartScreen, Play Protect or antivirus. If a real malware/spyware detection appears, stop installation, record the exact detection and submit the binary to the vendor for review only after investigating its provenance and dependencies.

Check Windows hashes with `Get-FileHash .\fabric-ledger-windows.zip -Algorithm SHA256` and compare to `checksums.txt` from the same release. Android certificate and digest can be inspected using `apksigner verify --verbose --print-certs fabric-ledger-android.apk` with Android SDK build tools. Hashes verify integrity relative to the published manifest; they do not establish safety independently. The web ZIP is built for hosting at a server root; do not open index.html via file://. The Pages site uses its own project base path. Browser data is origin-specific; export a backup before switching hosts.

## Verification gate

The pipeline retains Flutter analyze/test and independent matrix builds; no combined release is published unless all succeed. Windows and web artifacts can still be downloaded from successful jobs even if Android fails. Validate installation, backup/restore and update using a disposable demo database. Current source is still a release candidate: no Flutter build, real signing, GitHub release publication or Pages deployment has been performed in the authoring environment.
