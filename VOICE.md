# Using a voice assistant with Mic Toggle

Mic Toggle controls the system default input on this Mac. A slashed mic reports a device property. It cannot establish what Skydive or another app hears. No Skydive API, remote selection, audio routing or wake detection is implemented.

## Real-device checklist for a later private test

1. Leave calls and stop transcription. Note the original input, level, mute state and shortcut. Run only one build. Check Services, Shortcuts and other global shortcuts for the chosen key on each Mac. A successful registration cannot rule out every conflict. Check for keyboard sharing across Macs too.
2. Compare the device name with Sound settings and the voice app’s input selector. Prefer a local meter with no recording. If the app uses a different input or its source cannot be established, treat it as uncontrolled.
3. With hold off, test a single press each way, including while another app has focus. Verify one change per press, level restoration and one cue per observed transition. Verify external changes, the tooltip, VoiceOver and the icon on light and dark backgrounds.
4. Start muted and check Hold to Talk. Verify silence before pressing, input during the hold and mute after release using both device controls and the meter. Test a tap, releasing modifiers first, holding beyond 30 seconds and muting externally. If using F13, check it separately. Stop at any unexpected live reading.
5. Repeat with each available headset or USB input. Test switching defaults mid-hold, unplugging, sleep and waking in private. Check both original and replacement inputs independently. A disconnected input may return live. Never assume an unknown state is safe.
6. Only with consent for a voice session, use a different harmless test phrase per turn. Verify receipt by the intended session and check each other session for unintended input before, during and after the turn. Lack of a reply alone proves nothing. If an app offers no reliable evidence, leave exclusivity unverified. End the test and restore prior settings.

## Future work, in priority order

**1. Keep manual handoff until local checks pass.** Mute the previous Mac and verify every non-target input before opening the next one. Pause sessions with unknown sources. No software check protects against all external changes or hardware failures.

**2. Start with read-only per-Mac status.** If approved later, pair explicitly at both Macs by comparing a short code bound to a cryptographic key exchange. Pin peer keys, protect them in Keychain and allow revocation. Show each paired Mac’s name, input identity, verified state, last observation age and local authorization. Mark stale, unreachable or changed inputs unknown immediately on detection. Never infer mute from a disconnected Mac.

An existing Tailscale network could carry authenticated control messages. Restrict access to approved peers and the necessary port with [Tailscale grants](https://tailscale.com/docs/features/access-control/grants). Require app pairing even on the same network. Keep the standalone build usable without a VPN.

**3. Consider control only after status is reliable.** Require local opt-in each session, a visible target and a local stop control. Bind authenticated commands to one controller, session, device and fresh sequence number. Reject replay and expired requests. Send explicit mute or temporary open requests, never a remote toggle. Require fresh readback of mute from all other participating Macs before accepting a new user press for the target. Refuse if any peer is missing, uncertain or stale. Never resume after reconnect without a new press.

Use a short renewable lease enforced on the target while the key is held. On release, timeout, loss of a peer, changed input or failed verification, cancel the lease, request mute locally and alert on missing confirmation. Test partitions, concurrent controllers, delayed packets, restarts and crashes with fakes first. A crashed process cannot guarantee mute.

**4. Treat streaming as a separate project.** Opening a Mac’s input uses the microphone attached to that Mac. Sending one microphone to another Mac requires explicit capture permission, encrypted audio transport and a documented receiver or virtual input selected by the destination app. Verify receiver support and review driver licensing and privacy before considering this.

**5. Defer “wake up daddy’s home.”** A wake detector needs a listening input even between turns. It cannot rely on a muted source or bypass mute. Consider only a separate, clearly visible opt-in with permission, local inference, no retention, an immediate stop control and offline verification. Test false triggers and replay. A phrase could prompt for confirmation but must never authenticate, select a recipient or open a mic. Review any engine and model redistribution terms before adding them.
