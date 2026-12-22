# M7 final report — Dashboard, analytics, and notifications

## Verdict

The Flutter dashboard and notification inbox use the current Gateway contracts. The three tracked dashboard failures passed in the focused regression run. Both features passed live checks against the local Gateway using a fresh disposable shop.

## Dashboard

| Operation | Contract and behavior |
|---|---|
| Dashboard | `GET /analytics/dashboard` supplies order counts, revenue, cost, profit, GST, and the top-product and top-supplier lists. |
| KPI cards | `GET /analytics/kpi-cards` supplies the service KPI groups. The live test also checks the Order KPI at `GET /analytics/services/order`. |
| Period and GST | Both analytics reads carry `shop_id`, explicit dates, and `include_gst`. All Time starts at 1970-01-01 because omitted dates mean the current month on the server. Supplier selection applies to purchase data locally. |
| Detail lists | Reads active-shop Order, Purchase, Product, Inventory, and Supplier routes with zero-based offsets. Shop revenue and profit figures come from Analytics. Current catalog and stock counts use the primary services when data is available because a newly created product was missing from the Analytics snapshot during live testing. |
| Refresh and sync | The header refresh action reloads data. Manual replay returns 503 before a network request because it can duplicate stock movements. |

The service supplies no dashboard series for growth, customer rankings, or all chart breakdowns. Flutter still derives supported secondary detail from the paged source lists. These optional enrichment reads are bounded and can be empty or incomplete if an upstream fails or the page limit is reached. They do not replace the server's headline shop totals. Supplier filtering is client-side because Analytics exposes no supplier query.

## Notifications

| Operation | Contract and behavior |
|---|---|
| Inbox | `GET /notifications/shop/{shop_id}`. Flutter reads the `notifications` envelope and displays shop-wide messages and messages addressed to the signed-in recipient. |
| Read and mark all | `PATCH /notifications/{id}/read?shop_id=...`. Mark all enumerates the matching unread records before applying individual updates so the unread page does not shift during enumeration. |
| Send | `POST /notifications/send` with shop scope, `title`, `user_message`, and optional `recipient_id`. Flutter uses the in-app channel. |
| Delete and clear | Unsupported by the service. Live controls are hidden and repository calls return 501. |
| Updates | The live UI polls the authenticated inbox every 15 seconds. The WebSocket transport is not enabled in the live UI because the Gateway handler has no verified JWT check. Recipient filtering within the inbox is presentation logic. |

## Verification

- `flutter analyze --no-pub`: **no issues found**.
- Focused dashboard, analytics, notifications, and related regression tests: **36 passed**, including the three former dashboard failures.
- Final full Flutter suite: **412 passed, zero failed, two skipped**. The skipped cases are the opt-in M6 and M7 Gateway tests. M7's opt-in test passed separately.
- Live test: **1 passed** against `http://127.0.0.1:8080/api/v1`. Disposable shop `77dc3156-4fbf-49f8-a0a9-a7e10e296500`, sale `ORD-1`. The Flutter repository read one order, ₹100 in revenue, ₹60 in profit, the top product, one catalog product, four stock units after checkout, and the category and recent sale rows.
- Live inbox: a broadcast and a direct in-app notice persisted. Flutter read the message text, marked the direct notice read, marked the remaining notices read, and read back the persisted state.
- Live setup initially received a transient Order Service 503 from its Shop Service dependency. The successful run used a new disposable shop. Fixtures were retained in the development environment.
- Device execution was outside this M7 run. The live checks used the production Flutter repositories, and the standard suite includes widget coverage.

The three baseline failures covered the dashboard request contract, optional enrichment and legacy sync, and All Time/custom date queries. Their replacement assertions cover the actual server responses, explicit date bounds, supported query parameters, optional enrichments, and the disabled sync guard.

Run the opt-in check from `mobile_app` while the local Gateway and upstreams are running:

```powershell
flutter test --no-pub --dart-define=M7_LIVE_TEST=true test/m7_live_gateway_test.dart
```

## Files

- Flutter Dashboard repository, DTO mapper, provider, and header.
- Flutter Notification repository, DTO mapper, provider, and screen.
- Dashboard and Notification contract tests, the Phase 4 and Phase 5 regression fixtures, and `test/m7_live_gateway_test.dart`.
- `M7_API_MIGRATION_ANALYSIS.md` and this report.
