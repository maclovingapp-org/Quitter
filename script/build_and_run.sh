#!/usr/bin/env bash
# Builds Quitter with Xcode, stages dist/Quitter.app (plus the harmless QA fixture app, signed for local use),
# and launches Quitter as a real Mac app.
#
#   ./script/build_and_run.sh              release build, stop old instance, stage, launch
#   ./script/build_and_run.sh --verify     ...then confirm the launched process is running
#   ./script/build_and_run.sh --logs       ...then stream Quitter's unified log (Ctrl-C to stop)
#   ./script/build_and_run.sh --no-launch  build and stage only
#   ./script/build_and_run.sh --debug      debug configuration
#   ./script/build_and_run.sh --test       run the unit tests before building
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Quitter"
BUNDLE_ID="com.macloving.quitter"
FIXTURE_NAME="QuitterFixture"
FIXTURE_ID="com.macloving.quitter.fixture"
CONFIG="release"
VERIFY=0
LOGS=0
LAUNCH=1
TEST=0

for arg in "$@"; do
  case "$arg" in
    --verify) VERIFY=1 ;;
    --logs) LOGS=1 ;;
    --no-launch) LAUNCH=0 ;;
    --debug) CONFIG="debug" ;;
    --test) TEST=1 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "error: unknown option '$arg' (try --help)" >&2; exit 64 ;;
  esac
done

DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
FIXTURE_APP="$DIST/$FIXTURE_NAME.app"
LOG_DIR="$DIST/logs"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

step() { printf '\033[1m==>\033[0m %s\n' "$1"; }
fail() { printf '\033[31merror:\033[0m %s\n' "$1" >&2; exit 1; }

cd "$ROOT"
mkdir -p "$LOG_DIR"

# 1. Before launching, stop a running instance: ask politely, then insist.
if [[ "$LAUNCH" == 1 ]] && pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  step "Stopping running $APP_NAME"
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  for _ in $(seq 1 25); do
    pgrep -x "$APP_NAME" >/dev/null 2>&1 || break
    sleep 0.2
  done
  if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    pkill -x "$APP_NAME" || true
    sleep 0.5
  fi
  pgrep -x "$APP_NAME" >/dev/null 2>&1 && fail "could not stop the running $APP_NAME"
fi

# 2. Test (optional) and build.
if [[ "$TEST" == 1 ]]; then
  step "Running tests"
  swift test 2>&1 | tee "$LOG_DIR/test.log" | grep -E "Test run with|passed|failed|error:" | tail -5
  grep -q "Test run with .* passed" "$LOG_DIR/test.log" || fail "tests failed (log: $LOG_DIR/test.log)"
fi

# Versions: the marketing version comes from VERSION; the build number from the Git commit count (+1 with
# uncommitted changes), only so local builds keep rising. Public releases get theirs from Macloving.
MARKETING_VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
[[ "$MARKETING_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION must look like 1.2.3 (found '$MARKETING_VERSION')"
if BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null)"; then
  [[ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]] && BUILD_NUMBER=$((BUILD_NUMBER + 1))
else
  BUILD_NUMBER="$(date +%Y%m%d%H%M)"
fi

step "Building $APP_NAME ($CONFIG)"
XCODE_CONFIG="Release"; [[ "$CONFIG" == debug ]] && XCODE_CONFIG="Debug"
DERIVED="$ROOT/build/DerivedData"
if ! xcodebuild build -project "$ROOT/$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration "$XCODE_CONFIG" \
    -destination "platform=macOS" -derivedDataPath "$DERIVED" -allowProvisioningUpdates \
    MARKETING_VERSION="$MARKETING_VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" >"$LOG_DIR/build.log" 2>&1; then
  grep -E "error:" "$LOG_DIR/build.log" | head -30 >&2 || tail -30 "$LOG_DIR/build.log" >&2
  fail "compilation failed (full log: $LOG_DIR/build.log)"
fi
if ! swift build -c "$CONFIG" --product "$FIXTURE_NAME" >"$LOG_DIR/build-fixture.log" 2>&1; then
  tail -20 "$LOG_DIR/build-fixture.log" >&2
  fail "fixture compilation failed (full log: $LOG_DIR/build-fixture.log)"
fi
if grep -E "^/.*Sources/.*warning:" "$LOG_DIR/build.log" >/dev/null; then
  echo "warnings:" >&2
  grep -E "^/.*Sources/.*warning:" "$LOG_DIR/build.log" | sort -u >&2
fi
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

# 3. Stage the bundle Xcode built (signed by Xcode with the team's Apple Development certificate).
step "Staging $APP"
rm -rf "$APP"
ditto "$DERIVED/Build/Products/$XCODE_CONFIG/$APP_NAME.app" "$APP"
[[ -x "$APP/Contents/MacOS/$APP_NAME" ]] || fail "built app not found"

# 5. Stage the QA fixture app.
rm -rf "$FIXTURE_APP"
mkdir -p "$FIXTURE_APP/Contents/MacOS" "$FIXTURE_APP/Contents/Resources"
cp "$BIN_DIR/$FIXTURE_NAME" "$FIXTURE_APP/Contents/MacOS/$FIXTURE_NAME"
cat > "$FIXTURE_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$FIXTURE_NAME</string>
  <key>CFBundleIdentifier</key><string>$FIXTURE_ID</string>
  <key>CFBundleName</key><string>Quitter Fixture</string>
  <key>CFBundleDisplayName</key><string>Quitter Fixture</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# 6. Sign the fixture for local use with the Apple Development certificate of your team. SIGN_IDENTITY
#    overrides it; ad hoc when the certificate is missing.
SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: Your Name ([^"]*)\)".*/\1/p' | head -n1)}"
step "Signing (${SIGN_IDENTITY:-ad hoc, no Apple Development certificate for your team})"
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$FIXTURE_APP" >"$LOG_DIR/codesign.log" 2>&1 \
  || { cat "$LOG_DIR/codesign.log" >&2; fail "signing failed for $FIXTURE_APP"; }
for bundle in "$FIXTURE_APP" "$APP"; do
  codesign --verify --strict "$bundle" || fail "signature verification failed for $bundle"
done
"$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true

if [[ "$LAUNCH" == 0 ]]; then
  echo "Built $APP ($MARKETING_VERSION)"
  exit 0
fi

# 7. Launch the bundle as a real app (never the bare executable).
step "Launching $APP_NAME"
/usr/bin/open -n "$APP" || fail "could not open $APP"

if [[ "$VERIFY" == 1 ]]; then
  PID=""
  for _ in $(seq 1 50); do
    PID="$(pgrep -x "$APP_NAME" | head -n1 || true)"
    [[ -n "$PID" ]] && break
    sleep 0.2
  done
  [[ -n "$PID" ]] || fail "$APP_NAME did not start within 10 seconds"
  sleep 1
  kill -0 "$PID" 2>/dev/null || fail "$APP_NAME (pid $PID) exited right after launch"
  RUNNING_FROM="$(ps -o comm= -p "$PID" 2>/dev/null || true)"
  echo "Verified: $APP_NAME $MARKETING_VERSION is running (pid $PID) from $RUNNING_FROM"
fi

echo "Launched $APP ($MARKETING_VERSION)"
echo "QA fixture: open -n \"$FIXTURE_APP\"   (add --args --refuse-quit to make it decline normal quit)"

if [[ "$LOGS" == 1 ]]; then
  step "Streaming logs (Ctrl-C to stop). File log: ~/Library/Application Support/$BUNDLE_ID/Logs/Quitter.log"
  exec /usr/bin/log stream --style compact --level info --predicate "subsystem == \"$BUNDLE_ID\""
fi
