# Fabric Ledger v2.0 release checklist

All eight approved workstreams are bundled into one release candidate. The following are source implementation statuses, not passed runtime acceptance tests. No phases or intermediate production builds are proposed.

| Workstream | Source implementation | Acceptance to run on CI/device |
|---|---|---|
| 1.1 Global quick actions | Floating action sheet | Open from inventory, contacts, reports |
| 1.2 Global search | Search product, contact, purchase and sale rows; detail dialogs | Search exact SKU, name and invoice id |
| 1.3 Searchable selectors | Searchable fabric modal including stock | Pick from a large catalog |
| 1.4 Save/add another | Post and add another, refresh stock | Post two consecutive sales, ensure no duplicate |
| 1.5 Recent/favorite products | Recent ordering and favorite flag/filter | Star and use fabric; verify ordering |
| 1.6 Keyboard shortcuts | Ctrl/Cmd+K, Ctrl+Shift+N/P, Alt+1/2 | Windows, browser and keyboard-enabled tablet |
| 1.7 Adaptive forms | Fullscreen invoice on mobile; dialog on desktop; other forms scrollable | Small phone, keyboard, tablet, desktop |
| 1.8 Persistent filters | Inventory sort/status, dashboard/report date preferences, theme | Restart app and inspect state |
| 2.1 Date filtering | Today, yesterday, rolling 7/30 and custom | Select date ranges with no sales/returns |
| 2.2 Comparisons | Revenue/profit vs preceding equal-length range | Validate zero and negative prior profit |
| 2.3 Interactive charts | Bar tooltip and sales drill-down; category legend opens inventory | Tap chart bucket, inspect actual rows |
| 2.4 Inventory distribution | Animated category donut, current value | Validate totals, uncategorized stock |
| 2.5 Profitability ranking | Highest/lowest gross profit by fabric | Compare with reports |
| 2.6 Purchase/sale trends | Net purchased and net sold lengths | Verify refunds reduce net amounts |
| 2.7 Alerts | Low/out of stock, negative-margin warnings | Restock from alert; navigate to sales |
| 3.1 Product images | Local PNG/JPEG <=1MB | Select, restart, remove, export backup |
| 3.2 Variants | Color/pattern/material/width fields on separate unique catalog records | Test multiple colors of same fabric (unique names) |
| 3.3 Product timeline | Recent 30 stock movements in detail; full stock ledger elsewhere | Check chronological returns and adjustments |
| 3.4 Batch details | Remaining quantity and cost per batch | Buy different rates and sell FIFO |
| 3.5 Adjustments | In/out, reason, chosen roll or FIFO | Reject invalid quantity/reason |
| 3.6 Sorting | Name, stock, value, profit, recent | Verify order and restart |
| 3.7 Bulk operations | Category or archive up to 200 visible fabrics at a time | Atomic rejection of archived stocked fabric |
| 3.9 Physical rolls | Optional unique identifier per purchase line/batch, explicit sale/adjustment selection | Record two rolls, sell from second, check actual cost |
| 4.1 Multi-item transactions | Atomic multi-line invoices | One invalid line must roll back all lines/payments |
| 4.2 Invoices/receipts | Downloadable PDF; viewer printing; business branding | Export PDF on each platform, verify layout |
| 4.3 Reversal | Return remaining original sale quantities; purchase reversal restricted to unsold stock | Repeat reversal rejected; settle refund |
| 4.4 Returns | Partial customer return, unsold supplier return | Validate amounts and no excessive return |
| 4.5 Discounts | Line and invoice discounts allocated in paisa | Verify total, discounted purchase costing |
| 4.6 Payments | Method, partial named-customer sale settlement and explicit refund | Outstanding balance and overpayment rejection |
| 4.9 Drafts | Raw incomplete form drafts, resume/discard, no stock mutation | Save empty quantity and resume later |
| 5.1 Contact detail | Individual contact details and ledger | Open customer/supplier from list/search |
| 5.2 History | Combined contact transactions | Cross-check purchase/sale/return |
| 5.3 Contact stats | Net lifetime values, count and last activity | Test empty contact |
| 5.4 Ledger | Invoice settlement balances, payment/refund events | Partial sale, payment, return, refund |
| 5.5 Supplier pricing | Purchase-rate entries in contact history | Compare same fabric across suppliers |
| 6.1 Daily summary | Today report button, totals and per-fabric amounts | Verify midnight boundary |
| 6.2 Expenses | Add category, amount, note | Reject invalid amount |
| 6.3 Net result | Operating result from recorded gross profit, expenses, write-offs | Reconcile against hand calculation |
| 6.4 FIFO valuation | Product totals and roll/batch detail | Verify discount/return precision |
| 6.5 PDF reports | Summary, sales, purchases, inventory, expenses | Download and print from PDF viewer |
| 6.6 Excel reports | XLSX numeric cells, multiple sheets | Open in spreadsheet viewer, reconcile |
| 7.1 Page motion | Reduced-motion-aware AnimatedSwitcher | Navigate rapidly, check focus |
| 7.2 Skeleton loading | Actual initial data-load placeholder | Open populated database |
| 7.3 Chart motion | Animated counters, bars, donut | Switch periods, dark mode, reduced motion |
| 7.4 Empty states | Material icon/text/next action | Empty catalog, no records, no data in period |
| 7.5 Feedback | Native Material control states, dialogs and snackbars | Validation, error, success, loading |
| 7.6 Responsive | Adaptive table/cards/nav and fullscreen invoice | 360px, 768px, 1200px, rotated tablet |
| 7.7 Demo | Isolated database, labelled demo | Switch back and verify real data unchanged |
| 7.8 Onboarding | Three actionable steps until first purchase; dismiss | Fresh install |
| 7.9 Dark mode | Shared Material palette, persistent theme | Review contrast of all screens |
| 8.1 Profile | Business name, logo, address, phone | Restart and PDF output |
| 8.2 Restore | Portable v2 JSON, transaction validation, workspace guard | Backup then restore; reject corrupted file |
| 8.3 Auto backup | Native daily backup while app runs; browser manual only | Verify file, retention, external copy |
| 8.4 Imports | CSV/XLSX first sheet, new products only, atomic | Valid template, duplicate and malformed row |
| 8.5 Preferences | Invoice number prefix, default quantity unit, PKR display label | Post after changing prefix, ensure older number unchanged |
| 8.6 Activity log | Product/contact, stock, invoice, draft, return, payment, expense, import and restore audit | Inspect after a sequence |

## Release gate (not yet passed)

- Resolve dependencies and run `flutter analyze --no-fatal-infos --no-fatal-warnings` and `flutter test` successfully using the existing CI workflow.
- Successful Windows, Android and web builds; download artifacts. Test same-origin persistence, migration from a disposable v1.4 database, and all critical stock/financial operations including reversal and restore.
- Review phone/tablet/desktop layout, dark mode, input keyboard, file picker, actual PDF/XLSX files and accessible reduced-motion behavior. On web verify downloads and reload persistence. Test native backup retention.
- Retain a verified pre-upgrade backup. Do not declare production readiness until all acceptance checks pass. Known limitations are in README.
