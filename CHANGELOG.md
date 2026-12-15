# Changelog

## 1.1.0

New:

- Optional resizable **Mic HUD** badge that mirrors the verified input state. Drag either end to resize, or choose a size from the menu.
- **Configurable shortcut.** Control–Option–Command–M (⌃⌥⌘M) is still the default and the saved Direct ⌃⌥⌘M choice carries over. Direct F13 stays available. You can also record a custom key or combination.
- Optional **Hold to Talk** on a muted input with a direct shortcut selected.
- Minimal **Settings** window (General and Updates).
- Sparkle 2.11.0 is embedded, but **inactive**. This build has no update feed, no EdDSA public key and no stable signing identity, so updates are manual.
- Mute and unmute tones are 3.5 dB louder.

Release facts:

- Ad hoc signed and not notarized, so macOS Gatekeeper may warn when you open it.
- Intel runtime is unverified. Only a read-only status check under Rosetta was run.
- Requires macOS 13 or later. The bundle identifier and preferences are unchanged from 1.0.1.

## 1.0.1

- Rechecks the input about 100 ms after a device notification.
- At zero gain, confirms mute only from a negative-infinity dB reading.
- Makes the mute slash more visible.

## 1.0

- First release: menu-bar microphone indicator, optional Direct ⌃⌥⌘M and F13 shortcuts, read-only `MicToggle --status` command.
