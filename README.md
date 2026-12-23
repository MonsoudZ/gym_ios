# GymTracker

A strength-training and nutrition tracker for iPhone: double progression on every lift, weekly
sets per muscle, plate math, and an adaptive calorie target that learns your real expenditure
from what you eat and weigh. Everything stays on the phone. There's no account and no server.
DESIGN.md is the spec, including the research behind each rule.

## Put it on your iPhone

You need a Mac with Xcode 26, an iPhone on iOS 26, and an Apple Developer account. With a paid
account the app runs for a year before you rebuild it. With a free Apple ID it works too, but
expires after 7 days and can't use some capabilities.

1. **Install XcodeGen.** The Xcode project is generated from `project.yml` and isn't checked in.

   ```sh
   brew install xcodegen
   ```

2. **Put your team in `project.yml`, once.** Your Team ID is under Membership details at
   developer.apple.com/account. Add it under `settings: base:` so every regenerate keeps it:

   ```yaml
   settings:
     base:
       DEVELOPMENT_TEAM: ABCDE12345   # your Team ID
   ```

   The bundle IDs start with `com.monsoudzanaty`. If Xcode says one is taken by another team,
   change `bundleIdPrefix`, both `PRODUCT_BUNDLE_IDENTIFIER`s, and the
   `group.com.monsoudzanaty.GymTracker` app group (in `project.yml` and in
   `Shared/WidgetSnapshot.swift`) to a prefix of your own.

3. **Generate and open.**

   ```sh
   xcodegen generate
   open GymTracker.xcodeproj
   ```

4. **Run on the phone.** Plug the iPhone in, or pair it over Wi-Fi in Window → Devices and
   Simulators. On the phone, turn on Settings → Privacy & Security → Developer Mode and restart
   when asked. Pick the phone as the run destination, choose the GymTracker scheme and press ⌘R.
   Automatic signing registers the app ID, the app group (used by the widgets) and HealthKit
   for you. The first launch may ask you to trust the developer: on the phone, go to Settings →
   General → VPN & Device Management.

5. **Updating.** Pull the latest code, run `xcodegen generate` again and press ⌘R. Your data
   stays: it lives in the app's store on the phone, and every model change is written to migrate.

## Keep your data safe

Your data lives only on the phone, so turn on the weekly backup in Settings → Data and backup.
It writes a file you can see in Files → On My iPhone → GymTracker. Copy it to iCloud Drive now
and then, or use Export, to cover losing the phone. Export also writes CSVs of workouts,
weigh-ins and food.

## Tests

Press ⌘U in Xcode, or from the terminal, with any iPhone simulator you have installed:

```sh
xcodebuild test -scheme GymTracker -destination 'platform=iOS Simulator,name=iPhone 17'
```

GitHub Actions runs the unit and UI tests on every push to main and saves screenshots of every
screen as a build artifact.

## Data sources

- Bundled foods: USDA FoodData Central, SR Legacy (April 2018), public domain. Each food is matched
  by hand to one USDA record. Calories, macros, sugar, saturated fat, sodium, cholesterol and
  potassium per 100 g come from that record, along with cup and piece weights where USDA lists
  them.
- Barcode and name search: Open Food Facts, open data (ODbL), fetched live.
