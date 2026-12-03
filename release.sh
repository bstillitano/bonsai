#!/bin/sh
# Usage: ./release.sh 1.2.0
set -e
cd "$(dirname "$0")"
VERSION=${1:?usage: ./release.sh <major.minor.patch>}
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Version must be semver (e.g. 1.2.0), got: $VERSION" >&2; exit 1; }
UPDATE_REPO=${UPDATE_REPO:-bstillitano/bonsai}
OWNER_TOKEN=$(gh auth token --user "${UPDATE_REPO%%/*}" 2>/dev/null || true)
[ -z "$GH_TOKEN" ] && [ -n "$OWNER_TOKEN" ] && export GH_TOKEN=$OWNER_TOKEN

# Sign and notarise with a Developer ID when one is set up; otherwise ad-hoc.
SIGN_ID=${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application: Brandon Stillitano/ {print $2; exit}')}
if [ -n "$SIGN_ID" ] && [ -z "$NOTARY_PROFILE" ] && xcrun notarytool history --keychain-profile bonsai-notary >/dev/null 2>&1; then
  NOTARY_PROFILE=bonsai-notary
fi
echo "Signing: ${SIGN_ID:-ad-hoc}${NOTARY_PROFILE:+, notarising with $NOTARY_PROFILE}"

SIGN_ID=${SIGN_ID:--} NOTARY_PROFILE=$NOTARY_PROFILE VERSION=$VERSION UPDATE_REPO=$UPDATE_REPO ./build.sh
gh release create "v$VERSION" "dist/Bonsai-$VERSION.zip" --repo "$UPDATE_REPO" --title "Bonsai $VERSION" --generate-notes
