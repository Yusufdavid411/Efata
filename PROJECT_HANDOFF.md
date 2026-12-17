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
- **Next task:** Sign in to the Android debug build and run the two-role verification
  below. Do not redo the redesign or replace working services based on old screenshots.

## What we are building

EFATA is a passenger, driver, and transport platform for Nigeria. The current
production foundation handles goods delivery; local ride-hailing and intercity
transport are being built as separate service flows. In the UI the rider or sender
is a **Passenger**; `customer` remains the API/database role. Drivers deliver goods
and can be matched to rides only when they are approved, online, and eligible for
the requested ride class. Admins review drivers and manage operations.

| Area | In the code today | Not yet proven or not built |
| --- | --- | --- |
| Accounts | Email/password registration, eight-character minimum, branded confirmation, sign-in, Google account chooser and onboarding, profile and logout | Real inbox to app round trip and real existing/new Google-account checks on the latest build |
| Passenger | Pickup/drop-off selection, vehicle selection, immediate and scheduled orders, optional parcel photo, tracking, chat, history, rebooking | Full delivery with two accounts on the redesign build |
| Driver | Licence and vehicle photo for review, document replacement before approval, online/GPS gating, pickup preview, accept/withdraw before transit, start/complete, history and recorded earnings | Approval sync, job discovery, voice guidance, and completion persistence on the latest device build |
| Payments | Cash and bank-transfer flows; recorded earnings are not a withdrawable balance | Card checkout and EFATA Balance are [design only](PAYMENTS_DESIGN.md) |
| Local rides | Passenger dashboard and in-page map/location flow are being built as a separate taxi experience; authenticated nearby-to-statewide availability is implemented | Ride fares, booking persistence, scheduling lifecycle, payment collection, and dispatch are not yet production features; driver-class migration and staging verification remain pending |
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

## Keeping this current

Before pushing, review this file. Update it in the same change when workflows,
API contracts, migrations, configuration, build commands, or verification status
change. Record the date, functional commit or PR, tested environment/device,
what passed, and what remains unverified. Do not copy private chat transcripts,
credentials, or local machine inventory into Git. See the
[release verification checklist](docs/auth_dashboard_upgrade.md) for deeper checks.

## Driver vehicle inspection

New approvals require a driver application and a passed physical inspection.
Drivers add a VIN, vehicle details, document expiration dates, odometer, five
vehicle photos and an acknowledgement in Vehicle inspection. VIN details are
entered manually. The API stores each submitted set with a new revision and
clears the earlier review when vehicle evidence changes. Existing approved
drivers retain approval until vehicle evidence changes or they submit again.

Apply `20261210000100_driver_inspection.sql` before accepting submissions.
The existing admin drivers API returns `inspectionSubmission`,
`inspectionRevision` and `inspectionReview`. An authorized admin records
findings through `POST /api/admin-action` with action `driver-inspection`,
the driver `targetId`, current `revision`, the boolean `checks` defined in
`backend/lib/driver-inspection.mjs`, and a note. A failed inspection moves the
application to rejected. A pass enables the existing approval action. The
reviewer identity is taken from the authenticated session. The separate admin
frontend groups driver details, licence, vehicle evidence, and staff checks
in the Driver Applications drawer. The app displays the licence review result
from staff. A NIN verification provider and its data-handling flow are pending. Verify on staging with a fresh
driver application, a failed review/resubmission, and a passed review/approval
before deploying the gate.

December 10, 2026 local verification: all 20 backend tests passed. Targeted
Dart analysis reported info-level diagnostics only. The inspection migration
and approval flow still need a staging database and Android device check.

## Passenger support

Help & Support opens an in-app automated chat and lists answers for tracking,
delivery issues, booking, cancellations, payments, account access, and safety.
The first version uses built-in answers and keeps the conversation in memory.
Order chat remains available from delivery details. Staff handoff, case
tracking, and an online AI provider are pending. The six targeted support and
passenger profile Flutter tests passed locally on December 10, 2026.

### Staff support and Profile shortcuts

Passenger Profile has direct support-chat and settings shortcuts alongside the
existing entries. Help & Support adds delivery reports, My support requests,
and Talk to Efata staff. Reports link a passenger-owned delivery to a request
with an optional set of up to three private photos. Staff can reply and resolve
requests from the Support tab in Efata Admin. Passengers read updates and reply
in My support requests. The automated chat still answers from built-in help
content and can open the staff request form.

