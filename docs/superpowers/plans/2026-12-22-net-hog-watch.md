# net-hog-watch implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS launchd agent that notifies the user when one process is using more than 1 MB/s down or 500 KB/s up.

**Architecture:** One bash script samples `nettop` for 10 seconds, picks the heaviest process above the floor, and shows a notification through `osascript`, with a 10 minute per-process cooldown kept as timestamp files. `install.sh` writes a launchd plist with the script's absolute path and loads it. The decide step is separated from sampling so it can be tested with canned nettop output on stdin.

**Tech Stack:** bash, awk, nettop, osascript, launchd. No dependencies.

**Spec:** `docs/design.md`

## Global Constraints

- No personal paths, names, or emails anywhere in the repo. The plist label is `com.net-hog-watch`.
- Alert floors: `FLOOR_DOWN=1048576` (1 MB/s), `FLOOR_UP=512000` (500 KB/s), as variables at the top of the script.
- Sample window 10 s, launchd interval 60 s, cooldown 600 s.
- Exclude processes named `CloudflareWARP`, `utun*`, `nesessionmanager`, `neagent`. nettop `-t external` already excludes loopback.
- No "share of total" condition. Absolute rate only.
- Cooldown dir `~/Library/Application Support/net-hog-watch/`. Log `~/Library/Logs/net-hog-watch.log`.
- Commit messages: one plain line, no prefixes, no trailers. Commit and push to `main` directly, no PRs.
- Persisted prose (README, design, comments) is normal prose and goes through the humanizer skill before commit.

## Review Focus

1. nettop prints nothing (no permission, no interface, or no TTY under launchd). Expected: script exits 0 silently, no notification, nothing in the cooldown dir. Test in Task 2 (`empty input`).
2. Two processes both above the floor. Expected: one notification, for the one with the higher total. Test in Task 2 (`picks highest`).
3. Process names with spaces (`Google Chrome H.1716`). Expected: name parsed as `Google Chrome H`, cooldown file name works. Test in Task 2 (`space in name`).
4. Cooldown dir missing on first run. Expected: created, notification fires. Covered by Task 3 manual check.
5. Re-running `install.sh` when the agent is already loaded. Expected: old agent unloaded, new one loaded, no error. Covered by Task 4 manual check.

---

### Task 1: Repo skeleton and the nettop-under-launchd check

**Files:**
- Create: `LICENSE` (MIT, copyright line `Copyright (c) 2026 net-hog-watch contributors`)
- Create: `.gitignore` (one line: `.DS_Store`)
- Already present: `docs/design.md`, this plan

**Interfaces:**
- Produces: a confirmed fact, written into `docs/design.md` under "First check in the plan": nettop does or does not produce output when launched by launchd with no TTY.

- [ ] **Step 1: Write the temporary launchd check**

In the scratchpad directory, write `com.net-hog-watch.check.plist` with `Label` `com.net-hog-watch.check`, `ProgramArguments` `["/bin/bash", "-c", "nettop -P -d -J bytes_in,bytes_out -t external -L 2 -s 1 > <scratchpad>/nettop-check.out 2>&1"]`, `RunAtLoad` true. Explain to the user that it loads a temporary agent and removes it right after.

- [ ] **Step 2: Run the check**

Run:
```bash
launchctl bootstrap gui/$(id -u) <scratchpad>/com.net-hog-watch.check.plist
sleep 5
launchctl bootout gui/$(id -u)/com.net-hog-watch.check
wc -l <scratchpad>/nettop-check.out; head -3 <scratchpad>/nettop-check.out
```
Expected: at least two `time,,bytes_in,bytes_out,` header blocks and process rows. If the file is empty or holds an error, stop and bring the result back to the design, as the design says.

- [ ] **Step 3: Record the result in `docs/design.md`**

Replace the "First check in the plan" paragraph with one sentence stating the outcome and the date.

- [ ] **Step 4: Commit**

```bash
git add LICENSE .gitignore docs/
git commit -m "add design, plan, and license"
```

---

### Task 2: Decide step with tests

**Files:**
- Create: `net-hog-watch.sh`
- Create: `test.sh`

