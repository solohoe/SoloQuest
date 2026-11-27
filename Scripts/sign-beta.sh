#!/usr/bin/env bash
set -euo pipefail
umask 077

: "${TEAM_ID:?Missing APPLE_TEAM_ID}"
: "${CERTIFICATE:?Missing DIST_CERTIFICATE_BASE64}"
: "${CERTIFICATE_PASSWORD:?Missing DIST_CERTIFICATE_PASSWORD}"
: "${APP_PROFILE:?Missing APP_PROVISIONING_PROFILE_BASE64}"
: "${WIDGET_PROFILE:?Missing WIDGET_PROVISIONING_PROFILE_BASE64}"
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]

work="$(mktemp -d "$RUNNER_TEMP/soloquest-signing.XXXXXX")"
output="$RUNNER_TEMP/soloquest-beta"
profiles_dir="$HOME/Library/MobileDevice/Provisioning Profiles"
search_profiles_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
keychain="$work/beta.keychain-db"
keychain_password="$(openssl rand -hex 24)"
app_uuid=""
widget_uuid=""
cleanup() {
    security delete-keychain "$keychain" >/dev/null 2>&1 || true
    for uuid in "$app_uuid" "$widget_uuid"; do
        if [[ -n "$uuid" ]]; then
            rm -f -- "$profiles_dir/$uuid.mobileprovision" "$search_profiles_dir/$uuid.mobileprovision"
        fi
    done
    rm -f -- Config/GeneratedAppSigning.xcconfig Config/GeneratedWidgetSigning.xcconfig
    rm -rf -- "$work"
}
trap cleanup EXIT

mkdir -p "$profiles_dir" "$search_profiles_dir" "$output"
printf '%s' "$CERTIFICATE" | base64 -D > "$work/distribution.p12"
printf '%s' "$APP_PROFILE" | base64 -D > "$work/app.mobileprovision"
printf '%s' "$WIDGET_PROFILE" | base64 -D > "$work/widget.mobileprovision"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 7200 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$work/distribution.p12" -P "$CERTIFICATE_PASSWORD" -A -t cert -f pkcs12 -k "$keychain" >/dev/null
security set-key-partition-list -S apple-tool:,apple: -k "$keychain_password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"

for target in app widget; do
    security cms -D -i "$work/$target.mobileprovision" -o "$work/$target.plist"
done

python3 - "$work" "$TEAM_ID" <<'PY'
import datetime
import pathlib
import plistlib
import re
import sys

work = pathlib.Path(sys.argv[1])
team = sys.argv[2]
project = pathlib.Path("project.yml").read_text()
bundles = re.findall(r"PRODUCT_BUNDLE_IDENTIFIER:\s*(\S+)", project)[:2]
group = plistlib.loads(pathlib.Path("Config/SharedGroup.entitlements").read_bytes())
group = group["com.apple.security.application-groups"][0]
options = {
    "method": "app-store-connect",
    "destination": "export",
    "teamID": team,
    "signingStyle": "manual",
    "signingCertificate": "Apple Distribution",
    "manageAppVersionAndBuildNumber": False,
    "testFlightInternalTestingOnly": True,
    "provisioningProfiles": {},
}
def require(ok, message):
    if not ok:
        raise SystemExit(message)

require(len(bundles) == 2 and bundles[0] != bundles[1], "Expected app and widget bundle identifiers.")
for target, bundle in zip(("app", "widget"), bundles):
    profile = plistlib.loads((work / f"{target}.plist").read_bytes())
    entitlements = profile["Entitlements"]
    uuid = profile["UUID"]
    require(bool(re.fullmatch(r"[0-9a-fA-F-]{36}", uuid)), f"Invalid {target} provisioning profile UUID.")
    require(team in profile.get("TeamIdentifier", []), f"Wrong team in the {target} provisioning profile.")
    require(entitlements.get("application-identifier") == team + "." + bundle,
            f"Wrong bundle identifier in the {target} provisioning profile.")
    require(group in entitlements.get("com.apple.security.application-groups", []),
            f"Missing App Group in the {target} provisioning profile.")
    require(profile["ExpirationDate"] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None),
            f"The {target} provisioning profile has expired.")
    require(not profile.get("ProvisionedDevices") and not profile.get("ProvisionsAllDevices")
            and not entitlements.get("get-task-allow"), f"Use an App Store profile for the {target}.")
    options["provisioningProfiles"][bundle] = uuid
    (work / f"{target}.uuid").write_text(uuid)
    stem = "App" if target == "app" else "Widget"
    pathlib.Path(f"Config/Generated{stem}Signing.xcconfig").write_text(
        f"DEVELOPMENT_TEAM = {team}\nCODE_SIGN_STYLE = Manual\n"
        f"CODE_SIGN_IDENTITY = Apple Distribution\nPROVISIONING_PROFILE_SPECIFIER = {uuid}\n"
    )
(work / "ExportOptions.plist").write_bytes(plistlib.dumps(options))
PY

app_uuid="$(cat "$work/app.uuid")"
widget_uuid="$(cat "$work/widget.uuid")"
for directory in "$profiles_dir" "$search_profiles_dir"; do
    cp "$work/app.mobileprovision" "$directory/$app_uuid.mobileprovision"
    cp "$work/widget.mobileprovision" "$directory/$widget_uuid.mobileprovision"
done
xcodegen generate
xcodebuild archive -project SoloQuest.xcodeproj -scheme SoloQuest -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$output/SoloQuest.xcarchive" \
    CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER"
xcodebuild -exportArchive -archivePath "$output/SoloQuest.xcarchive" \
    -exportPath "$output/export" -exportOptionsPlist "$work/ExportOptions.plist"
test -f "$output/export/SoloQuest.ipa"
ditto -c -k --keepParent "$output/SoloQuest.xcarchive" "$output/SoloQuest.xcarchive.zip"
