#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:?}
sparkle=${2:?}
fail() { echo "$*" >&2; exit 1; }
read_info() { plutil -extract "$1" raw Info.plist; }
account=$(read_info CFBundleIdentifier)
version=$(read_info CFBundleShortVersionString)
build=$(read_info CFBundleVersion)
repo=JRHUK/prothid
tag=v$version
base=https://github.com/$repo/releases
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[1-9][0-9]*$ ]] || fail "Expected a three-part version and positive integer build."
[[ $(read_info SUFeedURL) == "$base/latest/download/appcast.xml" ]] || fail "Feed URL and release repository disagree."
key_args=(--account "$account")
case $mode in
    local) ;;
    test-update) destination=.build/update-test ;;
    release|publish)
        [[ ${SIGN_IDENTITY:-} == "Developer ID Application: "* ]] || fail "Set SIGN_IDENTITY to your full Developer ID Application certificate name."
        security find-identity -v -p codesigning | grep -F "\"$SIGN_IDENTITY\"" >/dev/null || fail "Developer ID identity unavailable."
        [[ $("$sparkle/bin/generate_keys" --account "$account" -p) == "$(read_info SUPublicEDKey)" ]] || fail "Restore the matching Sparkle signing key in Keychain."
        destination=.build/releases/$tag
        ;;
    *) fail "Use make test-update, release or publish." ;;
esac
if [[ $mode == publish ]]; then
    command -v gh >/dev/null || fail "Install GitHub CLI and run gh auth login."
    [[ -z $(git status --porcelain) ]] || fail "Commit the release changes first."
    commit=$(git rev-parse HEAD)
    [[ $(gh api "repos/$repo/commits/main" --jq .sha) == "$commit" ]] || fail "Push this commit to main before publishing."
    latest=$(gh api "repos/$repo/releases" --jq '[.[] | select(.draft == false and .prerelease == false)] | length')
    if (( latest > 0 )); then
        gh release download -R "$repo" -p appcast.xml -O - > .build/previous-feed.xml
        "$sparkle/bin/sign_update" "${key_args[@]}" --verify .build/previous-feed.xml
        previous=$(xmllint --nonet --xpath 'string(/rss/channel/item[1]/*[local-name()="version"])' .build/previous-feed.xml)
        [[ $previous =~ ^[0-9]+$ && $build -gt $previous ]] || fail "Increase CFBundleVersion above $previous."
    fi
