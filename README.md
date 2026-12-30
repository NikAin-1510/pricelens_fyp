<p align="center">
  <img src="pricelens/assets/logo_p.png" alt="PriceLens logo" width="140">
</p>

<h1 align="center">PriceLens</h1>

<p align="center">
  Scan a foreign price tag, see the price in your own currency, and stay within your trip budget.
</p>

<p align="center">
  <a href="https://github.com/NikAin-1510/pricelens_fyp/releases/latest"><b>Download the Android app</b></a>
</p>

PriceLens is my final year project at Universiti Malaysia Pahang Al-Sultan Abdullah (UMPSA). It is a mobile app for international students and travellers in Southeast Asia. It reads price tags with Optical Character Recognition (OCR) using Google ML Kit, so you don't have to type prices or do the maths yourself.

## Try it

You need an Android phone (Android 8.0 or newer).

1. Open the [latest release](https://github.com/NikAin-1510/pricelens_fyp/releases/latest) on your phone.
2. Under **Assets**, download the `.apk` file.
3. Open the file. If Android asks, allow your browser to install unknown apps.
4. Open PriceLens and register, sign in with Google, or tap **Continue as guest**.
5. Set your home currency in **Profile**. It starts as US dollars (USD).

Guests can scan and convert prices. Log in if you want to save your cart, trips and history.

## Features

- **Price scanner:** point the camera at a price tag and get the converted price
- **Currency detection:** from the symbol on the tag or your location (GPS)
- **Cashier Mode:** adds every scanned price to your cart automatically
- **Trip budget:** checkouts and manual expenses are deducted from your budget
- **Insights and history:** see your spending and past scans
- **Works offline:** scan without internet using the last saved exchange rates
- **Accessibility:** larger text, prices read aloud and a dyslexia-friendly font

## How to scan

1. **Aim:** fit the price inside the box.
2. **Hold steady:** keep still while the bar fills.
3. **Check:** make sure the price and currency are correct.
4. **Add or skip:** add it to your cart or scan another one.

For the best result, use good light and avoid glare. If a tag is hard to read, tap **Enter manually**.

## Supported currencies

| Region | Currencies |
|---|---|
| Southeast Asia | MYR, SGD, IDR, THB, PHP, VND, BND, KHR, LAK, MMK |
| Others | USD, SAR |

## Built with

| Part | Technology |
|---|---|
| App | Flutter (Dart) |
| OCR | Google ML Kit Text Recognition, on the device |
| Accounts | Firebase Authentication |
| Database | Cloud Firestore |
| Exchange rates | Bank Negara Malaysia rates from OpenDOSM, with FXRatesAPI as backup |
| Location | GPS and BigDataCloud |

## Run from source

You need Flutter 3.44 or newer and an Android phone with USB debugging turned on.

```bash
git clone https://github.com/NikAin-1510/pricelens_fyp.git
cd pricelens_fyp/pricelens
flutter pub get
flutter run
```

Google sign-in may not work in a build you make yourself. Use email or guest mode instead.

## Limitations

- The app is built and tested for Android only.
- The scanner works best on printed tags. Handwritten or stylised prices may not be read correctly.
- It reads Latin letters and numbers, so symbols such as ฿ may be missed. You can change the currency yourself.
- Converted prices are estimates. Money changers and banks may use different rates.

## Privacy

Price tags are read on your phone. If you log in, your trips, cart and history are saved to your own account, and other users cannot open them.

## Author

**Nik Ain Adawiyah Binti Alwai**
Software Engineering, UMPSA
GitHub: [@NikAin-1510](https://github.com/NikAin-1510)
