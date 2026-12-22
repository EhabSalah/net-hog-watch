# net-hog-watch

Tells you which macOS process is eating your internet.

A background process, often Apple's `nsurlsessiond`, can start a large download in the middle of a video call and macOS gives no warning. This tool checks once a minute and shows a notification when one process goes over the limit:

> **Network hog**
> nsurlsessiond: 2.1 MB/s down, 0 KB/s up. Apple download. Stop it: System Settings > General > Software Update.

The tool never kills or pauses anything. You decide what to do with the process.

## Install

```bash
git clone https://github.com/EhabSalah/net-hog-watch.git
cd net-hog-watch
bash install.sh
```

The first time a notification fires, macOS may ask whether Script Editor can send notifications. Allow it.

It starts right away and again at every login. No dependencies, no sudo.

## What counts as a hog

Every minute the tool samples network traffic for 10 seconds. A process is a hog when it averages more than:

- 1 MB/s download, or
- 500 KB/s upload

over those 10 seconds. If two processes are over the limit you are told about the heavier one. The same process will not alert again for 10 minutes.

## Tune it

Open `net-hog-watch.sh` and change the numbers at the top:

```bash
WINDOW="${WINDOW:-10}"              # seconds to sample
FLOOR_DOWN="${FLOOR_DOWN:-1048576}" # 1 MB/s
FLOOR_UP="${FLOOR_UP:-512000}"      # 500 KB/s
```

Only change the number after the `:-`. The cooldown is `COOLDOWN=600` further down. Changes take effect on the next run, no reinstall needed.

## Check it is running

```bash
launchctl print gui/$(id -u)/com.net-hog-watch | grep state
tail ~/Library/Logs/net-hog-watch.log
```

The log holds one line per alert. An empty log means nothing has gone over the limit yet.

## Uninstall

```bash
bash uninstall.sh
```

This removes the launchd agent. The log and the cooldown files under `~/Library/Application Support/net-hog-watch/` are left for you to delete.

## How it works

- `nettop` samples bytes in and out per process. Loopback and the Cloudflare WARP tunnel are left out so local traffic is not counted.
- A short `awk` program sums the samples and picks the heaviest process over the limit.
- One timestamp file per process name gives the 10 minute cooldown.
- `osascript` shows the notification. The same line is written to the log.

## Tests

```bash
bash test.sh
```

Feeds canned `nettop` output to the decision step and checks what comes out. No network needed.

## License

MIT
