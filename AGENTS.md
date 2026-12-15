# Mic Toggle local operation

## Scope

Mic Toggle works on a single Mac with no agent or additional machines required. One instance monitors this Mac’s system default input. It has no knowledge of other Macs or an agent’s chosen audio source. The user decides which mic to open. Never infer consent to unmute, synthesize a hotkey, edit Shortcuts, start a second controller or enable a different mode from a status request.

## Fresh Mac setup

- The user can enable the app’s own **Control–Option–Command–M** shortcut. No second toggle or workflow is needed. Use the [1.0.1 ZIP and checksum instructions](README.md#install-mic-toggle-101) for the v1.0.1 release. Do not substitute the v1.0 archive.
- Launch only on request. The installed app lives in `/Applications/Mic Toggle.app`. A fresh Mac starts in **Monitor Only**. The user checks that the shortcut is free, selects **Direct ⌃⌥⌘M → Enable Direct ⌃⌥⌘M** and verifies the checkmark. See [setup](README.md#set-up-the-shortcut) and [conflict troubleshooting](README.md#troubleshooting).
- Each Mac remembers its own selection. A failed registration leaves Monitor Only active. Never add a second handler or retry by simulating a keypress.

## Hold to Talk (source only)

The user can enable [Hold to Talk](README.md#hold-to-talk-unreleased-source-only) on a muted input with a direct shortcut selected. It changes the same shortcut’s behavior. Never infer mute from key release, a timeout or a mode name. Check the actual state. A new default input can be live while the old one is unavailable. See the [device checks](VOICE.md) before relying on a handoff.

## Optional source build

- Use a fresh source directory on macOS 13+ with Apple Command Line Tools or Xcode. Do not overwrite a running bundle.
- Run `sh build.sh test` for synthetic checks. No hardware, credentials or output playback are required.
- Build locally with `sh build.sh`, or `sh build.sh universal` for Apple silicon and Intel with a compatible SDK. Both write `build/Mic Toggle.app`. Neither launches it.

## Read-only status

Only when authorized to check the live input, run the executable directly on the relevant Mac. For a source build, replace `/Applications/` with `build/` from the project directory. Do not run this during synthetic-only testing.

```sh
"/Applications/Mic Toggle.app/Contents/MacOS/MicToggle" --status
```

Read one JSON line from stdout and capture the process exit code, including nonzero results. The scope must equal `local_default_input`. The command exits without starting the menu UI, writing preferences, registering keys, playing sounds or changing the input. The menu app need not be running.

| Exit | JSON state | Interpretation |
| --- | --- | --- |
| 0 | `muted` | The local default input reports mute at this instant |
| 1 | `unmuted` | The input may transmit audio |
| 2 | `unknown`, `unsupported`, `zero_unverified` | Mute cannot be confirmed |

Treat any other result, inconsistent exit code, invalid JSON, missing executable or stale observation as unknown. Never treat silence or a failed check as mute. Do not poll continuously. Report only the observed local state. No agent command changes microphone state.

## Optional multi-Mac handoff

Before speaking, the user should verify that each voice app follows its Mac’s default input. Mute the previous mic first, confirm every non-target input is muted, then manually open the intended one. If an input is uncertain or an app uses another source, pause that session or disconnect its mic before continuing. Recheck after wake, reconnection or device changes. A local check cannot guarantee exclusive listening across machines.
