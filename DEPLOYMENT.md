# Deployment from Windows

## Unsigned simulator builds

Publish the private SoloQuest repository from GitHub Desktop on Windows. On GitHub, open **Actions → iOS Simulator**. A push to main starts the workflow, and **Run workflow** can start it manually. The GitHub-hosted macOS runner prints the selected Xcode version, generates the Xcode project, builds the app and extension, tests them, and uploads the simulator artifact. The simulator artifact runs on a simulator and cannot install on an iPhone.

The unsigned workflow needs no Apple credentials. GitHub Actions usage depends on your plan and remaining allowance. Review available minutes before running optional build jobs. [GitHub billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

## Free personal install from Windows

This installs SoloQuest on your own iPhone with a free Apple ID. No Apple Developer Program membership is needed. The app stops opening after 7 days until you install it again. Your saved data stays on the phone between installs as long as you use the same Apple ID. Widgets may show as unavailable because free signing may not grant the shared App Group. The app itself falls back to its own storage and keeps working.

1. On GitHub, open **Actions → Free iPhone Build → Run workflow** and run it on main. It builds an unsigned iPhone copy and needs no Apple credentials.
2. When the run finishes, open it and download **SoloQuest-free-iphone-build** under Artifacts. GitHub keeps the download for 90 days. Unzip it. Use **SoloQuest-widgets.ipa**, which asks for the shared storage widgets need. If the sideloading tool rejects it, use **SoloQuest-basic.ipa**, which works everywhere but leaves widgets empty.
3. On Windows, install iTunes and iCloud from Apple's website, not the Microsoft Store versions, because the sideloading tool needs Apple's drivers. Then install a sideloading tool such as Sideloadly or AltStore with AltServer. These are third-party tools that ask for your Apple ID to sign the app. Some people use a separate Apple ID for this.
4. Connect the iPhone with a cable, unlock it and tap **Trust** if asked.
5. Open the sideloading tool, select the IPA, choose your iPhone, enter your Apple ID and start the install.
6. On the iPhone, open **Settings → General → VPN & Device Management**, select your Apple ID and tap **Trust**.
7. If iOS asks, turn on **Settings → Privacy & Security → Developer Mode** and restart the phone.
8. Open SoloQuest. Before 7 days pass, install the same file or a newer build again with the same Apple ID. AltStore can refresh automatically over Wi-Fi while AltServer runs on the PC.

Free Apple IDs can only have a few sideloaded apps at a time, and the widget extension may count toward that limit. If a free install fails because an app ID is unavailable, let the tool change the bundle ID, or update project.yml, Config/SharedGroup.entitlements and ProfileStore.groupID together.

## Personal iPhone beta

The **Personal iPhone Beta** workflow is manual and only accepts main. Archive signing and TestFlight upload use separate GitHub Actions environments. Have the repository owner approve enabling each environment and approve using credentials before running the workflow. Where the GitHub plan supports required reviewers for private environments, configure that approval gate too. Never put any signing files, private key text or passwords into Git, a commit message or chat.

1. After approving enrollment, join the Apple Developer Program and create the app record in App Store Connect. Apple lists US membership at $99 per year. [Apple membership](https://developer.apple.com/programs/whats-included)
2. Register the app and widget bundle IDs and an App Group. Both IDs need access to the same group. If they differ from the provisional values, update project.yml, Config/SharedGroup.entitlements and ProfileStore.groupID together before signing. Keep IDs stable for updates. [Apple App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups)
3. Prepare an Apple Distribution certificate and the corresponding private key as a password-protected .p12, plus separate **App Store** provisioning profiles for the app and widget. A signing certificate identifies your team, while each profile authorizes a specific target. If you do not have a signing identity, use an approved hosted macOS session or another workflow supported by your Apple team for generating and exporting it. No physical Mac is required for the simulator workflow.
4. In GitHub **Settings → Environments**, create **soloquest-signing**. Add variables **APPLE_TEAM_ID** and **SOLOQUEST_SIGNING_ENABLED**. Set the latter to **true** only when authorized. Add these environment secrets. **DIST_CERTIFICATE_BASE64** contains the base64-encoded .p12, **DIST_CERTIFICATE_PASSWORD** is its password, and **APP_PROVISIONING_PROFILE_BASE64** and **WIDGET_PROVISIONING_PROFILE_BASE64** are the base64-encoded profile files. On Windows, PowerShell’s `[Convert]::ToBase64String([IO.File]::ReadAllBytes('path-to-file'))` performs the conversion. Paste the values only into GitHub’s secret fields. [GitHub environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
5. To test signing without sending anything to Apple, open **Actions → Personal iPhone Beta → Run workflow**, select **archive**, type **ARCHIVE**, and run it. On success, the private run retains a signed archive and IPA for three days. Xcode 26 or newer is checked on the macOS 26 runner. This export is for internal TestFlight. [Apple SDK requirements](https://developer.apple.com/news/upcoming-requirements/)
6. When upload is separately authorized, create **soloquest-testflight** with variable **SOLOQUEST_TESTFLIGHT_ENABLED** set to **true**. Add **ASC_API_KEY_BASE64**, **ASC_KEY_ID**, and **ASC_ISSUER_ID** as environment secrets. Use an App Store Connect team API key with access to upload. Then manually run **testflight**, typing **UPLOAD**. The job signs and uploads an internal-testing build after the upload gate. [Apple upload instructions](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
7. In App Store Connect, create an internal tester group and assign the processed build. Invite your testing Apple Account. Install TestFlight on your iPhone and accept the invitation. TestFlight builds expire after up to 90 days. Start a new approved run with a new build number before expiry and update through TestFlight. [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)

Signing and uploads have to be validated with the actual Apple team, profiles and credentials. Optional automatic CloudKit sync requires separate design, entitlements and development and production validation.
