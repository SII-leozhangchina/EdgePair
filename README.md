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

<p align="center"><img src="Docs/onewayEN.png" width="42%" alt="One-way discovery"><img src="Docs/oneway.png" width="42%" alt="Chinese one-way discovery view"></p>

## Experimental milestone 1.4.1

[Apple silicon app](https://github.com/SII-leozhangchina/EdgePair/raw/refs/heads/builds/EdgePair-1.4.1-arm64.zip) · [SHA-256](https://github.com/SII-leozhangchina/EdgePair/blob/builds/SHA256SUMS) · [All builds](https://github.com/SII-leozhangchina/EdgePair/tree/builds)

Run on the receiving Mac mini. Active recovery targets `Mac18,5` on build `26B131`. The app is ad hoc signed and unnotarized. Review the actions below before starting. If macOS blocks the download, build from source with your security settings intact.

### After AirPlay display extension

Choose **Restore when AirPlay ends** on the mini, then stop extending to it from Control Center → Screen Mirroring on the sending Mac. If already stopped, choose **Restore and wait** once. Keep both Macs awake and unlocked. Wait up to 30 minutes. This path never ends AirPlay, flips the switch, or restarts services. A live AirPlay power assertion blocks writes.

The helper correlates a working Universal Control link and input, a receiver session and switch events, a disconnect, and an incoming deletion matching the previous display identifiers and current empty revision. It waits for a confirmed receiver end, automatic enable, fresh peer exchange and idle evidence. Only this explicit recovery can restore the last link before reciprocal listing. It first backs up the empty layout. The restored arrangement can sync to the other Mac and remains if you stop or time out. Only a unique matching backup and idle evidence permit local undo from Connection details. Changes synced elsewhere may persist. A saved layout alone does not establish a connection. Test the built-in trackpad and keyboard in both directions after a native connection is reported. Testing confirmed that both Macs can retain the restored layout while keyboard and pointer sharing remains disconnected.

<p align="center"><img src="Docs/displayLiveEN.png" width="44%" alt="AirPlay active"> <img src="Docs/displayDoneEN.png" width="44%" alt="Restore link"></p>

Version 1.4.1 can verify an idle two-way exchange across one complete lock and unlock after AirPlay has ended. A new explicit attempt and fresh post-unlock acknowledgement are required. Locking during an attempt still cancels it. Undo also handles the precise native disconnect event that names a single peer twice.

### Ordinary reconnect

With both Macs unlocked and no active Universal Control connection, open the app on the mini and choose **Start**. A fresh Apple keyboard and pointer connection is required to report success. Earlier testing confirmed one successful recovery after both Macs had already put each other in their sync lists. Forcing the other Mac to list this one remains unsolved.

- If the current user has turned Universal Control off, **Turn on and start** may appear. Only this explicit action removes the local boolean Disable preference once. It requires one saved layout link, matching native off events, no evidence of active input and no forced setting. The helper requires a new native enable event to continue. No service restart is attempted on this path. The switch stays on after stopping or quitting. To revert, turn off keyboard and pointer sharing in System Settings → Displays → Advanced while idle. This disconnects Universal Control. If the switch changes during a run the helper stops.
- The earlier build observed macOS reconnecting without a layout write. This does not establish what triggered the connection.
- Start no longer launches AirDrop. A scoped native event stream prompts an early history check for up to 30 minutes. Every write still needs independent confirmation. A peer reply and a keyboard connection are shown separately. The app cannot force the other Mac to accept a device marked Disabled.
- An explicit stalled scanner warning appears only with a local exclusion, prolonged zero-device scanner state and additional checks. Starting in that state allows one SIGTERM to the current user’s verified sharingd. This can interrupt AirDrop, Handoff and Universal Clipboard. Only start while idle.
- Ordinary Start never writes on one-way evidence. A missing link requires a confirmed disconnect and matching history. A single existing link requires stable reciprocal idle views and an empty active layout before a same-link refresh. Layout changes only write Configuration and ConfigurationID for the current user and host. The helper checks the original and candidate, both merge orders and the read-back. Changes can sync across Macs.
- Backups live under `~/Library/Application Support/EdgePair/Backups/`. Automatic rollback in ordinary mode requires an unchanged candidate and idle evidence. A conflict, a new connection or uncertain evidence stops rollback. A verified disconnect and a unique matching backup are required to restore from Connection details. Never upload these files.
- The desktop must be unlocked and in front with exactly two graphical sessions. Active mode is specific to Mac18,5 and 26B131. No login items, permanent services or input capture. Local ad hoc signature only. No claim of reliable recovery.

- All recovery paths temporarily request that the display stay awake. A native connection already starting for this peer takes priority over any write. The app distinguishes a new connection before a write from one detected afterwards.
- Connection details separates local activity calculations, the original activity field before broadcast and the system notification value. Samples come from the current user’s sharingd over the previous three hours. The other Mac’s interpretation cannot be established from these readings.

## Build from source

On the target Apple silicon Mac with Swift and command-line tools, run `./Scripts/build.sh` followed by `./Scripts/test.sh`. Open `.build/EdgePair.app`. Use `./Scripts/build.sh --diagnostics-only` for an app without the active helper. The previews in Docs use synthetic events.
