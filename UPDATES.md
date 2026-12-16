# Direct-download updates

## Proposed rollout, pending approval

The public [v1.1.0 release](https://github.com/bcharleson/mic-toggle/releases/tag/v1.1.0) is build 3. Its ZIP contains an ad hoc signed app with Sparkle but no feed or public key. A server-side change cannot activate those installs. Leave the published tag and ZIP unchanged.

- **Feed** — propose `https://bcharleson.github.io/mic-toggle/appcast.xml`. This is a plan, not an active endpoint. GitHub Pages is currently off. After approval serve `.nojekyll` and `appcast.xml` from the root of a dedicated `gh-pages` branch. Confirm the exact HTTPS address before distribution. Serve only public metadata there. Keep the binaries in GitHub Releases.
- **Signing** — the designated Mac has a Sparkle Ed25519 key in Keychain under account `mic-toggle-releases`. Reuse this account for every appcast. Do not generate a replacement. Only the Base64 public key belongs in `SparklePublicKey.txt`. The SHA-256 of its decoded 32 bytes is `f07979b4dd1262957a02a828edaf78a8aa60d2b2c3a1fde36406a531b0c47d9f`. Protect the signing Mac and plan for key recovery separately. Sparkle signs the ZIP. The app itself uses ad hoc signing.
- **Bootstrap** — 1.1.1 (build 4) is the locally staged manual install. The tag and publication are pending. The proposed asset is `https://github.com/bcharleson/mic-toggle/releases/download/v1.1.1/MicToggle-1.1.1-macOS-universal.zip`. After private validation, publish the ZIP and checksum first, then publish its appcast. Verify both anonymously. On each Mac, outside calls and with no hold in progress, quit the old app, replace it in Applications, open one copy and confirm the saved shortcut and HUD. Enable automatic checks only by choice. Use **Check for Updates** to verify the current release.
- **Next update** — keep the existing 1.1.2 (build 5) rehearsal out of the public feed. It exercises version progression with the same features. Package and sign a genuine change for the next release with a higher build number than any distributed copy. Do not reuse a test URL in production. Each public release needs its own approval. Roll back a bad offer by restoring the last verified feed. Send a fix with a higher build number to Macs that already updated.

## What works locally

The menu app uses the [official Sparkle 2.11.0 release](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0). The first build downloads the release archive. `Tools/sparkle.sh` pins its SHA-256 and verifies the framework signature. The build embeds the framework with its helpers and copies the license to Resources. The read-only CLI returns before creating the app or updater.

An ordinary build has neither `SUFeedURL` nor `SUPublicEDKey`. **Updates Not Configured…** opens Settings with an explanation. No Sparkle controller is started, no check is scheduled, and no update preference is written. Invalid configuration and initialization errors also disable checks. Existing HUD, audio and shortcut preferences keep their original names.

When configured, manual checks use Sparkle’s standard interface. Automatic checks default to off. The switch uses Sparkle’s persisted setting. Background discoveries wait for the user to open **Update available…**. Automatic downloads and installation are disabled. Last checked comes from Sparkle and does not certify that a check succeeded. An offline failure allows retry and never reports that the app is current.

## Keep the source, binary and feed in one repository

The existing public [Mic Toggle repository](https://github.com/bcharleson/mic-toggle) can host all three. Keep source in Git, upload each final ZIP to a versioned [GitHub Release](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases), and serve a stable appcast XML file from a dedicated [GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages) branch or publishing directory in that repo. A separate repository is unnecessary. Use the actual HTTPS Pages address once provisioned. Keep private keys and signing credentials outside the repository, app and public assets.

## Bootstrap publication checklist

The local candidate lives under `build/bootstrap-1.1.1/`. It is ignored by Git. Keep a copy of the approved bytes until the public downloads have been verified. Rebuilding or repacking requires a new checksum and signature.

1. Review the source changes including the public pin and release checker. After approval, commit the intended source and tag that commit `v1.1.1`. Recheck that the remote tag and release are still unused and that Pages can serve the exact embedded URL. Stop if the URL would differ.
2. Stage a draft GitHub release using `release-notes.md` as the body and only the ZIP and checksum from `assets/` as downloads. Leave the prior release intact. Verify the draft assets before publication.
3. Once authorized, publish the release assets first. Download both anonymously over HTTPS, compare to the approved local files and run the offline checker against the downloaded ZIP and staged appcast. Stop on any mismatch.
4. After Pages approval, deploy only the contents of `pages/`. Verify the public appcast returns XML over HTTPS without authentication and matches the staged bytes. Recheck the downloaded ZIP against the served XML. Keep announcements and manual installs on hold until these checks pass.
5. If the first feed fails, withdraw the offer with a valid empty channel. For subsequent releases restore the previous verified feed. Never replace a published ZIP in place.

## Preparing a future release

1. Keep the embedded feed URL stable. Verify anonymous access to the XML and prior release downloads.
2. After preparing the verified Sparkle tools with `sh Tools/sparkle.sh`, confirm the public pin on the signing Mac with `build/deps/Sparkle/bin/generate_keys --account mic-toggle-releases -p | cmp - SparklePublicKey.txt`. Stop on any error or mismatch. Never supply a private seed to the build.
3. Keep the bundle identifier stable. Set a new display version and increase the numeric `CFBundleVersion` in `Info.plist` for every release. Set only the verified feed URL. The build inserts the URL and pinned public key into the packaged plist before signing. An invalid configuration or conflicting key override fails the build.

   ```sh
   : "${SPARKLE_FEED_URL:?Provide the real HTTPS appcast URL}"
   unset SPARKLE_PUBLIC_ED_KEY
   export SPARKLE_FEED_URL
   sh build.sh test
   sh build.sh universal
   sh build.sh test-sparkle
   ```

4. Use the locally ad hoc signed app. Check it with `codesign --verify --deep --strict --all-architectures "build/Mic Toggle.app"`. This does not certify Gatekeeper acceptance. Stop if macOS blocks the app. The bootstrap must come from a trusted source because prior installations cannot authenticate it with Sparkle.
5. Package the verified app with `ditto -c -k --keepParent` and a versioned filename. Prepare a release containing that exact ZIP and its SHA-256. For each new version, put the final ZIP and a copy of the previous appcast, if any, in a clean staging directory. Use the real HTTPS download directory for the tag, including its trailing slash. Run the following only on the authorized signing machine with the matching private key available.

   ```sh
   build/deps/Sparkle/bin/generate_appcast --account mic-toggle-releases --maximum-deltas 0 \
     --download-url-prefix "${RELEASE_ASSET_PREFIX:?Missing versioned release download directory}" \
     "${APPCAST_STAGING_DIR:?Missing staging directory}"
   ```

6. Inspect the generated enclosure URL, length, EdDSA signature, version, minimum OS and prior release entries. Verify the URL downloads the exact signed ZIP. Avoid repacking it. Sparkle verifies the archive before extraction. See [publishing updates](https://sparkle-project.org/documentation/publishing/).
7. Test two configured, signed builds privately before public rollout. Check manual and scheduled discovery, the menu reminder, cancellation, offline retry, rejection of an altered archive, installation and relaunch. Use an isolated test Mac outside active calls. Verify preferences and shortcut registration after relaunch. Publish the ZIP first, then the appcast only after approval. Existing installs without a configured updater require one manual upgrade to the first configured build.

## Check the staged release offline

Set the approved feed URL as in step 3. The checker uses the same public pin as the build. For the proposed first configured build, run the following from the repository root with the signed files in an ignored staging directory.

```sh
sh build.sh check-release 3 build/staging/MicToggle-1.1.1-macOS-universal.zip build/staging/appcast.xml
```

The number is the previous public build. Change it to 4 for the next update. The checker reads the archived app plist and requires the expected identifier, feed, public key, opt-in defaults, higher numeric build, versioned filename, matching first RSS item, GitHub asset URL and byte length. It verifies the Ed25519 enclosure signature against the entire ZIP using CryptoKit. It never signs, installs or uploads anything. It does not authenticate the feed itself or verify Developer ID, notarization or network availability. Recheck the downloaded ZIP before deploying the appcast. The release owner must verify the trusted public key independently.

## Offline checks

`sh build.sh test` uses simulated hardware, registrations and updater responses, including offline errors and retries. It also verifies [RFC 8032 section 7.1, test 2](https://www.rfc-editor.org/rfc/rfc8032.html#section-7.1) using the published one-byte message, signature and public key. This exercises the enclosure verifier and rejection of altered content without signing a ZIP. It requires no network, release credentials or Sparkle archive.

With the verified archive in `build/deps/Sparkle-2.11.0.tar.xz`, run `SPARKLE_OFFLINE=1 sh build.sh universal` and then `sh build.sh test-sparkle`. A missing or changed archive fails closed. The smoke test loads Sparkle from the built app, verifies its delegate selectors and checks the actual plist. It never launches Mic Toggle or starts a network check. These checks cannot validate a live feed or the key pair.