fi
work=$(mktemp -d .build/package.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
app="$work/Prothid.app"
contents="$app/Contents"
out="$work/assets"
mkdir -p "$contents"/{MacOS,Resources,Frameworks} "$out"
cp Info.plist "$contents/"
cp Prothid.icns "$contents/Resources/"
mkdir -p "$contents/Resources/Icons"
cp Icons/*.png "$contents/Resources/Icons/"
cp "$sparkle/LICENSE" "$contents/Resources/Sparkle-License.txt"
framework="$contents/Frameworks/Sparkle.framework"
helpers="$framework/Versions/B"
archs=(arm64 x86_64)
if [[ $mode == local ]]; then
    archs=("$(uname -m)")
    ditto --arch "${archs[0]}" "$sparkle/Sparkle.framework" "$framework"
else
    ditto "$sparkle/Sparkle.framework" "$framework"
fi
# Prothid is unsandboxed. Keep Sparkle's runtime, updater, localisations and licence.
for component in Headers PrivateHeaders Modules XPCServices; do
    rm -rf "$framework/$component" "$helpers/$component"
done
binaries=()
for arch in "${archs[@]}"; do
    swiftc -Osize -whole-module-optimization -target "$arch-apple-macosx14.0" -F "$sparkle" -Xlinker -dead_strip -Xlinker -rpath -Xlinker @executable_path/../Frameworks ./*.swift -o "$work/$arch"
    strip -x "$work/$arch"
    binaries+=("$work/$arch")
done
if [[ $mode == local ]]; then
    mv "${binaries[0]}" "$contents/MacOS/Prothid"
else
    lipo -create "${binaries[@]}" -output "$contents/MacOS/Prothid"
fi
if [[ $mode == local || $mode == test-update ]]; then
    codesign --force --sign - "$framework"
fi
if [[ $mode == local ]]; then
    codesign --force --sign - "$app"
    codesign --verify --strict --deep "$app"
    if [[ -d Prothid.app ]]; then mv Prothid.app "$work/previous.app"; fi
    if ! mv "$app" Prothid.app; then
        if [[ -d $work/previous.app ]]; then mv "$work/previous.app" Prothid.app; fi
        fail "Could not replace the local app."
    fi
    exit 0
fi
archive() { ditto -c -k --sequesterRsrc --keepParent "$app" "$1"; }
if [[ $mode == test-update ]]; then
    account=$account.updatetest
    base=http://127.0.0.1:18763
    key_args=(--ed-key-file "$work/test.key")
    public=$(swift -e 'import Foundation
import CryptoKit
let key = Curve25519.Signing.PrivateKey()
try key.rawRepresentation.base64EncodedString().write(toFile:CommandLine.arguments[1],atomically:true,encoding:.utf8)
print(key.publicKey.rawRepresentation.base64EncodedString())' "$work/test.key")
    plutil -replace SUPublicEDKey -string "$public" "$contents/Info.plist"
    plutil -replace CFBundleIdentifier -string "$account" "$contents/Info.plist"
    plutil -replace SUFeedURL -string "$base/appcast.xml" "$contents/Info.plist"
    codesign --force --sign - "$app"
else
    sign() { codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$1"; }
    for binary in "$helpers/Autoupdate" "$helpers/Updater.app" "$framework" "$app"; do
        sign "$binary"
    done
    codesign --verify --deep --strict "$app"
    archive "$work/notary.zip"
    xcrun notarytool submit "$work/notary.zip" --keychain-profile "${NOTARY_PROFILE:-Prothid}" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute "$app"
fi
codesign --verify --strict --deep "$app"
zip=Prothid-$version.zip
archive "$out/$zip"
prefix="$base/download/$tag/"
if [[ $mode == test-update ]]; then prefix="$base/"; fi
"$sparkle/bin/generate_appcast" "${key_args[@]}" --maximum-deltas 0 --download-url-prefix "$prefix" "$out"
feed="$out/appcast.xml"
"$sparkle/bin/sign_update" "${key_args[@]}" --verify "$feed"
field() { xmllint --nonet --xpath "string(/rss/channel/$1)" "$feed"; }
[[ $(field '*[local-name()="bundleIdentifier"]') == "$account" ]] || fail "Wrong feed identifier."
[[ $(field 'item/*[local-name()="version"]') == "$build" ]] || fail "Wrong feed build."
[[ $(field 'item/enclosure/@url') == "$prefix$zip" ]] || fail "Wrong update URL."
signature=$(field 'item/enclosure/@*[local-name()="edSignature"]')
"$sparkle/bin/sign_update" "${key_args[@]}" --verify "$out/$zip" "$signature"
if [[ $mode == test-update ]]; then
    cp "$out/$zip" "$work/modified.zip"
    printf x >> "$work/modified.zip"
    sed 's/<title>Prothid/<title>Changed/' "$feed" > "$work/modified.xml"
    if "$sparkle/bin/sign_update" "${key_args[@]}" --verify "$work/modified.zip" "$signature" >/dev/null 2>&1 ||
       "$sparkle/bin/sign_update" "${key_args[@]}" --verify "$work/modified.xml" >/dev/null 2>&1; then
        fail "Modified update accepted."
    fi
    echo "Rejected modified ZIP and feed."
fi
mkdir -p "$destination"
mv "$out/$zip" "$out/appcast.xml" "$destination/"
echo "Verified $destination/$zip and $destination/appcast.xml"
if [[ $mode == publish ]]; then
    gh release create "$tag" "$destination/$zip" "$destination/appcast.xml" -R "$repo" --target "$commit" --title "Prothid $version" --generate-notes --latest
fi
