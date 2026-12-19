# RustDevice Preview

Standalone Flutter Web preview for the RustDevice desktop and tablet shells. It does **not** depend on
the Rust core: the device list, remote-control window, screen selector, sound manager and DeepSeek
Harness page all use local demo data. See the root README for the production integration status.

```bash
flutter pub get
flutter run -d chrome
```

For a static build:

```bash
flutter build web --release
cd build/web
python3 -m http.server 8770
```

Then open the printed URL. If you use the static build, open `http://127.0.0.1:8770/`.

## Query parameters

| Parameter | Values | Effect |
| --- | --- | --- |
| `platform` | `desktop` (default), `tablet` | Desktop shell or tablet shell |
| `theme` | `light`, `dark`, omitted | Forced theme or follow system |
| `view` | `remote`, `dsh`, `bare` | Open the remote-control window, the DSH page, or an isolated canvas |
| `target` | device id | With `view=remote`: open that remote device's temporary management preview |
| `screen` | `A1`, `A2`, `B1`, `C1` | Initial screen in the remote window |
| `sound` | `1` | Start with the sound manager open |
| `device` | device id | `view=dsh`: source device for the DSH page |
| `bare` | `1` | Isolated bubble canvas |
| `id` | digits | Initial device code in the connect field |

Examples:

```text
/?platform=desktop&theme=light
/?platform=desktop&theme=dark
/?platform=tablet&theme=dark
/?platform=desktop&theme=dark&view=remote&screen=A1&sound=1
/?platform=desktop&theme=dark&view=remote&screen=C1
/?platform=desktop&theme=dark&view=remote&target=100100106
/?platform=tablet&theme=dark&view=dsh&device=100100100
```

## What to try

- **Bubble names**: like the production app, bubbles show the connection ID (or alias), not the friendly device name; the friendly label remains in the tooltip. Double-tap still opens the classic three-dot menu.
- **Double-tap a device bubble**: mirrors the classic RustDesk three-dot menu (连接 / 传输文件 / 查看摄像头 / 终端 / 请求批准 / 重命名 / 删除); the preview shows the same menu shape and simulates the action.
- **Platform glyphs**: the bubble canvas now reuses the original SVG platform assets (`linux.svg`, `android.svg`, `win.svg`, `mac.svg`) instead of its own Material mapping, so Linux shows the Tux vector glyph (always pure white, matching the classic peer cards) and the peer-card icons match the other views. Android tablets use the new `tablet.svg` icon.
- **Current-device remote hub**: click the large "当前设备" bubble. Without a screen link it shows the
  app mark and `当前暂无屏幕连接`.
- **Other-device management**: click another device; it opens a temporary management preview without
  adding a line to the bubble list.
- **Add a device**: the tablet connect field is prefilled with `100100107`; click the arrow. The new
  Windows laptop bubble floats in, its satellites grow, and a link follows after arrival. Nothing opens
  automatically. On desktop an empty connect box uses the first demo device.
- **Source toggles**: click a screen/audio satellite on a device. Manually closing a source turns it
  grey with a slash and removes that source's outgoing channel from existing links. An offline device
  is grey without a slash (the slash only marks a manual close), and the large bubble no longer shows
  an online green dot.
- **Floating bubbles**: drag a big bubble and it chases the pointer with a spring, so it accelerates
  and decelerates smoothly. On release it keeps drifting and slows down in "water"; if it overshoots
  the canvas edge it is pushed back by a soft boundary spring rather than clamped. Neighbours ease
  out of a dragged bubble's way at a bounded, gentler speed so the canvas stays controllable, and the
  dropped bubble no longer has to return to its original slot: drag it from left to right and it stays
  on the right, while all bubbles are re-spaced evenly around the current device. Links follow the
  bubbles live and may cross other bubbles. Release on another bubble instead to create a connection.
  The old static "drag a bubble to connect" hint at the top has been removed; only the contextual drop
  hint remains.
