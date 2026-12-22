# M7 API migration analysis

M7 covers the Flutter analytics dashboard and notifications, as defined in the existing Flutter migration roadmap. The three recorded M6 dashboard failures reproduced before the first M7 edit.

## Dashboard

| Workflow | Current Flutter behavior | Verified contract |
|---|---|---|
| Dashboard totals and rankings | Sends a trailing slash and passes the response to a legacy overview mapper | `GET /analytics/dashboard` accepts `shop_id`, `start_date`, `end_date`, and `include_gst`. It returns `summary`, `top_selling_products`, `top_revenue_products`, and `top_suppliers`. |
| Service cards | Fetches legacy order, purchase, inventory, and supplier lists and swallows request errors | `GET /analytics/kpi-cards` and `GET /analytics/services/{service_name}` accept the same filter fields. React combines dashboard totals and service cards. |
| All Time | Omits dates | Omitted dates default to the current month. Flutter needs an explicit date range for All Time. |
| Supplier filter | Sends `supplier_id` to the analytics endpoint | Analytics has no supplier parameter. React filters purchase records by supplier for purchase-specific views. |
| Manual sync | The legacy action attempted a write | React disables analytics sync before making a request because replay can duplicate stock movement totals. Flutter now returns an explicit 503 with no HTTP request. |

The server summaries should drive totals. Map the flat response and service KPIs into the existing Flutter models, preserve errors on required reads, and distinguish any fallback data from full-shop totals. Update the obsolete test assertions once the dashboard reads are migrated.

## Notifications

| Workflow | Verified contract |
|---|---|
| Inbox | `GET /notifications/shop/{shop_id}` with optional `recipient_id`, `unread_only`, `limit` (1–200), and zero-based `offset`. |
| Mark read | `PATCH /notifications/{notification_id}/read?shop_id=...`. Mark all requires iterating over unread items because there is no bulk route. |
| Send | `POST /notifications/send` with `shop_id`, `title`, `user_message`, and optional `recipient_id`, `event_type`, `channel`, and `detailed_content`. |
| Delete and clear | There are no matching backend routes. |
| Live updates | Gateway exposes `/ws/notifications/{shop_id}`. The socket handler reviewed here does not validate JWTs. Use authenticated REST polling as the initial delivery path pending a verified socket authorization contract. |

Next, migrate notification DTO mapping and shop scope, then verify inbox, unread counts, and supported writes with a disposable Gateway shop. Verify dashboard reads with an authorized role against the same Gateway and rerun the cross-feature and full Flutter suites.

Sources are the local Analytics and Notification Service routes, Analytics Business Service, Gateway, React analytics client and dashboard, and the existing Flutter migration roadmap.
