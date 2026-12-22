# net-hog-watch design

Date: 2026-12-22

## Intent

A background check that notices when one process on this Mac is using a large share of the internet connection and shows a macOS notification naming it. The usual case is nsurlsessiond starting a large download during a meeting. The person then decides by hand what to do about it.

## Goals

- Runs on its own after login. No terminal, no Claude, no extra install.
- One notification per hog, then quiet for a while.
- A handful of small files, readable in one sitting. Anyone can clone and install it.

## Non-goals

- Killing or pausing anything.
- A menu bar view, history, or charts.
- Replacing the `/net-hogs` skill, which stays as the manual check.

## Anti-goals

- Alerts for normal traffic, such as Zoom during a call or Jamf's regular upload bursts.
- Repeated alerts for the same download.

## Approaches considered

1. launchd agent plus a small watcher script. Chosen because it survives reboot and needs no dependency or open terminal.
2. One long-running loop script. Dies with the terminal, so it ends up needing a launch agent anyway.
3. Menu bar app. Nicer to look at, but needs a new dependency or a compiled app.

## Design

Source lives in a public repo, `github.com/EhabSalah/net-hog-watch`, cloned at `~/IdeaProjects/net-hog-watch`. Files:

- `net-hog-watch.sh` samples nettop for 10 seconds, sums bytes in and out per process, and drops loopback and the WARP tunnel. If one process is above the alert floor, and no alert for that process name went out in the last 10 minutes, it shows a notification and writes a timestamp file for that name.
- `install.sh` writes a launchd plist labelled `com.net-hog-watch` into `~/Library/LaunchAgents`, with the absolute path of the script filled in, and loads it. The agent runs the script every 60 seconds and sends stdout and stderr to one log file.
- `uninstall.sh` unloads the agent and removes the plist.
- `test.sh`, `README.md`, `LICENSE` (MIT), and this document under `docs/`.

Nothing in the repo holds a personal path or name. Commits go straight to `main`, no pull requests.

Decisions, all mine unless marked:

- Alert floors are separate from the manual script's: 1 MB/s down or 500 KB/s up, as two variables at the top of the script. Today's sample showed Jamf at 101 KB/s up, which would trip the manual script's 100 KB/s floor every minute.
- No "share of total" condition. During a call the meeting app is itself a big consumer, so a real hog can sit under 50% and never fire. Absolute rate alone matches the problem.
- Cooldown is one timestamp file per process name under `~/Library/Application Support/net-hog-watch/`.
- Notification goes through `osascript` with `display notification`. It appears as a Script Editor alert, and macOS asks once for permission on first run. terminal-notifier can replace this later if the Script Editor label bothers you.
- Log at `~/Library/Logs/net-hog-watch.log`.
- Tests: the decide step reads nettop lines on stdin and prints the process to alert on, or nothing. A small test feeds canned lines and checks one fire case and one no-fire case. launchd and osascript are not tested.
- Install step: `install.sh` runs `launchctl bootstrap` on the written plist. That touches state outside the project, so it gets explained before it runs.
- No progress tracker artifact, since the work is three or four steps.

## First check in the plan

Checked on 2026-12-22: nettop produces normal output when launched by launchd with no TTY, so the sampler stays as designed.

## Left to the builder

- Exact notification wording.
- Whether the Apple daemon hint from the manual script, "stop it in Software Update", goes in the alert body.
