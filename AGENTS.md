# Mic Toggle local operation

## Scope

Mic Toggle works on a single Mac with no agent or additional machines required. One instance monitors this Mac’s system default input. It has no knowledge of other Macs or an agent’s chosen audio source. The user decides which mic to open. Never infer consent to unmute, synthesize a hotkey, edit Shortcuts, start a second controller or enable a different mode from a status request.

## Setup

- Run from a fresh source directory on macOS 13+ with Apple Command Line Tools or Xcode. Do not overwrite a running bundle.
- Synthetic checks only: `sh build.sh test`. No hardware, credentials or output playback required.
- Build locally with `sh build.sh`, or `sh build.sh universal` for Apple silicon and Intel with a compatible SDK. Both write `build/Mic Toggle.app`. Neither launches it.
- Launch only when requested. Use `open "build/Mic Toggle.app"`. Monitor Only is the first-run default. A previous direct mode persists on the same Mac. The menu offers Monitor Only, Direct ⌃⌥⌘M and Direct F13. Leave the choice to the user. See [shortcut setup](README.md#pick-a-shortcut).

## Read-only status

Only when authorized to check the live input, run the executable directly on the relevant Mac. Do not run this during synthetic-only testing.

```sh
"build/Mic Toggle.app/Contents/MacOS/MicToggle" --status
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
