# MacTrack

MacTrack is an early prototype of a trackpad control pad for macOS.

Hold the **right Command key (⌘)** and your trackpad becomes a control pad on the screen. Let go of the key and everything goes back to normal.

| Where you touch the trackpad | What it does |
| --- | --- |
| **Left edge** | Slide up and down to change the volume |
| **Right edge** | Slide up and down to change the brightness |
| **Top edge** | Previous / Play-Pause / Next track |
| **Bottom edge** | Copy / Paste / Undo |
| **Middle** | Draw a circle to open Mission Control |
| **Two fingers** | MacTrack steps aside, so scroll, pinch and swipe work as usual |

## What you need

- A Mac with a built-in trackpad or an Apple Magic Trackpad.
- macOS 14 (Sonoma) or newer.
- For the ready-made download: an Apple Silicon Mac (M1 or newer).
- For building from source: the Command Line Tools. To install them, run `xcode-select --install` in Terminal. Xcode is not needed.

## Install

### Option A: Download the app

1. Open the [latest release](https://github.com/Tanishqueshukla/MacTrack/releases/latest).
2. Download the `.zip` file, open it, and drag **MacTrack.app** into your Applications folder.
3. Open **MacTrack** from Applications.
   - The app is not signed by an Apple developer, so macOS blocks the first launch. Open **System Settings → Privacy & Security**, scroll down, click **Open Anyway**, and confirm.
   - If macOS says "MacTrack is damaged", open Terminal and run this command, then open the app again:
     ```bash
     xattr -dr com.apple.quarantine /Applications/MacTrack.app
     ```
4. MacTrack asks for **Accessibility** permission. Click **Open Settings**, turn on **MacTrack** in the list, then come back to the app. MacTrack starts working by itself.

### Option B: Build from source

```bash
git clone https://github.com/Tanishqueshukla/MacTrack.git
cd MacTrack
./build.sh
open MacTrack.app
```

Then allow Accessibility as described in step 4 above.

To see the log in Terminal, start the app this way instead:

```bash
./MacTrack.app/Contents/MacOS/MacTrack
```

When you start the app from Terminal, Terminal needs Accessibility permission, not MacTrack.

## How to use it

1. Look for **⌘ Pad** in the menu bar. The app has no Dock icon.
2. Hold the **right Command key** and touch the trackpad. The pad appears at the bottom of the screen.
3. Slide along an edge, tap a button, or draw a circle in the middle.
4. Let go of right Command. The pad closes.

From the **⌘ Pad** menu you can open **How to Use**, open **Accessibility Permission**, turn **Start at Login** on or off, or quit the app.

**Start at Login** is best when MacTrack.app is in your Applications folder. After you turn it on, macOS opens MacTrack at every login. If macOS asks for Accessibility permission after a login, allow it once and it will not ask again.

## Test modes

Check volume and brightness control without touching the trackpad. The values are restored at the end:

```bash
./MacTrack.app/Contents/MacOS/MacTrack --selftest
```

Feed fake touches through the whole pad (sliders, circle, line, two fingers, one media button). Note: this sends one Play/Pause key to your current music app:

```bash
./MacTrack.app/Contents/MacOS/MacTrack --demo
```

Check or change the login item from Terminal:

```bash
./MacTrack.app/Contents/MacOS/MacTrack --login-item status
./MacTrack.app/Contents/MacOS/MacTrack --login-item install
./MacTrack.app/Contents/MacOS/MacTrack --login-item remove
```

## Troubleshooting

- **The pad does not appear.** Open the ⌘ Pad menu, click **Accessibility Permission…**, and turn on **MacTrack**. If it is already on, turn it off and on again, then open MacTrack again.
- **Brightness does not change.** Brightness works on the built-in display only. External displays are not changed.
- **No trackpad found.** Use the built-in trackpad or connect a Magic Trackpad, then open MacTrack again.
- **A macOS update broke touch reading.** MacTrack reads touches through a private Apple framework (`MultitouchSupport`). Apple can change it in a future update.

## Uninstall

1. Quit MacTrack from the **⌘ Pad** menu.
2. Move **MacTrack.app** to the Trash.
3. Open **System Settings → Privacy & Security → Accessibility** and remove **MacTrack** from the list.

## Limits of this prototype

- No settings window, no per-app layouts, and no way to teach new shapes yet.
- Only one shape is supported: a circle opens Mission Control.
- A tap in the middle does not pass a click through to the app below.
- While right Command is held, pointer moves and clicks are hidden from other apps. Scroll and other multi-finger gestures still go to macOS.
- No license system, no updates, and no notarized signature.

## License

MIT. See [LICENSE](LICENSE).
