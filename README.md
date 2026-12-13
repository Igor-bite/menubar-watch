# MenubarWatch

A tiny macOS menu bar clock that shows the time in any time zone.

## Features

- Time in any system time zone, with search by city name or abbreviation
- Custom label next to the time (auto-filled with the city name)
- 12- or 24-hour format, optional seconds
- Optional date in a numeric format: `30.11`, `Mon, 30.11` or `30.11.2026`
  (the order follows your region settings)
- Monospaced (SF Mono) menu bar text, so the item keeps the same width as the time ticks
- Settings panel with the full date and the UTC offset
- Optional launch at login
- Lives in the menu bar only, no Dock icon

The settings panel is in Russian.

## Requirements

- macOS 14 Sonoma or later
- Swift 6.2 toolchain or later (Xcode 26+) to build

## Build and run

```bash
git clone https://github.com/Igor-bite/menubar-watch.git
cd menubar-watch
./Scripts/compile_and_run.sh
```

The script stops a running copy, builds a release, packages `MenubarWatch.app`
in the project folder with an ad-hoc signature and launches it. To keep the app,
copy `MenubarWatch.app` to `/Applications`.

Options:

- `./Scripts/compile_and_run.sh --release-universal` builds for both `arm64` and `x86_64`.
- `./Scripts/package_app.sh release` only builds and packages the app. It reads
  `ARCHES`, `BUNDLE_ID` and `APP_IDENTITY` (a signing identity; ad-hoc signing
  when unset) from the environment, and the version from `version.env`.

## Usage

Click the clock in the menu bar to open the settings panel: pick a time zone,
edit the label and choose what to show. Quit with the «Выйти» button or ⌘Q
while the panel is open.

«Открывать при входе» registers the copy of the app that is running, so turn it
on from the one in `/Applications`. The login item also shows up in
System Settings › General › Login Items, where it can be turned off as well.

## How the fixed width works

`MenuBarExtra` takes only the string from a `Text` label and ignores font
modifiers, so a proportional system font makes the item jump as digits change.
MenubarWatch renders the label with `ImageRenderer` into a template `NSImage`
set in SF Mono at the menu bar font size; being a template, it is tinted by the
system for light and dark menu bars and for the highlighted state. Dates use
numeric formats only and 12-hour times are padded (` 9:05 AM`), so the text
length, and with it the width, stays constant.

## License

[MIT](LICENSE)
