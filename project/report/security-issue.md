# Security Assessment Report — `flutter_boilerplate`

| Item | Value |
|---|---|
| Repository | `flutter-boilerplate` (remote `origin`, GitHub) |
| Branch reviewed | `bloc` |
| Commit reviewed | `8c12f2c77ea4dd0c5479c95629ec71f96fa3f58c` (clean worktree) |
| Review date | 2026-11-23 |
| Review type | Read-only source, configuration, CI and git-history review (static) |
| Secret handling | No secret values appear in this report. Historical secrets were identified by file type and variable name only. |

---

## 1. Executive Summary

`flutter_boilerplate` is a Flutter mobile client (Android/iOS, plus a default web shell) built with BLoC, go_router, get_it, Dio and Socket.IO. It talks to a REST backend and a Socket.IO server that are **not** in this repository.

Overall the security posture is **weak for production use**, and most of the risk comes from **secrets management and transport configuration**, not from Dart application logic:

1. **Signing material and payment secrets are in git history.** A real Android upload keystore (PKCS#12, base64-encoded), a Google Cloud service-account private key, and a `.env` file with a non-empty `STRIPESCERETKEY` were committed. Both commits can be reached from every local and remote branch (`origin/master`, `origin/bloc`, `origin/test`). Later deletions do not remove them from history.
2. **The real-time channel is unauthenticated by design.** The Socket.IO client sends no credential. It names the sender with a client-supplied user ID and subscribes to predictable per-user and per-chat event names. If the server works with this client, it must be delivering private messages without authenticating the socket, so anyone who knows the IDs can likely read and impersonate.

Other open findings: release builds signed with the debug key (the CI's `key.properties` is never used); CI third-party actions on mutable tags with access to signing and store credentials; disabled code shrinking/obfuscation; password trimming; and an old pinned HTML parser.

**Open totals:** 0 Critical · 4 High · 2 Medium · 1 Low · 2 Informational (9 findings). Eight further findings were resolved and removed (see Remediation Status).

---

## 2. Project Overview

### Technology stack

| Layer | Technology |
|---|---|
| Framework | Flutter (Dart SDK `^3.13.5`; CI uses Flutter `3.47.7`; FVM configured) |
| State / DI / routing | `flutter_bloc` 9, `get_it` 9, `go_router` 17 |
| Networking | `dio` 5.11.1 (+ `pretty_dio_logger`), `socket_io_client` 3.1.6 |
| Storage | `flutter_secure_storage` 11.2.0 (tokens), `shared_preferences` 2.5.6 (profile) |
| Rendering of remote content | `flutter_html` 3.0.0 (with `html` overridden to 0.15.6), `cached_network_image` 3.4.1 |
| Media | `image_picker` 1.2.4 |
| Android | AGP 8.11.1, compileSdk/targetSdk 36, Kotlin, Java 17 |
| iOS | Swift `AppDelegate`, CocoaPods |
| CI/CD | GitHub Actions: Play Store internal track (`flutter-play-store.yml`), TestFlight (`flutter-app-store.yml`) |

### Architecture and data flows

- **Clean-architecture feature modules** in `lib/features/*` (data → domain → presentation): `auth` (sign-in, sign-up, email OTP verification, forgot/reset password, change password), `profile` (multipart profile update), `message` (REST history + Socket.IO real-time chat), `notifications`, `setting` (delete account, remote HTML privacy policy/terms), `onboarding`, `splash`.
- **Core**: `lib/core/network` (Dio client, `AuthInterceptor`, response mapping, multipart builder), `lib/core/storage` (`LocalStorage`: tokens in secure storage, user profile in SharedPreferences), `lib/core/services/socket` (singleton Socket.IO client).
- **Trust boundaries**: device ↔ REST API (`ApiEndPoint.baseUrl`), device ↔ Socket.IO server (`ApiEndPoint.socketUrl`), device ↔ image host (`ApiEndPoint.imageUrl`), on-device storage ↔ other apps and backups, repository ↔ CI secrets ↔ app stores.

### Components reviewed

All 252 tracked files were enumerated. Every Dart file under `lib/` was reviewed for security-relevant behavior; the reads focused on networking, storage, socket, auth data sources and repositories, routing, remote-content rendering and logging. The review also covered `AndroidManifest.xml` (main/debug), `android/app/build.gradle.kts`, `proguard-rules.pro`, `ios/Runner/Info.plist`, `web/index.html`, `pubspec.yaml`/`pubspec.lock`, `.gitignore` files, both GitHub workflows, `.github/workflows/play-store.md`, and the git history of secret-like files across all branches.

---

## 3. Security Findings

### [SEC-01] Android upload keystore committed to git history

- **Severity:** High
- **Confidence:** Confirmed
- **Category:** Sensitive data exposure / Secrets management (CWE-312, CWE-540)
- **Affected File:** `.github/workflows/keystore_base64.txt` (historical content); contributing: `.github/workflows/play-store.md`, `.gitignore`
- **Line Numbers:** `keystore_base64.txt:1` (as of commit `5639900`); `play-store.md:46`; `.gitignore:1-51` (no matching rule)
- **Description:** Commit `5639900` (2026-02-09) added `.github/workflows/keystore_base64.txt` with 3,661 bytes of base64 content. Commit `bb61410` later truncated the file to 0 bytes, but the original blob remains in history. The setup guide tells developers to write the keystore's base64 to that exact tracked path, and the root `.gitignore` does not ignore it. The `android/.gitignore` ignores `*.jks`/`*.keystore`/`key.properties` but not this text file.
- **Evidence:**
  - `git log --all -- .github/workflows/keystore_base64.txt` → `bb61410` (0 bytes), `5639900` (3,661 bytes).
  - The decoded header of the historical blob starts with `30 82 0a b4 02 01 03 30 82 0a 5e 06 09 2a 86 48 86 f7 0d 01 07 01`, the ASN.1 signature of a **PKCS#12 keystore** (version 3, `pkcs7-data`). Only the header bytes were decoded; the key material was not extracted.
  - `git branch -a --contains 5639900` → `bloc`, `master`, `origin/master`, `origin/bloc`, `origin/test`.
  - `play-store.md:46`: `base64 -i android/app/upload-keystore.jks > .github/workflows/keystore_base64.txt`
  - The file is still tracked (empty) at HEAD, so the next person who follows the guide will commit the keystore again.
- **Security Impact:** Anyone with read access to the repository (or any clone or fork) holds the upload keystore. Its store and key passwords are not in the repo, but a PKCS#12 file can be brute-forced offline. With the key and its password, an attacker who also gets Play Console access (or who targets sideloaded or third-party-store distribution) can sign builds that look like legitimate updates. If the repository is or becomes public, exposure is immediate and permanent.
- **Remediation:**
  1. Treat the key as compromised. If Play App Signing is used, ask Google Play support for an **upload key reset** and generate a new upload key. If this keystore is the app signing key itself, plan a key rotation.
  2. Purge the blob from history (`git filter-repo --path .github/workflows/keystore_base64.txt --invert-paths`), force-push all branches, and ask collaborators to re-clone. Check forks and mirrors.
  3. `git rm` the tracked placeholder and add `*.b64`, `*base64*.txt`, `*.jks`, `*.keystore`, `*.p12`, `key.properties` to the root `.gitignore`.
  4. Change `play-store.md:46` so the output goes to the clipboard or a temp file outside the repo (for example `base64 -i upload-keystore.jks | pbcopy`).
  5. Add a pre-commit or CI secret scanner (gitleaks or trufflehog) and enable GitHub secret scanning and push protection.
- **References:** OWASP MASVS-CRYPTO-2 / MASVS-CODE; CWE-312; CWE-540; Android docs "Sign your app → Reset a lost or compromised upload key".

---

### [SEC-02] Stripe secret key committed in `.env` files (git history)

- **Severity:** High
- **Confidence:** Confirmed (a non-empty value was committed); whether the key is live or still valid was **not** verified
- **Category:** Secrets management / Sensitive data exposure (CWE-798, CWE-312)
- **Affected File:** `.env`, `lib/core/.env` and `lib/utils/payment_key.dart` (historical; all now deleted)
- **Line Numbers:** Line 2 (`STRIPESCERETKEY=`) in each historical version; lines 1 and 3 hold `STRIPEPUBLISHABLEKEY` and `STRIPEPAYMENTINTENT`
- **Description:** A `.env` file with Stripe configuration was committed at `lib/core/.env` (commits `d8bc6af` 2025-02-01, `92317ce`) and at the root `.env` (`92317ce` 2025-03-10, `579d84a` 2025-03-24). It was deleted in `c6c9142` (2026-01-06). A Stripe-format secret key also appeared in source at `lib/utils/payment_key.dart` (added `0cbd98b` 2024-07-16, removed `d8bc6af`). Each version has three keys with non-empty values, including `STRIPESCERETKEY`. A file under `lib/` is also a candidate for bundling as an app asset, and a Stripe **secret** key must never be on a client at all.
- **Evidence:**
  - `git log --all -- .env lib/core/.env` lists the commits above.
  - With values redacted, the key names are `STRIPEPUBLISHABLEKEY`, `STRIPESCERETKEY`, `STRIPEPAYMENTINTENT`. A count of non-empty assignments returns 3 for each historical version.
  - Those commits can be reached from `master`, `bloc`, `origin/master`, `origin/bloc` and `origin/test`.
- **Security Impact:** A Stripe secret key grants full API access to the Stripe account: creating charges and refunds, reading customer and payment data, and changing account objects. If the key is a live-mode key and has not been rolled, this is account-level financial compromise. A test-mode key has lower impact, but it still shows that secrets reach the client and the repository.
- **Remediation:**
  1. **Roll the Stripe secret key now** in the Stripe Dashboard (Developers → API keys → Roll key), whether it is test or live, and check Stripe logs for unexpected use since 2025-02-01.
  2. Purge `.env`, `lib/core/.env` and `lib/utils/payment_key.dart` from history (git filter-repo) and force-push.
  3. Add `.env`, `.env.*` and `**/.env` to the root `.gitignore`.
  4. Keep secret keys on the backend only. The mobile client should hold only the publishable key, and PaymentIntents must be created server-side.
- **References:** CWE-798; OWASP MASVS-STORAGE / MASVS-CODE; Stripe docs "Keep your keys safe".

---

### [SEC-17] Google Cloud service-account private key committed in `play-store.md` (git history)

- **Severity:** High
- **Confidence:** Confirmed (structure verified; key validity not tested)
- **Category:** Secrets management / Sensitive data exposure (CWE-798, CWE-312)
- **Affected File:** `.github/workflows/play-store.md` (historical content)
- **Line Numbers:** As of commit `5639900`; removed in `bb61410`
- **Description:** Found during the SEC-01/SEC-02 verification on 2026-11-23. Commit `5639900` (the same commit that added the keystore) put a complete Google Cloud service-account JSON key in the setup guide. It has the fields `type`, `project_id`, `private_key_id`, `private_key` (one 1,752-character line containing `BEGIN PRIVATE KEY`), `client_email`, `client_id` and `token_uri`. The guide names a GitHub Actions service account that gets Play Console release permissions, so this is very likely the `PLAY_STORE_JSON` publishing credential.
- **Evidence:** `git log --all -G'BEGIN [A-Z ]*PRIVATE KEY'` → `5639900`, `bb61410`. Field names were extracted; values were not printed. The commit can be reached from `bloc`, `master`, `origin/master`, `origin/bloc` and `origin/test`.
- **Security Impact:** Anyone with repository access can authenticate as that service account. If it has the Play Console permissions listed in the guide (production release, testing tracks, store presence), they can publish app updates.
- **Remediation:** Delete the key in Google Cloud Console (IAM → Service Accounts → Keys) and create a new one. Update the `PLAY_STORE_JSON` GitHub secret. Review Play Console and Cloud audit logs for activity since 2026-02-09. Purge `.github/workflows/play-store.md` at `5639900` from history together with SEC-01.
- **References:** CWE-798; Google Cloud "Best practices for managing service account keys".

---

### [SEC-04] Socket.IO channel is unauthenticated; sender identity and subscriptions are client-asserted

- **Severity:** High
- **Confidence:** Likely. The client side is confirmed; the server behavior is outside this repository and needs validation.
- **Category:** Broken authentication / Broken access control (CWE-306, CWE-639, CWE-290)
- **Affected File:** `lib/core/services/socket/socket_service.dart`; `lib/features/message/data/datasources/message_remote_data_source.dart`; `lib/main.dart`
- **Line Numbers:** `socket_service.dart:20-30`, `57-68`; `message_remote_data_source.dart:75-78`, `87-91`, `95-98`; `main.dart:31-33`
- **Description:**
  - The socket is built with only transport and reconnection options. No `setAuth`, `setExtraHeaders`, `setQuery` or token is ever sent (`socket_service.dart:20-30`). It is also opened at app start whether or not the user is logged in (`main.dart:31-33`).
  - Outgoing messages carry the sender's identity as a **client-supplied field**: `{'chat': chatId, 'message': text, 'sender': LocalStorage.user.id}` (`message_remote_data_source.dart:77`).
  - Private data is received by listening on **predictable event names** derived from IDs: `user-notification::$userId`, `update-chatlist::$userId`, `new-message::$chatId`.
- **Evidence:** No socket code path references `LocalStorage.token`. The only identity the server can see is whatever the client puts in the payload or the event name. Native mobile Socket.IO has no cookie jar, so there is no implicit credential either.
- **Security Impact:** For the official client to work, the server must accept these events from an unauthenticated socket. If it does, any party who learns or guesses a user ID or chat ID (MongoDB-style IDs are partly predictable, and IDs appear in API responses and image paths) can:
  - read another user's real-time messages, notifications and chat-list updates (cross-user disclosure);
  - send messages that appear to come from any user by setting `sender` (impersonation);
  - post into chats they do not belong to.
- **Remediation:**
  - **Client:** send the access token in the handshake, for example `OptionBuilder().setAuth({'token': LocalStorage.token})` or `setExtraHeaders({'Authorization': 'Bearer …'})`. Connect only after login and reconnect on token change. Remove `sender` from the payload.
  - **Server (required, outside this repo):** verify the token in a connection middleware and bind `socket.data.userId`. Derive the sender from the socket, never from the payload. Check chat membership on every `add-new-message`. Deliver events through server-managed rooms (`socket.join(userId)`, `socket.join(chatId)` after a membership check) rather than global event names the client can choose to listen to.
  - **Validation plan:** against a local or staging server with two dummy accounts, connect a raw Socket.IO client with no auth, listen on `new-message::<chatId of account A>`, and emit `add-new-message` with `sender` = account B's ID. Any delivery or acceptance confirms the issue.
- **References:** CWE-306; CWE-639; OWASP API Security Top 10 2023 API1 (BOLA) and API2 (Broken Authentication); Socket.IO docs "Middlewares → Sending credentials".

---

### [SEC-06] Release builds are signed with the debug key; CI signing configuration is never used

- **Severity:** Medium
- **Confidence:** Confirmed
- **Category:** Insecure build configuration / Code integrity (CWE-1188)
- **Affected File:** `android/app/build.gradle.kts`; `.github/workflows/flutter-play-store.yml`
- **Line Numbers:** `build.gradle.kts:37-46` (specifically `:41`); `flutter-play-store.yml:38-53`
- **Description:** The `release` build type uses `signingConfig = signingConfigs.getByName("debug")`. The CI workflow decodes the upload keystore and writes `android/key.properties`, but `build.gradle.kts` never reads `key.properties` and defines no release `signingConfig`. Every release AAB, from CI or a local machine, is signed with whatever debug keystore the build host has: a freshly generated one on each CI runner, or a developer's `~/.android/debug.keystore`.
- **Evidence:**
  ```kotlin
  release {
      signingConfig = signingConfigs.getByName("debug")
      isMinifyEnabled = false
      isShrinkResources = false
  }
  ```
  A search for `key.properties` in `android/` matches only `android/.gitignore`.
- **Security Impact:** There is no stable, controlled signing identity for release artifacts. Play will reject the upload, and releases signed by an arbitrary developer's debug key can be produced and distributed outside the store without anyone noticing. Debug keystores use the well-known password `android`. The keystore secrets exposed in CI also give no benefit, because they are never used.
- **Remediation:** Add a `release` signing config that loads `key.properties` (store file, store/key passwords, alias). Fail the build if it is missing for release. Remove the `debug` fallback.
- **References:** Android docs "Sign your app → Configure the build process to automatically sign your app"; CWE-1188.

---

### [SEC-07] CI workflows use mutable third-party action tags with access to signing and store credentials

- **Severity:** Medium
- **Confidence:** Confirmed (configuration)
- **Category:** CI/CD supply chain (CWE-829, CWE-1357)
- **Affected File:** `.github/workflows/flutter-play-store.yml`; `.github/workflows/flutter-app-store.yml`
- **Line Numbers:** Play: `:19`, `:23`, `:30`, `:57`, secrets at `:41`, `:46-48`, `:60`. iOS: `:15`, `:19`, `:57`, secrets at `:37-40`, `:48`, `:59-61`
- **Description:** The jobs that handle the Android keystore, keystore passwords, Play service-account JSON, iOS `.p12` and password, provisioning profile and App Store Connect private key use third-party actions pinned to **mutable major tags**: `subosito/flutter-action@v2`, `r0adkll/upload-google-play@v1`, `apple-actions/upload-testflight-build@v1`. Neither workflow declares a `permissions:` block, so `GITHUB_TOKEN` gets the repository default. The iOS job also creates its keychain with an empty password (`:38-42`), and neither job removes the decoded secrets (`cert.p12`, `upload-keystore.jks`, `key.properties`) afterwards.
- **Evidence:** See the `uses:` lines above. There is no `permissions:` key in either file.
- **Security Impact:** If any of these action repositories is compromised, or a tag is moved, malicious code runs with access to every secret in the job. That allows theft of app-store publishing credentials and signing keys, and with them the ability to push malicious builds to users.
- **Remediation:** Pin every third-party action to a full commit SHA (keep the tag as a comment) and keep it current with Dependabot. Add `permissions: contents: read` at workflow level. Use GitHub Environments with required reviewers for `production`. Use a random keychain password and add an `if: always()` cleanup step that deletes decoded key files and the temporary keychain.
- **References:** GitHub Docs "Security hardening for GitHub Actions → Using third-party actions"; CWE-829; OWASP CI/CD Top 10 CICD-SEC-3 and CICD-SEC-6.

---

### [SEC-12] Code shrinking and obfuscation disabled for release

- **Severity:** Low
- **Confidence:** Confirmed
- **Category:** Reverse engineering resilience (MASVS-RESILIENCE)
- **Affected File:** `android/app/build.gradle.kts`; `.github/workflows/flutter-play-store.yml`; `.github/workflows/flutter-app-store.yml`
- **Line Numbers:** `build.gradle.kts:42-43`; `flutter-play-store.yml:53`; `flutter-app-store.yml:53`
- **Description:** `isMinifyEnabled = false` and `isShrinkResources = false`, and the CI builds run `flutter build appbundle --release` / `flutter build ipa --release` without `--obfuscate --split-debug-info`. Endpoint URLs, socket event names and protocol details are easy to recover from the binary.
- **Security Impact:** Makes reverse engineering of the API and socket protocol easier (which raises the exploitability of SEC-04). It is not a vulnerability on its own.
- **Remediation:** Enable R8 (`isMinifyEnabled = true`, `isShrinkResources = true`) with the existing keep rules, and add `--obfuscate --split-debug-info=build/symbols` to release builds (archive the symbols privately).
- **References:** OWASP MASVS-RESILIENCE-3; Flutter docs "Obfuscating Dart code".

---

### [SEC-15] Passwords silently trimmed before submission

- **Severity:** Informational
- **Confidence:** Confirmed
- **Category:** Input handling / Authentication
- **Affected File:** `sign_in_remote_data_source.dart:25`; `sign_up_remote_data_source.dart:37`; `forgot_password_remote_data_source.dart:65-66`; `setting_remote_data_source.dart:23` (all under `lib/features/...`)
- **Line Numbers:** As listed
- **Description:** Password values are `.trim()`-ed before being sent, while `AppValidation.password` (`lib/core/utils/helpers/validation.dart:29-36`) validates the untrimmed value. A password with leading or trailing spaces is stored and checked differently from what the user typed, and the 8-character minimum can be met with whitespace that is then removed.
- **Security Impact:** Small reduction in effective password entropy and confusing behavior. Low security relevance.
- **Remediation:** Do not alter password input. Enforce password policy on the server.
- **References:** NIST SP 800-63B §5.1.1.2.

---

### [SEC-16] Remote HTML rendering with an older pinned `html` parser

- **Severity:** Informational
- **Confidence:** Confirmed (configuration); no exploitable path identified
- **Category:** Dependency hygiene / Remote content rendering
- **Affected File:** `lib/features/setting/presentation/screens/privacy_policy_screen.dart`; `lib/features/setting/presentation/screens/terms_of_services_screen.dart`; `pubspec.yaml`
- **Line Numbers:** `privacy_policy_screen.dart:40`; `terms_of_services_screen.dart:40`; `pubspec.yaml:64-65`
- **Description:** HTML from the API is rendered with `flutter_html` (`Html(data: state.data.content)`). `flutter_html` does not execute JavaScript and no `onLinkTap` handler is wired, so the XSS-style risk is low. The project forces `html: 0.15.6` through `dependency_overrides` to keep the unmaintained `flutter_html` 3.0.0 working, which blocks parser updates.
- **Security Impact:** If the content is tampered with (for example on a compromised device or server), an attacker can show phishing-style content inside the app. Pinning an old parser delays any future security fixes.
- **Remediation:** Serve the content over HTTPS. Consider a maintained renderer (for example `flutter_widget_from_html_core`) and remove the override. If links are added later, allow-list schemes (`https`, `mailto`).
- **References:** OWASP MASVS-PLATFORM-2; OWASP MASVS-CODE-3.

---

## Remediation Status (updated 2026-11-23)

SEC-03, SEC-05, SEC-08, SEC-09, SEC-10, SEC-11, SEC-13 and SEC-14 were fixed and verified on 2026-11-23, so they have been removed from this report. The remaining finding IDs keep their original numbers.

**Verification of SEC-01 and SEC-02 (2026-11-23): not resolved.** Local and `origin` refs are identical (`bloc` `8c12f2c`, `master` `5485177`, `test` `a954946`). The keystore blob (3,661 bytes at `5639900`) and every `.env` version (`d8bc6af`, `92317ce`, `579d84a`) still exist and can be reached from all branches. `.github/workflows/keystore_base64.txt` is still tracked, so the new `.gitignore` rule has no effect on it. Stripe key rotation cannot be confirmed from the repository. The same scan found SEC-17 and a second historical Stripe-format secret key in `lib/utils/payment_key.dart` (`0cbd98b`, removed in `d8bc6af`), which is now covered by SEC-02.

Backend dependency of those fixes: token refresh uses `POST auth/refresh-token` and logout uses `POST auth/logout`. Both paths are assumptions and must match the server.

---

## 4. Risk Summary

| Severity | Number of Findings |
|---|---:|
| Critical | 0 |
| High | 4 |
| Medium | 2 |
| Low | 1 |
| Informational | 2 |
| **Total** | **9** |

| ID | Title | Severity | Confidence |
|---|---|---|---|
| SEC-01 | Android upload keystore committed to git history | High | Confirmed |
| SEC-02 | Stripe secret key committed in `.env` (history) | High | Confirmed |
| SEC-17 | Google service-account key in `play-store.md` (history) | High | Confirmed |
| SEC-04 | Unauthenticated Socket.IO; client-asserted sender | High | Likely |
| SEC-06 | Release signed with debug key; `key.properties` unused | Medium | Confirmed |
| SEC-07 | CI actions on mutable tags with signing secrets | Medium | Confirmed |
| SEC-12 | Minification/obfuscation disabled | Low | Confirmed |
| SEC-15 | Passwords trimmed before submission | Informational | Confirmed |
| SEC-16 | Remote HTML rendering with old pinned parser | Informational | Confirmed |

**Severity rationale:** SEC-02 would be **Critical** if the committed key is a live-mode Stripe secret that has not been rolled. It is rated High because its live/test status and current validity could not be verified. SEC-04 is High because, if confirmed, it fully defeats per-user confidentiality and sender authenticity for messaging.

---

## 5. Security Recommendations

Prioritized remediation plan:

1. **Now (secrets):**
   - Roll the Stripe secret key (SEC-02).
   - Reset or rotate the Android upload key (SEC-01).
   - Delete and replace the Google service-account key, and update `PLAY_STORE_JSON` (SEC-17).
   - Purge `.env`, `lib/core/.env`, `lib/utils/payment_key.dart`, `.github/workflows/keystore_base64.txt` and the `5639900` version of `play-store.md` from all history and branches, force-push, and have collaborators re-clone.
   - Fix `.gitignore` and the `play-store.md` instruction.
   - Turn on GitHub secret scanning and push protection, and add gitleaks to CI.
2. **Before any production release (auth):**
   - Authenticate the Socket.IO handshake, and derive the sender and chat membership on the server (SEC-04).
3. **Build and release integrity:**
   - Add a proper release `signingConfig` driven by `key.properties` (SEC-06).
   - Pin CI actions to SHAs, add least-privilege `permissions`, use protected environments, and clean up secrets (SEC-07).
   - Enable R8 and Dart obfuscation (SEC-12).
4. **Hygiene:**
   - Stop trimming passwords (SEC-15).
   - Replace `flutter_html` and remove the `html` override (SEC-16).
   - Add `flutter pub outdated`, OSV-Scanner and Dependabot to CI.

---

## 6. Areas Not Reviewed

- **Backend REST API and Socket.IO server:** not in the repository. Server-side authorization, rate limiting (login, OTP and reset brute-force), OTP entropy and expiry, password policy enforcement, CORS and security headers could not be assessed. SEC-04 requires server-side validation.
- **Dynamic testing:** no app was built or run, and no traffic was intercepted. All findings come from static source and configuration review and git-history inspection. No live, staging or LAN endpoints (`10.10.26.205`) were contacted.
- **Secret validity:** the committed Stripe key and keystore were **not** tested or decrypted. Only file types and variable names were confirmed, and value checks were limited to non-emptiness. An attempt to inspect key prefixes (to tell live from test mode) was deliberately not completed, to avoid handling secret material.
- **Dependency CVE audit:** no online advisory database (OSV, GitHub Advisories) was queried, so no CVE claims are made. Resolved versions are recorded in Section 2 for follow-up with `osv-scanner --lockfile=pubspec.lock` and `pod outdated`.
- **iOS project internals:** `project.pbxproj` signing settings, entitlements and `Podfile.lock` were not reviewed in depth. Note that `Info.plist` lacks `NSCameraUsageDescription`/`NSPhotoLibraryUsageDescription`, which `image_picker` needs (a functional crash risk, not a security finding).
- **Web target:** `web/index.html` is the default Flutter shell with no CSP. The web build is not part of the CI release path and was not assessed as a deployed surface.
- **Committed build artifacts:** `android/build/reports/problems/problems-report.html` (tracked) and historical `.cxx`/`PIFCache` files were spot-checked for local user paths (none found) but not fully reviewed.
- **Remote fork or visibility status:** whether the GitHub repository is public was not checked. That determines how urgent SEC-01 and SEC-02 are.

---

## 7. Conclusion

The Dart application code is cleanly layered and mostly avoids classic client-side flaws. There is no WebView, no JavaScript execution, no dynamic code loading, logging is gated to debug builds, and no exported components beyond the launcher. The project's real exposure is **operational**: signing material and a payment secret are permanently in git history, and the real-time messaging protocol has no authentication on the client side. Release signing and CI supply-chain hygiene also need work before this boilerplate is used for production apps.

Rotating the exposed secrets and authenticating the socket channel (with matching server-side checks) would remove the four remaining High findings. Doing so would make this a reasonable starting point for new projects.
