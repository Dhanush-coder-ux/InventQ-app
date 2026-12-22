# M8 final report — Cleanup, live-mode audit, and release verification

The M8 cleanup, repository audit, regression suite, disposable Gateway smoke, and Android release verification passed. The Android session-expiry prompt on first launch and after sign-out was fixed and retested.

## Changes

- Removed the unused legacy endpoint block from `ApiEndpoints`, including old inventory, adjustment cart, shop subscription, utility, and printer paths. Updated the remaining references in Flutter source comments.
- Confirmed that all 14 repository providers select their HTTP-backed implementations when live mode is configured. Mock repositories remain available in the explicit demo mode.
- Product, customer, and supplier custom-field updates now stop on a failed prerequisite read. The product save also requires the product record so the write retains its category scope.
- Debug HTTP logging records method and status or error type. It omits URLs, headers, payloads, and full HTTP errors. The production token provider uses Flutter Secure Storage. Live verification uses temporary memory-only token storage.
- Updated the Flutter README with environment flags, test commands, and Android signing requirements.

## Verification

| Check | Result |
|---|---|
| Legacy route scan | No matches in Flutter source for the audited legacy route families. |
| Repository audit | 14 live provider types verified. |
| Static analysis | `flutter analyze --no-pub` reported no issues. |
| Flutter regression suite | 414 passed, zero failed, three opt-in live cases skipped. |
| Local Gateway smoke | M8 passed with the live compile-time flag. The M6 and M7 live scenarios also passed in a separate run. |
| Production-mode Android release build | Passed. `build/app/outputs/flutter-apk/app-release.apk` (94.7 MB as reported by Flutter). Android signature verification and physical-device installation passed. |
| Android local Gateway smoke | Signed-in flow, clean first launch, sign-out, and a cold relaunch after sign-out passed on an Android 16 emulator and on the physical Android 16 phone with disposable records. |

## Scope and existing limitations

M8 uses the existing Flutter migration roadmap. Optional read enrichments can still leave labels or secondary detail unavailable when an upstream fails. They do not substitute demo records in live mode. Previously documented backend gaps remain explicit, including unsupported deletion operations and manual analytics sync. The M6 native PDF save step remains a separate manual check.

The Android release build uses `APP_ENV=prod` and `USE_MOCK_DATA=false`. With no `android/key.properties`, this project's Gradle configuration signs the local release build with the debug key. Distribution requires the project's release signing credentials.

The first build reused the debug plugin registrant and failed at Java compilation. It also logged Kotlin incremental-cache errors across drive letters. The successful build regenerated plugin registration and used process-local Gradle flags for non-incremental compilation and two workers:

```powershell
$env:GRADLE_OPTS='-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.workers.max=2'
flutter build apk --release --dart-define=APP_ENV=prod --dart-define=USE_MOCK_DATA=false
```

The original APK was installed as an in-place update on a physical Android 16 device (model `24108PCE2I`) on 2026-12-17. The installed `com.inventq.mobile_app` base APK matched SHA-256 `B6EF92282CF3462FF98650B36F61E895814ACE74167C22C1D3DA45EA207AC91C`. This pre-fix artifact is preserved at `build/m8-artifacts/inventq-m8-original-release.apk`.

## Live evidence

The M8 test used the local Gateway with `APP_ENV=dev`, `USE_MOCK_DATA=false`, and the explicit loopback API URL. A fresh shop `05d580bb-0434-40ae-bb2d-ac3ce2b7d453` scoped the disposable records.

The same test also passed with `APP_ENV=prod` and an explicit loopback override, using disposable shop `26f50189-b57b-4da1-a8e2-32691f32abcb`. Both environments exercised local Gateway traffic.

- Account sign-up, credential sign-in, authenticated `/auth/me`, and access-token renewal through the shared refresh interceptor passed. Sign-out cleared the memory-only test session.
- Shop create, list, and update passed. Flutter read the saved digital storefront, catalog categories, sequence prefixes, suppliers, customers, and employees.
- Product create, update, and detail passed. Purchase `0eb790b1-7aba-4391-987c-4f9e4f7c17ce` created stock through the Purchase Service, and Flutter listed the edited purchase. Inventory went from 5 to 6 after a supported stock adjustment, with stock ledger entries present.
- The Utility Service persisted a generated product custom field and returned its saved value. Shop audit-log lookup also succeeded.
- The M6 recheck covered checkout idempotency, payment, stock restore, customer history, and online delivery OTP. The M7 recheck covered live analytics projection and inbox send/read.

A first purchase attempt returned a transient Inventory Service 503 during the build. The successful retry used a fresh shop and did not replay the earlier purchase. See [README.md](README.md) for the opt-in commands.

## Initial Android release smoke against the local Gateway

The original APK uses the production Gateway URL. The on-device local test uses a separate release-mode build with `APP_ENV=prod`, `USE_MOCK_DATA=false`, and `API_BASE_URL=http://127.0.0.1:8080/api/v1`. It was built with the temporary application ID `com.inventq.mobile_app.smoke` and a network policy that allows cleartext only on device loopback. ADB reverse forwarding connected device port `8080` to the host Gateway. The Android source used for the original build was restored after packaging the smoke build.

The smoke APK is `build/m8-artifacts/inventq-m8-local-smoke-release.apk`, SHA-256 `83069E3E9AAB07834CA34025985CB025ECBB266E53D664C077A1F80C010F8541`. The physical Android 16 device installed and cold-launched this build, and its installed base APK matched that hash. The host Gateway recorded app requests through the USB forward. The handset denied ADB tap and keyboard injection.

