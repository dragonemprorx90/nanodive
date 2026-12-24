#!/bin/zsh
# Brings the same app into OmniDive's folder under its own name, icon and version, so that both get every change.
#   tools/omnidive.sh ../stardive-ios18     then release there with its own tools/release.sh
set -euo pipefail
cd "${0:A:h}/.."
TO=${1:?folder of OmniDive}
[[ -f $TO/project.yml && -z $(git -C "$TO" status --porcelain) ]] || { echo "$TO is not a clean copy of OmniDive"; exit 1 }
VERSION=$(grep "^    MARKETING_VERSION: " "$TO/project.yml") BUILD=$(grep "^    CURRENT_PROJECT_VERSION: " "$TO/project.yml")
for part in App AppTests Core Shared Widgets; do
  rsync -a --delete --exclude .build --exclude Icon --exclude Package.resolved $part/ "$TO/$part/"
done
cp project.yml "$TO/project.yml"; cp docs/WebRTC-LICENSE.txt "$TO/docs/"
cd "$TO"
git ls-files -co --exclude-standard App AppTests Core Shared Widgets project.yml | grep -E '\.(swift|yml|h|m|plist)$' | while read -r f; do
  perl -pi -e 's/NanoDive/OmniDive/g unless /project|EarsTests/; s/nanodive/omnidive/g' "$f"
done
# The credit for what came from Skydive for iOS and WebRTC, once.
grep -q skydive-ios NOTICE || cat >> NOTICE <<'N'

The live call (Core/LiveCall and App/Live) holds and follows code of Skydive for iOS
(https://github.com/JuanQuenga/skydive-ios, at commit 1045601), from cell-use: Copyright 2026 Raynan
Wuyep and cell-use contributors, Apache License, Version 2.0. The files say so in their first lines.
WebRTC, as packaged by https://github.com/stasel/WebRTC: see docs/WebRTC-LICENSE.txt.
N
perl -pi -e 's/^cp LICENSE NOTICE "/cp LICENSE NOTICE docs\/WebRTC-LICENSE.txt "/' tools/release.sh
# Its own version and first eye.
perl -pi -e 'BEGIN { ($v, $b) = splice @ARGV, 0, 2 } s/^    MARKETING_VERSION: .*$/$v/; s/^    CURRENT_PROJECT_VERSION: .*$/$b/; s/Eye-blades/Eye-tenseigan/g' "$VERSION" "$BUILD" project.yml
perl -pi -e 's/static let first = "tenseigan"/static let first = "blades"/' App/EyeStyle.swift
perl -pi -e 's/named\("blades"\)\.iconName, "Eye-blades"/named("tenseigan").iconName, "Eye-tenseigan"/' AppTests/NanoDiveTests.swift
echo "Copied. Version there: $VERSION"
