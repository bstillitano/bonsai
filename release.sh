#!/bin/sh
# Usage: ./release.sh 1.1
set -e
cd "$(dirname "$0")"
VERSION=${1:?usage: ./release.sh <version>}
UPDATE_REPO=${UPDATE_REPO:-bstillitano/bonsai}

VERSION=$VERSION UPDATE_REPO=$UPDATE_REPO ./build.sh
gh release create "v$VERSION" "dist/Bonsai-$VERSION.zip" --repo "$UPDATE_REPO" --title "Bonsai $VERSION" --generate-notes
