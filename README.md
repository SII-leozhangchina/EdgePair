<p align="center">
  <img src="Docs/Icon.png" width="92" alt="">
</p>

<h1 align="center">EdgePair</h1>
<p align="center">
  A Mac menu bar utility for Apple Universal Control with two users signed in.<br>
  <a href="README.zh-Hans.md">简体中文</a> · <a href="#build-from-source">Build from source</a> · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <strong>Help build EdgePair!</strong> Share an idea in an <a href="https://github.com/SII-leozhangchina/EdgePair/issues">issue</a> or open a <a href="https://github.com/SII-leozhangchina/EdgePair/pulls">pull request</a>.<br>
  If EdgePair helped you, don’t forget to give it a ⭐ <strong>Star</strong> on GitHub.
</p>

**Mac mini experiments** · [1.2.0 discovery diagnostics](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.2.0) · [1.4.1 layout recovery after AirPlay](https://github.com/SII-leozhangchina/EdgePair/tree/milestones/v1.4.1) · [Downloads and checksums](https://github.com/SII-leozhangchina/EdgePair/tree/builds)

This branch keeps the 1.0.0 source. Neither experiment can force the other Mac to accept a peer. Both Macs can agree on a layout while keyboard and pointer sharing remains disconnected.

<p align="center">
  <img src="Docs/light.png" width="42%" alt="Connected state with two signed-in users and one display link">
  <img src="Docs/ready.png" width="42%" alt="A disconnected session that qualifies for recovery, in Simplified Chinese">
</p>

EdgePair checks the last connection reported by Universal Control. After a natural disconnect it can sometimes restore the display link while both macOS accounts stay signed in. Apple handles device trust, connection negotiation and all keyboard and pointer input.

**Experimental.** One end-to-end recovery was observed with an earlier prototype on a Mac mini and MacBook Pro. The other Mac had already returned to the sync group before the layout write. EdgePair cannot force that to happen. That observation does not establish a success rate or prove the write was necessary. The packaged app was checked with read-only diagnostics, historical replay and isolated tests.

## Compatibility

| Component | Scope |
| --- | --- |
| Menu bar and local diagnostics | Apple silicon, macOS 14 or later as the build target. Other system versions may expose different or incomplete logs. |
| Layout inspection, recovery and restore | Restricted to Mac mini model identifier `Mac18,5` on build `26B131`. The test system reported macOS 27.2.1. Other combinations use read-only diagnostics. |
| Devices | Two Macs with an existing Universal Control history. Run EdgePair on the Mac mini. No companion app is needed. |
| Session | Exactly two signed-in graphical users, matching login records, an unlocked foreground desktop and one previous peer. |

## Get the app

[Download EdgePair 1.0.0 for Apple silicon](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.0.0-arm64.zip) · [SHA-256](https://github.com/SII-leozhangchina/EdgePair/blob/builds/SHA256SUMS)

The app is ad hoc signed and has no Developer ID notarization. Gatekeeper may prevent opening a downloaded copy. Building locally is the recommended path in that case. Keep macOS security settings enabled.

## Use

1. Open **EdgePair.app**. Click the overlapping rectangles in the menu bar to reopen it. Opening or refreshing only reads local state. The result reflects log history and can lag the actual connection.
2. If the pointer already crosses screens, leave the connection alone. Check **Connection details** to see the event time. The activity notification alone cannot tell you whether input works.
3. After an actual disconnect, keep both Macs awake and unlocked. If the last disconnect and layout history match, choose **Review recovery** and read the effects before selecting **Start recovery**.
4. EdgePair waits up to 30 minutes for reciprocal sync. You can stop while waiting. Once the layout update begins, keep the session active for about 25 seconds. Closing the popover leaves the current operation running.
5. After a new connection is reported, move the pointer across, type in an empty document and move back. The app does not capture keystrokes or test typing for you.

No recovery button usually means a connection or layout still exists, a prerequisite is missing, or the recorded transition cannot be verified. EdgePair deliberately skips first pairing, uncertain identity, multiple peers and redacted or stale evidence.

## How recovery works

The system can exchange peer messages before the Macs agree on a sync group. Even after both devices appear in that group, the active layout can be empty. The last successful link may still exist in its version history. A newer empty version can win over an older saved layout during a merge.

EdgePair checks the current user's last 24 hours of relevant system records. It looks for a single connected peer followed by an explicit empty set. It checks the active session, agent, two device views, the remote sync list and the selected group again before writing. The helper uses the system's private layout types to add the previous link to the latest empty version. It verifies the digest, encoding and both merge orders.

Each confirmed attempt can submit one candidate to the current user's host-specific `com.apple.universalcontrol` preferences. Only `Configuration` and `ConfigurationID` are involved. Display placement and input focus may change on either Mac. This uses an undocumented format and matching system framework. The program never restarts services, changes login records, requests private entitlements or installs a login item.

## Backups and privacy

The helper saves original and proposed values under `~/Library/Application Support/EdgePair/Backups/` before writing. The menu can reveal the folder in Finder. Backups contain device identifiers. Keep them private.

If no connection is confirmed after the observation period, the helper tries to restore the original pair only when the collection is still empty, the session is unchanged and the current values match the candidate. **Connection details → Review restore** is available after a verified disconnect when exactly one matching backup exists. Stop if either Mac is connected. A crash, concurrent change, missing logs or an interrupted session can prevent rollback. A local restore cannot guarantee reversal of changes already synced to the peer.

All checks run locally. No analytics, network client, account setup, or screen and keyboard monitoring. The included previews use synthetic data. Please exclude raw logs, preferences and device IDs from issues.

## Build from source

Use an Apple silicon Mac with Apple's Command Line Tools. The full build was tested with Swift 6.4.2 and the macOS 27.2 SDK. The helper requires the matching system framework symbols. Its Swift declarations are used only for compilation. No Apple framework binaries are distributed.

```sh
git clone https://github.com/SII-leozhangchina/EdgePair.git
cd EdgePair
./Scripts/test.sh
./Scripts/build.sh
open .build/EdgePair.app
```

- `./Scripts/build.sh --diagnostics-only` builds without linking or packaging the private helper.
- `./Scripts/build.sh --previews` also renders the sample panels in `.build/Previews/`.
- `./Scripts/test.sh` runs offline checks using constructed sessions, log messages and in-memory writes. If the app has been built, the script also verifies its local signature.

[Core checks](Sources/Core) · [Recovery engine](Sources/Engine) · [SwiftUI app](Sources/App) · [Tests](Tests)

EdgePair is an independent project, unaffiliated with Apple. Universal Control and macOS are Apple product names.
