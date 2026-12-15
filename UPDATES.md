# Direct-download updates

## What works locally

The menu app uses the [official Sparkle 2.11.0 release](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0). The first build downloads the release archive. `Tools/sparkle.sh` pins its SHA-256 and verifies the framework signature. The build embeds the framework with its helpers and copies the license to Resources. The read-only CLI returns before creating the app or updater.

An ordinary build has neither `SUFeedURL` nor `SUPublicEDKey`. **Updates Not Configured…** opens Settings with an explanation. No Sparkle controller is started, no check is scheduled, and no update preference is written. Invalid configuration and initialization errors also disable checks. Existing HUD, audio and shortcut preferences keep their original names.

When configured, manual checks use Sparkle’s standard interface. Automatic checks default to off. The switch uses Sparkle’s persisted setting. Background discoveries wait for the user to open **Update available…**. Automatic downloads and installation are disabled. Last checked comes from Sparkle and does not certify that a check succeeded. An offline failure allows retry and never reports that the app is current.

## Keep the source, binary and feed in one repository

The existing public [Mic Toggle repository](https://github.com/bcharleson/mic-toggle) can host all three. Keep source in Git, upload each final ZIP to a versioned [GitHub Release](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases), and serve a stable appcast XML file from a dedicated [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages) branch or publishing directory in that repo. A separate repository is unnecessary. Use the actual HTTPS Pages address once provisioned. Keep private keys and signing credentials outside the repository, app and public assets.

## Remaining release work

1. Choose and authorize the permanent HTTPS appcast location. Verify anonymous access to the XML and release downloads. Pages has not been set up by this implementation.
2. Have the release owner obtain the real Ed25519 public key from their protected Sparkle signing identity. If none exists, arrange separate key creation and backup following [Sparkle’s setup guide](https://sparkle-project.org/documentation/). Keep the same key across releases. Only the Base64 public key belongs in the app.
3. Keep the bundle identifier stable. Set a new display version and increase the numeric `CFBundleVersion` in `Info.plist` for every release. Supply both environment variables to the build job. The script inserts them into the built plist before signing. An incomplete pair fails the build.

   ```sh
   : "${SPARKLE_FEED_URL:?Provide the real HTTPS appcast URL}"
   : "${SPARKLE_PUBLIC_ED_KEY:?Provide the public Ed25519 key}"
   export SPARKLE_FEED_URL SPARKLE_PUBLIC_ED_KEY
   sh build.sh test
   sh build.sh universal
   sh build.sh test-sparkle
   ```

4. The script signs locally with an ad hoc signature. Before public distribution, use a Developer ID Application release pipeline to sign the nested Sparkle executables, helpers, framework and app inside out with the appropriate entitlements, hardened runtime and timestamp. Verify signatures, notarize, staple and verify the final app. Follow [Sparkle’s distribution guidance](https://sparkle-project.org/documentation/). Do not use the ad hoc build as the public release.
5. Package the final stapled app with `ditto -c -k --keepParent` and a versioned filename. Prepare a release containing that exact ZIP and its SHA-256. For each new version, put the final ZIP and a copy of the previous appcast, if any, in a clean staging directory. Use the real HTTPS download directory for the tag, including its trailing slash. Run the following only on the authorized signing machine with the matching private key available.

   ```sh
   build/deps/Sparkle/bin/generate_appcast --maximum-deltas 0 \
     --download-url-prefix "${RELEASE_ASSET_PREFIX:?Missing versioned release download directory}" \
     "${APPCAST_STAGING_DIR:?Missing staging directory}"
   ```

6. Inspect the generated enclosure URL, length, EdDSA signature, version, minimum OS and prior release entries. Verify the URL downloads the exact signed ZIP. Avoid repacking it. Sparkle verifies the archive before extraction. See [publishing updates](https://sparkle-project.org/documentation/publishing/).
7. Test two configured, signed builds privately before public rollout. Check manual and scheduled discovery, the menu reminder, cancellation, offline retry, rejection of an altered archive, installation and relaunch. Use an isolated test Mac outside active calls. Verify preferences and shortcut registration after relaunch. Publish the ZIP first, then the appcast only after approval. Existing installs without a configured updater require one manual upgrade to the first configured build.

## Offline checks

`sh build.sh test` uses simulated hardware, registrations and updater responses, including offline errors and retries. It requires no network, release credentials or Sparkle archive.

With the verified archive in `build/deps/Sparkle-2.11.0.tar.xz`, run `SPARKLE_OFFLINE=1 sh build.sh universal` and then `sh build.sh test-sparkle`. A missing or changed archive fails closed. The smoke test loads Sparkle from the built app, verifies its delegate selectors and checks the actual plist. It never launches Mic Toggle or starts a network check. These checks cannot validate a live feed or the key pair.
