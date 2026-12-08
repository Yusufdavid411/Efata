# EFATA project handoff

Start here when moving to another machine or handing development to someone else.
This is the project-level record. The linked feature docs and code own implementation
details. Keep production status and device-test evidence distinct.

## Current baseline

- **Mobile and API:** [Yusufdavid411/Efata](https://github.com/Yusufdavid411/Efata),
  branch `master`. The last functional baseline for this handoff is
  `d9f1090be677b9ccf9b0d6d868cf5cd5635392ff` (November 19, 2026), which shipped the
  source for the driver and passenger redesign. This is a source baseline, not a
  claim that the latest APK was installed or that an iOS build exists.
- **Admin:** [Yusufdavid411/Efata-Admin](https://github.com/Yusufdavid411/Efata-Admin),
  branch `main`, deployed separately at [admin.efata.io](https://admin.efata.io).
  Mobile and admin use [api.efata.io](https://api.efata.io). An app repo push does
  not change admin source; a phone receives new app code only through a new build.
- **Next task:** Install the redesign on Android and run the two-role verification
  below. Do not redo the redesign or replace working services based on old screenshots.

## What we are building

EFATA coordinates local and intercity goods deliveries in Nigeria. In the UI the
sender is a **Passenger**; `customer` is still the API/database role. Drivers
deliver the goods; admins review drivers and manage delivery operations.

| Area | In the code today | Not yet proven or not built |
| --- | --- | --- |
| Accounts | Email/password registration, eight-character minimum, branded confirmation, sign-in, Google account chooser and onboarding, profile and logout | Real inbox to app round trip and real existing/new Google-account checks on the latest build |
| Passenger | Pickup/drop-off selection, vehicle selection, immediate and scheduled orders, optional parcel photo, tracking, chat, history, rebooking | Full delivery with two accounts on the redesign build |
| Driver | Licence and vehicle photo for review, document replacement before approval, online/GPS gating, pickup preview, accept/withdraw before transit, start/complete, history and recorded earnings | Approval sync, job discovery, voice guidance, and completion persistence on the latest device build |
| Payments | Cash and bank-transfer flows; recorded earnings are not a withdrawable balance | Card checkout and EFATA Balance are [design only](PAYMENTS_DESIGN.md) |
| Notifications | In-app/local Android chat alerts while running and best-effort review/approval emails | Remote push for a killed app is not implemented; mail delivery and no-replay behavior need device checks |

## What was actually verified

- **November 19, 2026, Dell/Windows:** All 19 Flutter tests passed. Flutter
  analysis had no errors or warnings (six existing info-level lints). The Android
  debug APK built successfully. Wireless ADB refused the connection, so the new
  build was not installed or visually checked on the phone. The saved file was
  `latest apk/EFATA-dashboard-redesign-20261119.apk` in the Dell's old project
  directory; GitHub has its source, not its binary.
- An earlier Google-sign-in APK installed wirelessly and launched on a Galaxy S21+.
  Sixteen backend tests passed at that stage and the live API rejected an invalid
  Google token. A successful real-account login was not observed. An earlier
  production check returned a pending job for an approved driver after the jobs
  query fix. No iOS build or device result was recorded.
- **December 6, 2026:** Production `/api/live` and `/api/health` returned HTTP 200.
  That proves the server and read-role database connection responded, not that
  registration, mail, writes, or trip transitions worked end to end. GitHub and
  the Dell app checkout matched at `d9f1090` before this documentation was added.

## How it fits together

| Location | Responsibility |
| --- | --- |
| [`lib/main.dart`](lib/main.dart) | Flutter startup, theme, routes and Android confirmation deep link |
| [`lib/core/services/efata_session.dart`](lib/core/services/efata_session.dart), [`efata_api_client.dart`](lib/core/services/efata_api_client.dart) | Auth/session and HTTP boundary for the mobile app |
| [`lib/features/auth/`](lib/features/auth/), [`booking/customer/`](lib/features/booking/customer/), [`driver/`](lib/features/driver/), [`tracking/`](lib/features/tracking/), [`chat/`](lib/features/chat/) | Passenger and driver screens, booking, tracking and conversation |
| [`lib/shared/`](lib/shared/) | Theme, shared bottom navigation and live map widgets |
| [`backend/api/`](backend/api/), [`backend/lib/core-repository.mjs`](backend/lib/core-repository.mjs) | Node 24/Vercel handlers and private PostgreSQL access; includes profile, driver availability/location, orders, actions, messages and admin APIs |
| [`backend/vercel.json`](backend/vercel.json), [`backend/supabase/`](backend/supabase/) | `/api/auth` and `/confirm-email` rewrites, database migrations and confirmation template |

Supabase Auth verifies identities behind EFATA's API. EFATA records live in a
private Postgres schema, accessed via TLS with separate runtime and health read
roles. The app does not use a Firebase SDK or a legacy sign-in fallback. Admin
roles are provisioned by a trusted operator, not through public registration.
See the [backend README](backend/README.md) for configuration and migrations.

## Set up and run on another machine

From the repo root, run `git status --short --branch`, `git rev-parse HEAD` and
`git ls-remote origin refs/heads/master` to identify your starting point. Use
Flutter stable with Dart compatible with `^3.10.4`, Java 17, and the Android SDK
and platform-tools. The Dell SDK inventory was Flutter 3.41.9 / Dart 3.11.5.
Use Node 24 for the API. Check `flutter doctor -v` for missing tools or licences.

**Mobile configuration names only:** `GOOGLE_MAPS_ANDROID_API_KEY`,
`GOOGLE_ROUTES_API_KEY`, `GOOGLE_SIGN_IN_WEB_CLIENT_ID`, `EFATA_API_ORIGIN`,
`EFATA_ACCENT_ARGB`. Read keys from authorized project settings. The Android Maps
key is read by Gradle via the shell environment or `android/local.properties`.
The app defaults to the live API; for write tests, use the staging origin.

```sh
flutter doctor -v
flutter pub get
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
flutter devices
flutter run -d "$ANDROID_DEVICE_ID" \
  --dart-define="GOOGLE_SIGN_IN_WEB_CLIENT_ID=$GOOGLE_SIGN_IN_WEB_CLIENT_ID" \
  --dart-define="GOOGLE_ROUTES_API_KEY=$GOOGLE_ROUTES_API_KEY"
(cd android && ./gradlew signingReport)
```

Set `ANDROID_DEVICE_ID` from `flutter devices`. The signing report uses the local
Gradle wrapper generated by Flutter. Add
`--dart-define="EFATA_API_ORIGIN=$EFATA_API_ORIGIN"` after setting the staging
origin; do not pass an empty override. For a saved debug APK, use
`flutter build apk --debug` with the same defines. For USB or already connected
ADB, use `adb devices`; for fresh wireless pairing, use `adb pair HOST:PAIR_PORT`
and then `adb connect HOST:DEBUG_PORT` with the two current phone endpoints.

A new machine's debug key may not match the Dell's. Register the actual signing
SHA-1 for `com.efata.logistics` in Android OAuth and Maps key restrictions. A
differently signed APK cannot update the existing install in place; do not
uninstall or clear its data without approval. The tracked Android release block
still uses debug signing, not distribution signing. iOS needs its own signing,
privacy permissions, Maps setup, and OAuth/deep-link verification.

**Backend configuration names only:** `EFATA_DATABASE_URL`,
`EFATA_READ_DATABASE_URL`, `EFATA_DB_CA_PEM`, `EFATA_SUPABASE_URL`,
`EFATA_SUPABASE_PUBLIC_KEY`, `EFATA_ALLOWED_ORIGINS`, `EFATA_RESEND_API_KEY`,
`EFATA_EMAIL_FROM`, `PORT`. Use an authorized staging project. Use the tracked
[environment example](backend/.env.example) and do not commit real credentials.

```sh
cd backend
npm ci
npm test
npm start
# In another terminal:
curl -fsS http://127.0.0.1:3000/api/live
```

Export the server settings first, or replace `npm start` with
`node --env-file=.env.local scripts/serve.mjs` when using a privately supplied
local env file. The development server is loopback-only. A physical Android can
use `adb -s "$ANDROID_DEVICE_ID" reverse tcp:3000 tcp:3000` and an API-origin
override; the Android emulator can use `10.0.2.2`. Use hosted staging for testing
the confirmation page: the local server does not implement Vercel's
`/confirm-email` rewrite. Apply the tracked migrations in order on staging,
including the vehicle and parcel photo migrations, before testing uploads.

## Decisions to preserve

- **Data:** EFATA intentionally started fresh rather than continuing with the
  imported legacy accounts. Do not reintroduce that runtime or merge accounts
  from client-supplied email. The retired import cleanup migration is historical.
- **Google auth:** Keep the native chooser and browser PKCE fallback. The Web
  client ID is the token audience; it does not make this a web-only flow. Past
  failures included a missing build-time client ID and Android account reauth.
  See [Google sign-in](docs/google-sign-in.md) for signing and provider setup.
- **Email:** Use one branded welcome-and-confirm message via Supabase custom
  SMTP and Resend, then return to Android sign-in via `efata://login`. Driver
  submission and approval have separate, best-effort emails. Approval state is
  refreshed while the app is open; mail failure must not undo it. The sender
  settings were saved; receiving these messages in a real inbox is still a test.
- **Map:** Use the Maps SDK's location indicator and the standard remote driver
  marker; keep pickup/drop-off pins. The consumer Google Maps 3D car is not an
  SDK marker asset. Traffic-aware routes and ETA use the Routes API; an
  approximate fallback is not live traffic. Place suggestions use a bundled
  Nigerian catalog and recents. See [Maps integration](docs/google_maps_integration.md).
- **UI:** One persistent bottom bar per role, with an `IndexedStack` for tabs.
  Open separate detail pages only for drill-down. Keep summaries compact, put
  detailed earnings in Profile, and show one vehicle preview per booking choice.
  Mixer is hidden for new bookings only. See [Theme](docs/app-theme.md) for the
  temporary brand accent and how to change it.

## Machine-local handoff

No unpushed mobile/API implementation was found on the Dell at handoff. An older
Desktop clone at `c5e3e37` and a detached-from-GitHub backend workspace at
`797182c` are not the current source. Four generated desktop plugin entries
only showed line-ending warnings; the local stash had no source delta. Nothing
from them needs porting. Recreate `android/local.properties` for the new machine.
Local Vercel link/auth files and old credential or import artifacts are not
portable project state. Use authorized access to re-create machine setup; never
commit secrets, account records, or historical data exports.

## Next three verification steps

1. **Install and inspect the redesign on Android.** Check both dashboards,
   persistent bottom tabs, profile editing and logout. Tap Continue with Google:
   verify cancel is quiet, an existing account keeps its role/records, and a new
   one enters role selection/onboarding. Check maps render with the Mac signing
   configuration before changing map code.
2. **Test email and driver approval on staging.** Register with a fresh inbox,
   receive branded mail, confirm it, return to sign-in, and log in. Submit and
   replace licence/vehicle documents before approval. Approve in admin; check
   that profile and dashboard update without relogin, both review emails arrive,
   and an approved online driver sees a test pending order.
3. **Complete one delivery with two test accounts.** Book, preview pickup and
   ETA, accept, enable location, start transit, and complete. Verify driver
   movement, ETA, voice, and matching status in both histories and admin. Check
   that a chat alert does not replay after completion or relogin. Keep iOS,
   final brand colors, card/wallet, and remote push separate from this baseline.

## December 8 customer email-change verification

The app requests an email change via authenticated `PATCH /api/me`. The backend
rejects unavailable addresses, asks Supabase Auth to send confirmation, and
keeps the stored profile email unchanged until the identity provider reports the
new verified address. The backend release does not include local mobile UI edits.

The initial backend release deployed, and a controlled email-change request
delivered a message, but the default link sent the browser to localhost. Use
`backend/supabase/change-email.html` for the matching Supabase Auth **Change
email address** template only after the backend landing page is live. The page
handles the first-of-two confirmations without falsely reporting success.
Leave secure email change enabled and do not change the global Site URL or
other templates as part of this rollout. Request fresh links after the template
is updated; previously sent links do not change. Verify the entire flow with
approved test inboxes and check Profile Info after both confirmations.

A controlled email change on the initial deployment succeeded after manual
refresh. This release adds automatic profile refresh, photo editing inside
Profile Info, and an explicit prompt before sending the two confirmations.
It also includes pending app design, Android and navigation changes, and fixes
the compact login overflow found by the full suite. The isolated release passed
26 Flutter and 19 backend tests. Tool-generated lock/config edits are excluded.

## Keeping this current

Before pushing, review this file. Update it in the same change when workflows,
API contracts, migrations, configuration, build commands, or verification status
change. Record the date, functional commit or PR, tested environment/device,
what passed, and what remains unverified. Do not copy private chat transcripts,
credentials, or local machine inventory into Git. See the
[release verification checklist](docs/auth_dashboard_upgrade.md) for deeper checks.