**Interfaces:**
- Produces: `net-hog-watch.sh --decide` reads raw nettop output (the format below) on stdin and prints at most one line `NAME<TAB>BYTES_IN_PER_S<TAB>BYTES_OUT_PER_S`, or nothing. Exit 0 in both cases. Reads `WINDOW`, `FLOOR_DOWN`, `FLOOR_UP` from the environment, with the defaults from Global Constraints.

nettop raw format (`nettop -P -d -J bytes_in,bytes_out -t external -L N -s 1`):
```
time,,bytes_in,bytes_out,
05:01:42.773768,apsd.576,19816,17714,
05:01:42.773769,Google Chrome H.1716,6609478,3844580,
```
A header line starts each sample. Sample 1 is cumulative since boot and is dropped. Samples 2 to N are per-second deltas. Field 2 is `name.pid`; strip the trailing `.pid`. Sum fields 3 and 4 per name across the kept samples and divide by `WINDOW`.

- [ ] **Step 1: Write the failing tests**

`test.sh` is a bash script. Each case pipes a heredoc into `WINDOW=2 ./net-hog-watch.sh --decide` and compares stdout to an expected string with `[ "$got" = "$want" ]`, printing `ok NAME` or `FAIL NAME` and exiting 1 at the end if any failed. Cases:

- `empty input`: stdin empty, want empty.
- `below floor`: header, one row `x.1,100,100`, header, one row `x.1,100,100`. Want empty.
- `cumulative dropped`: header, `hog.1,999999999,0`, header, `hog.1,100,100`. Want empty.
- `fires on download`: two headers, each followed by `hog.1,2097152,0` (2 MB in one second, window 2 gives 2097152 B/s). Want `hog	2097152	0`.
- `fires on upload`: two samples of `up.1,0,1048576`. Want `up	0	1048576`.
- `picks highest`: two samples each with `a.1,2097152,0` and `b.1,4194304,0`. Want `b	4194304	0`.
- `space in name`: two samples of `Google Chrome H.1716,4194304,0`. Want `Google Chrome H	4194304	0`.
- `tunnel excluded`: two samples of `CloudflareWARP.830,4194304,0`. Want empty.

- [ ] **Step 2: Run tests to verify they fail**

Run: `bash test.sh`
Expected: every case prints FAIL (the script does not exist), exit 1.

- [ ] **Step 3: Implement `--decide` in `net-hog-watch.sh`**

Top of file: `#!/bin/bash`, `set -u`, the three variables with `${VAR:-default}` so the environment overrides them, then a `decide()` function built on one awk program that does the header counting, name stripping, exclusion, per-name sums, floor check, and prints the single highest-total offender. `case "${1:-}" in --decide) decide; exit 0;; esac` at the bottom. The main sampling path comes in Task 3.

- [ ] **Step 4: Run tests to verify they pass**

Run: `bash test.sh`
Expected: eight `ok` lines, exit 0.

- [ ] **Step 5: Commit**

```bash
git add net-hog-watch.sh test.sh
git commit -m "add decide step with tests"
```

---

### Task 3: Sample, cooldown, and notify

**Files:**
- Modify: `net-hog-watch.sh`

**Interfaces:**
- Consumes: `decide` from Task 2.
- Produces: running `net-hog-watch.sh` with no arguments samples, decides, and notifies. Exit 0 always.

- [ ] **Step 1: Add the main path**

Below `decide()`:

- `STATE_DIR="$HOME/Library/Application Support/net-hog-watch"`, `COOLDOWN=600`.
- `fmt()` copied from the manual script's idea: bytes per second to `N KB/s` or `N.N MB/s`.
- `hint()`: for `nsurlsessiond|softwareupdated|mobileassetd` returns ` Apple download. Stop it: System Settings > General > Software Update.`, else empty.
- Main: `RAW=$(nettop -P -d -J bytes_in,bytes_out -t external -L $((WINDOW + 1)) -s 1 2>/dev/null)`; `LINE=$(printf '%s\n' "$RAW" | decide)`; exit 0 if empty. Split with `IFS=$'\t' read -r NAME BIN BOUT`. `STAMP="$STATE_DIR/$NAME"`; if the file exists and `$(( $(date +%s) - $(stat -f %m "$STAMP") )) -lt $COOLDOWN`, exit 0. `mkdir -p "$STATE_DIR"; touch "$STAMP"`. Notification body: `"$NAME: $(fmt "$BIN") down, $(fmt "$BOUT") up.$(hint "$NAME")"`. Run `osascript -e "display notification \"$BODY\" with title \"Network hog\""`. Print `$(date '+%F %T') $BODY` to stdout so launchd writes it to the log.

