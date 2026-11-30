# CI and TestFlight delivery

## Continuous integration

`.github/workflows/ios-ci.yml` runs on pushes and pull requests targeting `main`. It uses a `macos-26` runner with Xcode 27.1 selected, caches Swift Package Manager directories, resolves package dependencies, builds the `Untitled12` scheme for the iOS Simulator, runs the scheme's unit and UI tests, then installs and launches the app in a booted iPhone simulator. The launch screenshot is uploaded as a seven-day `simulator-launch` workflow artifact. The project currently has no Swift Package Manager or CocoaPods dependencies; the resolve step and cache are ready for package dependencies if they are added later. CI does not use signing secrets, so pull requests can run without them.

The simulator device is selected from the available iPhone simulators on the runner. A missing device, build error, test failure, install failure, launch failure, or screenshot failure fails the workflow.

## Continuous delivery

`.github/workflows/testflight.yml` runs for `v*` tags and can also be started with the GitHub Actions `workflow_dispatch` button. It uses the same pinned macOS/Xcode environment, creates an ephemeral keychain, imports the App Store distribution certificate and the app and widget provisioning profiles, archives and exports an IPA, then uploads it with Apple's `xcrun altool` authenticated by an App Store Connect API key. This uses Apple's Xcode archive/export and upload tools directly, avoiding a separate signing or upload dependency. A final `always()` cleanup step deletes the temporary keychain, installed provisioning profiles, API key file, and temporary signing files, including after a failure.

The TestFlight workflow intentionally fails at its preflight step with a named missing-secret error until all signing secrets below have been configured. This does not affect CI or pull requests. The app and widget bundle identifiers and App Group entitlement are currently:

- App: `com.organizationName.Untitled12`
- Widget: `com.organizationName.Untitled12.untitled12widgetextension`
- App Group: `group.com.organizationName.Untitled12.shared`

Register these identifiers and the App Group in the Apple Developer account used for signing, and create matching App Store provisioning profiles. If these identifiers are changed in Xcode, update the bundle identifier mappings in the workflow and this document as well. The workflow reads provisioning profile names and UUIDs from the supplied profiles.

## GitHub Actions secrets

Add these as repository Actions secrets under Settings > Secrets and variables > Actions. Keep the raw certificate, profiles, and API private key out of Git.

| Secret | Expected value | How to create it |
| --- | --- | --- |
| `APPLE_TEAM_ID` | The Apple Developer Team ID (10-character alphanumeric identifier). | Find it in the Apple Developer account membership details. |
| `APPLE_DISTRIBUTION_CERTIFICATE_BASE64` | Base64 text for the distribution certificate exported as a password-protected `.p12` file. | Create/download an Apple Distribution certificate in the Apple Developer account, export it from Keychain Access as `.p12`, then base64-encode the file (on macOS: `base64 -i distribution.p12`). |
| `APPLE_DISTRIBUTION_CERTIFICATE_PASSWORD` | The password used when exporting the `.p12`. | Set this when exporting the certificate; store the same password here. |
| `APPLE_PROVISIONING_PROFILE_BASE64` | Base64 text for the App Store provisioning profile matching `com.organizationName.Untitled12` and its App Group entitlement. | Create an App Store distribution profile in Certificates, Identifiers & Profiles, download the `.mobileprovision`, then base64-encode it (on macOS: `base64 -i app.mobileprovision`). |
| `APPLE_WIDGET_PROVISIONING_PROFILE_BASE64` | Base64 text for the App Store provisioning profile matching `com.organizationName.Untitled12.untitled12widgetextension` and its App Group entitlement. | Create and download a separate App Store distribution profile for the widget bundle ID, then base64-encode it. |
| `APP_STORE_CONNECT_API_KEY_ID` | The key ID shown for an App Store Connect API key. | In App Store Connect, open Users and Access > Integrations > App Store Connect API, create a key with an App Manager role, and record its key ID. |
| `APP_STORE_CONNECT_ISSUER_ID` | The issuer UUID shown for the App Store Connect API. | Copy the issuer ID from the App Store Connect API page. |
| `APP_STORE_CONNECT_API_KEY_P8_BASE64` | Base64 text of the downloaded `AuthKey_<KEY_ID>.p8` private key. | Download the `.p8` when creating the API key (Apple only offers the download once), then base64-encode it (on macOS: `base64 -i AuthKey_<KEY_ID>.p8`). |

The macOS base64 commands print the encoded output to standard output; copy that output into the corresponding GitHub secret. Never paste the original files or secret values into a workflow, issue, or commit. The App Store Connect app record must exist for the app bundle identifier before the upload can be processed by TestFlight.

## Release procedure

1. In Xcode, increment `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` for the app and widget targets as appropriate; App Store Connect requires a new build number for each upload.
2. Push a version tag such as `v1.0.1` to start delivery, or manually run `TestFlight Delivery` from the Actions tab.
3. Wait for the `Sign, archive, and upload` job to finish. App Store Connect processes the uploaded build before it appears in TestFlight.

The Xcode project currently sets the app version to `1.0` and build number to `1`.
