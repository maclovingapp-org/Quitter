# Changelog

All notable changes to Quitter. Versions follow [Semantic Versioning](https://semver.org): **major** for breaking or data-format changes, **minor** for new features, **patch** for fixes and polish.

## [1.2.2] - 2026-12-24

- One damaged Keep Open rule no longer makes Quitter ignore the others.
- Auto Quit checks again right before it acts, and leaves an app you've gone back to.
- Settings changed just before you quit Quitter are saved.
- The About window has a new look.

## [1.2.1] - 2026-11-06

- A sharper app icon, made from higher-resolution artwork.

## [1.2.0] - 2026-11-06

- Quitter is now available from macloving.app, signed and notarized by Apple.
- Updates arrive automatically. You can also choose Check for Updates… from the Quitter menu or Settings.
- A new app icon and menu-bar icon.
- New About window with links to the website, support and privacy policy.
- Your settings, Keep Open and Auto Quit rules, and Activity carry over from earlier test versions.

## [1.1.0] - 2026-09-25

- Renamed the app to Quitter (bundle ID `app.macloving.Quitter`). Settings, Keep Open and Auto Quit rules, and Activity are copied over from TidyQuit on first launch.
- Quit All: with nothing selected, the panel's main button quits every open app in one click (sparing the app in front, protected apps, and Keep Open apps). Also in the ⋯ menu, the right-click menu, the Apps menu, the Control Room toolbar, and as an optional global shortcut. Hold Option for Force Quit All, which always asks first.
- A more compact panel: 340 pt wide, 28 pt rows, 18 pt icons, state on the trailing edge, and a slimmer action surface.
- New app icon and menu-bar glyph: a stack of app tiles, the front one marked with a bold ✕. Quit actions now use quit-specific symbols throughout.
- New Permissions page in the welcome guide and in Settings. It explains that Quitter needs no special system permissions, shows the live status of the two optional approvals (Login Items, notifications) with step-by-step instructions, and lists the details an IT allow list needs.
- The welcome guide is shown once more to people who finished the earlier version, so everyone sees the Permissions page.
- Automatic versioning: `VERSION`, this changelog, a Git build number, and `script/release.sh`, which bumps, tests, commits, tags, builds, and zips a release in one step.

## [1.0.0] - 2026-09-24

First version, developed as "TidyQuit".

- Menu-bar panel with search, selection, and a Liquid Glass action surface that morphs into progress and honest results.
- Normal quit through `NSRunningApplication.terminate()`, Needs Attention for apps that don't quit, explicit Force Quit only.
- Control Room with Running Apps, Auto Quit, Keep Open, and Activity; native Settings; first-run guide.
- Keep Open rules (keep running or hide instead), always-protected system processes, opt-in Auto Quit with sleep and lock awareness.
- Global shortcuts with validation, Launch at Login through `SMAppService`, local-only persistence with corruption recovery.
