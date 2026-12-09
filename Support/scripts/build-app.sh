#!/bin/bash
# Builds Rabbit.app in ./build and signs it with the Hardened Runtime.
#
#   ./Support/scripts/build-app.sh                 ad-hoc signature (fine for your own Mac)
#   SIGN_IDENTITY="Developer ID Application: ..." ./Support/scripts/build-app.sh
#                                          real signature, needed before notarizing
#
# Versioning:
#   version      = the latest git tag vX.Y.Z           -> CFBundleShortVersionString
#   build number = the version as one number, MAJOR*1000000 + MINOR*1000 + PATCH
#                  (0.35.0 -> 35000), so it only goes up -> CFBundleVersion
#   revision     = `git describe`, e.g. v0.2.0-3-gabc1234-dirty -> RabbitSourceRevision
# Nothing is edited in the source tree; the values are stamped into the built app only.
set -euo pipefail

# Only system tools: nothing in a folder you (or anything running as you) can write to, such as
# ~/.local/bin, can stand in for git, swift, strip or codesign. And no SwiftTerm build switches.
# Start again with an empty environment (DEVELOPER_DIR, SWIFT_EXEC, CC, GIT_CONFIG_*, SWIFTTERM_*
# and the like can't change the build), keeping only a Developer ID identity if one is given.
if [[ "${RABBIT_CLEAN_ENV:-}" != "1" ]]; then
    exec /usr/bin/env -i RABBIT_CLEAN_ENV=1 HOME="$HOME" USER="${USER:-}" LOGNAME="${LOGNAME:-}" TERM="${TERM:-dumb}" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
        SIGN_IDENTITY="${SIGN_IDENTITY:-}" /bin/bash "$0" "$@"
