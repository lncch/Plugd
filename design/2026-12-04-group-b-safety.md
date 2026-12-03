# Group B: safer car changes (battery, backup, Remove)

Status: draft for the owner's approval. Date: 2026-12-04.

## Why

Writing a setting with FORScan is the one risky thing people do with Plugd. Two things turn a
bad write into a dead module: a weak battery, and no backup to write back. Separately, "Remove Wine
and FORScan" moves folders to the Trash, so it must never reach the user's files and backups.

## Goals

1. When the last battery reading is low, say so plainly where the user opens FORScan.
2. When there is no As-Built backup yet, remind the user once at Open FORScan, with the steps.
3. Prove in a self-test that Remove never trashes Documents/Plugd or anything around it.

## Non-goals

- Blocking FORScan. Every warning here is text or a skippable sheet; Open FORScan always works.
- Reading voltage while FORScan runs. The adapter is read only when `canUseAdapter` is true
  (FORScan closed, port not held by another program). Group B adds no new reads.
- Knowing which car a backup is for before FORScan connects (the car is only known from FORScan's log).
- Watching voltage during a write. Plugd cannot talk to the adapter while FORScan holds it.

## Anti-goals (a failure even if it works)

- A warning that stops someone from opening FORScan.
- A backup reminder that shows more than once per Plugd launch, or comes back after "Don't Remind Me Again".
- Remove touching any file in Documents/Plugd.

## Design

### 1. Battery warning

Thresholds, for the reading at the OBD port (ATRV), unchanged from today's `ELM.Info.lowBattery`:

| Reading | Meaning | Shown |
|---|---|---|
| under 12.4 V | engine off, battery about half charged or less | orange warning |
| 12.4 to 13.2 V | engine off, battery fine | voltage only |
| over 13.2 V | engine running or a charger connected | voltage only |

Why 12.4 V and not 12.2 V: a rested battery at 12.4 V is about 75 % charged, at 12.2 V about 50 %.
With the ignition on for a long FORScan session, modules draw a few amps, so voltage keeps falling.
A false alarm only says "use a charger", which FORScan's own advice says for any module write anyway.
Keeping today's line also keeps today's self-tests as they are.

Where it shows:
- Home, Open FORScan card: today's orange line under the voltage gets a warning icon. It stays while
  FORScan is open (the last reading before FORScan took the adapter).
- Menu bar menu: the same line under "Car battery 12.1 V", above Open FORScan. New.
- The backup reminder sheet (below), when it shows and the battery is low. New.

String (exists already): "Car battery is low. Put a charger on before you change any settings."

### 2. Backup reminder

When the user clicks Open FORScan on the Home card and all of these hold:
- no As-Built backup in the files folder (`engine.backups` empty),
- the setting `remindBackup` is on (on by default),
- the reminder has not shown since Plugd started (in memory, `backupReminded`),

Plugd shows a sheet instead of opening FORScan at once. The sheet has the Files page warning
("No As-Built backup yet. Save one before you change any setting."), the same 3 steps as
"How to back up", the battery line if low, and the buttons:
- "Don't Remind Me Again": sets `remindBackup` off, then opens FORScan.
- "Cancel": closes the sheet.
- "Open FORScan" (default): opens FORScan.

Once per launch, not once per car: Plugd cannot know the car before FORScan connects. Once a backup
exists the reminder never shows. The menu bar's Open FORScan does not show it: sheets wait for a window,
and a reminder that pops up later would be confusing.

Settings gets "Remind me to back up" (`remindBackup`), next to "Ask if FORScan worked", so the
reminder can be turned back on.

New strings:
- "Don't Remind Me Again"
- "Remind me to back up"
- "Before FORScan opens, Plugd reminds you once to save an As-Built backup, until you have one."

### 3. Remove safety

Checked today: Remove trashes `~/Library/Application Support/Plugd`, and the files folder is
`~/Documents/Plugd`, so they do not meet. In test runs (`PLUGD_HOME`) the files folder is inside the base
folder, and Remove skips it by name. Inside the Wine folder, drive O: and Wine's Documents links are
symbolic links: the Trash moves the link, not the folder it points to.

What could go wrong: nothing checks the two folders against each other. If a later change ever put the
files folder at the base folder, above it, or deeper inside it, Remove would trash the user's backups.

Change: the list of folders to trash moves into a pure function, `Engine.removeTargets`. It drops any
folder that is the files folder, holds it, or sits inside it (after following symbolic links). Self-test:
the real layout, the test layout, files folder equal to the base folder, the base folder inside the files
folder, the files folder two levels deep, and a symbolic link to the files folder.

Confirm text gets one more sentence, so it says what stays:
"FORScan's license, settings and saved car profiles go with it. Your files and backups in Documents/Plugd
stay. Setting up again can need a new license key from forscan.org. To undo, put the Plugd folder back
from the Trash."

## Verification

- `NOTARIZE=0 ./build.sh` builds.
- `Plugd --self-test` prints `SELF-TEST OK`, with new cases for the reminder rule and `removeTargets`.
- Needs a real car to check: the voltage reading itself (unchanged code).
