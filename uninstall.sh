#!/bin/bash
# Removes the net-hog-watch launchd agent. Keeps the log and cooldown files.
set -u

LABEL="com.net-hog-watch"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
echo "Removed."
