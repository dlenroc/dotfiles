#!/bin/sh
# Keeps the apps below, in this order, as the only apps in the Dock, each as the
# tile the Dock itself makes for it. The folders on the right side, such as
# Downloads, stay.
set -eu
# One app a line, at its real location: Safari is in the system's cryptex.
apps='
/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app
'

want=''
set --
while IFS= read -r app; do
  [ -n "$app" ] || continue
  [ -d "$app" ] || { echo "No app at $app" >&2; exit 1; }
  url="file://$(printf '%s' "$app" | sed 's/ /%20/g')/"
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
  want="$want$url
"
  set -- "$@" "<dict><key>tile-type</key><string>file-tile</string>
  <key>tile-data</key><dict><key>bundle-identifier</key><string>$id</string>
  <key>file-data</key><dict><key>_CFURLString</key><string>$url</string>
  <key>_CFURLStringType</key><integer>15</integer></dict></dict></dict>"
done <<APPS
$apps
APPS
have=$(defaults read com.apple.dock persistent-apps 2>/dev/null |
  sed -n 's/^ *"_CFURLString" = "\{0,1\}\([^"]*\)"\{0,1\};$/\1/p')
[ "$have" != "${want%?}" ] || exit 0
defaults write com.apple.dock persistent-apps -array "$@"
killall Dock 2>/dev/null || true
echo "Dock: its apps are as listed now."