Apply `20261210000200_passenger_support.sql` before deploying `/api/support`
and the Admin and mobile clients. The endpoints require a passenger or admin
session. A local PostgreSQL and HTTP round trip verified private request
ownership, photo attachment, retry deduplication, replies, and resolution.
Seven targeted Flutter tests passed. The Admin production build and lint
checks passed locally. Production rollout and a live staff response test
are pending.

## Interstate transport catalog and driver matching

The passenger dashboard has service tiles and three bottom tabs. Delivery
overview moved to Orders. The website's forest green `#124B40` is the default
mobile accent. Driver availability moved into the dashboard header. Available
delivery jobs use a fresh location, the same Nigerian state, and a 35 km radius,
with the rule checked again when accepting a job.

The first transport slice has separate passenger and cargo catalog screens,
state and destination filtering, park markers, and staff forms for registering
parks and publishing passenger schedules. Apply
`20261210000300_transport_catalog.sql` before enabling it. Merchant sign-in,
live seat inventory and payments, cargo quotes and operator conversations are
pending. See [the interstate pilot design](docs/interstate-merchant-pilot.md).

All 22 backend tests passed. A local PostgreSQL probe verified the matching
rules and separate catalogs. The Admin build and lint passed. Flutter ran
28 passing tests and reported a layout overflow in the Google sign-in screen.
The transport UI and road routing still need an emulator walkthrough.

Passenger and cargo catalog browsing works with checkout disabled without
requiring the seat-hold migration. Only passenger listings fetch departures.
The backend suite and isolated PostgreSQL catalog and seat-hold probes passed:
staff registered synthetic passenger and cargo operators, passenger discovery
returned the sample departure, and cargo discovery stayed separate. Admin
browser and mobile emulator walkthroughs and production rollout remain pending.

## Compact dashboards and passenger booking pilot

Passenger service cards use neutral surfaces in three columns. Driver home
keeps earnings and availability near the top, enlarges the online map, and
groups current and nearby jobs below it. Departure review shows available
seats and estimated totals for one seat, two seats, or the whole vehicle.

Apply `20261211000100_transport_holds.sql` after the catalog migration.
`EFATA_TRANSPORT_PILOT_HOLDS=1` is for the isolated pilot environment.
Holds are temporary, have server-calculated totals, and do not collect payments
or confirm tickets. The targeted Dart check reported no errors or warnings.
A local PostgreSQL probe verified pricing, retries, capacity conflicts, expiry,
and whole-vehicle holds. Hosted checkout and payment confirmation are pending.

## Driver verification steps

Driver Profile links to a single Driver verification screen with separate
driver details, phone, email, vehicle inspection, NIN and face steps. Driver
details can be saved independently and include a declared country and state or
region. The declared operating region is visible in Admin. Live job matching
still uses the driver's recent GPS position. Apply
`20261211000200_driver_base.sql` before deploying writes for the operating
region. Driver email changes use the existing Supabase confirmation-link flow.

Vehicle inspection now saves the licence, plate, type, document dates,
photos and vehicle details together. Ready for inspection sends the evidence to
staff review. Motorcycles skip the cabin photo and cabin fields. Admin groups
contact checks, identity evidence and vehicle inspection. SMS OTP, NINAuth and
face-video verification remain pending provider integration. Profile has
shortcuts to driver help articles and Settings.

An isolated PostgreSQL check verified independent driver details, state
normalization and the Admin readback. The motorcycle evidence test passed, and
the Admin production build and lint passed. Production rollout and real inbox
verification are pending.

The driver-only production release was promoted on December 11, 2026 after
applying the operating-country/region SQL in Supabase. The API health endpoint
and Admin homepage responded successfully. The release was assembled from the
previous production source plus the driver-specific changes, leaving unrelated
local support, transport and matching changes out of the deployment. Both
emulators and the refreshed Admin browser prompted for sign-in. A new
authenticated emulator submission and live Admin readback are pending.

The post-deployment Admin check showed Driver Details, Contact checks, Driver
Identity with the existing licence attachment, Vehicle Inspection, and Staff
Review in one record. The signed-in Pixel driver had an in-transit job and an
existing pending record. No synthetic documents were submitted to that account.
Vercel confirmed removal of the temporary automation bypass.

## Ride option screen (December 16)

