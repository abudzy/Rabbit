#!/bin/bash
# Cuts a release: checks everything is in order, creates the annotated tag vX.Y.Z,
# builds the app with that version stamped in, zips it with a SHA-256 checksum, and signs
# that checksum file with the release signing key (see Support/release-signers). With a Developer ID set
# up (see below) the app is also signed with it and notarized by Apple.
#
#   ./Support/scripts/release.sh 0.3.0             tag + build locally, then print the publish steps
#   ./Support/scripts/release.sh 0.3.0 --publish   also push and create the GitHub Release
#                                          (notes come from CHANGELOG.md, zip attached)
#
# Before running it: describe the release under "## [0.3.0]" in CHANGELOG.md and commit.
#
# Each release leaves main as ONE commit, "Rabbit X.Y.Z", with no parents, so on GitHub every file
# shows the current version. Publishing force-pushes main and deletes the previous release and
# its tag, so GitHub only ever holds the newest release, one tag and one commit.
set -euo pipefail

# Start again with an empty environment: only system tools, the one Xcode, and what signing and
# publishing need. Nothing set in the shell this runs from (DEVELOPER_DIR, SWIFT_EXEC, CC,
# GIT_CONFIG_*, ...) can change what gets built, signed or uploaded.
if [[ "${RABBIT_CLEAN_ENV:-}" != "1" ]]; then
    exec /usr/bin/env -i RABBIT_CLEAN_ENV=1 HOME="$HOME" USER="${USER:-}" LOGNAME="${LOGNAME:-}" \
        TERM="${TERM:-dumb}" SSH_AUTH_SOCK="${SSH_AUTH_SOCK:-}" \
        PATH="/usr/bin:/bin:/usr/sbin:/sbin" DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
        RABBIT_ALLOW_BUILD_CHANGE="${RABBIT_ALLOW_BUILD_CHANGE:-}" RABBIT_ALLOW_KEY_CHANGE="${RABBIT_ALLOW_KEY_CHANGE:-}" \
        /bin/bash "$0" "$@"
fi
GH="/usr/local/bin/gh"   # root-owned

cd "$(dirname "$0")/../.."

