# Fractions

A menu bar app for macOS that puts the window you're working in on a fraction of the
display — halves, thirds, fourths, fifths, sixths — from the keyboard. Made for a very
wide display, where a window is rarely meant to take all of it.

## How it works

Each display is divided into a number of **columns**, from 2 to 6. You choose how many,
and then send windows to a column by its number:

| Shortcut | What it does |
| --- | --- |
| ⌃⌥⌘2 … ⌃⌥⌘6 | Divide the display into 2 … 6 columns |
| ⌥⌘1 … ⌥⌘6 | Put the window in column 1 … 6 |
| ⇧⌥⌘1 … ⇧⌥⌘6 | Stretch the window as far as column 1 … 6 |
| ⌥⌘← ⌥⌘→ | Left half, right half |
| ⌥⌘C | Center half |
| ⌥⌘↑ ⌥⌘↓ | Top half, bottom half |
| ⌃⌥⌘↑ | Maximize |
| ⌃⌥⌘→ ⌃⌥⌘← | Move the window to the next or previous display |

Every display remembers its own number of columns; the menu bar icon shows the one of the
display you're on. Stretching is how a window gets two fifths or two thirds: put it in a
column, then stretch it to another.

Top half and bottom half keep the columns of a window that is already in some, so a
column can be split between two windows. That gives quarters as corners and sixths in
two rows.

There are also shortcuts for fixed fractions (left third, second fifth, …) that don't
depend on the number of columns. They start unassigned: record them in Settings ›
Fractions. All shortcuts can be changed or removed in Settings.

### Choosing the display

By default a window stays on the display it is on. In the menu (or Settings › Displays),
**Place Windows On** picks one display instead: every shortcut then sends the window in
front there, wherever it is.

## Permission

Fractions moves other apps' windows through the accessibility API, so macOS asks for it
in System Settings › Privacy & Security › Accessibility the first time it runs. Until
it's granted the shortcuts stay off.

## Building

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
Scripts/install.sh
```

builds the app, signs it and installs it in `/Applications`. To work on it in Xcode, run
`xcodegen generate` and open `Fractions.xcodeproj`. The tests cover the arithmetic of
where windows go:

```sh
xcodebuild -project Fractions.xcodeproj -scheme Fractions test
```

`Harness/run.sh` checks the rest against the real system: it moves transparent windows
of its own across every connected display and presses a global shortcut. It needs the
Accessibility permission for the terminal it runs in.
