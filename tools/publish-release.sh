#!/bin/bash
# Publica msxcore-live-x86.iso, msxcore-live-x86.img, su .sha256 y build.log en un
# Release de GitHub. Requiere la CLI `gh` autenticada (GH_TOKEN en CI) y los
# artefactos ya generados con build-msx.sh y tools/make-usb-img.sh.
#
# Uso:  ./tools/publish-release.sh
#       TAG=live-20261214-120000 ./tools/publish-release.sh
#       DATA_MB=2048 ./tools/publish-release.sh
#       REPO=msxcorelive/MSXCore_x86 ./tools/publish-release.sh
set -euo pipefail

PROJ="$(cd "$(dirname "$0")/.." && pwd)"
REPO="${REPO:-${GITHUB_REPOSITORY:-msxcorelive/MSXCore_x86}}"
TAG="${TAG:-live-$(date -u +%Y%m%d-%H%M%S)}"
FILES=(msxcore-live-x86.iso msxcore-live-x86.img msxcore-live-x86.img.sha256 build.log)

cd "$PROJ"

command -v gh >/dev/null || {
    echo "ERROR: falta la CLI de GitHub (gh)" >&2
    exit 1
}

for f in "${FILES[@]}"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: falta $f (ejecuta build-msx.sh y tools/make-usb-img.sh antes)" >&2
        exit 1
    fi
done

NOTES="Compilado con el tag ${TAG}."
if [ -n "${GITHUB_SHA:-}" ]; then
    NOTES="Compilado por GitHub Actions desde ${GITHUB_SHA}."
fi
if [ -n "${DATA_MB:-}" ]; then
    NOTES="${NOTES} Particion MSXMEDIA: ${DATA_MB} MiB."
fi

TITLE="MSXCore x86 Live ${TAG#live-}"

gh release create "$TAG" \
    --repo "$REPO" \
    --title "$TITLE" \
    --notes "$NOTES" \
    "${FILES[@]}"

echo "OK: release $TAG"
echo "https://github.com/${REPO}/releases/tag/${TAG}"