A fresh install opened a **Session Expired** prompt before any credentials had been entered. On the same launch, the local Gateway returned `401` to unauthenticated dashboard and supporting requests carrying the fallback shop ID `shop_demo_001`. This reproduced on both the handset and emulator. **Restart Session** dismissed the prompt on the emulator and allowed sign-in. The rebuild and retest below verified the fix.

The same smoke APK was installed and checksum-verified on a fresh Pixel 6 Android Virtual Device running Android 16 (API 36, x86_64). The signed-in smoke used a disposable merchant and shop `b13afd5d-e888-4b34-a071-a483f797d8ee`.

| Workflow | Result |
|---|---|
| Sign-in and shop context | The Gateway returned `200` for credential sign-in, and the app selected the disposable shop. |
| Dashboard | The dashboard displayed ₹200.00 in net purchases and one purchase. The Gateway returned `200` for the shop's dashboard and KPI requests. |
| Procurement | The purchase list and detail showed invoice `M8-ANDROID-1797522459`, purchase `7fb817cc-44b4-444a-9df9-8ee6109d2270`, with a five-unit line item at ₹40.00 per unit. The Gateway returned `200` for the detail request. |
| Notifications | The seeded message appeared in the inbox. **Mark all read** changed the unread count from 7 to 0. The Gateway returned `200` for the read updates, and independent readback confirmed `is_read=true` for notification `d91f4ec0-0b73-41a4-b578-e857fcd45c0f` and an empty unread inbox. The app showed **Polling** during the test. |
| Sign-out | The app returned to Merchant Sign In. The **Session Expired** prompt reappeared, and the Gateway recorded another round of unauthorized fallback-shop requests. |

After that run, the original M8 APK remained installed on the phone. The test package and USB port forward were removed from the phone. The emulator was shut down after confirming the signed-out screen. Test records belong to the disposable shop on the local stack.

## Android session-expiry fix and retest

Protected routes now wait for live session initialization. The live dashboard waits for a selected shop before reading Gateway data. The demo dashboard still has a default shop.

A `401` only initiates refresh or expiry handling when the request used the current session's access token. Late responses from signed-out sessions and refresh results for a superseded session no longer reopen the session prompt. An active session with an invalid token and a failed refresh still receives the expiry prompt.

Static analysis of the changed Dart files passed. The full Flutter suite passed with 418 tests and three opt-in Gateway cases skipped. Regression tests covered the protected-route startup gate, anonymous and late `401` responses, and a refresh completing after sign-out.

The Android 16 x86_64 emulator ran the updated `com.inventq.mobile_app.smoke` release-mode APK with a loopback Gateway override and disposable shop `0a43f6e9-0ebc-4585-b91e-b7eec5198961`. Its installed SHA-256 matched the signature-verified artifact `build/m8-artifacts/inventq-m8-session-fix-local-smoke-release.apk`, `FE4D462E6D34114D79C41F5C729D58D4A197E81A8919BB9263A41DDD5D3DF830`.

| Emulator flow | Result |
|---|---|
| Fresh install and cold launch | Merchant Sign In opened without the session-expiry prompt. The Gateway recorded zero requests before sign-in. |
| Disposable sign-in | The Gateway returned `200` for sign-in and the dashboard request for the disposable shop. The app displayed that shop. |
| Sign-out through Settings | The app returned directly to Merchant Sign In. The prompt stayed closed, and the Gateway recorded zero unauthorized or fallback-shop requests. |
| Force stop and cold launch after sign-out | Merchant Sign In opened again without the prompt or unauthorized Gateway traffic. |

The rebuilt production-mode APK is `build/app/outputs/flutter-apk/app-release.apk`, SHA-256 `E5298A08C960296C9E22A97AD36B5FBA0A257A3BA798B49C45B14C5F79891AFB`. The package is `com.inventq.mobile_app` and includes ARM64, ARMv7, and x86_64. Android signature verification passed with the project's local debug signing key. The release build succeeded after regenerating the stale Flutter plugin registrant, which had included the test-only integration plugin.

## Physical-phone follow-up

On 2026-12-18, the rebuilt production APK was installed using Android's in-place update on the physical Android 16 handset (model `24108PCE2I`, ARM64). The installed base APK matched SHA-256 `E5298A08C960296C9E22A97AD36B5FBA0A257A3BA798B49C45B14C5F79891AFB`. The production package keeps its production Gateway URL, so the local-Gateway retest uses the separately installed ARM64 smoke package.

The signature-verified ARM64 smoke APK is `build/m8-artifacts/inventq-m8-session-fix-phone-smoke-release.apk`. Its installed SHA-256 matched `9014DD223B3BF32EDDF0CEA4EF270D7C373049752D9EB8699FC6806AC1606438`. ADB forwarded device loopback port `8080` to the local Gateway. On fresh install and cold launch, the phone displayed **Merchant Sign In** without the **Session Expired** prompt. The Gateway recorded zero requests before sign-in.

The tester signed in with the disposable account and opened shop `188cf01f-3abc-4a8a-a58f-f37161c40276`. The local Gateway returned `200` for both sign-in and the shop's dashboard request. The tester signed out through **Settings**, and a device UI check confirmed that **Merchant Sign In** returned without the **Session Expired** prompt. After a force stop and cold launch, the app stayed signed out and the prompt remained absent. The Gateway recorded no unauthorized or fallback-shop requests during the phone run.

The ARM64 smoke package and its USB forwarding rule were removed after verification. The rebuilt production APK remained installed, and its checksum was verified again after cleanup.