The ride map keeps Standard ride and Efata Executive options visible when fare
loading fails, and shows each class's online-driver count/search result from the
state-wide availability endpoint. A class with no eligible online drivers is
disabled. The bottom request/schedule action remains visible in the review
panel, but stays disabled until a real fare quote is available. The client
requests `/api/ride-booking` for quotes and booking; that handler and the
admin-managed local-ride fare configuration are not present in this repository,
so the UI must not invent prices or submit a ride until those backend pieces
exist. The screen distinguishes a missing server route from a connection
failure and hides Retry when the server route or fare configuration is missing.
This local UI change was analyzed with Dart; it has not been built or checked on
an emulator.

## Merchant, cargo quote, and ticket test pilots (December 11)

The live catalog remains separate; these changes are local and not deployed.
Admin-issued one-time codes bind a confirmed Supabase email and identity to an
active operator and park. The cargo flow lets a customer send load and route
details and read the price a staff member submits. Payment is not part of a
cargo quote. Apply merchant and cargo migrations only in an isolated pilot and
set `EFATA_CARGO_QUOTES_PILOT=1` and `EFATA_MERCHANT_ACCESS_PILOT=1` there.
Production is explicitly blocked. Admin development enables the invite form
with `VITE_EFATA_MERCHANT_PILOT=1`; the separate portal is at `/merchant/`.
Add the local Admin origin to `EFATA_ALLOWED_ORIGINS`. An operator needs a
confirmed Efata email/password identity; the API issues a code but does not
email it. A real company login with Supabase has not been exercised.

Passenger tickets use a time-limited hold, hosted Paystack test checkout, and
server-side verification before confirming seats. A matched successful payment
after inventory has been released goes to reconciliation. Set
`EFATA_TRANSPORT_PILOT_HOLDS=1`, `EFATA_TRANSPORT_PAYSTACK_TEST=1`,
`EFATA_PAYSTACK_TEST_SECRET_KEY`, and an HTTPS
`EFATA_TRANSPORT_PAYSTACK_CALLBACK_URL` only in the isolated pilot after applying
the hold and payment migrations. The endpoint rejects live secret keys and
production. No test or real Paystack account transaction, live email invite,
refund, operator payout, or app-store rollout was performed.

Local verification: 29 backend tests and three targeted Flutter widget tests
passed. An isolated PostgreSQL/HTTP run verified cargo request deduplication,
customer separation, and park-scoped price replies. Merchant invite/revocation
and hosted checkout were exercised with fixtures; Admin lint and build passed.
The proposed public sign-in hostname is `partners.efata.io`, not provisioned.


## Passenger map and upcoming-trip dashboard (requested Dec 11)

- On Interstate travel and cargo maps, with permission, show the passenger’s
  location distinctly from registered nearby company/park pins. Keep manual
  state browsing available when permission is off. The small map should open
  full screen for easier exploration. Let the passenger pick a park, highlight
  that exact terminal, and see a road route plus an estimated travel time from
  their location. If the route provider cannot return a time, say so instead
  of inventing one. Keep existing approximate discovery location handling.
- Once a passenger has a confirmed scheduled booking, show an Upcoming trip
  card automatically on the passenger dashboard. Show the company/park,
  departure date and time, and a way to get directions to the booked park.
  A selection, unpaid hold, or failed payment is not a confirmed booking.
- The card opens a dedicated booking page. Put company announcements and
  passenger–company communication here, restricted to that booking and
  authorized participants. Keep the card active until the trip completes
  or the booking expires; then remove it from the active dashboard. Keep
  historical booking and communication records rather than deleting them.
  Archive/notification policy and handling of cancellation can be confirmed
  during the booking implementation. This workflow is separate from local
  delivery updates, cargo quote replies, and admin staff support tickets.

### Implementation and local verification

The local passenger build has a full-screen map, permission-based blue
location pin, selected terminal highlight, road preview and estimated drive
time when routing responds. Passengers can still browse without permission
and can open external Maps for directions. Road estimates are not guaranteed
arrival times.

In the isolated bookings pilot, the dashboard reads only provider-verified
tickets owned by the signed-in passenger. Tap a trip to see the booked park,
board/departure times in WAT, directions, company notices, and the thread.
An authorized passenger company can mark its departure as departed or complete.
Completed, cancelled, and expired trips go to Trip history without deleting
the ticket or thread. An unstarted scheduled departure expires at its scheduled
time; a marked departed trip stays active up to 48 hours past scheduled
departure in this pilot. Closing a trip makes messages read-only.

