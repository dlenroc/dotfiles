#!/bin/sh
# Settings that differ from a new user's on macOS 27. Finder and the Dock
# restart when one of their values changes; the others take effect after a new
# login. Some apps, such as Safari and Mail, keep their settings in a protected
# folder: your terminal app needs Full Disk Access to change them (System
# Settings > Privacy & Security > Full Disk Access). Without it, those settings
# are skipped and listed at the end.
set -eu
changed='' denied=''

has() { # LIST WORD: whether the space-separated LIST holds WORD
  case " $1 " in *" $2 "*) ;; *) return 1 ;; esac
}

set_default() { # [-currentHost] DOMAIN KEY TYPE VALUE: writes it if different
  host=''
  [ "$1" != -currentHost ] || { host=$1 && shift; }
  case $3 in
    -bool) if [ "$4" = true ]; then want=1; else want=0; fi ;;
    *) want=$4 ;;
  esac
  [ "$(defaults ${host:+"$host"} read "$1" "$2" 2>/dev/null || true)" = "$want" ] &&
    return 0
  if defaults ${host:+"$host"} write "$1" "$2" "$3" "$4" 2>/dev/null; then
    has "$changed" "$1" || changed="$changed $1"
  else
    has "$denied" "$1" || denied="$denied $1"
  fi
}

# Keyboard: fast key repeat, no accent menu when you hold a key
set_default NSGlobalDomain KeyRepeat -int 2
set_default NSGlobalDomain InitialKeyRepeat -int 15
set_default NSGlobalDomain ApplePressAndHoldEnabled -bool false

# Typing: no smart quotes, no smart dashes, no autocorrect
set_default NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false
set_default NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false
set_default NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false

# No .DS_Store files on network and USB disks
set_default com.apple.desktopservices DSDontWriteNetworkStores -bool true
set_default com.apple.desktopservices DSDontWriteUSBStores -bool true

# Finder: list view, path bar, folders first, search the current folder,
# new windows open the home folder, no recent tags in the sidebar, no external
# disks on the desktop
set_default com.apple.finder FXPreferredViewStyle -string Nlsv
set_default com.apple.finder ShowPathbar -bool true
set_default com.apple.finder _FXSortFoldersFirst -bool true
set_default com.apple.finder _FXSortFoldersFirstOnDesktop -bool true
set_default com.apple.finder FXDefaultSearchScope -string SCcf
set_default com.apple.finder NewWindowTarget -string PfHm
set_default com.apple.finder ShowRecentTags -bool false
set_default com.apple.finder ShowExternalHardDrivesOnDesktop -bool false
set_default com.apple.finder ShowRemovableMediaOnDesktop -bool false

# Dock: hide automatically and at once, no recent applications
set_default com.apple.dock autohide -bool true
set_default com.apple.dock autohide-delay -float 0
set_default com.apple.dock autohide-time-modifier -float 0.2
set_default com.apple.dock show-recents -bool false

# Mission Control: keep Spaces in their order; a swipe down shows App Expose
set_default com.apple.dock mru-spaces -bool false
set_default com.apple.dock showAppExposeGestureEnabled -bool true

# Windows: no margins between tiled windows. Stage Manager: recent apps hidden,
# no desktop items, all windows of an app at once.
set_default com.apple.WindowManager EnableTiledWindowMargins -bool false
set_default com.apple.WindowManager AutoHide -bool true
set_default com.apple.WindowManager HideDesktop -bool true
set_default com.apple.WindowManager AppWindowGroupingBehavior -bool true

# Shut down and log out: do not reopen the windows
set_default com.apple.loginwindow TALLogoutSavesState -bool false

# Not shared with Apple: Spotlight search queries, and Siri and Dictation
# recordings (Improve Siri & Dictation)
set_default com.apple.assistant.support 'Search Queries Data Sharing Status' -int 2
set_default com.apple.assistant.support 'Siri Data Sharing Opt-In Status' -int 2

# Spotlight: no related content from the web, no iPhone apps. Each switched-off
# item is an entry of EnabledPreferenceRules; other entries stay.
for rule in Custom.relatedContents System.iphoneApps; do
  defaults read com.apple.Spotlight EnabledPreferenceRules 2>/dev/null | grep -qF "\"$rule\"" &&
    continue
  defaults write com.apple.Spotlight EnabledPreferenceRules -array-add "$rule"
  has "$changed" com.apple.Spotlight || changed="$changed com.apple.Spotlight"
done

# No Handoff: this Mac neither offers nor takes activities from other devices
set_default -currentHost com.apple.coreservices.useractivityd ActivityAdvertisingAllowed -bool false
set_default -currentHost com.apple.coreservices.useractivityd ActivityReceivingAllowed -bool false

# Passwords: icon in the menu bar
set_default com.apple.Passwords EnableMenuBarExtra -bool true

# Activity Monitor: only your own processes; no window when it starts
set_default com.apple.ActivityMonitor ShowCategory -int 102
set_default com.apple.ActivityMonitor OpenMainWindow -bool false

[ -z "$denied" ] ||
  echo "Not changed:$denied. Give your terminal app Full Disk Access, then apply again."
for app in finder:Finder dock:Dock; do
  case " $changed " in *" com.apple.${app%%:*} "*) killall "${app#*:}" 2>/dev/null || true ;; esac
done
[ -z "$changed" ] || echo "Changed:$changed. A new login applies the rest."
