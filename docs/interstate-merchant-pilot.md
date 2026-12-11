# Interstate transport pilot

## Partners and service boundaries

The National Union of Road Transport Workers (NURTW) is a trade union. NARTO
represents commercial vehicle owners across passenger movement, general cargo,
and other haulage. Treat affiliation as verified metadata. Classify the profile
by the service it actually provides. A park can have separate Passenger and Cargo
listings when the operator is approved for both. Do not show union branding or
schedules as official until an agreement is in place.

- [National Industrial Court of Nigeria on NURTW and local approvals](https://nicnadr.gov.ng/news/1327/faq)
- [NARTO's organizational profile](https://narto.org/wp-content/uploads/2021/01/NARTO-PROFILE.pdf)

## Pilot workflow

| Role | What they do |
| --- | --- |
| Efata Admin | Verify the operating company and park, select the service, register the exact pin, and suspend a listing when needed. For the first catalog, staff can publish schedules on behalf of a verified passenger operator. |
| Operator | Use a separate desktop-first Flutter Web portal. Efata sends a time-limited invitation to the verified business inbox. Confirm first access by email code and let the operator choose a password. Scope each staff member to verified operator and park memberships. |
| Passenger | Look for registered parks in the selected state, filter departures by destination, and see boarding time, departure time, vehicle and fare. Location permission is optional. Pick one or two seats, or reserve the whole vehicle before any seats are held or sold. Seat selection by number is a later feature. |
| Cargo customer | Browse registered cargo parks separately. Start the cargo pilot with a quote request for route, load category, dimensions, weight, and pickup requirements. The operator confirms capacity, pickup/drop-off and quote before checkout. |

The pilot is Abuja to Lokoja. A published departure is a separate vehicle run,
so several buses can leave at the same time. Nigeria time is shown as WAT.
After the scheduled time, stop selling and remove the departure from discovery.
Record actual departure from a staff or operator action. Mark trips completed
after an arrival or staff confirmation. Keep boarding confirmations, status
history, gross paid, refunds, fees and amount due in the operator and Admin
audit history. Use booking-scoped conversations for operator communications.

## Checkout contract

- Calculate the fare server-side in kobo. Hold inventory in a transaction that
  locks the departure row. For each hold, check remaining capacity against
  confirmed bookings plus unexpired holds and cap ordinary orders at two seats.
  Whole-vehicle bookings require all capacity to be available.
- Use a hosted provider checkout. A browser redirect is only a progress signal.
  Confirm when the server verifies the provider event, merchant reference,
  amount, and currency. Make both hold creation and payment processing
  idempotent. Keep expired or late payments in reconciliation for refund or
  staff resolution if the seats are no longer available.
- Paystack is a candidate to validate in test mode before launch. Pilot terms
  must cover no-shows, cancellation, refunds, and operator settlement.
- [Paystack payment verification](https://paystack.com/docs/payments/verify-payments/)
- [Supabase Auth invitation and account setup](https://supabase.com/docs/guides/auth/users)

## Matching and maps

Delivery jobs are filtered server-side to approved online drivers with a
location at most 10 minutes old. Initial radius is 35 km within the pickup's
state. Show nearby pickups closest first and enforce matching again on accept.
State attribution uses simplified GRID3 ADM1 polygons distributed by
[geoBoundaries](https://www.geoboundaries.org/api/current/gbOpen/NGA/ADM1/)
under CC BY 4.0. The stored copy rounds coordinates to five decimal places and
removes unused feature fields. Boundary attribution is approximate at borders.

The transport map highlights the selected state. Only Efata park markers are
shown and common third-party POI markers are hidden. Exact passenger location
stays on-device for display. Discovery sends approximate coordinates to compute
the state and park distance. A selected park can show a road route and ETA when
Google Routes is available. User location is optional, with state selection as
the fallback.