Set `EFATA_TRANSPORT_BOOKINGS_PILOT=1` and
`EFATA_TRANSPORT_MESSAGES_PILOT=1` only on the isolated API, with migrations
through `20261211000600_transport_booking_messages.sql` (after the earlier
catalog, merchant, holds and payment migrations). Build the pilot app with
`--dart-define=EFATA_TRANSPORT_BOOKINGS_PILOT=true` and its isolated API
origin. The normal app keeps the booking widget hidden. The local API suite
(36 tests), isolated PostgreSQL fixtures, and nine focused Flutter tests
passed. No production flags or real bookings/payments were changed. A
staging account and actual device route/walkthrough are still required
before launch.

### Passenger park map follow-up
- Both map views use a red device pin and the same palette for the same ordered park list. Discovery requests foreground location on entry, retains manual state selection, and lets passengers select a park before expanding the map. Park selection shows directions status and a separate Details entry point.
- Removed external Maps links for passenger discovery and booking details. Both maps display only genuine road geometry and estimated time when the existing Routes service returns results; otherwise show an in-app unavailable state, with retry on the full-screen map. The local preview has no separate Google Routes credential configured; map tiles and route/ETA are separate. Do not represent the estimate as verified until a Nigeria route succeeds with the authorized provider.

### Earlier service card explorations (superseded by the December 16 dashboard)
- Renamed Executive bus rental to Executive Bus Hire and hid “Coming soon” on the three placeholder tiles without enabling bookings. Service grid uses shared frosted backgrounds with green icons and labels, centered content, wider spacing, and subtle elevation. Tile sizes accommodate larger text; widget tests cover labels, callback availability, and narrow layouts.

- Refined the glass cards: no shared gradient or shadow behind the grid, just a lighter, tighter shadow on each tile.

- Removed every card fill and outline; glass is blur-only with independently clipped outer shadows and larger gaps.

### Efata app background
- Standardized app page backgrounds to pure white for passenger and driver, including splash and driver navigation chrome. The app stays light regardless of device dark mode; the green accents, status colors, map content, and transparent service cards remain.

- Unreleased dashboard services now show the same temporary Coming soon banner as the assistant only when tapped; booking stays off.

### Profile photo loading
- Passenger and driver profiles use a neutral shimmer until a photo frame arrives, with a static neutral fallback for missing or failed images and reduced-motion support. Camera/gallery controls are unchanged.

### Efata capitalization standard
- Use title case for service names (Dispatch Ride, Send Goods, Schedule Pickup, Interstate Travel, Interstate Cargo) and all caps for main dashboard and order headings (SERVICES, YOUR ORDERS, ORDERS, DELIVERY OVERVIEW, CURRENT ORDERS, PREVIOUS ORDERS, and delivery section headings). Keep explanatory text and data unchanged.

- Keep bottom passenger tabs in title case (Dashboard, Orders, Profile); all caps applies inside pages only. Section headings use 16 and the Orders page title uses 18 logical pixels.


## Local ride-hailing UX (requested December 15)

The passenger dashboard starts with **Ready to go?** and groups Rides,
Send and Travel. The profile holds support and settings. Delivery status
belongs on Orders. See the final dashboard section below for service ordering.

The taxi booking flow should keep its service context throughout: pickup and
destination, a real road-route preview, Standard Ride and admin-assigned Efata
Executive choices, fares visible before selection, payment method, now/schedule,
review and confirmation, driver matching, and live trip status. Switching from
Rides to Send goods must take the passenger into the goods flow rather than
showing goods-specific Send/Receive choices inside ride selection. Pickup defaults to the passenger's current location. Destination search and map
picking stay on the ride screen. Schedule asks for Ride, Dispatch Ride or Send Goods before date and time. Today is the default;
a future time later the same day is valid. The ride screen keeps its calendar
control and shows Today until the passenger selects another time.

Ride fares are to be configured by Admin per ride class using a base fare,
per-kilometre rate, per-minute rate, and minimum fare. Efata Executive vehicles
are staff-assigned. Ride availability and dispatch must use the existing nearby
matching rule: approved and online driver, location no older than 10 minutes,
same state, starting with drivers within 35 km of pickup and expanding as described below. Busy classes remain visible with their
fare but cannot be selected for immediate dispatch; scheduled trips may follow
a separate assignment rule. The mobile dashboard grouping is being implemented;
ride quotes, prices, dispatch, payment collection, and Admin configuration are
still pending. Do not use the delivery order endpoint to create a taxi ride.


