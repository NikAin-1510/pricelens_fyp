# PriceLens

Scan foreign price tags with the camera and convert them to ringgit, with
trip budgets, spending insights and history.

- **Accounts:** Firebase Authentication (email/password and Google). The last
  account stays signed in until it logs out. Guests can scan and convert, but
  nothing is saved.
- **Data:** Cloud Firestore: `users/{uid}` with `trips`, `cart`, `shops`,
  `checkouts` and `history` sub-collections, plus shared `exchangeRates`.
  Records are linked to their trip by `tripId`, and each trip also keeps its
  totals (`spentMYR`, `purchaseCount`, `scanCount`, `lastActivity`). Rules in
  `firestore.rules` let each user reach only their own data.
- **Rates:** live from fxratesapi.com, refreshed every 2 minutes while the app is
  open, with open.er-api.com as a daily backup. The rate graph (hourly for 1D,
  daily for 7D/1M/1Y) also comes from fxratesapi.com. Everything is cached on
  the device for offline use.
- **Location:** GPS plus BigDataCloud reverse geocoding picks the local currency.
- **Accessibility:** visual impairment mode, read-aloud prices, the OpenDyslexic
  font (SIL Open Font License, `assets/fonts/OFL.txt`) and colour-vision filters.

## Run

```
flutter pub get
flutter run              # phone
flutter run -d chrome    # web
```

## Deploy rules

```
firebase deploy --only firestore:rules --project pricelens-database
```
