# Fabric Ledger 2.0.0-rc.3

Local-first textile inventory and sales manager, incrementally updated from the v1.4 source archive. Flutter Material 3, forest-green theme, adaptive navigation and records, SQLite, PKR. **This is the single consolidated v2.0 release candidate, not a verified production executable.**

## Downloads and distribution

Use the **Releases** section on the repository home page for compiled Android, Windows and web bundles. The optional GitHub Pages download center provides direct links and a live preview. See [DISTRIBUTION.md](DISTRIBUTION.md) for signing secrets, setup, security warnings and versioning.

## Upgrade with GitHub Actions (recommended)

1. Before updating, export a database backup from the current v1.4 app. Do not clear browser site data or uninstall the application if it contains real data.
2. Merge the extracted package at the repository root, including the hidden `.github` folder, `lib`, `test`, `tools`, `pubspec.yaml`, `web`, and docs. Preserve any platform runners or independent fixes from your working repo. The supplied `.github/workflows/build.yml` now adds release publishing, Android signing and optional Pages deployment. Signing secrets are optional for development prereleases; stable Android releases require them. Debug-signed APKs may not support updates across CI runs.
3. Commit to a test branch and open a pull request, or manually dispatch the existing workflow. The validation job runs dependency resolution, Flutter analysis and tests before builds. Successful build jobs provide Windows portable, Android APK and web artifacts. Download the complete Windows release directory including DLLs and data, not just the EXE.
4. Check the release checklist and test on the isolated demo or a disposable copy of your real database. Do not install over your only live copy until the checks pass. After a successful migration, v1.4 cannot open the upgraded database without restoring its pre-upgrade backup.
5. Once CI resolves dependencies, commit the generated `pubspec.lock` to the repo for reproducible application builds. A lockfile was not generated in the authoring environment.

## Local development (optional)

Dart >=3.12 and a compatible Flutter stable SDK are required. Generate missing native runners with `flutter create --no-pub --platforms=windows,android,ios,macos,linux --project-name fabric_ledger .` on the intended platform, then run `flutter pub get`, `flutter analyze --no-fatal-infos --no-fatal-warnings`, and `flutter test`. Delete the default generated counter widget test if Flutter creates it. For browser development run `dart run sqflite_common_ffi_web:setup` and `flutter run -d web-server --web-hostname localhost --web-port 8080`. The existing `run-web.ps1` and `run-web.sh` scripts automate the browser setup. Use the same browser profile and origin to keep IndexedDB data. Browser data can be lost by clearing site data; export backups regularly.

## What changed

- Global quick action sheet, global search, keyboard shortcuts (Ctrl/Command+K, Ctrl+Shift+N for sale, Ctrl+Shift+P for purchase, Alt+1 for overview, Alt+2 for inventory), searchable fabric selection, recent/favorite fabric ordering, persisted inventory filters and dashboard/report periods.
- Multi-line purchase and sales invoices, raw drafts with no stock effect, post-and-add-another, discount allocation, payment method, named-customer partial payments, outstanding balance and explicit refunds. On mobile the invoice editor is full screen; on larger devices it is a dialog.
- Product metadata (color/pattern/material/width), local PNG/JPEG images, stock batches and roll identifiers, selected-roll costing, timeline, category bulk operations and safe zero-stock archiving. Variants are individual catalog records with unique names, not nested product families.
- Transaction returns and reversals with linked allocations. Explicit return batches preserve original allocated cost. Purchase returns are restricted to the original unsold batch. A full purchase reversal is rejected if any original stock has been sold or adjusted. Returns create accounting movements; refunds are recorded separately in the invoice/contact ledger.
- Advanced dashboard periods, comparisons, animated counters, revenue/profit and net stock-flow charts, bar drill-down, inventory category donut, top/bottom gross profit, actionable stock and margin warnings. Current stock value is not a historical point-in-time value.
- Contact details, purchase/sale histories, supplier prices, payment/refund history, expense records, daily report, operating result, per-batch stock valuation, PDF and XLSX business reports. PDF receipts/invoices are downloadable for printing through a PDF viewer. XLSX includes numeric cells and multiple sheets.
- First-use onboarding card, persistent light/dark theme, reduced-motion-aware transitions, loading placeholders, demo workspace with separate database file, business name/address/phone/logo, invoice prefix and default quantity units, PKR display label.
- JSON backup export and transactionally validated restore, native daily backup with retention (1–30 files), CSV/XLSX opening-stock import, and activity log.

