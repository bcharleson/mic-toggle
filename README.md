# Mic Toggle

Mic Toggle is a free, open source menu bar app for macOS. It shows whether this Mac’s default microphone is muted, and it can mute or unmute that input.

Use **Control–Option–Command–M (⌃⌥⌘M)** to mute or unmute your Mac’s default microphone. Mic Toggle handles the shortcut itself and shows the input state in the menu bar. No separate workflow is required. The app does not record audio.

If you use more than one Mac, install a copy on each computer. Each Mac runs its own copy, and you control that Mac’s mic locally from its own menu bar or shortcut, so you always know which Mac is listening. The Macs do not communicate with each other. Mic Toggle has no network listener.

A fresh Mac starts in **Monitor Only**: the keyboard shortcut is off, but the menu bar indicator and HUD still show mic state.

Mic Toggle reads and changes the default input’s mute and level controls through Core Audio. It does not open a recording stream, and `Info.plist` has no microphone usage description. Network use is limited to optional update checks. The app uses no analytics.

## Set up the shortcut

1. [Install Mic Toggle 1.1.1](#install-mic-toggle-111) and open it from Applications. Click the microphone in the menu bar. A fresh Mac starts in **Monitor Only**, so the app has no shortcut until you choose one.
2. Check that **⌃⌥⌘M** is free. If another app or service uses it, [resolve the conflict](#troubleshooting) first. Only one control should handle each press.
3. Choose **Direct ⌃⌥⌘M → Enable Direct ⌃⌥⌘M**. Reopen the menu and confirm the checkmark beside **Direct ⌃⌥⌘M**.
4. Outside a call, press the shortcut once. Check the icon and device name. If the change is confirmed, press again to restore the starting state. If the icon is hollow or a warning appears, check the input controls before pressing again.

Keep Mic Toggle running. The mode is saved on this Mac. **Each Mac’s microphone state is independent.** Muting this computer leaves every other computer unchanged.

For a single-key alternative, choose **Direct F13 → Enable Direct F13** if F13 is free. This replaces the previous hotkey and overrides normal F13 use. Choose **Monitor Only** to release the app’s shortcut and keep the indicator.

### One-handed use

On an extended keyboard with a reachable, unused **F13**, use **Direct F13**. A mouse click on the HUD also toggles without changing the selected shortcut. The HUD always toggles, even in Hold to Talk mode.

Version 1.1.1 includes **Direct ⌃⇧A**. Choose **Direct ⌃⇧A → Enable Direct ⌃⇧A** for a left-hand chord on a US keyboard. The preset uses the physical A position. You can also record this combination under **Choose Shortcut…**. Check your layout, terminal and app bindings first. Some terminals treat Control-Shift-A like Control-A. Avoid unmodified typing keys. If you prefer another function key, record it with **Choose Shortcut…** and check whether your keyboard requires Fn.

Only one shortcut is active. Choosing another replaces it and keeps any existing Hold to Talk preference. A registration failure returns to **Monitor Only**. Reopen the menu to check the selection. Choose **Direct ⌃⌥⌘M → Enable Direct ⌃⌥⌘M** to return to the original binding. No keyboard remapper or additional shortcut is required.

## Settings and updates

Open **Settings…** from the menu-bar mic. **General** uses the same keyboard shortcut, Hold to Talk and HUD preferences as the menu. **Updates** shows the app version and build, last check, manual check button and automatic-check switch.

The 1.1.1 download includes Sparkle update checks against `https://bcharleson.github.io/mic-toggle/appcast.xml`. Automatic checks start off, and automatic installation stays off. Use **Check for Updates**, or turn on automatic checks in Settings. A scheduled update shows **Update available** in the menu bar. Open the menu and select the update to review it in Sparkle. Installation requires a user choice. The mic, HUD and shortcuts work offline. A local build with no feed or public key leaves updates inactive. [Release setup and testing](UPDATES.md) covers hosting downloads and the feed in one repository.

## Custom shortcut

Choose **Choose Shortcut…** in the mic menu, press a single key or combination, and review it before clicking **Enable**. Escape cancels. The current shortcut is suspended while recording. Pick an unused key such as F14 if available. A global letter, number or Space can take over normal typing and toggle the microphone unexpectedly. macOS may reserve some shortcuts or require Fn for function keys.

The shortcut follows the physical key and is saved on this Mac. **Change Shortcut…** replaces a custom binding. The existing **Direct ⌃⌥⌘M** and **Direct F13** choices remain available. A registration conflict leaves **Monitor Only** active. Free the shortcut or choose another. Check the selected mode before relying on it.

## Mic HUD

Click the menu-bar mic and choose **Mic HUD → Top Right** or another corner. Each Mac remembers its own choice. Choose **Off** (the default) to hide it. The translucent badge sits inside the primary display’s usable area and accepts a single click to mute or unmute the default input without switching apps.

Hover over either end to see a horizontal resize cursor. **Drag either end horizontally to resize** or choose **Mic HUD → Size** for 1× through 5×. The badge remembers its size on this Mac. The narrow ends are reserved for resizing. Click the icon or text to toggle.

**Drag the middle of the badge to move it.** Release to save the spot on that display. Dragging never toggles the microphone. The HUD stays above ordinary windows across Spaces. If you choose a corner or hide the badge, **Mic HUD → Last Dragged Position** brings it back. If the display disconnects, the badge temporarily moves to the primary display’s top right.

The HUD works even in **Monitor Only**, which disables the keyboard shortcut. **Hold to Talk** applies to the keyboard only. A HUD click toggles until the next change. Clicks are ignored during a hold, while a change is being verified, or if the displayed state or device no longer matches. Wait for the badge to confirm the change.

- **MIC ON** (green) means the default input may transmit audio.
- **MUTED** (red) means Mic Toggle confirmed mute.
- **Amber warning triangle** shows the input name and **Mute unverified**. **UNKNOWN** means the name is unavailable. Long names are shortened in the middle. Hover for the full name and explanation. The toggle stays disabled while mute is uncertain.

For multiple Macs, check each display separately and verify that each voice app follows that Mac’s default input. The HUD cannot show another Mac’s mic or an app using a different input.

### Nimvo Microphone and uncertain mute

Nimvo’s iPhone audio reaches macOS through a virtual input. The observed driver (0.1.0) publishes no device mute or input gain on its main element or mono channel. Process mute only affects the calling process. Mic Toggle cannot verify or change what another app hears through this input. Version 1.1.0 shows **UNKNOWN**. Version 1.1.1 shows **Nimvo Microphone** with an amber warning and **Mute unverified**. Both disable the HUD toggle and report `unsupported` (exit 2). Version 1.1.1 adds guidance to the menu and HUD tooltip.

For isolation, pause the listening session first. In Nimvo on the iPhone, touch and hold the mic button and turn off **Use as Mac mic**. [Nimvo may automatically restore the previous Mac input](https://nimvo.cwb.sh/guides/use-iphone-as-mac-microphone/). Check the new default and the listening app’s actual input before resuming. Stopping the iPhone stream does not prove that the Mac is muted.

## Hold to Talk

Mic Toggle 1.1.0 adds one optional checkbox. Version 1.0.1 supports toggle only.

1. Choose one direct shortcut. Leave **Hold to Talk** unchecked for ordinary toggle. Outside a call, use toggle to mute if needed. Verify **Muted** on the intended device.
2. Check **Hold to Talk**. Hold the same key or chord, wait for **Mic On**, speak, then release and verify **Muted**. The icon and tones follow observed input changes, never key position. Wait for verification before pressing again.
3. Uncheck to return to toggle. Monitor Only suspends the saved hold preference. If an input is already live, holding leaves it live. Uncheck and mute it explicitly. Unknown or unsupported inputs cannot start a hold. Gain-only inputs need a previously saved level from muting with the app.

Release requests mute on the original device, even after a short tap. A switch of default input never opens the replacement. Check both devices after a switch. The app also attempts to end a hold on uncertain readings, shortcut changes, sleep notifications, session deactivation or after about 30 seconds. Release and press again for another turn. An external mute ends an open hold.

**Check the slashed mic after release.** Mute can be retried once during a roughly 750 ms verification window. A missing key-up, stalled app, crash, disconnect or late driver write can leave a mic live. Stop speaking and use the device’s own mute if uncertain.

## Install Mic Toggle 1.1.1

[Mic Toggle 1.1.1](https://github.com/bcharleson/mic-toggle/releases/tag/v1.1.1) is the latest published release. It requires **macOS 13 or later**. The universal ZIP contains both Apple silicon (`arm64`) and Intel (`x86_64`) code. **Intel runtime is unverified.** The only Intel check was a read-only status command under Rosetta on Apple silicon. No developer tools are needed to use the prebuilt app.

**macOS may block the app from opening.** The app is signed ad hoc and has not been notarized by Apple. Leave security settings in place if macOS blocks it. A matching checksum verifies the file against the expected bytes. It cannot authenticate the publisher or guarantee that the app will open.

1. Download both release files into the same folder. Keep the original filenames.
   - [`MicToggle-1.1.1-macOS-universal.zip`](https://github.com/bcharleson/mic-toggle/releases/download/v1.1.1/MicToggle-1.1.1-macOS-universal.zip) contains Mic Toggle.app. The MIT license is in this repository and the Sparkle license is inside the app.
   - [`MicToggle-1.1.1-macOS-universal.zip.sha256`](https://github.com/bcharleson/mic-toggle/releases/download/v1.1.1/MicToggle-1.1.1-macOS-universal.zip.sha256) contains the ZIP’s SHA-256 checksum.
2. Open Terminal in that folder and run the following command.

   ```sh
   shasum -a 256 -c MicToggle-1.1.1-macOS-universal.zip.sha256
   ```

   Continue only if you see `MicToggle-1.1.1-macOS-universal.zip: OK`. The expected SHA-256 is `efabc3bdc483d26c76177e813487c42acd6fed283f6b4472a958ac70178ae74d`.
3. Double-click the ZIP in Finder and drag `Mic Toggle.app` into Applications. Quit any older copy before replacing it.
4. Open Mic Toggle from Applications, then [set up the shortcut](#set-up-the-shortcut).

### Everyday use

There is no Dock icon or main window. Click the menu-bar icon for the input name, state, checked mode, warnings and **Quit Mic Toggle**. Quitting releases the shortcut. During an active hold, normal quit requests mute without waiting for confirmation. Otherwise quitting leaves the input alone.

**Start at login.** Mic Toggle does not add itself to Login Items. Open it manually after login, or add `Mic Toggle.app` yourself in System Settings → General → Login Items, where macOS lists it as Mic Toggle. Advanced users can use a LaunchAgent that runs `/Applications/Mic Toggle.app/Contents/MacOS/MicToggle` directly and sets `AssociatedBundleIdentifiers` to `local.mictoggle.MicToggle`. Avoid launching through `/usr/bin/open`, which makes macOS label the item “open”. Quit the old copy before launching a new one, because two copies cannot share one shortcut.

To switch builds safely, wait until outside calls. Confirm **Monitor Only** in the old copy, quit it, wait for its icon to disappear, then open the new copy by its exact path. Verify the device and mode. Keep the old build until satisfied. To roll back, quit the new copy before opening the old one. Copies share preferences on the same Mac.

## Read the indicator

| Icon | Menu and accessibility state | Meaning |
| --- | --- | --- |
| Solid mic | **Mic On** | Default input reports unmuted |
| Slashed mic | **Muted** | Default input reports muted |
| Hollow mic with a dashed cradle | **Unknown** | Input missing, changed during a read or unreadable |
| Hollow mic with a dashed cradle | **Input level zero · mute unknown** | Gain is zero but silence is unverified |
| Hollow mic with a dashed cradle | **Unsupported** | No supported master control |

**Treat the hollow mic as potentially live.** Hover for details or use VoiceOver. An exclamation mark beside the icon signals a shortcut or input-control warning, including a live mic between holds. macOS tints the icon for the current menu bar. Auto-hide and limited space can hide it. Source builds also generate `build/StatusPreview.png` with simulated light and dark appearances.

A soft low tone indicates mute and a higher tone indicates unmute. Version 1.1.0 raises both tones by 3.5 dB compared with 1.0.1. Both last 100 ms and use the current audio output. Only transitions observed between two verified states on the same input produce a cue. On current main, only a change you make in Mic Toggle plays a cue. Outside changes stay silent. The published 1.1.1 release still cues a verified outside change on the same input. Launch, repeated readings, device switches and recovery from an uncertain state are silent. An external action may also produce its own sound.

## Troubleshooting

### Shortcut unavailable or toggles twice

If registration fails, the menu shows a warning and the app returns to Monitor Only. If a press toggles twice, select **Monitor Only** yourself. Check System Settings → Keyboard → Keyboard Shortcuts → Services and other apps for duplicate assignments. Free the key before reselecting the direct mode, or choose an unused F13. The M shortcut uses the physical US M key position.

### If an existing Quick Action uses the same keys

1. Outside a call, restore any input level saved by the Quick Action. Mic Toggle cannot access that saved state. To try direct control first without reassigning the chord, use a free F13 key.
2. Choose **Monitor Only**. Remove just the keyboard assignment in Shortcuts or System Settings → Keyboard → Keyboard Shortcuts → Services. Keep the action. Check for synced bindings on each Mac and verify that pressing the chord no longer changes the input.
3. Enable **Direct ⌃⌥⌘M** and [test outside a call](#verification). Never assign the chord to both paths.
4. To revert, restore the original level while direct mode is available, select **Monitor Only**, then restore the Quick Action’s assignment.

## Behavior and limits

- Core Audio notifications and a one-second fallback check track the default device. Version 1.0.1 also rechecks about 100 ms after a notification burst begins in case the driver reported the change early. Very fast transitions may be missed. The indicator describes driver controls. It cannot establish acoustic silence, a hardware switch outside Core Audio, or the input, mute or recording state of an individual app.
- A set master mute bit takes priority. In 1.0.1, when the input gain is zero and the driver offers a current dB reading, the monitor requires negative infinity dB to confirm silence. A finite or unreadable value leaves mute unverified. If that property is absent, the monitor uses the driver’s zero-to-dB conversion. A writable mute switch leaves gain untouched. Without a switch, gain-based control requires writable master gain and a driver mapping zero to negative infinity dB. A finite minimum may still pass audio. Devices with only per-channel controls are unsupported. Read-only controls can report state but cannot be toggled.
- For gain-based mute, the app saves the previous nonzero level by device UID in local preferences and requests that exact value on unmute. If no saved value exists, set a level manually in System Settings → Sound → Input. If the switch and gain disagree, check both controls.
- Ordinary toggle requests one change per press and checks immediately. While waiting for the driver it also rechecks every 25 ms for about 750 ms. Held-key repeats and new presses during a pending write are ignored. A timeout warns without retrying the write. A late driver change can still occur. Timing depends on keyboard delivery, the driver and output buffering.

## Optional use with voice agents and multiple Macs

Run one copy per Mac and select one direct shortcut on each. Confirm each agent uses the system default input. Mute the current mic before opening the next one. Verify the other Macs show slashed mics, then manually unmute only the intended Mac. If any reading is uncertain, pause that voice session or disconnect its input first. Recheck after switching headsets or waking a Mac.

Each Mac is independent. There is no cross-Mac coordination. On current main, after you mute or unmute an input in Mic Toggle, the app remembers that choice for the input and restores it if something else changes the mute switch, including after an outside mute. This restore also runs in Monitor Only, and the saved choice survives a relaunch. If mute keeps changing, the restore pauses and then tries again. The published 1.1.1 release does not restore mute state this way. In 1.1.1, an outside mute or unmute stays as the other control left it. For a copy installed in Applications, a local agent can read one snapshot with `"/Applications/Mic Toggle.app/Contents/MacOS/MicToggle" --status`. See [AGENTS.md](AGENTS.md) for the JSON schema, exit codes and limits. This command reads the live input properties. Skip it during simulated testing.

See the [real-device checklist and future options](VOICE.md) for checking which input a voice app uses and planning safe handoffs.

## Optional build from source

Extract the source archive on a Mac with Xcode or Apple Command Line Tools and Swift 6 or newer (Swift 5 language mode).

In Terminal, enter the folder containing `build.sh`. If a copy is running from this folder, build in a separate source folder or quit that copy first.

```sh
sh build.sh test
sh build.sh
```

The first command runs simulations. The second builds for the current architecture, generates artwork, signs the app locally with an ad hoc signature and verifies it. Neither command launches Mic Toggle, registers a shortcut or accesses the microphone. The simulations run offline. Building downloads the official Sparkle archive once, checks its SHA-256 and verifies the framework signature. After caching, use `SPARKLE_OFFLINE=1 sh build.sh` for a network-free build. Run `sh build.sh test-sparkle` after building to verify the embedded framework and update configuration. If the compiler is missing, check `xcrun swiftc --version` and the selected developer tools. For one binary containing both Apple silicon and Intel code, run `sh build.sh universal` instead of `sh build.sh` with an SDK supporting both targets. This uses `lipo` and writes the same output path. A universal build still requires macOS 13 or newer.

Local builds also use ad hoc signing and do not submit anything for notarization.

When ready, launch from the same folder or double-click `Mic Toggle.app` inside `build/` in Finder.

```sh
open "build/Mic Toggle.app"
```

## Verification

`sh build.sh test` uses fake devices, simulated registrations, isolated preferences and in-memory image buffers. It checks read-only status JSON and exit codes across five independent simulated inputs, input changes, uncertain readings, duplicate events, device switches, level restoration, write failures, timeouts, conflicts and held keys. Hold tests cover early release, delayed writes, missed release, device replacement and failed mute. It inspects generated tone samples without playback and checks the template masks at 1× and 2× with simulated light and dark backgrounds. It does not test real hardware, global key delivery or the live menu bar.

For a manual check, leave calls, dictation and recordings. Use a private location and comfortable output volume.

1. Note the default input, mute state and gain. Confirm the menu names that device. Check the icon, tooltip and VoiceOver label on light and dark menu bars.
2. Press the selected direct shortcut once. Compare with the input controls. Expect one tone for a verified change and no repeat when holding a direct key. Toggle back and verify the original level.
3. If you are using the published 1.1.1 release, change mute externally and restore it. Switch inputs and back. Check for a silent device change. Verify warnings on unavailable inputs and check that a hollow mic never reports definite mute. If you build from current main, an outside mute or unmute can be restored to the last state you chose in Mic Toggle, including in Monitor Only.
4. If a change fails, inspect the menu and actual device controls before retrying. Restore the original input, level and mute state before returning to a call.

## Privacy and dependencies

The app reads device properties without opening a recording stream. It records no audio and uses no analytics. Shortcuts use registered Carbon hotkeys. Custom shortcut recording uses a local event monitor inside the app. The default build makes no update requests. In a configured build, Sparkle uses the network for manual checks, optional automatic checks and requested downloads. The selected shortcut, Hold to Talk setting, HUD placement and size, update preferences, saved device levels and, on current main, the saved mute choice stay on this Mac. Do not include preferences or personal device details in reports.

The code uses Swift and the macOS SDK (AppKit, Foundation, Core Graphics, Core Audio and Carbon hot key APIs). The shell build uses installed tools including xcrun, swiftc, plutil, iconutil and codesign. The app embeds the official Sparkle framework and its license. Local builds need no signing credentials. Original vector paths live in `Sources/MicIcon.swift`. `Tools/main.swift` renders the icon and previews. `Sources/Cue.swift` synthesizes the tones. Generated artifacts stay under the ignored `build/` directory.

## Contributing

Mic Toggle is open source under the MIT license. Report bugs and ideas in [Issues](https://github.com/bcharleson/mic-toggle/issues), and send changes as [pull requests](https://github.com/bcharleson/mic-toggle/pulls). Leave personal device details out of reports.

## License

Mic Toggle is released under the [MIT License](LICENSE). Copyright (c) 2026 Mic Toggle contributors.
