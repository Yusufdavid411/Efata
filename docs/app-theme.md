# EFATA mobile design system

The mobile app uses the forest-green EFATA accent `#124B40`, shared in
`EfataPalette`. Light screens use a soft neutral canvas, white surfaces, and a
pale green accent surface. Status colors remain separate from brand colors.
`EfataCorners` and `EfataSpacing` provide reusable shape and spacing tokens.
`EfataTheme` applies shared typography and control styling throughout the app.

To preview another accent without editing source, pass an opaque ARGB value:

```sh
flutter run --dart-define=EFATA_ACCENT_ARGB=0xFF124B40
```

The `customer` wire role is retained for compatibility. Passenger is the
user-facing label.

Driver home displays the total recorded amount for completed deliveries, not a
withdrawable balance. The detailed breakdown is on the driver profile. On the
map, drivers see the SDK's My Location indicator and passengers see the SDK's
standard marker at the latest available driver position. The consumer Google
Maps 3D car isn't exposed by the Maps SDK as a marker asset.
