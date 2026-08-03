#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
identity=${CODE_SIGN_IDENTITY:-Jayden Local Code Signing}
official_app="/Library/Input Methods/Squirrel.app"
build_dir="${repo_root}/manual-build"
app="${build_dir}/SquirrelSpacing.app"
executable="${build_dir}/SquirrelSpacing"

if [ ! -d "${official_app}" ]; then
  echo "Official Squirrel installation not found: ${official_app}" >&2
  exit 1
fi

if ! /usr/bin/security find-identity -p codesigning -v | /usr/bin/grep -Fq "\"${identity}\""; then
  echo "Code-signing identity not found: ${identity}" >&2
  exit 1
fi

/bin/mkdir -p "${build_dir}"
/bin/rm -rf "${app}"

cd "${repo_root}"
/usr/bin/xcrun swiftc \
  -module-name SquirrelSpacing \
  -O \
  -whole-module-optimization \
  -enable-bare-slash-regex \
  -sdk "$(/usr/bin/xcrun --show-sdk-path)" \
  -I librime/dist/include \
  -Xcc "-I${repo_root}/librime/src" \
  -Xcc "-I${repo_root}/librime/include" \
  -import-objc-header sources/Squirrel-Bridging-Header.h \
  -F Frameworks \
  -L lib \
  -Xlinker -rpath \
  -Xlinker '@executable_path/../Frameworks' \
  -framework AppKit \
  -framework Carbon \
  -framework InputMethodKit \
  -framework UserNotifications \
  -framework Sparkle \
  -lrime.1 \
  sources/*.swift \
  -o "${executable}"

/usr/bin/ditto "${official_app}" "${app}"
/bin/rm "${app}/Contents/MacOS/Squirrel"
/usr/bin/install -m 755 "${executable}" "${app}/Contents/MacOS/SquirrelSpacing"
/bin/cp "${repo_root}/resources/Info.plist" "${app}/Contents/Info.plist"
/bin/cp "${repo_root}/data/squirrel.yaml" "${app}/Contents/SharedSupport/squirrel.yaml"

/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.jayden.inputmethod.SquirrelSpacing" "${app}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion 1.1.2-local.1" "${app}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string 1.1.2-local.1" "${app}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string Squirrel Spacing" "${app}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 13.0" "${app}/Contents/Info.plist"

for localization in en zh-Hans zh-Hant; do
  strings_file="${app}/Contents/Resources/${localization}.lproj/InfoPlist.strings"
  case "${localization}" in
    en) display_name="Squirrel Spacing" ;;
    zh-Hans) display_name="鼠须管·空格版" ;;
    zh-Hant) display_name="鼠鬚管·空格版" ;;
  esac
  /usr/bin/plutil -replace CFBundleDisplayName -string "${display_name}" "${strings_file}"
  /usr/bin/plutil -replace CFBundleName -string "${display_name}" "${strings_file}"
done

/usr/bin/codesign \
  --force \
  --options runtime \
  --timestamp=none \
  --sign "${identity}" \
  --entitlements "${repo_root}/resources/Squirrel.entitlements" \
  "${app}"

/usr/bin/codesign --verify --deep --strict --verbose=2 "${app}"
/usr/bin/codesign -dv --verbose=4 "${app}" 2>&1 | /usr/bin/grep -E 'Identifier|Authority|TeamIdentifier|Signature'

echo "Built: ${app}"