## Local ride availability matching (December 16, 2026)

`POST /api/ride-availability` authenticates the passenger and checks approved,
online drivers with location updates no older than 10 minutes. It invokes
`searchRideDrivers` and searches the pickup state in expanding bands: 35 km,
75 km, 150 km, then statewide if earlier bands have no eligible driver. Results
are limited to the first nonempty band and ordered by distance. Driver ride class
is stored in `driver_profiles.ride_class`; Admin can assign `standard`,
`executive`, or `unassigned` with the `driver-ride-class` admin action. The mobile
ride screen requests availability for Standard and Executive and shows the
search area with the count.

Apply `20261215000100_driver_ride_class.sql` before deploying the API. Node syntax
checks passed for the modified backend modules on December 16. Dart formatting
could not run because `dart` is not on the current shell PATH. Tests, database
migration, Flutter build, emulator walkthrough, and deployment were not run.
The separate taxi fare quote and booking APIs remain pending.


## Dashboard map and service scheduling update (December 16, 2026)

This section supersedes earlier dashboard drafts. Passenger and driver home
start white. The map button switches the current session to a darkened map.
Allow location access to centre it on the device. Online driver tracking
remains separate. The driver controls sit above the scrolling review and
jobs area with 20 logical pixels of separation. Sign-in scrolls on small screens.

- Rides contains Ride then Efata Executive. Standard is first in the normal
  ride list. Staff assign Executive eligibility.
- Send contains Dispatch Ride (motorbike), Send Goods and Executive Bus Hire.
  The Moving home option stores load size, access and a request for help in
  the order description alongside the normal load photo option. Direct distance
  is used in the existing delivery estimate. A road preview depends on Routes.
- Executive Bus Hire collects route, trip dates, purpose, group size and notes.
  It sends a quote enquiry through the existing authenticated support API with
  a stable request ID. Staff respond in My support requests. This does not
  reserve a bus, calculate a rental fare or take payment.
- Travel contains Interstate Travel then Interstate Cargo. Park selection,
  road previews and directions share the dashboard map.
- Schedule offers Ride, Dispatch Ride then Send Goods. Pick a future time
  today or another day. Bus hire has its own departure and optional return.
  Ride to Send Goods retains the selected points and scheduled time.

### Reuse the map and motion

Use `DashboardStage.show` for map tasks and `MapWorkspace` for their controls.
`DashboardMapLayer` supplies markers, routes, style, padding and tap handling to
the single dashboard GoogleMap. The dashboard owns its native controller.
Standalone routes outside the stage can mount their own map. Keep non-map
dialogs, chat and checkout separate. Use `DashboardMotion` on each group.
The heading and Schedule exit up, the content exits left, the assistant exits
right and navigation exits down. The backdrop fades out as the dashboard
clears, then controls arrive from their corresponding edges. Back reverses
the transition. Reduced motion removes travel. Jobs and Orders use the shared
`TripCard` for current and past trips.

### Local verification

All 49 Flutter tests passed with `flutter test --no-pub`. The tests cover
narrow and large-text cards, driver spacing, map widget identity across task
changes and Back, schedule order, moving options and the bus enquiry screen.
Targeted Dart analysis reported informational lints only. A debug APK built
and installed on Android emulators 5554 and 5556 and both cold starts succeeded.
The Android build still warns about future Kotlin Gradle Plugin compatibility.
Both emulators were at sign-in. Authenticated device interaction, live map
tiles, road estimates, actual bus requests, taxi fares and dispatch remain
unverified. No backend or production deployment was performed for this update.

## Booking, dashboard and account preferences (December 16, 2026)

This update replaces the session-only background behaviour above. Map bookings
share a draggable panel with compact, review and expanded positions. The map
workspace paints the bottom system inset to match the sheet. The bottom bar
reserves 78 logical pixels plus the device inset. Current orders and jobs expand
inline before opening tracking. The delivery overview filters the fetched orders
by Active, Pending or Delivered. Expand and filter selections are temporary.

Driver setup uses borderless rows. The account email flag and approved vehicle
status control Verified badges. A separate Licence verified badge can appear
during partial review and clears when replacing the file. Saved details, pending
uploads and unavailable checks do not count as verified.

Apply `20261216000200_account_preferences.sql` before enabling preference writes.
The account bootstrap returns account preferences. Authenticated PATCH /api/me
merges boolean mapBackground and orderNotificationsEnabled values for the active
customer or driver. Per-account device storage retains unsynced changes for retry
on sign-in. No database migration or production deployment was performed.
Reconcile the divergent GitHub master history before merging, including the
upstream admin exclusion for the Users API and email confirmation changes.

