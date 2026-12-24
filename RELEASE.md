# Updating Prothid for macOS

Prothid 0.10.0 (build 28) is the first version with Sparkle. After the first public release, ask users of older builds to quit, download the ZIP from [Latest](https://github.com/JRHUK/prothid/releases/latest), unzip it and replace Prothid in Applications once. Requires macOS 14 or later.

The app checks [the signed feed](https://github.com/JRHUK/prothid/releases/latest/download/appcast.xml) on launch and approximately hourly while running. This URL only works after the first release. The green arrow opens the update prompt when a download is ready. Otherwise the update installs on quit. Restarting disconnects IRC. Help includes manual checking and an automatic updates toggle.

## Set up the release Mac once

1. Install Xcode command line tools and a Developer ID Application certificate with its private key from your Apple Developer account. Run `security find-identity -v -p codesigning`. Set the SIGN_IDENTITY environment variable to the full quoted Developer ID Application name in your release shell. If there is exactly one such identity you can use the command below.
2. Run `xcrun notarytool store-credentials Prothid` and follow the prompts. Use an app-specific password if authenticating with an Apple ID. Set NOTARY_PROFILE if using another profile.
3. Install [GitHub CLI](https://cli.github.com/) and run `gh auth login` with write access to JRHUK/prothid.
4. Keep the Sparkle key for account `app.prothid.irc` in the login Keychain. Make an encrypted backup following [Sparkle's signing instructions](https://sparkle-project.org/documentation/). Never commit, upload or casually replace the private key. The public key in Info.plist must match installed copies.

```sh
export SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application:/{print $2}')"
```

## Publish

For the first release keep 0.10.0 and 28. For each subsequent release increase both CFBundleShortVersionString and CFBundleVersion in Info.plist. For example, for the next patch run

```sh
plutil -replace CFBundleShortVersionString -string 0.10.1 Info.plist
plutil -replace CFBundleVersion -string 29 Info.plist
```

1. Run `make test-update`. It builds for Intel and Apple silicon, verifies signatures and checks that a changed feed and ZIP are rejected. Test files use a disposable key and a local feed. Never distribute .build/update-test or the development Prothid.app.
2. Review and commit all release changes on main, then run `git push origin main`.
3. Run `make publish` from the project root. This checks the pushed commit and previous feed, builds, signs, notarises, staples, verifies and publishes a public Latest GitHub release with the version tag and both assets. Approve signing prompts locally.
4. Check the Latest link and use Help → Check for Updates on a Mac running the previous updater-enabled release. Verify the new version after relaunch.

For manual publication, run `make release` and attach the untouched ZIP and appcast.xml from .build/releases/v0.10.0/ (using the current version) to the matching v0.10.0 tag on GitHub. Publish both together as Latest. Keep the repository public and include both assets on every Latest release. To roll back, release the corrected code with a new version and a higher build number.
