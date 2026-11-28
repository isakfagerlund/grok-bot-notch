# Grok Bot Notch

A small macOS app that shows what your [Grok Bot](https://x.ai) bots are doing, in a pill at the notch.

![Closed pill showing the active bot, its task and how many bots are busy](docs/notch-closed.png)

Hover the pill and it opens into the list of your bots:

![Open panel with active bots on tinted cards and recent bots below](docs/notch-open.png)

*Made-up bots from `GrokMenu --demo`.*

Unofficial. Not affiliated with xAI. It depends on Grok Bot internals (built against 1.3.0) and can break when Grok Bot updates.

## What it does

- **Closed pill:** the active bot's avatar and current task ("Searching the web", "Typing", …), with a count when several bots are busy. With nothing running it points at the newest bot with unread messages.
- **Open panel:** active bots on top, recent bots below, each with its unread count.
- **Living avatars:** each bot breathes and blinks, hops while working, tilts its head while it waits for you, and follows the pointer with its eyes.
- **Finished and failed:** when a turn ends the bot stays on the pill for a few seconds with a tick or a warning mark.
- **Click to chat:** clicking a bot opens Grok Bot's pop-out chat under the pill. It closes when you click anywhere else.
- **Haptics:** a tap on the trackpad when the panel opens and a lighter one per row.

On a Mac with a camera notch the pill wraps around it. On other displays it floats in the menu bar.

## Build and run

Needs macOS 14.4+ and the Swift toolchain (Xcode or Command Line Tools).

```bash
./build.sh --run
```

This builds `build/Grok Menu.app` and starts it. Right-click the open panel to quit.

To try it without Grok Bot, run `.build/release/GrokMenu --demo`.

## How it works

| Data | Source |
| --- | --- |
| Bot list, names, last message | Grok Bot's roster file in `~/Library/Application Support/Grok Bot/sand-client-persistence` (read-only) |
| Photo avatars | `~/Library/Application Support/Grok Bot/roster-avatars` |
| Shape avatars and their animation | Drawn locally from the bot's shape and colour |
| Live status, turn outcome, unread counts | The running Grok Bot window, over the Chromium DevTools protocol |
| Pop-out chat | Grok Bot's own pop-out window, opened over the same connection |

Grok Bot keeps live status only in memory, so reading it needs Grok Bot started with
`--remote-debugging-port=9347`. The panel offers a button for this when live status is off.
Started from the Dock, Grok Bot has no port and the panel shows the bot list without live status.
Live status is read from the main window, so it also pauses while that window is closed.

**Security note:** while that port is open, any program running on your Mac can inspect and
control the Grok Bot window. The port listens on 127.0.0.1 only. Quit Grok Bot and start it
normally to close it.

**Private API:** the trackpad taps use Apple's private MultitouchSupport framework, with a
fallback to the public haptics API. An OS update may break them.

## Thank you

- **[Peer Richelsen](https://github.com/PeerRich)** for
  [grok-bot-macos-menu-bar](https://github.com/PeerRich/grok-bot-macos-menu-bar). This project is
  a fork of it: reading the roster, the live status probe and the avatar drawing are all his work.
  The notch UI is built on top.
- **The Grok Bot team at xAI** for building Grok Bot and its characters. Thank you for an app
  worth keeping an eye on all day.
- **[Jérémy Perret](https://github.com/jeremy-prt)** for [bloub](https://github.com/jeremy-prt/bloub)
  (MIT), which the avatar silhouettes and eyes are ported from. See
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Alcove**, whose notch set the bar for how this one should move.

## License

MIT. See [LICENSE](LICENSE). "Grok" and "xAI" belong to their owners; the licence covers this code only.
