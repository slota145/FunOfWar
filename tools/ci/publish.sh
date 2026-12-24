#!/usr/bin/env bash
# Publishes build/ (tools/build.sh) as the GitHub release "nightly": full installs, update packs, version.json.
# version.json goes last, so a game never sees a new build before its pack is there.
# Needs GH_TOKEN with contents: write (CI) and GITHUB_REPOSITORY.
set -euo pipefail

project="$(cd "$(dirname "$0")/../.." && pwd)"
out="$project/build"
tag="nightly"
read -r build commit version < <(python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); print(v["build"], v["commit"], v["version"])' "$out/version.json")
notes="Najnowsza wersja testowa: $version, kompilacja $build (kod $commit).

- Android: pobierz \`FunOfWar.apk\` na telefonie i zainstaluj. Kolejne wersje gra pobiera sama (przycisk „Aktualizuj” w menu).
- Windows / Linux: pobierz i rozpakuj \`FunOfWar-windows.zip\` albo \`FunOfWar-linux.zip\`.

Pliki \`game-*.pck\` i \`version.json\` służą aktualizacjom w grze."

if ! gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    gh release create "$tag" --repo "$GITHUB_REPOSITORY" --prerelease --title "Wersja testowa (nightly)" --notes "$notes"
fi
gh release upload "$tag" --repo "$GITHUB_REPOSITORY" --clobber \
    "$out/FunOfWar.apk" "$out/FunOfWar-windows.zip" "$out/FunOfWar-linux.zip" \
    "$out/game-android.pck" "$out/game-desktop.pck"
gh release upload "$tag" --repo "$GITHUB_REPOSITORY" --clobber "$out/version.json"
gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --title "Wersja testowa $version (kompilacja $build)" --notes "$notes"
echo "Published build $build: https://github.com/$GITHUB_REPOSITORY/releases/tag/$tag"
