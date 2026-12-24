# MacTrack

A small native macOS prototype of the ZincWolf Trackpad idea:

- Hold **right Command** (⌘) and the trackpad becomes a control pad.
- **Left edge**: slide for volume.
- **Right edge**: slide for brightness.
- **Top edge**: Previous / Play-Pause / Next.
- **Bottom edge**: Copy / Paste / Undo.
- **Middle**: draw a circle to open Mission Control.
- Release the key and everything goes back to normal.

## Build

```bash
./build.sh
```

This uses the Swift compiler that comes with the Command Line Tools. No Xcode project is needed.

## Run

From Terminal (best for the prototype, because Terminal already has Accessibility permission):

```bash
./TrackpadPrototype.app/Contents/MacOS/TrackpadPrototype
```

Hold right Command and touch the trackpad. The log in Terminal prints slider values, button presses, the shape result and every action.

If you launch the app with `open TrackpadPrototype.app` or double-click it, macOS may ask you to allow Accessibility for the app:

**System Settings → Privacy & Security → Accessibility → add TrackpadPrototype.app**

On macOS 27.3 and later, Apple moved this permission. See zincwolf.app/help/macos-27-3.

## Test modes

Check volume and brightness control without touching the trackpad:

```bash
./TrackpadPrototype.app/Contents/MacOS/TrackpadPrototype --selftest
```

Feed fake touches through the whole pad (sliders, circle shape, line shape, two-finger cancel, media button). Note: this sends one media key to your current music app:

```bash
./TrackpadPrototype.app/Contents/MacOS/TrackpadPrototype --demo
```

## Quit

Press `Ctrl+C` in Terminal, or use the `⌘ Pad` menu in the menu bar → Quit.

## Known prototype limits

- Touches are read through Apple's private `MultitouchSupport` framework. It works on this Mac (macOS 27), but Apple can change it in a future update.
- While right Command is held, pointer moves and clicks are hidden from other apps. Two-finger gestures (scroll, pinch, swipe) still go to macOS.
- A tap in the middle does not pass a click through (the real app does).
- No settings window, no per-app layouts, no shape teaching, no license or updates yet.
- External Magic Trackpad works too, but only the built-in display is controlled for brightness.