## Storage and accounting rules

Database version 2 uses an additive SQLite migration. Existing products, contacts, batches, sales, allocations and settings remain in the same real database. New invoices, payments, return links, expenses and audit tables are added. Money is stored as integer paisa; lengths as integer millimeters. Default sale costing remains FIFO. Selecting a named roll explicitly uses specific identification (actual cost of that batch). Use one purchase line per physical roll; legacy aggregate batches cannot be automatically split into physical rolls. Discounts on purchase batches reduce their cost basis. Sales discounts reduce revenue. Original cost allocations are preserved, including after returns. Only full payments were tracked implicitly in the previous interface; legacy transactions do not have verifiable payment records and remain unlinked to invoices. No invented payment history is generated.

The new customer ledger allows partial payments only for named customers. Purchases are paid in full. This is included to satisfy the approved outstanding balances and credit-history feature; no separate financing or credit-limit management module is included. A return reduces the invoice net amount; any excess previously settled amount becomes a refund due until the user records it. No actual money moves through the app.

A sale return treats returned fabric as resalable and creates a distinct returned batch; damaged returned material can then be written off. For a return crossing more than one original allocation, returned quantity is matched in original allocation order. No tax/VAT accounting, invoice tax compliance or full accounting ERP is supplied. Operating result is recorded gross profit minus recorded expenses and stock write-offs; not a formal statutory net-income statement.

## Backup and import

Use Settings > Export portable backup for version-2 JSON snapshots. Restore replaces the current workspace only after confirmation, validates table references, allocation quantities and costs, and runs inside a transaction. Demo snapshots cannot restore into real workspaces, or vice versa. Native daily backup files are created in the `backups` directory alongside the app database while the app is open. They are local, not remote or device-loss protection. Browser automatic backups are not included: export JSON manually. A v1 SQLite backup is not a v2 portable JSON file; on native devices use the old file only via a manual database-file recovery with the app closed. Browser database file import is not supplied. Keep external copies.

Opening stock import accepts CSV or XLSX (first sheet) with unique column names: `name`, `quantity_m`, `rate_pkr_m`; optional `sku`, `category`, `roll_code`. New fabric records only; existing names are rejected atomically to avoid accidental duplicate stock. File size <=5 MB, <=5000 rows. Quantity 0 creates a catalog entry without stock. Use plain text/numeric cells, not formulas. Example: `examples/opening-stock.csv`.

## Demo and portfolio use

Settings > Open demo workspace creates an isolated fictional dataset. Demo is labeled in the navigation/header and uses `fabric-demo.sqlite`. Real records remain in `fabric.sqlite`; changes made in the demo stay there. Do not restore a real business backup into demo.

## Verification performed

- Actual SQLite DDL extracted from `lib/store.dart`: fresh schema, populated legacy migration, representative rollback, foreign-key/return references and restore deletion order passed using Python SQLite (`python tools/verify_schema.py`).
- Dart lexical delimiter/string/interpolation checks passed; these do not establish compiler correctness.
- RC1 workflow was verified byte-identical to v1.4; RC2 extends it for distribution.
- Flutter regression tests authored for multi-line rollback, incomplete drafts, discounts, explicit rolls, partial returns, reversal/refunds, stock preservation, backup restore rollback, bulk operations, imports and precision. Existing dashboard tests adapted for added ranking values.

**Not executed here:** `flutter pub get`, Dart/Flutter analysis and compilation, Flutter tests, visual rendering, actual migration in Flutter's SQLite plugin, device file picker/export tests, PDF/XLSX generation, or GitHub Actions. The environment has no Flutter/Dart SDK and no accessible live Fabric Ledger repository. New dependencies are `pdf` and `excel`; dependency resolution is pending CI. Do not treat these checks as a production-readiness certificate. PDFs use built-in Latin fonts and replace unsupported non-ASCII characters; Excel/JSON preserve source Unicode. Direct in-app print dialog is not supplied; print exported PDFs from the device viewer. A small single-user local business is the design target, not concurrent multi-device use.

See `RELEASE_CHECKLIST.md` for feature-by-feature status and the one consolidated release gate.
