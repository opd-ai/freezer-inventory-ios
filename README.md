# Freezer Inventory

A native SwiftUI app for keeping track of meals in the freezer and deciding what to use next. Inventory data is stored on-device.

## Features

- Record meals with a frozen date, portion count, freezer spot, photo, and note; edit or delete them later.
- See the oldest meals first, search the inventory, and take one or all portions from a list row or detail screen.
- Manage freezer spots, set optional local reminders, and review recent freezer activity and monthly totals.
- Create printable/shareable freezer labels, export CSV or JSON backups, and restore from a JSON backup.
- Add a home-screen widget showing meals to use next.

## Requirements

- Xcode 27.1 is the version pinned for CI and is known to build this project. The app and widget targets set iOS 26.0 as their minimum deployment target.
- Swift Package Manager dependencies: none. CocoaPods dependencies: none.
- The app uses Apple's SwiftUI, WidgetKit, Charts, UserNotifications, PhotosUI, and PDF/printing APIs.

## Setup

1. Clone the repository and open `Untitled12.xcodeproj` in Xcode:

   ```sh
   git clone https://github.com/opd-ai/freezer-inventory-ios.git
   cd freezer-inventory-ios
   open Untitled12.xcodeproj
   ```

2. Resolve project package dependencies (there are currently no external packages):

   ```sh
   xcodebuild -resolvePackageDependencies -project Untitled12.xcodeproj -scheme Untitled12
   ```

3. In Xcode, select the `Untitled12` scheme and an installed iOS 26 simulator, then use Product > Run. To see the destinations available to the command line, run:

   ```sh
   xcodebuild -showdestinations -project Untitled12.xcodeproj -scheme Untitled12
   ```

## Build, run, and test from the command line

Use a simulator name shown by `-showdestinations` in place of `iPhone 17 Pro` below:

```sh
xcodebuild build -project Untitled12.xcodeproj -scheme Untitled12 -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build CODE_SIGNING_ALLOWED=NO
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Untitled12.app
xcrun simctl launch booted com.organizationName.Untitled12
xcodebuild test -project Untitled12.xcodeproj -scheme Untitled12 -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build CODE_SIGNING_ALLOWED=NO
```

Boot the selected simulator in Simulator.app before using the `simctl` commands. The Xcode project currently uses the `Untitled12` scheme and the app bundle identifier `com.organizationName.Untitled12`.

## CI and CD

GitHub Actions runs simulator builds, unit/UI tests, and a simulator launch check on pushes and pull requests to `main`. A separate workflow archives and uploads tagged or manually dispatched releases to TestFlight after signing secrets are configured. See [docs/CI-CD.md](docs/CI-CD.md) for workflow details and required secrets.

## Project structure

- `Untitled12/` — SwiftUI app, data models, views, app resources, and entitlements.
- `Untitled12WidgetExtension/` — WidgetKit extension.
- `Untitled12Tests/` — unit tests.
- `Untitled12UITests/` — UI and launch tests.
- `Untitled12.xcodeproj/` — Xcode project and targets.
- `.github/workflows/` — GitHub Actions CI and TestFlight delivery workflows.
- `docs/CI-CD.md` — pipeline and signing setup.

## License and contributions

No license has been selected. Until one is added, all rights are reserved. Contributions should be submitted through pull requests.
