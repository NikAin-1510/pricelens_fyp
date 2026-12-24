# PriceLens

Scan foreign price tags with the camera and convert them to ringgit, with
trip budgets, spending insights and history.

- **Accounts:** Firebase Authentication (email/password and Google). The last
  account stays signed in until it logs out. Guests can scan and convert, but
  nothing is saved.
- **Data:** Cloud Firestore: `users/{uid}` with `trips`, `cart`, `shops`,
  `checkouts` and `history` sub-collections. Exchange rates are not stored in
  Firestore; each record keeps the rate it was converted with. Records are linked to their trip by `tripId`, and each trip also keeps its
  totals (`spentMYR`, `purchaseCount`, `scanCount`, `lastActivity`). Rules in
  `firestore.rules` let each user reach only their own data.
- **Rates:** Bank Negara Malaysia's official rates from OpenDOSM
  (api.data.gov.my, updated at 9 am, 12 pm and 5 pm on working days), checked
  every 2 minutes while the app is open. fxratesapi.com is the backup and fills
  in currencies OpenDOSM does not list (LAK) or rounds too much (VND). The
  rate graph (hourly for 1D, daily for 7D/1M/1Y) also comes from fxratesapi.com. Everything is cached on
  the device for offline use.
- **Location:** GPS plus BigDataCloud reverse geocoding picks the local currency.
- **Accessibility:** visual impairment mode, read-aloud prices and the OpenDyslexic
  font (SIL Open Font License, `assets/fonts/OFL.txt`).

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
