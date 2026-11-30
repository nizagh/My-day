#!/bin/sh
# Xcode Cloud : lancé juste après la récupération du code sur GitHub.
# MyDay.xcodeproj n'est pas stocké sur GitHub : on le génère ici à partir de project.yml (XcodeGen).
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"

# Numéro de build croissant (exigé par TestFlight)
if [ -n "$CI_BUILD_NUMBER" ]; then
  sed -i '' "s/CURRENT_PROJECT_VERSION: \"1\"/CURRENT_PROJECT_VERSION: \"$CI_BUILD_NUMBER\"/" project.yml
fi

# XcodeGen (binaire officiel, sans Homebrew)
curl -sSL -o /tmp/xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
rm -rf /tmp/xcodegen && unzip -q -o /tmp/xcodegen.zip -d /tmp
XG=$(find /tmp/xcodegen -type f -name xcodegen -perm -u+x | head -1)
if [ -z "$XG" ]; then brew install xcodegen; XG=xcodegen; fi
"$XG" generate

echo "Projet prêt : build $CI_BUILD_NUMBER"
