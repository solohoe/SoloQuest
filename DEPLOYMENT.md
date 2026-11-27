# Deployment from Windows

## Unsigned simulator build

Install GitHub Desktop if you need a visual Git client. Use **File → Add local repository** to open the SoloQuest source folder when it contains Git history. For a ZIP extraction, create a new local repository in the extracted SoloQuest folder first. If you have already created an empty private repository online, connect it as the origin and push the main branch. If you have not created a repository, use **Publish repository** and keep **Keep this code private** selected.

On GitHub, open **Actions → iOS Simulator**. The workflow uses the hosted macos-15 image and its default Xcode, which it prints in each run. It installs or reuses XcodeGen, selects an available iPhone simulator and builds and tests without signing. Runner images change over time. Review the Xcode version in the log whenever the image changes. Download the simulator app and test result artifact from the completed run. The simulator app cannot be installed on a physical iPhone. [GitHub runner image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-Readme.md)

GitHub Actions usage depends on your repository's plan and remaining allowance. Keep paid usage disabled unless you explicitly approve spending. [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

## Later, with explicit approval

1. Enroll in the Apple Developer Program for TestFlight distribution. Apple lists US membership at $99 per year. Create the app record in App Store Connect. [Membership](https://developer.apple.com/programs/whats-included)
2. Register distinct bundle identifiers for the app and widget. Replace the provisional identifiers in project.yml. Register an App Group, enable it for both identifiers, and update Config/SharedGroup.entitlements and ProfileStore.groupID together. Keep these identifiers stable for updates.
3. Create an Apple Distribution certificate and App Store provisioning profiles for both targets. The certificate identifies the signing team. The profiles authorize the specific app and extension identifiers and group capability.
4. Create an App Store Connect API key with the minimum suitable role. In **Settings → Secrets and variables → Actions**, use encrypted secrets for the certificate, its password, both profiles, the API key, key ID and issuer ID. Keep key files out of Git.
5. After simulator CI is green, implement the signed archive/export job using a temporary runner keychain. Keep distribution manually dispatched and require explicit approval before configuration and upload. Verify the current submission SDK before selecting its Xcode. Signed builds and uploads are gated at this milestone.
6. In App Store Connect, assign the uploaded build to an internal tester group and invite your Apple Account. Install TestFlight on your iPhone and accept the invitation. Upload a newer approved build with an incremented build number and update through TestFlight before the old build expires. Each TestFlight build is available for up to 90 days. [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
7. If synchronization is later approved, configure a CloudKit container and validate migration, conflict handling and both CloudKit environments before enabling it for users.

A physical Mac is unnecessary for an unsigned build. If provisioning or signing tooling later requires interactive Xcode access, evaluate a temporary hosted macOS session before any hardware purchase.
