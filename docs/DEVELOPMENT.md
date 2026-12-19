# Working on Quitter

## Build and run

Requirements: macOS 26 or later, Xcode 26 or later (Swift 6.2 toolchain).

```bash
./script/build_and_run.sh            # release build, stop old instance, stage dist/Quitter.app, launch
./script/build_and_run.sh --verify   # ...and confirm the launched process is running
./script/build_and_run.sh --logs     # ...and stream Quitter's unified log
./script/build_and_run.sh --test     # run the unit tests first
./script/build_and_run.sh --no-launch
swift test                           # unit tests (QuitterCore)
```

The script builds with SwiftPM, stages a real bundle at `dist/Quitter.app` (Info.plist,
compiled Icon Composer icon, ad-hoc signature), and launches it with `open -n`. It also stages
`dist/QuitterFixture.app`, a harmless test app (see QA below).

## What it does

- **Quit All** — with nothing selected, the panel's main button quits every open app in one
  click. It spares the app in front (optional), protected system apps, and Keep Open apps, and
  asks once first unless you turn that off. Hold **Option** for Force Quit All, which always asks.
  Also in the right-click menu, the Apps menu, the Control Room toolbar, and as an optional
  global shortcut.

- **Menu-bar panel** — search, select, and act on running apps. Clicking an app's icon or name
  brings it forward; the checkbox only changes selection. A floating Liquid Glass action surface
  offers **Quit Selected**; holding **Option** turns it into **Force Quit Selected** (label, icon,
  color, tooltip, and VoiceOver value all change together). After an action the surface becomes
  an honest result: "5 apps closed · 2 need attention · 1 was kept open".
- **Needs Attention** — an app that doesn't quit within 10 seconds (usually a save dialog) is
  marked, with Bring Forward, Retry Quit, and Force Quit offered on the row. Nothing escalates
  to Force Quit on its own. If the app quits later, the result updates.
- **Control Room** — a full window (`NavigationSplitView`) with Running Apps (table, search,
  filters, sorting, multi-selection, inspector), Auto Quit, Keep Open, and Activity.
- **Keep Open** — per-app rules by bundle identifier: *Keep running* or *Hide instead of
  quitting*. Rules apply to bulk quits, shortcuts, one-click quitting, and Auto Quit; choosing
  Quit on one specific app still quits it. Finder, the Dock, SystemUIServer, loginwindow,
  WindowServer, Control Center, and similar core processes are always protected. Quitter never
  quits itself.
- **Auto Quit** — off by default. Opt individual apps in with an inactivity time (15 min to
  4 hours, or custom). Never the frontmost app, never protected apps, never Force Quit. Time
  asleep or locked doesn't count, there's a grace period after wake/login, and a declined quit
  is recorded and left alone until the app is used again.
- **Activity** — a local rolling history (200 sessions) of what was requested and what actually
  happened. App names and outcomes only. Clearing it asks first.
- **Global shortcuts** — Show Quitter (⌃⌥⌘T by default), Quit Selected, Hide Selected, Open
  Control Room. Only Show Quitter has a default; the others stay unassigned until you record
  them. Shortcuts that act on other apps need two modifiers and always use a normal quit.
- **Settings** — General (Launch at Login via `SMAppService`, menu-bar/Dock icon, click
  behavior, confirmations, restore selection), Shortcuts, Automation, Keep Open, Appearance,
  Privacy, About.
- **First-run guide** — four short pages; reopen it from Help or Settings → About.

## Permissions

Quitter needs **no special system permissions** and never asks for Accessibility, Automation,
Input Monitoring, Screen Recording, or Full Disk Access. The welcome guide and Settings →
Permissions explain why, show live status for the two optional approvals, and give exact
steps:

- **Login Items** (only for Launch at Login): System Settings → General → Login Items &
  Extensions → turn on Quitter under "Allow in the Background".
- **Notifications** (only for Auto Quit alerts, requested when you turn them on): System
  Settings → Notifications → Quitter → Allow notifications.
- **Security / device-management allow lists**: add the app at its install path with bundle
  identifier `com.macloving.quitter`. Its only network use is update checks with macloving.app.

## Safety

- Normal quit uses `NSRunningApplication.terminate()`; Force Quit uses `forceTerminate()`.
  No Accessibility-driven ⌘Q, no `kill`/`killall`, no AppleScript.
- Results are observed, not assumed: an app counts as closed only when it has actually exited.
- Global shortcuts use Carbon `RegisterEventHotKey`, which only reports Quitter's own
  combinations. No keyboard monitoring, no Accessibility permission.