NEW="${1:-}"
PUBLISH="${2:-}"
if [[ ! "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: $0 MAJOR.MINOR.PATCH   (e.g. $0 0.3.0)" >&2
    exit 1
fi

if [[ -n "$(git status --porcelain --ignored -- .swiftpm 'Package@swift*.swift')" ]] \
   || compgen -G 'Package@swift*.swift' >/dev/null || [[ -e .swiftpm ]]; then
    # SwiftPM uses a Package@swift-N.swift instead of Package.swift when one exists, and reads
    # mirror and registry settings from .swiftpm: either could change the build unseen.
    echo "Remove Package@swift*.swift and .swiftpm/ first: Rabbit's build is defined by Package.swift alone." >&2
    exit 1
fi

if [[ "$(git symbolic-ref -q --short HEAD)" != "main" ]]; then
    echo "Release from main." >&2
    exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
    echo "You have uncommitted changes. Commit (or stash) them first." >&2
    exit 1
fi

if git rev-parse -q --verify "refs/tags/v$NEW" >/dev/null; then
    echo "Tag v$NEW already exists." >&2
    exit 1
fi

# The last release is recorded on this Mac, outside the repository, when it's published: a tag
# pushed by anyone with write access can't move the starting point of the checks below.
RECORD="$HOME/.config/rabbit/last-release"
if [[ ! -f "$RECORD" ]]; then
    echo "No record of the last release at $RECORD (one line: <version> <commit>)." >&2
    exit 1
fi
read -r LAST BASE < "$RECORD"
if [[ ! "$LAST" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$BASE" =~ ^[0-9a-f]{40}$ ]]; then
    echo "$RECORD must be one line: <version> <40-hex commit>." >&2
    exit 1
fi
if ! git merge-base --is-ancestor "$BASE" HEAD; then
    echo "The last release ($LAST, $BASE) isn't in this branch's history: was main rewritten?" >&2
    exit 1
fi

# Everything since the last release, so nothing slips in unseen (collaborators can push too).
# cat -v: names and subjects are shown as typed, so escape codes can't hide a line.
echo "Commits since $LAST:"
git log --format='  %h %an  %s' "$BASE..HEAD" | cat -v
echo
git diff --stat "$BASE" HEAD | cat -v
echo
# Only Rabbit's own Swift sources and the docs may change without a deliberate review: anything
# else (scripts, Package.*, resources, Info.plist, entitlements, new targets or folders) runs on
# the Mac that holds the release key or decides what gets signed.
OTHER_CHANGES="$(git diff --name-only "$BASE" HEAD | grep -vE '^(Sources/Rabbit/[A-Za-z0-9_]+\.swift|CHANGELOG\.md|README\.md|Support/Art/.*)$' || true)"
if [[ -n "$OTHER_CHANGES" && "${RABBIT_ALLOW_BUILD_CHANGE:-}" != "1" ]]; then
    echo "These files outside Sources/Rabbit and the docs changed since $LAST:" >&2
    sed 's/^/  /' <<<"$OTHER_CHANGES" | cat -v >&2
    echo "Review them (git diff $BASE -- <file>), then run again with RABBIT_ALLOW_BUILD_CHANGE=1." >&2
    exit 1
fi
# A changed release key is exactly what someone with write access to the repo would try, so it
# needs to be deliberate: RABBIT_ALLOW_KEY_CHANGE=1 (and tell everyone the new fingerprint).
if ! git diff --quiet "$BASE" HEAD -- Support/release-signers && [[ "${RABBIT_ALLOW_KEY_CHANGE:-}" != "1" ]]; then
    echo "Support/release-signers changed since $LAST. If that's intended, run again with RABBIT_ALLOW_KEY_CHANGE=1." >&2
    exit 1
fi
HIGHEST="$( (echo "$NEW"; git tag -l 'v[0-9]*' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$') | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
if [[ "$HIGHEST" != "$NEW" ]]; then
    echo "New version $NEW must be higher than every existing tag (highest: v$HIGHEST)." >&2
    exit 1
fi

# The release signing key never leaves this Mac and isn't on GitHub, so a zip swapped on
# GitHub (by anyone who can edit releases) fails verification against Support/release-signers.
SIGNING_KEY="$HOME/.ssh/rabbit_release_signing"
if [[ ! -f "$SIGNING_KEY.pub" ]]; then
    echo "No release signing key at $SIGNING_KEY." >&2
    exit 1
fi
# Support/release-signers must be exactly one line in exactly this form (no extra options or keys).
SIGNERS_FORMAT='rabbit-release namespaces="rabbit-release" ssh-ed25519 [A-Za-z0-9+/]+=*'
if [[ "$(grep -c '' Support/release-signers)" != "1" ]] || ! grep -qxE "$SIGNERS_FORMAT" Support/release-signers; then
    echo "Support/release-signers must be a single line: rabbit-release namespaces=\"rabbit-release\" ssh-ed25519 <key>" >&2
    exit 1
fi
KEY_BODY="$(cut -d' ' -f2 "$SIGNING_KEY.pub")"
if [[ "$(cut -d' ' -f4 Support/release-signers)" != "$KEY_BODY" ]]; then
    echo "Support/release-signers doesn't hold the public half of $SIGNING_KEY." >&2
    exit 1
fi
# Use the key from ssh-agent when it's loaded there (e.g. a passphrase-protected key added with
# ssh-add --apple-use-keychain); otherwise the key file itself (asks for its passphrase, if any).
SIGN_WITH="$SIGNING_KEY"
if ssh-add -L 2>/dev/null | grep -qF "$KEY_BODY"; then
    SIGN_WITH="$SIGNING_KEY.pub"
fi

# Developer ID: once set up, the app is signed with Alex's Developer ID certificate and notarized
# by Apple, so a downloaded copy opens with a double-click. Without it the app is signed ad hoc,
# and macOS asks people to allow it once (the release notes say how).
# The settings live on this Mac, outside the repository, in two lines:
#   Developer ID Application: Name (TEAMID)
#   <notarytool keychain profile>   (made once with: xcrun notarytool store-credentials <name> ...)
DEVELOPER_ID_CONFIG="$HOME/.config/rabbit/developer-id"
NOTARIZE=0
SIGN_IDENTITY="-"
if [[ -f "$DEVELOPER_ID_CONFIG" ]]; then
    NOTARIZE=1
    SIGN_IDENTITY="$(sed -n 1p "$DEVELOPER_ID_CONFIG")"
    NOTARY_PROFILE="$(sed -n 2p "$DEVELOPER_ID_CONFIG")"
    if [[ ! "$SIGN_IDENTITY" =~ ^"Developer ID Application: ".+" ("[A-Z0-9]{10}")"$ ]]; then
        echo "Line 1 of $DEVELOPER_ID_CONFIG must be 'Developer ID Application: Name (TEAMID)'." >&2
        exit 1
    fi
    if [[ ! "$NOTARY_PROFILE" =~ ^[A-Za-z0-9._-]+$ ]]; then
        echo "Line 2 of $DEVELOPER_ID_CONFIG must be a notarytool keychain profile name." >&2
        exit 1
    fi
    if ! security find-identity -v -p codesigning | grep -qF "\"$SIGN_IDENTITY\""; then
        echo "The signing certificate '$SIGN_IDENTITY' isn't in the keychain." >&2
        exit 1
    fi
    if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
        echo "The notary profile '$NOTARY_PROFILE' doesn't work (xcrun notarytool store-credentials $NOTARY_PROFILE ...)." >&2
        exit 1
    fi
else
    echo "No Developer ID settings at $DEVELOPER_ID_CONFIG: this release is signed ad hoc, not notarized."
fi

if ! grep -q "^## \[$NEW\]" CHANGELOG.md; then
    echo "CHANGELOG.md has no '## [$NEW]' section. Add one, commit it, then run this again." >&2
    exit 1
fi

# Squash: main becomes one parentless commit with exactly the tree checked above.
BEFORE_SQUASH="$(git rev-parse HEAD)"
SQUASHED="$(git commit-tree "HEAD^{tree}" -m "Rabbit $NEW")"
git update-ref -m "release $NEW: squash" refs/heads/main "$SQUASHED" "$BEFORE_SQUASH"
git tag -a "v$NEW" -m "Rabbit $NEW"
# If anything below fails before publishing, undo the squash and the tag so the release can simply
# be re-run.
trap 'git tag -d "v$NEW" >/dev/null 2>&1; git update-ref refs/heads/main "$BEFORE_SQUASH" "$SQUASHED"; echo "Release failed; removed the local tag v$NEW and put main back at $BEFORE_SQUASH." >&2' ERR
echo "Squashed main to $(git rev-parse --short HEAD) and tagged v$NEW (last release: $LAST; before squashing: $BEFORE_SQUASH)."
echo

SIGN_IDENTITY="$SIGN_IDENTITY" ./Support/scripts/build-app.sh

if [[ "$NOTARIZE" == "1" ]]; then

    # Notarize: Apple checks the signed app, then the ticket is stapled to it so it opens without
    # a warning even offline. Only an "Accepted" result goes on.
    UPLOAD="build/Rabbit-$NEW-notarize.zip"
    rm -f "$UPLOAD"
    ditto -c -k --norsrc --noextattr --noacl --keepParent build/Rabbit.app "$UPLOAD"
    echo "Notarizing (usually a few minutes)..."
    RESULT="$(xcrun notarytool submit "$UPLOAD" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)"
    rm -f "$UPLOAD"
    STATUS="$(plutil -extract status raw -o - - <<<"$RESULT" 2>/dev/null || true)"
    if [[ "$STATUS" != "Accepted" ]]; then
        SUBMISSION="$(plutil -extract id raw -o - - <<<"$RESULT" 2>/dev/null || true)"
        echo "Notarization failed ($STATUS). Details: xcrun notarytool log $SUBMISSION --keychain-profile $NOTARY_PROFILE" >&2
        false
    fi
    xcrun stapler staple -q build/Rabbit.app
    xcrun stapler validate -q build/Rabbit.app
    codesign --verify --strict build/Rabbit.app
    spctl --assess --type execute build/Rabbit.app      # what Gatekeeper will decide on a download
    echo "Notarized and stapled."
fi

ZIP="build/Rabbit-$NEW.zip"
rm -f "$ZIP" "$ZIP.sha256"
ditto -c -k --norsrc --noextattr --noacl --keepParent build/Rabbit.app "$ZIP"   # no Mac metadata in the zip
(cd build && shasum -a 256 "Rabbit-$NEW.zip" > "Rabbit-$NEW.zip.sha256")
# Sign the checksum file: it holds the zip's SHA-256 *and* its name (with the version), so an
# older signed zip can't be passed off as a newer release.
rm -f "$ZIP.sig" "$ZIP.sha256.sig"
FINGERPRINT="$(ssh-keygen -lf <(cut -d' ' -f3,4 Support/release-signers) | awk '{print $2}')"
ssh-keygen -Y sign -q -f "$SIGN_WITH" -n rabbit-release "$ZIP.sha256"
ssh-keygen -Y verify -f Support/release-signers -I rabbit-release -n rabbit-release -s "$ZIP.sha256.sig" < "$ZIP.sha256"
(cd build && shasum -a 256 "Rabbit-$NEW.zip" | cmp -s - "Rabbit-$NEW.zip.sha256")

# Release notes = this version's section of CHANGELOG.md, plus install instructions.
NOTES="build/release-notes-$NEW.md"
OPEN_ONCE=""
if [[ "$NOTARIZE" != "1" ]]; then
    OPEN_ONCE="
The first time, macOS says it can't check Rabbit for malicious software. Open **System Settings →
Privacy & Security**, scroll down and click **Open Anyway** next to Rabbit, then open it again."
fi
awk -v v="$NEW" '$0 ~ "^## \\[" v "\\]" {f=1; next} f && /^## \[/ {exit} f' CHANGELOG.md > "$NOTES"
cat >> "$NOTES" <<EOF

### Install
1. Download **Rabbit-$NEW.zip** below and open it.
2. Drag **Rabbit.app** into your Applications folder, replacing any older copy.
3. Open it. Rabbit lives in the menu bar; press **⌘⎋** to show or hide it.
$OPEN_ONCE

<details>
<summary>Check the download from the command line (optional)</summary>

First time only: save the release key, then confirm the fingerprint it prints with Alex directly
(not from this page, which anyone who can edit releases can change):

\`\`\`bash
gh api 'repos/abudzy/Rabbit/contents/Support/release-signers' -H 'Accept: application/vnd.github.raw' > ~/rabbit-release-signers &&
[ "\$(grep -c '' ~/rabbit-release-signers)" -eq 1 ] &&
grep -qxE 'rabbit-release namespaces="rabbit-release" ssh-ed25519 [A-Za-z0-9+/]+=*' ~/rabbit-release-signers &&
ssh-keygen -lf <(cut -d' ' -f3,4 ~/rabbit-release-signers)
\`\`\`

Then:

\`\`\`bash
gh release download v$NEW -R abudzy/Rabbit -p 'Rabbit-$NEW.zip*' &&
ssh-keygen -Y verify -f ~/rabbit-release-signers -I rabbit-release -n rabbit-release -s Rabbit-$NEW.zip.sha256.sig < Rabbit-$NEW.zip.sha256 &&
shasum -a 256 Rabbit-$NEW.zip | cmp - Rabbit-$NEW.zip.sha256 &&
rm -rf rabbit-$NEW && ditto -x -k Rabbit-$NEW.zip rabbit-$NEW &&
codesign --verify --strict rabbit-$NEW/Rabbit.app &&
rm -rf /Applications/Rabbit.app && ditto rabbit-$NEW/Rabbit.app /Applications/Rabbit.app
\`\`\`

The \`Good "rabbit-release" signature\` line must show the fingerprint you confirmed. This release was signed with \`$FINGERPRINT\`.
</details>
EOF

trap - ERR   # from here the tag is pushed; keep it
if [[ "$PUBLISH" == "--publish" ]]; then
    git push --force-with-lease origin main
    git push origin "v$NEW"
    "$GH" release create "v$NEW" --title "Rabbit $NEW" --notes-file "$NOTES" --latest "$ZIP" "$ZIP.sha256" "$ZIP.sha256.sig"
    mkdir -p "$(dirname "$RECORD")"
    echo "$NEW $(git rev-parse "v$NEW^{commit}")" > "$RECORD"
    echo "Published Rabbit $NEW (recorded in $RECORD)."
    # Only the newest release stays on GitHub. The old tag is kept on this Mac (it's what stops a
    # lower version being released) but removed from GitHub.
    "$GH" release delete "v$LAST" --yes 2>/dev/null && echo "Deleted the GitHub release v$LAST." || true
    git push origin --delete "v$LAST" 2>/dev/null && echo "Deleted the tag v$LAST on GitHub." || true
else
    echo
    echo "Built $ZIP. Publish the release with:"
    echo "  git push --force-with-lease origin main && git push origin v$NEW"
    echo "  then record it:  echo \"$NEW \$(git rev-parse v$NEW^{commit})\" > $RECORD"
    echo "  gh release create v$NEW --title \"Rabbit $NEW\" --notes-file $NOTES --latest $ZIP $ZIP.sha256 $ZIP.sha256.sig"
    echo "  gh release delete v$LAST --yes && git push origin --delete v$LAST"
fi
