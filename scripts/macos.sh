#!/usr/bin/env bash

set -e

echo "⚙️  Configuring macOS developer defaults..."

osascript -e 'tell application "System Preferences" to quit' 2>/dev/null || true

defaults write -g InitialKeyRepeat -int 15
defaults write -g KeyRepeat -int 2

defaults write -g NSAutomaticCapitalizationEnabled -bool false
defaults write -g NSAutomaticDashSubstitutionEnabled -bool false
defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false
defaults write -g NSAutomaticQuoteSubstitutionEnabled -bool false
defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false

defaults write -g ApplePressAndHoldEnabled -bool false

defaults write com.apple.finder AppleShowAllFiles -bool true

defaults write -g AppleShowAllExtensions -bool true

defaults write com.apple.finder ShowStatusBar -bool true
defaults write com.apple.finder ShowPathbar -bool true

defaults write com.apple.finder _FXSortFoldersFirst -bool true

defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

defaults write com.apple.dock expose-animation-duration -float 0.1

defaults write com.apple.dock mru-spaces -bool false

defaults write com.apple.dock show-recents -bool false

for app in "Finder" "Dock"; do
    killall "${app}" >/dev/null 2>&1 || true
done

echo "✅ macOS defaults applied successfully! (Some changes take full effect after logout/restart)"