All 60 Flutter tests and 37 backend tests passed. The updated debug APK built,
installed and cold-started on emulators 5554 and 5556. Both stopped at sign-in
after the final update. The earlier build showed the passenger Ride panel on
5554 and the driver dashboard on 5556. Final signed-in badge rendering, live
cross-device sync, and live bookings remain unverified.

## Local ride pricing and booking implementation (December 16)

This supersedes the earlier note that `/api/ride-booking` is absent. The endpoint
now provides authenticated quotes and booking, plus Admin-only price reads and
writes. The separate Admin repository adds a Ride prices tab for Standard and
Executive base fare, per-kilometre, per-minute, minimum fare and enabled state.
Values are entered in naira and stored in integer kobo. No sample rates are
published automatically. Five-minute quotes snapshot the server route and price;
booking locks a passenger-owned quote and returns the same order on an identical
retry. It rechecks online availability and enabled status before creating a job.
Cash and Bank Transfer use the existing driver payment collection flow.

Apply `20261216000300_local_rides.sql` after the existing driver ride-class
migration before deploying this backend. Set `EFATA_GOOGLE_ROUTES_API_KEY` on the
server to an authorized Routes API key. Client route distances and prices are
never used to charge a booking. Rates must be saved and enabled in Admin before
quotes can succeed. Ride requests carry a separate ride_class; discovery and
acceptance enforce that class, recent approved online GPS, the pickup state and
the first nonempty search band (35/75/150 km, then statewide). Scheduled requests
become discoverable 30 minutes before pickup. Future rides store a requested
pickup time; this does not reserve a particular driver in advance.

Verification: 41 backend tests passed. An isolated PostgreSQL engine applied the
core, ride-class and local-rides schemas and exercised Admin rate publication,
server-computed fares, booking retries, class isolation, nearest-band job
visibility and acceptance. Admin lint and production build passed using official
Node 24. The production database, server configuration and Admin have not been
updated for this implementation; authenticated live booking remains unverified.

The updated Android debug APK built successfully; targeted Flutter analysis had
no errors or warnings (three existing informational diagnostics). Search widening
was also exercised after the nearest driver became busy. No production rollout
was performed as part of these checks.

## Live ride service activation (December 17, 2026)

The live Supabase SQL editor successfully applied the ride-class and local-ride
schema additions, including orders.payment_destination. No fares or synthetic
orders were inserted. Production-based backend commits c8b074a and a963e59 were
pushed to master and deployed by Vercel; Admin ef5c128 and f26fcd9 were pushed to
main and deployed. The existing Routes-only Google key was saved as production
EFATA_GOOGLE_ROUTES_API_KEY without changing its Google restrictions.

Authenticated Admin loaded both empty fare forms at
https://admin.efata.io/#ride-prices. Its Check routing action returned
“Routing connected. Road distance and journey time are available.” The live
ride endpoint rejects unauthenticated access. Admin can assign approved drivers
to Standard/Executive inside driver review. Changing class sets them offline.
The signed-in Admin currently has one rejected motorcycle application; do not
approve it merely to make a ride test possible. A live booking still requires
Admin-entered rates and a genuinely approved online eligible driver.

Deployment used isolated production-based clones in /tmp rather than merging
the feature branch wholesale. Preserve upstream email confirmation and Admin
Users scoping fixes when reconciling this working branch. Availability is served
through /api/ride-booking?endpoint=availability with a Vercel rewrite so the
backend remains within the function allowance. Production release verification:
29 backend tests, isolated PostgreSQL fare/booking/matching checks, Admin ESLint
and Vite build passed. No live ride request or price publication was performed.

## Sign-in correction and public help (December 17)

Rejected driver verification no longer blocks an otherwise active account from
signing in via email or Google. Suspended verification and non-active account
status still block access. Approved verification is still required for going
online, discovering jobs and accepting them; this change grants no job eligibility.
Login includes Get sign-in help, with public FAQs and a reviewable email draft
plus a copyable support address. The address comes from the website source
(hello@efata.ng), overridable at build time by EFATA_SUPPORT_EMAIL; email delivery
has not been exercised. No support message is sent automatically. A live
read-only account check confirmed active account status with rejected verification
and a staff correction note; account status and review findings were not changed.

