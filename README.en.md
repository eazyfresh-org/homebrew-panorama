# Panorama

[Français](README.md) · Website: **[panorama.ilyanalouani.com](https://panorama.ilyanalouani.com/en/)**

For ultrawide displays (49", 32:9) on a Mac: snap windows into zones, and share in Teams **only** the zones you pick, instead of an unreadable 5120-pixel strip.

Teams on Mac shares a whole screen or a single window: not part of a screen, nor several windows at once. Panorama records the chosen zones (ScreenCaptureKit) and shows them side by side in its "Panorama — share" window. In Teams, you share that window, and you can change zones at any time without restarting the share.

| Shortcut | Action |
| --- | --- |
| ⌃⌥1 … ⌃⌥9 | Move the active window to zone 1 to 9 |
| ⌃⌥1 then ⌃⌥2 (within 1.5 s) | Span the window over zones 1 to 2 |
| ⇧ while dragging a window | Show zones; release to snap the window |
| ⌃⌥⇧1 … ⌃⌥⇧9 | Add or remove a zone from the share |
| ⌃⌥0 | Open or close the share window |
| ⌃⌥⌘1 … ⌃⌥⌘9 | Restore a saved workspace |

Options: never shared apps, gap between windows, border around shared zones. Workspaces remember the zone of each open window.

Layouts are column widths in %: `20,60,20`; `:2` splits a column into two rows (`25:2,50,25:2` gives 5 zones).

```bash
brew install eazyfresh-org/panorama/panorama
panorama
```

Requires macOS 13 or later, plus the Accessibility and Screen Recording permissions. Without an Apple Developer ID signature (see `scripts/setup-signing.sh`), macOS asks for these permissions again after each update.

MIT license.
