# EFATA project handoff

Start here when moving to another machine or handing development to someone else.
This is the project-level record. The linked feature docs and code own implementation
details. Keep production status and device-test evidence distinct.

## Current baseline

- **Mobile and API:** [Yusufdavid411/Efata](https://github.com/Yusufdavid411/Efata),
  branch `master`. The latest functional source baseline is `4e97bf9`
  (December 8, 2026). Its `backend/` deployed on Vercel and serves
  [api.efata.io](https://api.efata.io). GitHub source and a Vercel deployment
  do not update installed phone apps. The debug app was checked on the Pixel
  emulator; no iOS release or updated physical-device installation was verified.
- **Website:** [Yusufdavid411/efata-website](https://github.com/Yusufdavid411/efata-website),
  a separate repository and Vercel project. The mobile/API push does not change it.
- **Admin:** [Yusufdavid411/Efata-Admin](https://github.com/Yusufdavid411/Efata-Admin),
  branch `main`, deployed separately at [admin.efata.io](https://admin.efata.io).
  Mobile and admin share the Efata API.
- **Next checks:** Retest fresh emails after the send limit clears, then verify
  Android road routing with a real two-role trip and a configured Maps/Routes build.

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

## December 8 release: verified changes and decisions

### Mobile design and profile

- Use the shared [palette](lib/shared/theme/efata_palette.dart) and
  [corner styles](lib/shared/theme/efata_corners.dart) rather than repeating
  display values. Keep passenger and driver dashboards organized around their
  main actions. Use a floating robot icon instead of a literal “AI” badge;
  that icon marks the assistant entry, not additional AI capabilities.
- Keep the EFATA sign-in heading centered, Google above email sign-in, and
  sign-in controls scrollable on short screens. Signup and role selection
  were refreshed without changing the account-role boundary.
- Profile Info shows the round avatar and registered name, uses the existing
  camera/gallery action, and fetches the current record on opening or manual
  refresh. Name saves update both views. The camera/gallery choice was tested;
  successful live photo upload was not independently verified in this release.

### Road routing and navigation

- The [shared live map](lib/shared/widgets/app_live_map.dart) requests the
  pickup-to-drop-off road route and a separate live driver-to-next-stop route.
  Before pickup, the next stop is pickup; once underway it is drop-off. The
  [driver navigation view](lib/features/driver/driver_voice_navigation_screen.dart)
  supplies the pickup and drop-off waypoints as appropriate. Do not substitute
  a straight line and present it as a road route. Show unavailable when Google
  does not return one, and label approximate ETA honestly.
- Keep distinct pickup, drop-off, and live position indicators. The exact
  animated 3D car from the consumer Google Maps app is **not** a delivered
  asset; use SDK-supported position indicators and marker fallbacks. Verify
  real movement, both route legs, ETA and voice on a live controlled trip.

### Email change and production verification

1. After entering a new address, the passenger sees both addresses and an
   explicit **Send confirmation emails** action. Cancel sends nothing; repeat
   taps while sending do not start another request.
2. Authenticated `PATCH /api/me` requests confirmation through Supabase Auth.
   Keep the current address until Auth reports the verified new one. Preserve
   secure email change: both old and new inboxes must approve.
3. The production **Change email address** template was saved and reloaded in
   Supabase. It has a short sentence naming the new address, the **Confirm new
   email address** link immediately below, and one short safety line. The link
   targets `https://api.efata.io/confirm-email?flow=email_change` and carries
   Supabase's one-time token hash. Previously sent emails do not change.
   The repository's [template source](backend/supabase/change-email.html) is
   the earlier, longer version with the same link; sync that file with the live
   copy in a future approved code release. Do not alter global redirect settings
   or other Auth templates for this flow.
4. The [landing page](backend/lib/confirm-email.mjs) does not verify on a GET
   (email scanners may visit links). A deliberate confirmation shows either
   **One more step** for the other inbox, **Email address updated**, or a useful
   invalid/expired message. Refresh Profile Info after both confirmations.

**Evidence:** The combined source passed 26 Flutter and 19 backend tests.
One earlier two-inbox test updated the app after manual refresh even though
the old landing page went to localhost. The new production route and saved
template were verified separately. The fresh-template test hit HTTP 429 on
the send step; the specific Supabase limit and exact reset time are unverified.
Do not weaken security or spam retries. Confirm delivery to both controlled
inboxes, the first/second landing states, and automatic refresh before calling
the new email flow fully verified.

### Roadmap boundaries

The existing [transport roadmap](TRANSPORT_ROADMAP.md) and
[payment design](PAYMENTS_DESIGN.md) are planning references, not proof of
merchant, union, or settlement decisions. Do not infer new operating roles,
money splits, or payment terms from those earlier drafts.

## Keeping this current

Before pushing, review this file. Update it in the same change when workflows,
API contracts, migrations, configuration, build commands, or verification status
change. Record the date, functional commit or PR, tested environment/device,
what passed, and what remains unverified. Do not copy private chat transcripts,
credentials, or local machine inventory into Git. See the
[release verification checklist](docs/auth_dashboard_upgrade.md) for deeper checks.

### Driver inspection release

The driver profile API stores vehicle documents, photos, and inspection
findings. Staff review targets a specific submission revision and a new
approval requires a passed inspection, including a verified licence.
The additive inspection migration was applied to the production Efata
database and its three columns were verified. The matching admin UI is
maintained in Efata-Admin. End-to-end submission and staff approval with
controlled driver data still need verification.

## Interstate catalog release (2026-12-11)

Admin can register interstate passenger and cargo operators with a park and
publish passenger departures. Passenger and cargo discovery remain separate.
Browse-only mode does not require seat holds. The protected catalog migration
was applied to production. The scoped backend passed 23 tests and the Admin
lint and production build passed. This also records the driver operating
region and inspection changes already on production. Unrelated local matching
and support changes, mobile app-store release, merchant sign-in, cargo quotes,
and paid booking are outside this release. Verify an authenticated Admin and
Android walkthrough separately.

## Admin Users and refresh protection

The Admin Users list is limited to customers and drivers, including CSV
exports. The Users API excludes admins before pagination. The existing
transactional guard rejects attempts to suspend or reactivate an admin.
Admin now restores its browser session via a secure same-origin cookie after
refresh, and preserves the open dashboard section. Existing memory-only
sessions need one sign-in on rollout. Tested with synthetic accounts only.

## Ride service production release (December 17, 2026)

Production-based release adds Admin-controlled ride prices, five-minute
server-routed quotes, idempotent passenger bookings and class-aware
nearby-to-statewide discovery/acceptance. Availability shares the ride-booking
function through a rewrite to stay within the project's function allowance.
The ride and ride-class schema additions and driver payment destination were
applied successfully through the live SQL editor. Existing records remain.
Requires EFATA_GOOGLE_ROUTES_API_KEY and Admin-published rates. The isolated
release backend has 29 passing tests; Admin lint/build checks passed before
publishing. Live quotes and bookings must be checked after server routing is set.

The existing Routes-only Google key was saved as the production secret
EFATA_GOOGLE_ROUTES_API_KEY in Vercel. No Google key restrictions were changed.

## Dashboard notifications, email identity and trip controls (December 17)

Passenger and driver dashboards include a notification bell backed by authenticated
GET /api/me?notifications=1. Driver review updates are derived from the driver's
own admin audit records, pending submission status and owned trip records.
PATCH /api/me with notificationsReadBefore saves a server-validated read cutoff
inside account preferences, so read state follows the account across devices.
No new database table is needed. This is an in-app feed refreshed while the app
is open; remote push to a terminated app remains separate.

Company email now includes the existing official mark, EFATA Technologies sender
name, EFATA subject prefix, preview text, HTML and plain-text versions, action
and footer. Driver corrections include the staff note and link to verification.
Staff status/failed inspection writes trigger best-effort mail after commit;
email failure does not undo a review. Public /api/live?asset=logo serves the
brand image for auth templates. Supabase Confirm sign up and Change email address
templates were saved with matching branding and existing confirmation URLs.
No real recipient email delivery has been tested for this version.

The primary Start ride/Start trip action is near the top of the draggable job
panel. Start requires an actual current position before changing trip state,
then opens the existing native Google Navigation UI and streams driver location
to the API. Additional photo/withdraw controls live under details. Native
navigation uses Google's own location indicator; the consumer Maps custom car
is not a Maps SDK marker asset. Physical movement/passenger synchronization
still needs an authenticated two-device field test.

Email/Google sign-in includes the EFATA location explanation with Later. Later
suppresses automatic permission requests until an explicit location action.
Interstate discovery is headed Parks near you and retains automatic GPS-based
state discovery with manual fallback. Service tiles now have white translucent
blurred surfaces with dark text, and driver earnings has a white glass treatment.
Verification banners link to setup and display staff correction notes in red.

Verification: all 62 Flutter tests passed; targeted and whole-app analysis found
informational diagnostics only. The production-based backend's 30 tests passed.
An isolated PostgreSQL check verified feed ownership and persistent read state
alongside ride pricing, booking and matching. The updated APK build and live
notification read still require completion before claiming a device walkthrough.

The account email templates were saved successfully in live Supabase. Backend
675438d deployed the notification feed, correction mail and logo endpoint.
The public logo returned HTTP 200 image/png; the notification endpoint rejected
unauthenticated access with HTTP 401. The ARM64 Android debug APK built. The
62-test Flutter suite passed after updating the card contrast expectation for
white glass; native navigation and physical movement still need a field test.

## Dispatch map booking and driver service eligibility
Dispatch now opens the shared map booking screen restricted to motorcycle
options, with payment, schedule, fare and server booking. Admin pricing supports
dispatch as a distinct class. Migration 20261217000100_dispatch_service expands
class constraints and classifies existing standard profiles by vehicle type;
it was applied in production via Supabase SQL Editor (Success). Vehicle changes
assign Car to standard, motorcycles to dispatch and goods/bus vehicles to no
passenger ride class. Executive remains Admin-assigned. Registration vehicle
setup shows Rides/Send choices and explains merchant-operated interstate travel.
Availability returns at most 20 approximate, anonymous same-state eligible
vehicle positions; the booking map refreshes them every 15 seconds. Pickup
estimates use routing from the nearest observation when available. Map headings
RIDES/SEND/TRAVEL are white; glass card fill is 46% opaque.
Validation: six pricing/matching unit tests passed. Isolated PostgreSQL verified
dispatch migration, fare, anonymous positions, booking and class isolation.
Whole app analysis found no errors/warnings (existing informational diagnostics).
Remaining: smoothly interpolated 3D vehicle sprites, promotions, and the full
video-inspired pickup-confirmation animation have not been completed.

## Vehicle artwork, map motion, promotions and pickup confirmation
Original transparent vehicle artwork generated with image_gen now lives in
assets/vehicles for Standard, Executive and Dispatch. It is used by dashboard
shortcuts, fare choices and flat map markers. Vehicles interpolate between
received approximate observations over three seconds; new observations arrive
every 15 seconds, so this is observed-position smoothing, not road-snapped live
navigation. No fabricated drivers or synthetic movement are inserted.
Pickup review now zooms to the pickup and animates a transparent-barrier
confirmation panel; Change pickup returns to the inline pickup editor.
Promotions are per ride class, automatic, with percentage, a maximum naira
discount and expiry configured in Admin pricing. Quotes retain original fare
and discounted fare for their five-minute validity. There is no redemption
count or coupon-code support in this version. A booking retains at least one
kobo because orders require a positive amount. Promotions default to disabled.
Migration 20261217000200_ride_promotions applied successfully in production.
Six backend unit tests passed. Isolated PostgreSQL verified capped discount,
disabled promotion, dispatch booking and class isolation. Of 62 Flutter tests,
only an obsolete motorcycle-icon assertion failed after artwork replacement;
removing it left both targeted grid tests passing (other 61 already passed).
Admin Vite build passed. Emulator Pro was restarted with SwiftShader after a
saved-state/window problem; identical saved positions were separated in its
window settings. APK install and final device checks are recorded separately.

## Inspection submission and approved vehicle protection
Inspection saving checks existing/replacement vehicle documents independently of name/phone profile completion. Missing contact details still affect account profile completeness, but do not block saving vehicle evidence. Approved vehicle evidence changes return vehicle_inspection_locked; Admin must reopen verification before edits. Omitted licence fields retain the existing licence.
Validation: all 33 production-backend tests passed. Production deployment and live account diagnosis are checked separately. No schema migration required.

## Website contact inbox

Apply the passenger support migration if it is missing, then apply `20261217000300_website_support.sql` before deploying the support endpoint.
Set the server-only `EFATA_WEBSITE_CONTACT_SECRET` on the API project to key
rate-limit sender hashes. Website inquiries appear under Admin Support with the sender's name
and email. Existing customer tickets still require a signed-in account. Reply to website visitors via their email address. The release passed 34 locally
run backend tests. Both web builds and lint passed. Both migrations were applied in production through the Supabase SQL editor after
explicit authorization. The production form and inbox still require an end-to-end
check after rollout.
## Admin trip history and shared public naming
Driver GPS updates append server-timestamped samples, at most once per 15 seconds, to assigned accepted/inTransit orders in existing legacy_data.trackingHistory (bounded to newest 10,000 samples). No schema migration required. Admin-authorized tracking returns recorded history; other roles receive no history. Completed/canceled trips never expose a driver's subsequent current position. Previously unrecorded trips have no retroactive trail. api/live?config=brand supplies public Passenger/Driver display labels; internal customer role identifiers stay compatible. Production rollout remains to be verified.