- The shortcut recorder listens to key events only inside Quitter's own window while recording.
- Notifications (optional, for Auto Quit apps that stay open) ask for permission only when you
  turn them on.
- No analytics or accounts, and no network use except update checks with macloving.app. Data lives in
  `~/Library/Application Support/com.macloving.quitter/` (`Settings.json`, `Policies.json`,
  `Activity.json`, `Logs/`). Files are written atomically; an unreadable file is moved aside as
  `*.corrupt-<timestamp>.json` and defaults are used, so bad data can't stop launch.

## Architecture

```
Sources/QuitterCore/        Foundation-only, fully unit tested
  Models/                    RunningApplication, ApplicationIdentity, ApplicationPolicy,
                             QuitAction, ActionResult, ActivitySession, AppSettings
  Policy/                    ApplicationClassifier, ActionPlanner, SelectionReconciler, AppListQuery
  Automation/                AutoQuitEvaluator (pure inactivity math)
  Shortcuts/                 KeyShortcut, ShortcutValidator
  Persistence/               JSONFileStore (atomic writes, corruption quarantine)
Sources/Quitter/            The app (Swift 6, main-actor by default)
  App/                       QuitterApp (scenes), AppDelegate, AppModel, Commands, WindowRouter
  Stores/                    ApplicationStore, PolicyStore, SettingsStore, ActivityStore, OnboardingStore
  Services/                  WorkspaceObserver, ApplicationActionService, ActionRun, AutoQuitService,
                             GlobalShortcutService, LaunchAtLoginService, IconService,
                             SessionStateService, NotificationService
  Views/                     MenuBar/, ControlRoom/, Settings/, Onboarding/, Components/
  Support/                   Theme, Motion, Paths, DiagnosticLog, MenuBarSymbol, QAChannel
Sources/QuitterFixture/     Harmless local app for manual QA
Tests/QuitterCoreTests/     Swift Testing suites
Resources/                   Info.plist, AppIcon.icon (Icon Composer layers), AppIcon-preview.png
script/                      build_and_run.sh, qa.sh and helpers
```

Design decisions worth knowing:

- **Menu bar:** `NSStatusItem` + `NSPopover` hosting SwiftUI, rather than `MenuBarExtra`.
  `MenuBarExtra` can't be opened from a global shortcut, can't offer a right-click menu, and
  can't support the optional one-click quit mode or the app-count badge. The popover still
  gets system Liquid Glass; everything inside is SwiftUI.
- **Control Room:** a single-instance SwiftUI `Window` scene (not `WindowGroup`), so opening it
  again brings the existing window forward instead of creating duplicates.
- **Activation:** Quitter runs as an accessory app. A Dock icon appears only while one of its
  windows is open (so it takes part in ⌘-Tab), or always if you ask for it in Settings.
- **Idle cost:** no polling. Inventory changes come from `NSWorkspace` notifications (coalesced),
  and Auto Quit sleeps until its single earliest deadline. The only timed loop runs while an
  action is waiting for apps to exit (at most 10 seconds).
- **Liquid Glass:** system glass for the toolbar, sidebar, inspector, popover, and controls.
  Custom `glassEffect` only on the panel's action surface and the Control Room result bar,
  grouped in a `GlassEffectContainer` with `glassEffectID` morphs. With Reduce Transparency the
  custom surfaces switch to solid system fills; Increase Contrast adds a visible edge; Reduce
  Motion (system or in-app) replaces morphs with short fades.

## QA mode (development only)

`./script/qa.sh launch` starts Quitter with `QUITTER_QA=1`, which enables a local
command channel used to drive the real UI (`./script/qa.sh "select com.macloving.quitter.fixture"`,
`"quit-selected"`, `"dump /tmp/state.json"`, `"ax /tmp/ax.txt"`, …). In QA mode an interlock
blocks every quit, hide, force quit, and activate except on the bundled **Quitter Fixture**, so
tests can't touch real work. `QUITTER_DATA_DIR` points the app at a scratch data folder.
Normal launches never listen for QA commands.

The fixture: `open -n dist/QuitterFixture.app` quits normally; add `--args --refuse-quit` (or
tick its checkbox) to make it decline normal quit requests like an app with unsaved changes.

## Known limitations

- Development-signed local builds: `dist/` copies are signed with the Apple Development certificate
  of your team (ad hoc if it is missing), so Launch at Login works on this Mac, but a
  distributable build needs the team's Developer ID signature and notarization.
- Apps macOS reports without a process (pid −1) are not listed, since they can't be asked to quit.
- Quitter doesn't show CPU, memory, energy, or unsaved-document state: there's no reliable
  public API for those per app, and it doesn't guess.
