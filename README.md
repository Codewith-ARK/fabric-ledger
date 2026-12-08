# Fabric Ledger v1.2
Local textile inventory and sales ledger. Flutter, SQLite, FIFO batch costing, PKR, metres/centimetres. This patch preserves the v1.0 database schema and UI, adds web support and separates native file access from browser code.

## Quick start: Chrome
Requires Flutter with Dart 3.12 or later (`flutter --version`). If needed, upgrade Flutter before running these commands. Extract the ZIP into a new directory. The web runner is included. From the project root:

```sh
flutter pub get
dart run sqflite_common_ffi_web:setup
flutter run -d web-server --web-hostname localhost --web-port 8080
```

Open http://localhost:8080 in your normal Chrome profile. Alternatively, Windows PowerShell: `powershell -ExecutionPolicy Bypass -File .\run-web.ps1`. Linux/macOS: `./run-web.sh`. First setup needs network access and generates `web/sqlite3.wasm` and `web/sqflite_sw.js`; neither binary is bundled. After dependency updates, regenerate with `dart run sqflite_common_ffi_web:setup --force`. This application uses the default JavaScript Flutter web build, with SQLite itself running in WebAssembly. For release: `flutter build web` after setup, and serve `build/web` via HTTP (not file://).

**Browser storage:** IndexedDB is bound to browser profile, host, scheme and port. Always use localhost:8080; a different port appears as a separate empty inventory. Incognito and Flutter's temporary debug Chrome profiles may not retain data across sessions. To use your ordinary persistent Chrome profile, run `flutter run -d web-server --web-hostname localhost --web-port 8080`, then open http://localhost:8080 manually in your normal browser. Do not clear site data. Native and browser databases are independent. Export backups regularly. Browser SQLite is experimental and should be tested before business use.

## Native setup
Native runners are generated locally. Preserve `lib/`, `test/`, `pubspec.yaml`, and `web/` if Flutter regenerates files. To generate missing runners:

```sh
flutter create --platforms=windows,macos,linux,android,ios --project-name fabric_ledger .
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

Remove generated template `test/widget_test.dart` if present; it does not apply to this app. Use `flutter devices` to select another target. Native platform build prerequisites apply. macOS file exports may require user-selected read/write entitlement. Build via `flutter build windows`, `flutter build apk`, etc. on appropriate hosts.

## Smoke test (browser and native)
1. Open Inventory and add Silk. Record a purchase of 50 m at PKR 5/m.
2. Record a sale of 10 m at PKR 20/m. Check remaining stock 40 m, revenue 200, cost 50, profit 150, inventory value 200.
3. Attempt to sell 41 m. Expect a validation error and no stock change.
4. Reload on the same browser origin/profile; confirm the records remain. Close/reopen using the ordinary browser profile to test persistence across sessions.
5. Export sales CSV and SQLite backup. Check the downloaded database with a SQLite viewer and verify all records. Try startup without the generated worker files in a separate test copy; confirm the startup screen reports a problem or provides diagnostic guidance.

## Changes and limitations
- `lib/platform/`: conditional native/browser database, export and backup implementations.
- `lib/main.dart`: renders a loading screen before initialization, displays startup errors and supports retry.
- `lib/store.dart`: BigInt intermediate arithmetic for exact money calculations in JavaScript; schema remains version 1.
- Browser CSV and SQLite backup downloads use browser Blob URLs. Native backup uses VACUUM INTO (SQLite 3.27+). No in-app restore yet; for native restore close app and replace database with a verified backup after preserving current data. Browser restore requires a separate import utility, not included.
- Single device, no sync/auth, no credit or expense ledger, tax, multi-line invoices, returns, barcode or printing. Gross profit excludes operating expenses and separately reported write-offs. Theme toggle is session-only. Dates recorded at entry time.
- Flutter/Dart SDK unavailable in authoring environment. Dependency resolution, Flutter analysis, unit tests, browser runtime and native build remain unverified. Do not treat this as a tested release.

## v1.2: GitHub Actions cloud builds
Create a private GitHub repository and commit all project files, including `.github/workflows/build.yml`. In Actions, select Fabric Ledger builds and Run workflow (or push to main/master). Validation must pass before Windows, Android and web builds run in parallel. Download artifacts from the successful run summary. Windows: extract the entire artifact and run the EXE alongside its DLLs and data directory. Install the Visual C++ redistributable if required. Android: extract the APK; this is a test distribution, not a production signing setup. Web: serve the extracted static files via HTTP/HTTPS, not file://. Artifacts expire after 14 days. This workflow uses the current stable Flutter channel, which must satisfy the Dart SDK constraint in pubspec.yaml; it has not yet been executed. No automatic public hosting or release publishing is configured. Private repository build minutes may be metered.

## v1.3 — adaptive Material 3 release

- Shared Material 3 theme, native navigation drawer/rail, responsive metric cards.
- Paginated desktop tables and stacked labelled mobile records.
- Direct purchase/sale actions from catalog, live remaining stock and FIFO estimates.
- Existing SQLite schema, storage paths and GitHub Actions workflow retained.
- Added adaptive table widget tests. Flutter execution is required to verify this release.

## v1.4 — workflow and dashboard release

- Overview: animated period revenue and gross profit, current inventory totals, daily paired bars including negative gross profit, ranked fabrics, actionable low-stock list, recent sales, and empty-workspace onboarding. Period controls affect sales performance, not current stock totals.
- Inventory: active / low stock / archived / all filters; tap fabric name to view remaining FIFO batches and lifetime sales and open restock/sale/edit actions.
- Transactions: previous purchase/sale rate prefilled in PKR per meter when available; verify it before saving. Starting a transaction on an empty catalog opens product creation and resumes the transaction after successful creation.
- Material 3 theme and existing storage, schema and CI workflow retained. No new dependencies.
- Added dashboard period and responsive widget tests. Flutter/Dart SDK unavailable in the authoring environment; compilation, tests and device rendering remain unverified until CI runs.