The three targeted login/access/help tests passed and the Android debug APK
built successfully. Targeted analysis reported informational diagnostics only.
The operator changed the application to incomplete during this fix; that status
already permits sign-in in the prior app. This change also allows rejected
applications to return for corrections without altering staff approval.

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

## Efata brand spelling and authentication refresh (December 17)

User confirmed Efata (one f). The original bold wordmark with an encircling
road is assets/brand/efata-logo.png, generated with image_gen. Shared BrandLogo
replaces the truck mark in auth headings and splash. Android, iOS, macOS and
web launcher PNGs use the same artwork. Login has icon-only support at the top
right and travel/rides/delivery wording; authentication and location checks
are preserved. All 62 Flutter tests passed and targeted analysis had only
Material package deprecation information. The Android ARM64 debug APK now builds successfully. Installation and visual device
review remain unverified for this branding change. Nearby vehicle animation, promos
and the additional Bolt-inspired journey enhancements are not part of this
brand change and must not be represented as completed.

## Driver resubmission review and country-aware location input (December 17)

Driver inspection resubmission now keeps the previous staff check results so
the reviewer can see and retain prior passes and correct only changed findings.
Admin review choices sit within Driver Identity, Vehicle Inspection, safety
checks and Road test; notes remain at the bottom. The Admin Approve action is
available from the driver list without first opening the request. Backend
approval now records an explicit administrator action even if all inspection
checks have not been marked, so staff must verify evidence before approving.
Review audit metadata remains recorded.

Driver operating country/state fields offer searchable pick lists populated from
the bundled country/state dataset; changing country clears the prior state. The
data is attributed in assets/data/NOTICE-country-states.txt.

Admin build follow-up: The Admin UI source changes are ready in its working
checkout, but local Vite build could not start because the installed Rolldown
native binding is missing. No dependency tree or lockfile was changed to work
around this. Deployment and live review remain pending.

## Audit follow-up
The dispatch video segment at 04:00–04:20 shows motorcycle-only choices,
bike markers, pickup estimate, cash, schedule and Continue. Efata still uses
the older delivery form for dispatch: that journey is not equivalent yet.
Promotions, nearby vehicle animation and service-based driver registration
remain outstanding. Dashboard map-mode card opacity reduced from 78% to 46%.
Country selection display fixed to use country names instead of state arrays.
These audit follow-up changes are local pending build/device review.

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

Final release verification: Android ARM64 APK built successfully and installed
on emulator-5554 (Pixel 10) and emulator-5556 (Pixel 10 Pro); both launches
returned Status: ok / Complete and both Efata processes remained running. Pro
uses SwiftShader, no snapshot load/save, scale 0.3 and saved position 600,80
to avoid the previous identical window position. The desktop UI connector
could not attach to QEMU windows, so desktop visibility was not independently
screenshot-verified. Backend b2adafa and Admin 50164b2 were pushed to production
branches; mobile e7fd6da was pushed to the feature branch. Promotions remain
inactive until Admin configures them. Physical driver motion and a real paid
booking were not exercised.

## Side-view dashboard artwork and Dispatch switching
Generated matching side/front/rear art for seven service identities: Standard,
Executive, Dispatch, goods, executive bus hire, interstate travel and cargo.
Original three front assets remain unchanged. Dashboard tiles use larger side
images; booking rows use clear front images regardless of availability. Row
backgrounds and unselected borders are transparent; selection adds a green
outline. Prices remain readable when busy. New service detail previews allow
front/side/rear viewing; rear car/bike variants are used for observations moving
away on the map. All runtime variant assets are bundled under assets/vehicles.
Choose a ride now lists Standard, Executive and Dispatch in that order,
including a nonbookable Fare pending row when a class has no configured price.
Dispatch row acts as a service switch even if busy: it retains route/payment/
schedule, filters options and map to motorcycles, and keeps booking disabled
until there are drivers and a valid fare. Entering Dispatch directly shows only
Dispatch. Back to ride options restores the combined list. A race guard prevents
an old availability response overwriting a changed service selection.
Verification: whole-app analysis has no errors/warnings; all 65 Flutter tests
passed, including busy-row visibility, selected outlines and view cycling.
Android APK built; final install/review results are recorded separately.

