# App Store listing: GOTTA.BIKE: BLE Watts (iPhone, iPad, Mac)

Everything to paste into **App Store Connect** for the first Apple release
(`version: 1.3.1+1003001`, bundle ID `ble.watts.bike.gotta`, one record for
iOS + macOS, universal purchase). The build, signing and test steps are in
`apple-app-store.md`; this file is the listing, the questionnaires and the
order to do it all in.

- Text blocks sit between `BEGIN`/`END` markers. The counts come from the
  script in [Re-checking the counts](#re-checking-the-counts).
- The listing is shared by iPhone, iPad and Mac (App Store Connect has one
  text set per language; screenshots are per device).
- Apple changes field rules and questionnaires; anything marked **verify**
  should be checked on the page before you rely on it.

## Order of work

1. **Icon.** The launcher icons are still the placeholder from
   `assets/icon/generate_icon.py`. Replace them (and re-run the script)
   before the first upload: the 1024 px App Store icon comes from the build,
   and changing it later needs a new build.
2. **Signing** (Xcode, once): open `ios/Runner.xcworkspace` and
   `macos/Runner.xcworkspace`, Runner target › Signing & Capabilities ›
   Automatically manage signing, Team **2NASZXUF9E**. Commit the
   `DEVELOPMENT_TEAM` lines Xcode writes. Details: `apple-app-store.md` §3.
3. **App record**: App Store Connect › Apps › + › New App, platforms iOS
   **and** macOS, bundle ID `ble.watts.bike.gotta`, primary language
   English (U.S.), SKU e.g. `ble-watts`. §2 of `apple-app-store.md`.
4. **Upload** an iOS build (`flutter build ipa --release`, then Organizer ›
   Distribute App › App Store Connect) and a macOS build (Xcode › Product ›
   Archive › Distribute App). §5.
5. **TestFlight on a real iPhone** (and iPad / Mac if you have them) with
   the checks in §6. Nothing has run on Apple hardware yet, so don't skip
   this.
6. **Listing**: paste the text below, upload the screenshots, answer App
   Privacy and the age rating, fill in App Review information.
7. **Submit** both platforms for review (Add for Review on each version).

## Summary

| Field | Value | Limit | Count |
|---|---|---|---|
| Name | `GOTTA.BIKE: BLE Watts` | 30 | 21 |
| Subtitle (recommended) | see below | 30 | 27 |
| Subtitle, alternate | see below | 30 | 29 |
| Promotional text | see below | 170 | 161 |
| Description | see below | 4000 | 3464 |
| Keywords | see below | 100 | 100 |
| What's New | not shown for the first version | 4000 | n/a |
| Primary category | **Utilities** (see [Category](#category)) | | |
| Secondary category | **Sports** | | |
| Support URL | `https://ble.gotta.bike/support` (leads to GitHub issues; see below) | | |
| Marketing URL | `https://ble.gotta.bike` | | |
| Privacy Policy URL | `https://ble.gotta.bike/privacy` | | |
| Copyright | `2026 Vincent Davis` | | |
| Price | Free, all territories, no in-app purchases | | |

## Name

<!-- BEGIN name -->
```text
GOTTA.BIKE: BLE Watts
```
<!-- END name -->

Same as `CFBundleDisplayName` in `ios/Runner/Info.plist`.

## Subtitle

Recommended:

<!-- BEGIN subtitle -->
```text
Emulate BLE cycling sensors
```
<!-- END subtitle -->

Alternate:

<!-- BEGIN subtitle-alt -->
```text
Bluetooth cycling sensor tool
```
<!-- END subtitle-alt -->

## Promotional text

Can be changed at any time without a new build.

<!-- BEGIN promo -->
```text
Test bike computers and cycling apps with repeatable power, cadence, heart rate and speed from your iPhone, iPad or Mac. Or record two real sensors side by side.
```
<!-- END promo -->

## Description

Plain text, `•` bullets. It differs from the Play text in `listing.md`:
no Android-only features (screen-off mode), no other platforms named (App
Review guideline 2.3.10), the iOS foreground limit stated, and no
third-party app names (keep those for the review notes).

<!-- BEGIN description -->
```text
GOTTA.BIKE: BLE Watts turns your iPhone, iPad or Mac into a Bluetooth LE cycling sensor emulator. It advertises standard Bluetooth LE sensor services, so cycling apps, bike computers and BLE tools can pair with it like a real sensor and receive the values you choose.

It is built for developers, testers and enthusiasts who want to check head units, cycling apps and indoor-training setups with repeatable input, without pedalling. All broadcast values are simulated: the app does not measure your power, cadence, heart rate or speed.

Sensors it emulates
• Cycling Power: instantaneous power plus crank revolution data, so receivers work out cadence the same way they do with a crank-based power meter
• Heart Rate
• Cycling Speed and Cadence
• Device Information with an editable manufacturer name and model number
• New values are sent twice per second

Manual mode
• Set power (0 to 800 W in 5 W steps), cadence, speed and heart rate with large plus and minus buttons; press and hold to change values quickly
• Save up to 5 presets and switch levels with one tap

Test-profile mode
• Play scripted, timed power profiles made of steady steps, ramps and coasts, identical on every run
• Watch a live power-vs-time chart with a playhead and the active step highlighted
• Choose a built-in profile, build your own in the profile editor, or import a recorded ride from a CSV file and replay it second by second
• CdA · Crr · Mass estimation profile (10 minutes): a steady-power ladder, a hard acceleration and two coast-downs, designed to help estimate the drag area, rolling resistance and effective mass that a virtual-riding app assigns to an equipment setup
• Surface Crr profile for comparing rolling resistance on off-road surfaces

Dual record
• Connect to two real Bluetooth sensors at once, for example a crank power meter and a smart trainer
• See both live side by side with running averages and the difference between them
• Record every reading to a CSV file and share or save it

Identity and control
• Set the advertised device name, the manufacturer name and the model number
• See a live count of connected apps, with one button to start and stop
• The screen stays on while broadcasting

Privacy
• No account, no ads, no analytics, no tracking
• No data is collected. Presets, profiles, settings and recordings stay on your device until you choose to share a recording.
• Anything you type into the device name is broadcast openly over Bluetooth, so leave personal information out of it

Requirements and limits
• iOS 27, iPadOS 27 or macOS 27, with Bluetooth
• On iPhone and iPad, keep the app open while broadcasting: the system only advertises a sensor while the app is in the foreground
• The app follows the standard Bluetooth LE sensor profiles, so it is meant for any app or bike computer that accepts standard BLE sensors. Whether it works depends on the receiving app or device.
• It is a sensor emulator, not a smart trainer: it has no resistance or ERG control.

Responsible use
This app creates simulated sensor data for testing. Don't use it to record, upload or submit rides, races, results or leaderboard efforts as if they were real, and follow the rules of every platform you connect it to.

Trademarks
GOTTA.BIKE: BLE Watts is an independent app, not affiliated with or endorsed by any cycling platform, device maker or the Bluetooth SIG. The Bluetooth® word mark and logos are registered trademarks owned by Bluetooth SIG, Inc.
```
<!-- END description -->

Every claim is on `main` and is the same feature as in `listing.md`'s
source table, plus: Dual record (`lib/dual_record_page.dart`), CSV ride
import (`lib/csv_power_import.dart`), speed and heart-rate steppers
(`lib/main.dart`). If a TestFlight check fails, delete that line.

## Keywords

Comma-separated, no spaces after commas, 100 bytes at most. Words already in
the name or subtitle (GOTTA, BIKE, BLE, Watts, emulate, cycling, sensors) are
indexed anyway, so they are left out. No competitor or app names (guideline
2.3.7).

<!-- BEGIN keywords -->
```text
power meter,cadence,heart rate,speed,simulator,bluetooth,bike computer,head unit,trainer,CdA,Crr,CSV
```
<!-- END keywords -->

## Category

**Recommendation: Utilities, with Sports as the secondary category.** Same
reasoning as the Play choice of Tools (`listing.md` › Category): the app is
a test instrument that generates simulated data, not a workout tracker, and
a Health & Fitness listing would invite health-data questions (guideline
1.4.1 / 5.1.3) about heart-rate output that is not real. Sports keeps it
findable for cyclists.

The Mac app's `LSApplicationCategoryType` is set to
`public.app-category.utilities` to match.

## Screenshots

Rendered from the real widgets (fake Bluetooth, iOS / macOS look, so the
Android-only screen-off setting is hidden) by
`tool/screenshots/capture_test.dart`:

```bash
SHOTS=apple flutter test tool/screenshots/capture_test.dart --update-goldens
python3 tool/screenshots/flatten_alpha.py   # App Store Connect rejects alpha
```

| Device set | Size (px) | Folder |
|---|---|---|
| iPhone 6.9" | 1320 x 2868 portrait | `store/screenshots/apple/iphone-6.9/` |
| iPad 13" | 2064 x 2752 portrait | `store/screenshots/apple/ipad-13/` |
| Mac | 2880 x 1800 (16:10) | `store/screenshots/apple/mac/` |

Upload in file order (01 to 05): Manual broadcasting, Test profile running,
Dual record, Profile editor, Settings. App Store Connect scales the 6.9" and
13" sets down to the smaller devices (**verify**: the "Media Manager" shows
which sizes are still required).

Notes:

- The text renders in Roboto, not San Francisco (`flutter test` can't load
  the Apple system font). That is fine for review; if you want pixel-exact
  shots, take them on the device with TestFlight (side button + volume up on
  iPhone, Cmd-Shift-4 then Space on a window on Mac) and replace the files.
- The status bar area at the top of the iPhone / iPad shots is left empty.
- Keep third-party logos out of the screenshots. Some in-app text names
  Zwift (the CdA profile description, the "Run profile" hint, Settings ›
  Device identity), so it shows in shots 02 and 05. That is factual
  compatibility text and usually passes review; if Apple objects under
  guideline 5.2, make that text generic and re-render.

## App Privacy

App Store Connect › App Privacy › Get Started:

| Question | Answer |
|---|---|
| Do you or your third-party partners collect data from this app? | **No, we do not collect data from this app.** |

That gives the "Data Not Collected" label. Why it is true: no account, no
network code or analytics/ads/crash SDK; settings, presets, profiles and
CSV recordings stay on the device (Apple counts data as collected only when
it leaves the device to you or a partner; a CSV the user shares through the
share sheet is user-initiated and not collected). It matches
`ios/Runner/PrivacyInfo.xcprivacy`, `macos/Runner/PrivacyInfo.xcprivacy`,
`data-safety.md` and https://ble.gotta.bike/privacy. Re-answer if any of
that changes.

## Age rating

App Information › Age Rating › Edit. Apple's questionnaire (**verify**: it
was reworked in 2025 with 4+, 9+, 13+, 16+ and 18+ ratings and new questions
on in-app controls and capabilities):

| Question group | Answer |
|---|---|
| Violence, sexual content, nudity, profanity, horror, drugs, alcohol, tobacco, mature themes, contests | **None** for every item |
| Gambling, simulated gambling, loot boxes | **None / No** |
| Medical or treatment information; health or wellness topics | **None / No** (the heart-rate value is simulated test output, not health information) |
| Unrestricted web access | **No** (the only link opens the privacy policy in the system browser) |
| User-generated content; messaging or chat; social features | **No** (device, preset and profile names are labels on the user's own device) |
| Advertising | **No** |
| Parental controls / age assurance | **No** |

Expected result: **4+**. The full reasoning per topic is in
`content-rating.md` (Play's IARC answers; the facts are the same).

## Support URL

Support goes to GitHub issues, but keep the Support URL on
`https://ble.gotta.bike/support` rather than the issues page itself.
Guideline 1.5 asks for "an easy way to contact you" at the Support URL,
and the support page adds the troubleshooting answers around the GitHub
issues link. The email is deliberately not on the site (Vincent,
2026-11-30). If App Review rejects under 1.5 because posting needs a
GitHub account, add `ble-watts@gotta.bike` back to `website/support.html`.
In the app, Settings › About › Help & feedback opens GitHub issues
directly.

## App Review information

- Sign-in required: **No**.
- Contact: Vincent Davis, `ble-watts@gotta.bike`, a phone number (required,
  not shown publicly).
- Attach a short screen recording: a second device running a BLE scanner
  receiving power notifications from the app, and Dual record connecting to
  a sensor. Apple often asks for one for apps that work with hardware.

Notes (paste):

<!-- BEGIN review-notes -->
```text
This app turns the device into a Bluetooth LE cycling sensor for testing cycling apps and bike computers. It uses only standard Bluetooth SIG services (Cycling Power 0x1818, Heart Rate 0x180D, Cycling Speed and Cadence 0x1816, Device Information 0x180A); no MFi accessory is involved.

How to test without cycling equipment:
1. Open the app and allow Bluetooth when asked.
2. Tap "Start advertising".
3. On a second iPhone, iPad or Mac, open any BLE scanner (for example nRF Connect or LightBlue), find "GOTTA.BIKE Watts", connect, and subscribe to the Cycling Power Measurement characteristic (0x2A63). It receives a notification twice per second with the power shown in the app. Changing the power with + / - changes the received value.
4. "Test profile" plays a scripted power profile over the same connection.
5. "Dual record" (top-right icon) is the reverse: it connects to two real Bluetooth sensors and records them to a CSV file. Without real sensors you can point it at a second device running this app with "Start advertising".

There is no account, no network access, no analytics and no data collection. All broadcast values are simulated; the app makes no health or fitness measurement.
```
<!-- END review-notes -->

## Other App Store Connect answers

| Where | Answer |
|---|---|
| Export compliance (per build) | Not asked: `ITSAppUsesNonExemptEncryption = false` is in both Info.plists |
| Content Rights | **No**, the app does not contain, show or access third-party content |
| Pricing and Availability | Free; all countries; **iPhone and iPad Apps on Apple Silicon Macs**: off (the native Mac app replaces it) |
| App Store version release | Manually release this version (lets you check the live listing first) |
| Accessibility / Nutrition labels (if shown) | **verify**; skip optional ones for the first release |
| EU Digital Services Act trader status (if distributing in the EU) | Required before EU release (**verify**): trader if you are a business, otherwise non-trader; a trader's address, phone and email are shown publicly |

## Re-checking the counts

```bash
python3 - <<'EOF'
import pathlib, re
doc = pathlib.Path("store/app-store-listing.md").read_text(encoding="utf-8")
limits = {"name": 30, "subtitle": 30, "subtitle-alt": 30, "promo": 170,
          "description": 4000, "keywords": 100, "review-notes": 4000}
pat = r"<!-- BEGIN (\S+) -->\n```text\n(.*?)\n```\n<!-- END \1 -->"
for name, body in re.findall(pat, doc, re.S):
    n = len(body.encode("utf-8")) if name == "keywords" else len(body)
    ok = "OK" if n <= limits[name] else "TOO LONG"
    print(f"{name}: {n} / {limits[name]} {ok}")
EOF
```

(Keywords are limited in bytes; the rest in characters.)
