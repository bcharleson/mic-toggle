# Mic Toggle

Check and toggle your Mac’s default microphone from the menu bar and keyboard. The icon shows the current input state during meetings, dictation, voice chats and recording sessions. Quiet tones confirm observed changes. The app does not record audio.

## Download and install on macOS 13 or later

The links and checksum below are for the published 1.0 release. The 1.0.1 source adds an indicator fix that is not in those downloads.

[Mic Toggle 1.0](https://github.com/bcharleson/mic-toggle/releases/tag/v1.0) is a universal app for **macOS 13 or later**. The ZIP includes Apple silicon (`arm64`) and Intel (`x86_64`) slices. The Intel slice has not been tested on an Intel Mac. You can use the app without Git, Xcode or a compiler.

**macOS may block the app from opening.** The app is signed ad hoc and has not been notarized by Apple. If macOS blocks it, leave your security settings in place. A checksum verifies the ZIP against the published hash. It cannot authenticate the publisher or guarantee that macOS will open the app.

1. Open the [v1.0 release](https://github.com/bcharleson/mic-toggle/releases/tag/v1.0). Under **Assets**, download both files into the same folder. The separate **Source code** archives are for building from source.
   - `MicToggle-1.0-macOS-universal.zip` contains `Mic Toggle.app` and the MIT license.
   - `MicToggle-1.0-macOS-universal.zip.sha256` contains the ZIP’s SHA-256 checksum.
2. Keep the original ZIP and filenames. Open Terminal in the download folder and run the following command.

   ```sh
   shasum -a 256 -c MicToggle-1.0-macOS-universal.zip.sha256
   ```

   Continue only if you see `MicToggle-1.0-macOS-universal.zip: OK`. The expected SHA-256 for this build is `3bd99dfadd65d703b7b226b7898f9309b8c71fbe68439fd051bd8af9c7e01080`.
3. Double-click the ZIP in Finder. Open the extracted folder and drag `Mic Toggle.app` into Applications. Quit any older copy before replacing it.
4. Open Mic Toggle from Applications. Look for the microphone in the menu bar, then [choose a shortcut](#pick-a-shortcut).

## Pick a shortcut

Click the microphone in the menu bar. A checkmark shows which of three modes is active.

- **Monitor Only** is the first-run default. It registers no hotkey and never changes the mic. Keep it selected to use your existing Quick Action or other controls.
- **Direct ⌃⌥⌘M → Enable Direct ⌃⌥⌘M** enables Control–Option–Command–M. Only enable it if the shortcut is free. If a Quick Action already uses it, [switch safely](#migrate-from-a-quick-action).
- **Direct F13 → Enable Direct F13** uses a single key. Choose this only if your keyboard has an available F13 key. It overrides the usual F13 action.

The two direct shortcuts are presets. There is no custom key recorder. Choose one mode per Mac. Direct mode works while Mic Toggle is running and requires no Shortcuts workflow. Press the selected key once to toggle, then check the icon. Choose **Monitor Only** to release the shortcut.

### Everyday use

There is no Dock icon, main window or login item. Click the menu-bar icon for the input name, state, checked mode, warnings and **Quit Mic Toggle**. Launch manually after login. Quitting releases the shortcut and leaves the microphone as it is.

To switch builds safely, wait until outside calls. Confirm **Monitor Only** in the old copy, quit it, wait for its icon to disappear, then open the new copy by its exact path. Verify the device and mode. Keep the old build until satisfied. To roll back, quit the new copy before opening the old one. Copies share preferences on the same Mac.

## Read the indicator

| Icon | Menu and accessibility state | Meaning |
| --- | --- | --- |
| Solid mic | **Mic On** | Default input reports unmuted |
| Slashed mic | **Muted** | Default input reports muted |
| Hollow mic with a dashed cradle | **Unknown** | Input missing, changed during a read or unreadable |
| Hollow mic with a dashed cradle | **Input level zero · mute unknown** | Gain is zero but silence is unverified |
| Hollow mic with a dashed cradle | **Unsupported** | No supported master control |

**Treat the hollow mic as potentially live.** Hover for details or use VoiceOver. An exclamation mark beside the icon signals a shortcut or input-control error. macOS tints the icon for the current menu bar. Auto-hide and limited space can hide it. Source builds also generate `build/StatusPreview.png` with simulated light and dark appearances.

A soft low tone indicates mute and a higher tone indicates unmute. Both last 100 ms and use the current audio output. Only transitions observed between two verified states on the same input produce a cue. External changes count. Launch, repeated readings, device switches and recovery from an uncertain state are silent. An external action may also produce its own sound.

## Shortcut conflicts

The selected mode persists on each Mac. If registration fails, the menu shows a warning and the app returns to Monitor Only. Free the key and reselect the mode to retry. Some Services or application shortcuts may still intercept a key even after successful registration. The M shortcut uses the physical US M key position.

### Migrate from a Quick Action

1. Outside a call, restore any input level saved by the Quick Action. Mic Toggle cannot access that saved state. To try direct control first without reassigning the chord, use a free F13 key.
2. Choose **Monitor Only**. Remove just the keyboard assignment in Shortcuts or System Settings → Keyboard → Keyboard Shortcuts → Services. Keep the action. Check for synced bindings on each Mac and verify that pressing the chord no longer changes the input.
3. Enable **Direct ⌃⌥⌘M** and test below. Never assign the chord to both paths.
4. To revert, restore the original level while direct mode is available, select **Monitor Only**, then restore the Quick Action’s assignment.

## Behavior and limits

- Core Audio notifications and a one-second fallback check track the default device. Version 1.0.1 also rechecks about 100 ms after a notification burst begins in case the driver reported the change early. Very fast transitions may be missed. The indicator describes driver controls. It cannot establish acoustic silence, a hardware switch outside Core Audio, or the input, mute or recording state of an individual app.
- A set master mute bit takes priority. In 1.0.1, when the input gain is zero and the driver offers a current dB reading, the monitor requires negative infinity dB to confirm silence. A finite or unreadable value leaves mute unverified. If that property is absent, the monitor uses the driver’s zero-to-dB conversion. A writable mute switch leaves gain untouched. Without a switch, gain-based control requires writable master gain and a driver mapping zero to negative infinity dB. A finite minimum may still pass audio. Devices with only per-channel controls are unsupported. Read-only controls can report state but cannot be toggled.
- For gain-based mute, the app saves the previous nonzero level by device UID in local preferences and requests that exact value on unmute. If no saved value exists, set a level manually in System Settings → Sound → Input. If the switch and gain disagree, check both controls.
- Direct mode requests one change per press and checks immediately. While waiting for the driver it also rechecks every 25 ms for about 750 ms. Held-key repeats and new presses during a pending write are ignored. A timeout warns without retrying the write. A late driver change can still occur. Timing depends on keyboard delivery, the driver and output buffering.

## Optional use with voice agents and multiple Macs

Run one copy per Mac. Keep the existing Quick Action with **Monitor Only**, or use one direct key on that Mac. Confirm each agent uses the system default input. Mute the current mic before opening the next one. Verify the other Macs show slashed mics, then manually unmute only the intended Mac. If any reading is uncertain, pause that voice session or disconnect its input first. Recheck after switching headsets or waking a Mac.

Each Mac is independent. There is no cross-Mac coordination or automatic unmute. For a copy installed in Applications, a local agent can read one snapshot with `"/Applications/Mic Toggle.app/Contents/MacOS/MicToggle" --status`. See [AGENTS.md](AGENTS.md) for the JSON schema, exit codes and limits. This command reads the live input properties. Skip it during simulated testing.

## Optional build from source

Extract the source archive on a Mac with Xcode or Apple Command Line Tools and Swift 5.7 or newer.

In Terminal, enter the folder containing `build.sh`. If a copy is running from this folder, build in a separate source folder or quit that copy first.

```sh
sh build.sh test
sh build.sh
```

The first command runs simulations. The second builds for the current architecture, generates artwork, signs the app locally with an ad hoc signature and verifies it. Neither command launches Mic Toggle, registers a shortcut, accesses the microphone or downloads packages. If the compiler is missing, check `xcrun swiftc --version` and the selected developer tools. For one binary containing both Apple silicon and Intel code, run `sh build.sh universal` instead of `sh build.sh` with an SDK supporting both targets. This uses `lipo` and writes the same output path. A universal build still requires macOS 13 or newer.

Local builds also use ad hoc signing and do not submit anything for notarization.

When ready, launch from the same folder or double-click `Mic Toggle.app` inside `build/` in Finder.

```sh
open "build/Mic Toggle.app"
```

## Verification

`sh build.sh test` uses fake devices, simulated registrations, isolated preferences and in-memory image buffers. It checks read-only status JSON and exit codes across five independent simulated inputs, input changes, uncertain readings, duplicate events, device switches, level restoration, write failures, timeouts, conflicts and held keys. It inspects generated tone samples without playback and checks the template masks at 1× and 2× with simulated light and dark backgrounds. It does not test real hardware, global key delivery or the live menu bar.

For a manual check, leave calls, dictation and recordings. Use a private location and comfortable output volume.

1. Note the default input, mute state and gain. Confirm the menu names that device. Check the icon, tooltip and VoiceOver label on light and dark menu bars.
2. Using one chosen control path, toggle once. Compare with the input controls. Expect one tone for a verified change and no repeat when holding a direct key. Toggle back and verify the original level.
3. If available, change mute externally and restore it. Switch inputs and back. Check for a silent device change. Verify warnings on unavailable inputs and check that a hollow mic never reports definite mute.
4. If a change fails, inspect the menu and actual device controls before retrying. Restore the original input, level and mute state before returning to a call.

## Privacy and dependencies

The app reads device properties without opening a recording stream. It records no audio, makes no network requests and uses no analytics. The selected mode and any saved device levels stay in local preferences. Do not include preferences or personal device details in reports.

The code uses Swift and the macOS SDK (AppKit, Foundation, Core Graphics, Core Audio and Carbon hot key APIs). The shell build uses installed tools including xcrun, swiftc, plutil, iconutil and codesign. No third-party packages, credentials or downloaded assets are required. Original vector paths live in `Sources/MicIcon.swift`. `Tools/main.swift` renders the icon and previews. `Sources/Cue.swift` synthesizes the tones. Generated artifacts stay under the ignored `build/` directory.

## License

[MIT License](LICENSE) · Copyright (c) 2026 Mic Toggle contributors