- **Connections**: drag a big bubble to connect both channels, or a satellite for one channel. The
  dragged bubble is the sending/controlled side and the drop target is the receiving/controlling side.
  The demo allows current↔remote, remote↔remote and current sharing to a remote. Production also
  allows all three pairs: drops onto the current device use the normal local connect path, while
  drops onto another device are delegated through the 21122 hub; the target device then starts the
  normal client connection and reports `started`/`ended` for the drawn link.
- **Links and palette**: links are defined by the two big-bubble centres and trimmed at the bubble
  edges. Every link is a smooth downward-bowed arc with its sag limited to 16–40px — upward bows are
  not generated — and links no longer detour around other bubbles. Each link has a unified 1.8px
  light-grey edge (visible on white), a soft pastel glow and only in-line light-grey `<` chevrons; no
  terminal arrow. Single-channel links are solid pastel colours; only "screen + sound" uses a
  two-stop blue-to-violet gradient. The palette is whiter overall: light mode uses near-white pastel
  tints inspired by the supplied color board, dark mode switches bubbles, satellites and links to
  deeper tones. The light fills were tuned to a clear but soft pastel (not washed out); big bubbles,
  small satellites and links share one light-grey edge close to white (`#DDE3EB`), inline arrows use
  `#B8C3D1`, and offline devices stay a lighter grey.
- **Smooth settling**: link changes animate their reveal over about 0.76s; device/canvas changes make
  existing bubbles drift toward the new tidy layout through the same water physics.
- **Power menu**: long-press a large bubble to show the white shutdown/restart mini bubbles. In the
  preview both are simulated (shutdown takes the device offline, restart briefly offline then back).
  Production wires restart through the existing remote session; the current protocol has no remote shutdown
  message, so production shows an explanatory message for shutdown.
- **Agent / DeepSeek Harness**: the Mac mini (A) and Pixel (C) have agent mini bubbles, now using a
  sparkle/agent icon instead of the robot. On desktop this opens a new browser tab with a DSH demo page
  (simulating the default-browser relay); on tablet it slides in from the top. Return with the top close
  button; the bottom swipe-up hint has been removed, and the header no longer shows `Relay :21122`.
  Production uses the same page shape backed by the real 21122 DSH relay (`RustDeviceDshSheet`), while
  desktop opens the real relay URL in the default browser.
- **Remote window**: the screen selector is next to the sound manager. `A1`, `A2`, `B1` are real
  screen-capable demo devices; `C1` is connected only for audio and demonstrates the no-screen state.
  The sound manager has one live volume slider per streaming device in the demo data.

## Demo data

- A: 客厅 Mac mini (Mac OS, two screens `A1`/`A2`, agent enabled)
- B: iPad Air (iOS, `B1`)
- C: Pixel 9 Pro (Android, `C1`; audio-only connection, so `C1` is the no-screen case, agent enabled)
- D–G: iPhone, Ubuntu, meeting TV, offline development server
- `100100107`: Windows laptop added by the connect field; it also has two demo satellites plus an agent.

Pre-seeded links: A→current both channels, B→current screen, C→current audio (with Bluetooth marker).

## Production status and scope

The left desktop pane, connect cards, tab strip, bottom navigation and the original-style remote
toolbar are preview chrome. In the production client the main window keeps the real remote-control surfaces;
the peer list and square channel buttons are replaced/extended as described in the root README. The
remote window, screen selector, sound manager, temporary management preview, DSH page and relay port
21122 shown here are interactive **design previews**. Production has since wired the hidden remote
windows, current-device hub and no-screen placeholder, cross-device selector/sound manager, remote
source toggles, temporary sessions, 21122 DSH relay, delegated control, session lifecycle, mobile
in-app DSH sheet and restart action; the preview still simulates the remote desktop picture, DSH
conversation, connection states and power actions.

The remote desktop picture, DSH conversation and connection states are simulated. The preview does not
talk to a real harness relay or open a 21122 service.

The bundled Noto Sans CJK font (SIL Open Font License; see `assets/fonts/NotoSansCJK-LICENSE.txt`) and
the app mark copied from `res/icon.png` are preview assets only. The production client uses the
system fonts configured upstream and its own RustDevice branding assets.
