<p align="center">
  <a href="https://macloving.app/apps/quitter"><img src="docs/icon.png" width="128" height="128" alt="Quitter app icon"></a>
</p>

<h1 align="center">Quitter for Mac</h1>

<p align="center"><strong>A clear desk for your Mac.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/quitter"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/quitter">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

End a work session calmly: see what's running, then quit, hide or bring apps forward from the menu bar, without losing unsaved work.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Quitter is a menu-bar app for ending a work session calmly. See what's running, then quit everything at once, quit a few, hide them, or bring one forward. It asks apps to quit the normal way, so each one can save your work or ask you first.

It isn't a memory cleaner, because macOS already manages memory well. It's for reducing distraction, getting ready to present, recovering from a stuck app and getting back to a clean workspace.

Use it to:

- Clear your desk at the end of the day
- Get ready to share your screen
- Recover from an app that won't respond

## Features

- **Quit All:** One click quits every open app, sparing the one in front and any you keep open.
- **Needs Attention:** An app that hasn't quit after 10 seconds is marked, with Bring Forward, Retry and Force Quit on its row.
- **Keep Open:** Set per-app rules to keep an app running or hide it instead of quitting it.
- **Auto Quit:** Opt apps in to quit after a time you choose, never counting time asleep or locked.
- **Control Room:** A full window to search, filter and sort running apps and manage your rules.
- **Activity:** A local history of what you asked for and what actually happened.
- **Global shortcuts:** Show Quitter, quit or hide your selection, or open the Control Room from anywhere.

## Install

1. [Download Quitter](https://macloving.app/download/quitter) from macloving.app.
2. Open the disk image and drag Quitter to Applications.
3. Open it. Quitter checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon

## Privacy

- **Network:** Only checks macloving.app for updates.
- **Your data:** Rules, settings and activity history stay on your Mac. Activity keeps only app names and outcomes.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Will I lose unsaved work?

Quitter asks each app to quit the normal way, so it can save or ask you first. Force Quit is always a separate choice you make yourself.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/Quitter.git
cd Quitter
open Quitter.xcodeproj
```

Pick the **Quitter** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/Quitter/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [BrowserPick](https://github.com/maclovingapp-org/BrowserPick): The right browser for every link.
- [Clonewell](https://github.com/maclovingapp-org/Clonewell): Keeps a complete, verified copy of your Mac on another disk, up to date on a schedule and simple to restore.
- [Crossmount](https://github.com/maclovingapp-org/Crossmount): Read and write Windows and Linux disks on your Mac, right in Finder.
- [Edgehop](https://github.com/maclovingapp-org/Edgehop): Use one keyboard and mouse for your Mac and the PC beside it, moving the pointer across the shared screen edge.

See [all apps](https://macloving.app/apps).

## License

Quitter is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and Quitter names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
