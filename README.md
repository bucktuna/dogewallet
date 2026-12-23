# Buck's Dogewallet

> **Alpha status:** Dogewallet is early v0.1 alpha software. Back up your recovery phrase before using it, and test on Testnet or with small amounts first.

## Install on Android (Easy)

Download the signed Android app from one link. No computer or developer tools needed.

**[Download Dogewallet for Android (dogewallet.apk)](https://github.com/bucktuna/dogewallet/releases/latest/download/dogewallet.apk)**

You can also open [All Releases & SHA-256 Checksums](https://github.com/bucktuna/dogewallet/releases/latest).

1. Tap the download link (or scan the QR code) on your Android phone to download `dogewallet.apk`.
2. Tap the downloaded file in your notifications or Downloads app.
3. If Android asks to allow installing apps from your browser, tap **Settings → Allow from this source**, go back, and tap **Install**.

This is early alpha software. Keep your recovery phrase offline, and start with Testnet or a small amount of DOGE.

The simplest Dogecoin wallet: native iOS and Android apps that create or import a 12-word wallet, show a DOGE balance, and send or receive with no extra clutter.

Private keys and recovery phrases stay on the device. The apps never log secrets and never send them to a server.

## Repository layout

```
spec/test-vectors.json          Deterministic BIP39 → BIP44 → address → signed tx vectors
spec/reference/                 Independent generator and cross-check script
ios/DogewalletCore              Swift package: crypto, fees, transactions, network client
ios/DogewalletApp               SwiftUI app
ios/Dogewallet.xcodeproj        Ready-to-open Xcode project
ios/project.yml                 Optional XcodeGen spec
android/core                    Kotlin JVM library with the same wallet rules
android/app                     Jetpack Compose app
```

## Architecture

Both apps share the same flows and the same money rules:

1. **Onboarding** — create a new 12-word BIP39 wallet and confirm the backup, or import an existing 12–24 word phrase.
2. **Home** — DOGE balance, Send, Receive, and recent activity. While Home is open in the foreground, the wallet refreshes about every 50 seconds and again when the app returns to the foreground. Pull-to-refresh still works.
3. **Receive** — QR code of the bare Dogecoin address (`D…` / `n…`) and one-tap copy.
4. **Send** — paste or scan a recipient as a bare address, a `dogecoin:` BIP21 URI, or a `dogecoin://` URI (optional `?amount=` plus `label` / `message`), enter an amount or Max, preview the fee, sign locally, broadcast, and return Home with a short confirmation. Saved recipient labels stay on the device only. Sends work to P2PKH (`D…` / `n…`) and P2SH (`9…` / `A…` / `2…`) addresses.
5. **Settings** — Mainnet/Testnet, recovery phrase reveal, API base URL, and wipe.

Derivation:

- Mainnet default: `m/44'/3'/0'/0/0`
- Testnet default: `m/44'/1'/0'/0/0`

Core derivation also accepts BIP44 `change` (`0` external, `1` change) and a non-hardened `addressIndex`. The apps keep `0 / 0` as the default so the current single-address UX and BlockCypher rate limits stay unchanged.

This wallet receives to legacy P2PKH addresses and can send to P2PKH or P2SH. Dogecoin has no SegWit in this wallet.

| Network | P2PKH version | P2SH version | WIF version | Receive prefix | P2SH send prefix |
| --- | --- | --- | --- | --- | --- |
| Mainnet | `0x1e` | `0x16` | `0x9e` | `D…` | `9…` / `A…` |
| Testnet | `0x71` | `0xc4` | `0xf1` | `n…` | `2…` |

Amounts are integer koinu everywhere (`1 DOGE = 100,000,000 koinu`). The wallet never uses floating-point arithmetic for balances, fees, or change.

## Privacy

Dogewallet currently uses a single static address for receives and change. Anyone you share this address with, and the configured explorer API, can see this wallet's full balance, transaction history, and request IP. Treat Dogewallet like a small spending wallet and avoid storing large balances here.

## Doginals & DRC-20 / NFTs

Dogewallet is a native DOGE wallet and is **not inscription-aware**. Coin selection skips uneconomical dust UTXOs below about **0.015 DOGE**, but inscriptions sitting on larger UTXOs can still be spent or burned as fees. Keep Doginals and DRC-20 tokens in a separate inscription-aware wallet.

## Security model

- Creating a wallet generates a 12-word recovery phrase. Import accepts a 12–24 word BIP39 phrase. The recovery phrase is the only secret stored on device.
- **iOS:** Keychain item with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, plus user-presence access control when the device supports it.
- **Android:** AES-256-GCM encryption with a key held in the Android Keystore. The ciphertext is stored in app-private SharedPreferences.
- If a wallet exists, Dogewallet starts locked and asks for Face ID, Touch ID, fingerprint, PIN, pattern, or the device passcode before showing the address, balance, or history. The app locks again when it moves to the background.
- Sending, changing the API URL, wiping the wallet, and revealing the recovery phrase each require a fresh biometric or device-credential check. If the device has no screen lock or biometric enrolled, Dogewallet shows an error and does not bypass the gate.
- Transactions are built and signed locally with RFC6979 deterministic ECDSA, canonical low-S DER, and `SIGHASH_ALL`.
- Before signing, the wallet fetches each selected previous transaction, checks that its hash matches the UTXO txid, and confirms the output value and P2PKH script. A mismatch fails closed.
- Signed fees are capped at **100 DOGE**. The Send confirmation screen warns when a fee is at least **1 DOGE** or above **10 DOGE/kB**.
- Wipe deletes the on-device secret. Restore is possible only from the written backup.
- Android backup and device transfer are disabled (`allowBackup=false`, `dataExtractionRules`).

This is client-side wallet software. Treat a phone with a funded wallet like cash.

## Money, dust, and fees

Dogecoin Core recommendations used here:

- Recommended fee: **0.1 DOGE/kB**, charged on estimated exact size (`10000` koinu per byte), with a **0.01 DOGE** minimum transaction fee.
- Soft dust / change discard: **0.01 DOGE** (`1,000,000` koinu).
- Hard dust: **0.001 DOGE** (`100,000` koinu). Sends below the soft dust limit are rejected.

A spend is estimated as `10 + 148 × inputs + 34 × outputs` bytes. That estimate matches P2PKH outputs and slightly overestimates P2SH outputs, which is safe for relay. If leftover change would be below `0.01` DOGE, that leftover is added to the fee instead of creating a dust output.

The wallet never signs a transaction whose fee is above `10_000_000_000` koinu (100 DOGE). Confirmation warns when the fee is at least `100_000_000` koinu (1 DOGE) or the fee rate is above `1_000_000_000` koinu/kB (10 DOGE/kB).

## API endpoints

`DogecoinNetworkClient` is swappable. The default base URL can be overridden in Settings.

| Network | Default base URL | Style |
| --- | --- | --- |
| Mainnet | `https://sochain.com/api/v3` | SoChain v3 (`DOGE`) |
| Testnet | `https://sochain.com/api/v3` | SoChain v3 (`DOGETEST`) |

If the configured URL contains `sochain.com`, the SoChain client is used. If it contains `blockcypher.com` or `/v1/doge/`, the BlockCypher client is used. Any other URL is treated as an Esplora-compatible API. A blank stored URL, or the old default BlockCypher URLs `https://api.blockcypher.com/v1/doge/main` and `https://api.blockcypher.com/v1/doge/test3`, migrate to SoChain automatically.

SoChain v3 is read-only. Balance, history, and UTXOs come from SoChain. Broadcast posts to BlockCypher `POST /txs/push`. On Mainnet, HTTP 429 or 5xx from BlockCypher falls back to Blockchair `POST https://api.blockchair.com/dogecoin/push/transaction`.

SoChain:

- `GET /balance/{NET}/{address}`
- `GET /transactions/{NET}/{address}/1`
- `GET /unspent_outputs/{NET}/{address}/{page}`
- `GET /transaction/{NET}/{txid}`

BlockCypher:

- `GET /addrs/{address}/balance`
- `GET /addrs/{address}?unspentOnly=true`
- `GET /addrs/{address}`
- `POST /txs/push` with `{"tx":"<hex>"}`

Esplora:

- `GET /address/{address}`
- `GET /address/{address}/utxo`
- `GET /address/{address}/txs`
- `POST /tx` with the raw hex body

The public testnet Esplora host is community-operated and may be unavailable. Point Settings at your own Electrs/Esplora instance if needed.

## Test vectors

`spec/test-vectors.json` uses the public BIP39 phrase:

```
abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about
```

It records the seed, mainnet and testnet keys, WIF, P2PKH addresses, and a deterministic signed transaction.

Regenerate and independently cross-check:

```bash
python3 -m pip install coincurve mnemonic base58 ecdsa
python3 spec/reference/generate_and_verify.py
```

The generator uses hashlib/HMAC/PBKDF2 plus libsecp256k1 (`coincurve`). The verifier uses the `mnemonic`, `ecdsa`, and `base58` packages. The mainnet address `DBus3bamQjgJULBJtYXpEzDWQRwF5iwxgC` is the widely published Dogecoin address for this phrase.

## Build and run iOS

Requirements: macOS, Xcode 15+, iOS 16+.

1. Open `ios/Dogewallet.xcodeproj`.
2. Select the **Dogewallet** scheme and an iPhone simulator or device.
3. If Xcode asks for a signing team, choose your team under Signing & Capabilities.
4. Run.

The project links the local `DogewalletCore` package. Camera and Face ID usage strings are already in `Info.plist`.

Optional XcodeGen:

```bash
cd ios
xcodegen generate
open Dogewallet.xcodeproj
```

Core tests on a Mac or Linux with Swift:

```bash
cd ios/DogewalletCore
swift test
```

## Build and run Android

Requirements: Android Studio Ladybug or newer, JDK 17+, Android SDK 35.

1. Open the `android/` directory in Android Studio.
2. Let Gradle sync. If needed, copy `android/local.properties.example` to `android/local.properties` and set `sdk.dir`.
3. Run the **app** configuration on a device or emulator with API 26+.

Command line:

```bash
cd android
./gradlew :core:test
./gradlew :app:assembleDebug
```

The debug APK is written to `android/app/build/outputs/apk/debug/app-debug.apk`.

## What this wallet does not do

No DeFi, swaps, NFTs, tokens, multiple accounts, or cloud backup. One phrase, one default address per network, send and receive. The current apps reuse that static address for every receive and for change.