Multiview release result: final APK built and installed on emulator-5554 and
emulator-5556. Both Efata MainActivity launches returned Status: ok after the
Android package-update overlay completed, and both app processes remained
running. Follow-up row/grid tests passed after the final outline adjustment.
Feature changes pushed as 6f571b7. The physical phone was disconnected: the
previous endpoint refused connection and mDNS advertised no devices, so this
new artwork build has not been installed on the phone. No backend change or
production migration was needed for this mobile presentation update.

## Retained ride choices, fixed footer and map gestures
Selecting a class now changes only selection and map vehicle class; it never
filters the combined Standard/Executive/Dispatch list. Direct Dispatch entry
remains dispatch-only. Header Send/back-to-rides shortcuts were removed. Busy
rows are moderately faded (60%) with Unavailable, a driver icon/count for the
initial 35km band (zero nearby when only expanded/statewide drivers exist),
route ETA when available and Comfort · premium cars for Executive. Cash and
Schedule are in the fixed booking footer; the CTA is capped at 280px and says
No rides available when appropriate.
Dashboard labels and hints are white in map mode and dark on white mode, with
slightly lighter glass, a 1px white outline and a subtle text shadow. The map
now accepts gestures at home. A render hit-test gate passes empty scrolling
space to the map but retains controls' hit paths; driver/passenger content is
marked separately from empty scroll viewports.
Removed outlines on both profile action groups, passenger details and logout
cards. Earnings borders remain unchanged. Circular ProfilePhoto has a 1px
brand outline, matching the previous profile group stroke width and explicit
dashboard stroke width. Ten targeted layout/interaction tests passed, including
map gap gestures and control isolation. Final full suite/build/install follow.

Final refinement checks: all 66 Flutter tests passed, whole-app analysis had
no errors or warnings (existing informational diagnostics remain), and the
Android ARM64 debug APK built successfully. Phone unavailable to ADB/mDNS.
This update changes only mobile UI/interaction and needs no backend deployment.

Follow-up: Marked the floating Efata assistant as dashboard overlay content so
its taps and drag gestures remain captured above the movable map. The latest
mobile update was installed on both emulators. Physical phone is currently
absent from ADB/mDNS; requested its current wireless debugging endpoint.

## Online stationary-driver investigation
Added a 45-second foreground GPS refresh for approved online drivers because a movement-only stream can leave stationary drivers stale after ten minutes. It requires a fresh device position and does not renew cached coordinates. Exact live account exclusion remains unverified. Background availability remains separate.

## Retained licence when editing verification
The inspection form retains its saved licence and omits unchanged licence evidence from edits. It explicitly identifies an already submitted licence and shows only the actual missing requirements instead of a generic message asking for the licence again. Approved profiles also display the licence badge. Backend already retains omitted licence fields with COALESCE; live-account reproduction and deployment remain unverified.

## Inspection independence and approved-record locks
Vehicle submission now checks stored/replacement vehicle documents independently of name/phone completion. Account profile completeness remains separate. Approved vehicle evidence changes are rejected by the API with vehicle_inspection_locked; Admin must reopen verification first. The mobile form locks approved vehicle fields and directs change requests to support, retains submitted licence evidence, adds example placeholders and an owner full-name label, and maps actual API failures instead of blaming contact details for every failure. This supersedes the earlier approved-edit regression: returned/incomplete inspections remain editable, approved inspections are locked. Verified licence replacement in the UI also directs to support.
Validation: 8 Flutter dashboard preference/inspection tests, 6 inspection policy tests, and 14 matching/core API tests passed. Live account cause, backend deployment and device installation of this change are not yet verified.

## Inspection release and emulator matching setup (December 17)
Backend release fed4ceb was pushed to production master from an isolated checkout; GitHub's Vercel check reports deployment complete and api.efata.io/api/live responds healthy. All 33 release-backend tests passed. The app debug APK built and installed/launched successfully on both emulators and the connected phone, retaining app data. The refreshed app includes stationary-driver foreground GPS refresh. Both emulators were at Android's default California GPS location, outside the Nigeria state matching area. Emulator GPS is being set to nearby Abuja positions for the test; phone GPS is unchanged. Both emulators showed sign-in screens after restart; live driver account category/approval and booking still require authenticated testing.

## Shared Passenger display terminology
Public naming is served by api/live?config=brand and read by the website, Admin and mobile role selection (with offline Passenger defaults). Internal customer role IDs/routes remain compatible; user-facing Customer copy is replaced with Passenger. App startup loads labels with a two-second timeout. Admin work consolidates driver verification under Users rather than duplicating the navigation. Mobile changes need a new build to reach installed devices.