fi
for name in $(env | sed -n 's/^\(SWIFTTERM_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$name"; done

cd "$(dirname "$0")/../.."

fail() { echo "build-app.sh: $*" >&2; exit 1; }

# SwiftPM would use a Package@swift-N.swift instead of Package.swift, and reads mirror and registry
# settings from .swiftpm: Rabbit's build is Package.swift alone.
if compgen -G 'Package@swift*.swift' >/dev/null || [[ -e .swiftpm ]]; then
    fail "remove Package@swift*.swift and .swiftpm/ first."
fi

VERSION="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null | sed 's/^v//' || true)"
VERSION="${VERSION:-0.0.0}"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Latest tag 'v$VERSION' is not a vMAJOR.MINOR.PATCH version." >&2
    exit 1
fi
# Not the commit count: each release squashes main to one commit (see release.sh).
IFS=. read -r V_MAJOR V_MINOR V_PATCH <<<"$VERSION"
BUILD=$((10#$V_MAJOR * 1000000 + 10#$V_MINOR * 1000 + 10#$V_PATCH))
REVISION="$(git describe --tags --match 'v[0-9]*' --always --dirty 2>/dev/null || echo unknown)"

# Only the exact dependency versions pinned in Package.resolved: fail rather than re-resolve.
# -no_exported_symbols: Rabbit is an app, not a library; it exports nothing.
swift build -c release --arch arm64 --only-use-versions-from-resolved-file -Xlinker -no_exported_symbols
BIN_DIR="$(swift build -c release --arch arm64 --only-use-versions-from-resolved-file -Xlinker -no_exported_symbols --show-bin-path)"

# The SwiftTerm source just compiled must be exactly the pinned commit, unmodified.
PIN="$(sed -n 's/.*revision: "\([0-9a-f]\{40\}\)".*/\1/p' Package.swift)"
CHECKOUT=".build/checkouts/SwiftTerm-Rabbit"
[[ -n "$PIN" && "$(git -C "$CHECKOUT" rev-parse HEAD)" == "$PIN" ]] || fail "$CHECKOUT isn't at the pinned commit $PIN."
[[ -z "$(git -C "$CHECKOUT" status --porcelain)" ]] || fail "$CHECKOUT has local changes."

APP="build/Rabbit.app"
PLIST="$APP/Contents/Info.plist"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Rabbit" "$APP/Contents/MacOS/Rabbit"
cp "Support/Resources/Info.plist" "$PLIST"
cp "Support/Resources/AppIcon.icns" "Support/Resources/MenuBarIcon.pdf" "$APP/Contents/Resources/"   # from Support/scripts/make-icons.sh

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :RabbitSourceRevision string $REVISION" "$PLIST"

# Remove the library search paths (LC_RPATH) the linker adds. Rabbit loads every library by its
# full system path, so they're never used, and one points into this Mac's Xcode. Refuse to
# build if anything is ever linked through @rpath, rather than strip a path it needs.
BINARY="$APP/Contents/MacOS/Rabbit"
# No debug map or local symbols: they'd only tell a reader how Rabbit is built (and where, with
# this Mac's paths in them). Crash logs still name system frames; keep .build's dSYM if needed.
strip -S -x "$BINARY"
if LC_ALL=C grep -aq "/Users/" "$BINARY"; then
    fail "the binary still contains a /Users/ path."
fi
LINKED="$(otool -L "$BINARY")"
if grep -q "@rpath" <<<"$LINKED"; then
    echo "Rabbit links a library through @rpath; not removing its search paths." >&2
    exit 1
fi
# "path <path> (offset N)" lines only appear in LC_RPATH load commands; paths may contain spaces.
RPATHS="$(otool -l "$BINARY" | sed -n 's/^ *path \(.*\) (offset [0-9]*)$/\1/p')"
while IFS= read -r RPATH; do
    [[ -n "$RPATH" ]] || continue
    if ! install_name_tool -delete_rpath "$RPATH" "$BINARY"; then
        echo "Couldn't remove the library search path $RPATH." >&2
        exit 1
    fi
done <<<"$RPATHS"
LOAD_COMMANDS="$(otool -l "$BINARY")"
if grep -q "LC_RPATH" <<<"$LOAD_COMMANDS"; then
    echo "Couldn't remove Rabbit's library search paths." >&2
    exit 1
fi

TIMESTAMP=()
if [[ "${SIGN_IDENTITY:--}" != "-" ]]; then
    TIMESTAMP=(--timestamp)          # needed for notarization with a Developer ID
fi
codesign --force ${TIMESTAMP[@]+"${TIMESTAMP[@]}"} \
    --options runtime \
    --entitlements "Support/Resources/Rabbit.entitlements" \
    --sign "${SIGN_IDENTITY:--}" \
    "$APP"

codesign --verify --strict --verbose=2 "$APP"

# What was just signed must be exactly what Rabbit is meant to be, whatever the source tree said.
ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null)"
if [[ -n "$ENTITLEMENTS" ]]; then
    # Parsed, not pattern-matched: exactly an empty dictionary, nothing else.
    [[ "$(plutil -convert json -o - - <<<"$ENTITLEMENTS" 2>/dev/null)" == "{}" ]] \
        || fail "the app has entitlements; Rabbit must have none."
fi
SIGNATURE="$(codesign -dv "$APP" 2>&1)"
grep -q '^CodeDirectory.*flags=.*runtime' <<<"$SIGNATURE" || fail "the Hardened Runtime isn't on."
ALLOWED_KEYS=" CFBundleShortVersionString CFBundleIdentifier LSUIElement CFBundleIconFile CFBundleDisplayName CFBundleName NSHighResolutionCapable CFBundleExecutable CFBundlePackageType CFBundleVersion LSMinimumSystemVersion LSMultipleInstancesProhibited RabbitSourceRevision "
# Every top-level key, whatever characters it has (-, ~, ., spaces).
while IFS= read -r key; do
    [[ "$key" =~ ^[A-Za-z0-9_]+$ && "$ALLOWED_KEYS" == *" $key "* ]] || fail "Info.plist has an unexpected key: $key"
done <<<"$(plutil -p "$PLIST" | sed -n 's/^  "\(.*\)" => .*/\1/p')"
while IFS= read -r library; do
    [[ ( "$library" == /System/Library/* || "$library" == /usr/lib/* ) && "$library" != *..* ]] \
        || fail "links a library outside the system: $library"
done <<<"$(otool -L "$BINARY" | tail -n +2 | awk '{print $1}')"
echo
echo "Built $APP  (version $VERSION, build $BUILD, $REVISION)"
echo "Run it with:  open $APP"