- [ ] **Step 2: Manual check with low floors**

Run: `rm -rf "$HOME/Library/Application Support/net-hog-watch"; FLOOR_DOWN=1 FLOOR_UP=1 bash net-hog-watch.sh`
Expected: a notification appears (macOS may ask for permission the first time), one line printed, one file in the cooldown dir. Run the same command again: no notification, no output. Report both results.

- [ ] **Step 3: Run the tests again**

Run: `bash test.sh`
Expected: eight `ok` lines.

- [ ] **Step 4: Commit**

```bash
git add net-hog-watch.sh
git commit -m "add sampling, cooldown, and notification"
```

---

### Task 4: install.sh and uninstall.sh

**Files:**
- Create: `install.sh`
- Create: `uninstall.sh`

**Interfaces:**
- Consumes: `net-hog-watch.sh` from Task 3, by absolute path.
- Produces: a loaded launchd agent `com.net-hog-watch` running the script every 60 s.

- [ ] **Step 1: Write `install.sh`**

`set -eu`. `DIR="$(cd "$(dirname "$0")" && pwd)"`. `PLIST="$HOME/Library/LaunchAgents/com.net-hog-watch.plist"`. Write the plist with a heredoc: `Label` `com.net-hog-watch`, `ProgramArguments` `/bin/bash` and `$DIR/net-hog-watch.sh`, `StartInterval` 60, `RunAtLoad` true, `StandardOutPath` and `StandardErrorPath` both `$HOME/Library/Logs/net-hog-watch.log`. Then `launchctl bootout "gui/$(id -u)/com.net-hog-watch" 2>/dev/null || true` and `launchctl bootstrap "gui/$(id -u)" "$PLIST"`. Print `Installed. Log: ~/Library/Logs/net-hog-watch.log`.

- [ ] **Step 2: Write `uninstall.sh`**

`set -u`. `launchctl bootout "gui/$(id -u)/com.net-hog-watch" 2>/dev/null || true`, `rm -f "$HOME/Library/LaunchAgents/com.net-hog-watch.plist"`, print `Removed.` Does not delete the cooldown dir or log.

- [ ] **Step 3: Install and check**

Explain to the user that this loads the agent on their Mac. Run: `bash install.sh && launchctl print "gui/$(id -u)/com.net-hog-watch" | grep -E 'state|interval'`
Expected: `Installed.` line, state `waiting` or `running`, interval 60. Run `bash install.sh` a second time: same output, no error. Run `launchctl kickstart -k "gui/$(id -u)/com.net-hog-watch"; sleep 15; cat ~/Library/Logs/net-hog-watch.log`. Expected: empty or an alert line, no errors. Leave the agent installed.

- [ ] **Step 4: Commit**

```bash
chmod +x install.sh uninstall.sh net-hog-watch.sh test.sh
git add install.sh uninstall.sh net-hog-watch.sh test.sh
git commit -m "add install and uninstall scripts"
```

---

### Task 5: README, GitHub repo, push

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write `README.md`**

Plain English, short. Sections in sentence case: what it does (two sentences and an example notification), install (three commands: `git clone`, `cd`, `bash install.sh`, plus the one-time notification permission note), what counts as a hog (the two floors, 10 s sample every minute, 10 min cooldown), tune it (edit the two variables at the top of the script and run `bash install.sh` again), check it is running (`launchctl print` line and the log path), uninstall (`bash uninstall.sh`), how it works (four lines: nettop, decide, cooldown, osascript), run tests (`bash test.sh`). Run the humanizer skill on it before commit.

- [ ] **Step 2: Create the public repo and push**

Confirm with the user that the repo goes public under their personal account now. Run:
```bash
gh repo create EhabSalah/net-hog-watch --public --source . --remote origin --description "Tells you which macOS process is eating your internet"
git add README.md
git commit -m "add readme"
git push -u origin main
```
Expected: repo URL printed, push succeeds.

- [ ] **Step 3: Verify**

Run: `gh repo view EhabSalah/net-hog-watch --web=false | head -5; git log --oneline`
Expected: repo is public, five commits on main.
