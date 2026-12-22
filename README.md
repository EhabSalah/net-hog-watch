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

## How to use it

There is nothing to run day to day. After `install.sh` the tool starts at every login and works in the background:

1. Every minute it samples network traffic for 10 seconds.
2. Most of the time nothing is over the limit, so you see nothing.
3. When one process goes over the limit, a "Network hog" notification appears in the top right corner with the process name and its rates.
4. You decide what to do: quit the app, stop it in Activity Monitor, pause the update, or ignore it.
5. The same process stays quiet for 10 minutes, then can alert again if it is still over the limit.

To see a notification right away without waiting for a real hog, run it once by hand with the limits set to almost zero:

```bash
cd net-hog-watch
FLOOR_DOWN=1 FLOOR_UP=1 bash net-hog-watch.sh
```

Within about 10 seconds you get a notification naming whatever is busiest at that moment. If no notification appears but a line is printed in the terminal, macOS is blocking the notification. Open System Settings > Notifications, find Script Editor, and allow notifications.

## What counts as a hog

Every minute the tool samples network traffic for 10 seconds. A process is a hog when it averages more than:

- 300 KB/s download, or
- 200 KB/s upload

over those 10 seconds. These defaults suit a connection of around 5 Mbit/s. On a fast connection raise them, otherwise normal browsing will trigger alerts. If two processes are over the limit you are told about the heavier one.

## The 10 minute cooldown

The tool checks every minute, so a long download would otherwise give you a notification every minute. After an alert, the same process stays quiet for 10 minutes. Here is a 25 minute Jamf download:

```
05:33  Jamf over 300 KB/s  ->  alert
05:34  still over          ->  quiet, last alert was 1 minute ago
05:35  ...                 ->  quiet
05:43  still over          ->  alert again, 10 minutes have passed
05:44  ...                 ->  quiet
05:53  still over          ->  alert again
05:58  download finished   ->  nothing to report
```

Three alerts instead of twenty five. If the download stops before the 10 minutes are up, nothing more happens.

The cooldown is per process. If Jamf alerts at 05:33 and `nsurlsessiond` starts hogging at 05:36, you hear about `nsurlsessiond` right away. Each process has its own timestamp file in `~/Library/Application Support/net-hog-watch/`.

To change it, edit `COOLDOWN=600` in `net-hog-watch.sh`. The value is in seconds.

## Tune it

Open `net-hog-watch.sh` and change the numbers at the top:

```bash
WINDOW="${WINDOW:-10}"              # seconds to sample
FLOOR_DOWN="${FLOOR_DOWN:-307200}"  # 300 KB/s
FLOOR_UP="${FLOOR_UP:-204800}"      # 200 KB/s
```

Only change the number after the `:-`. The cooldown is `COOLDOWN=600` further down, see the next section. Changes take effect on the next run, no reinstall needed.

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
- `osascript` shows the notification with the Sosumi alert sound, so it is easy to tell apart from other alerts. The same line is written to the log.

## Tests

```bash
bash test.sh
```

Feeds canned `nettop` output to the decision step and checks what comes out. No network needed.

## License

MIT
