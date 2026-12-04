# Group D: compare two As-Built backups

Status: draft for the owner's approval. Date: 2026-12-04.

## Why

Owners save an As-Built backup before a change and one after, or have backups from two cars.
Today Plugd only lists them. To see what changed, people open both files in a text editor and
compare long hex lines by eye. Plugd can show the blocks that differ, grouped by module.

## Goals

1. Pick two backups on the Files page and see what differs: module, block id, old value, new value.
2. Changed bytes stand out.
3. Say plainly when the two backups are the same, or hold different modules (other modules or another car).
4. Any file Plugd cannot read as As-Built data still gets a plain line-by-line diff. No crash on odd files.

## Non-goals

- Editing, merging or writing back a backup. Plugd never writes to a backup file.
- Naming what each byte means (that needs per-car tables Plugd does not have).
- Module names (BCM, PCM). The block id starts with the module address, as in FORScan.
- Checking checksums. Plugd ignores the checksum byte, since it changes whenever data changes.
  So two files that differ only in a checksum byte show as the same. That is on purpose: the settings are the same.

## What the formats look like (what I could confirm)

### `.abt`: FORScan's own format

Plain text, one As-Built line per text line. Lines starting with `;` are comments (`;Block 1`).
A line is: module address (3 hex digits), block number, line number, data bytes as hex, then a
1-byte checksum. FORScan shows the same line as `720-01-01 4301 0000 6D`.

- Old format (before FORScan 2.3.23): block and line are 2 decimal digits.
  `720-01-01 4301 0000 6D` is stored as `7200101430100006D`.
- New format (2.3.23 and later), so blocks over 99 fit: each number is one byte written as 2 characters.
  The low half is a hex digit; the high half is a letter counted from G (G=0, H=1, I=2 ...).
  So 1 is `G1`, 28 is `HC`, 36 is `I4`, 162 is `Q2`. `720-28-01 FF3F 1900 A7` is stored as `720HCG1FF3F1900A7`.
- FORScan 2.3.23 and later read both. Plugd reads both, and shows ids the way FORScan does (`720-28-01`).
- Checksum: low byte of the sum of the module address bytes, block, line and data
  (`760-01-04 3733 D6`: 07+60+01+04+37+33 = D6).

### `.ab`: Ford / Motorcraft format

XML from Ford's As-Built site (motorcraftservice.com). The module data sits in elements like:

```xml
<AS_BUILT_DATA><VEHICLE>
  <BCE_MODULE>
    <DATA LABEL="726-02-01"><CODE>1E1E</CODE><CODE>0000</CODE><CODE>006C</CODE></DATA>
  </BCE_MODULE>
</VEHICLE></AS_BUILT_DATA>
```

`LABEL` is the block id with decimal block and line numbers. The `CODE` values joined are the data
bytes, and the last byte is the checksum (07+26+02+01+1E+1E = 6C). The file also holds the VIN, part numbers
(`F113` style tags) and sometimes `ERROR` entries. Plugd reads only `DATA` elements that have a `LABEL`,
and never shows the VIN.

Because both formats give the same block ids, Plugd can also compare an `.ab` from Ford with an `.abt`
saved in FORScan (factory settings against today's).

### Sources

- FORScan developer on the ABT format and the 2.3.23 change: https://forum.forscan.org/viewtopic.php?p=36323
- Checksum example and line layout: https://forum.forscan.org/viewtopic.php?p=8817 (search result summary only)
- Open-source parser reading both formats (`.abt` lines `line[7:-2]`, `.ab` `BCE_MODULE/DATA[@LABEL]/CODE`,
  last byte checksum): https://github.com/consp/apim-asbuilt-decode (src/asbuilt.py)
- Open-source As-Built comparer with `.ab` test files and checksum tests (`726-02-01 1E1E 0000 006C`):
  https://github.com/carp3/AsBuilt-Browser (src/types.ts, src/components/__tests__)
- Not confirmed: I found no official Ford schema for `.ab`, and I have no real FORScan `.abt` file to check
  against. If a file has lines Plugd cannot read, it falls back to the line diff, so a wrong guess shows
  less detail but never wrong data.

## Design

### Parsing and comparing (`Sources/Compare.swift`, no UI)

- `AsBuilt.blocks(_ text:) -> [(id, data)]?`: XML (text starts with `<`) goes through a streaming `XMLParser`
  (no tree, so deep nesting cannot crash it). Files with `<!DOCTYPE` or `<!ENTITY`, or over 4 MB, are refused before
  parsing (falls back to lines), so entity tricks cannot hang it. The `<?xml …?>` line is dropped, since the text is
  already decoded. In `.ab`, an even number of hex digits loses its last byte (the checksum); an odd number is kept as is. Otherwise every line that is not empty and not `;` must parse as an ABT line,
  else the whole file is "not readable" (nil). A file with no blocks is also nil.
- Data is kept as uppercase hex without the checksum byte. Ids are `MMM-BB-LL` (2 digits, more if needed).
- `AsBuilt.compare(_ a:, _ b:) -> Result`:
  - same text, or the same blocks and data: `.identical`
  - both readable: `.blocks(changes, sameModules:)`. A change is an id with old and new data; one side is
    nil when the block is only in one file. `sameModules` is false when the sets of module addresses differ.
  - a block id twice in one file: compared line by line, so no copy hides a change.
  - otherwise: `.lines(...)` from Swift's `difference(from:)`: up to 250 removed and 250 added lines, and
    "N more lines not shown". VIN-like strings are replaced with `[VIN]` (the rule from `Engine.redact`), since an
    `.ab` that falls back here holds the VIN. Over 2,000 lines in a file: `.tooLong`, no diff (a diff of two all-different 5,000-line files took 11 s).
- Files are read with `Data(contentsOf:)` only (UTF-16 with or without a byte-order mark, UTF-8, else Latin-1). Nothing is written.
- The sheet compares once per pick, off the main thread, with a spinner meanwhile.

### UI (Files page)

- "Compare Backups…" button next to Add Files / Open Folder, shown when there are 2 or more backups.
- Right-click on a backup row: "Compare with…" opens the same sheet with that backup as the first one.
- The sheet: two pickers (Before, After) listing the backups (car label shown when Plugd knows it).
  The result updates when either changes.
  - Same: green "These backups are the same."
  - Different modules: orange "These backups hold different modules. They may be from different cars."
  - Changes grouped under "Module 726": block id, old value, arrow, new value, monospaced, changed bytes in orange bold.
    A missing side reads "not in this backup".
  - Line diff: a note "Plugd could not read these as As-Built data, so it shows the lines that differ."
    then `-` lines in red and `+` lines in green.

### Self-tests (fake data only)

Identical files; one changed byte (the changed block and only it); a block only in one file; old and new
ABT formats give the same blocks; an `.ab` and an `.abt` with the same blocks compare as identical;
different module sets; a file with a junk line falls back to the line diff; empty and binary text do not crash;
a repeated block id; DOCTYPE/ENTITY and 50,000 nested tags fall back in under 1 s; the line cap per side; too long;
a VIN in the line diff is hidden; odd `.ab` codes; an encoding line; full-width hex; UTF-16 without a mark.

## Verification

- `NOTARIZE=0 ./build.sh` builds.
- `./Plugd.app/Contents/MacOS/Plugd --self-test` prints `SELF-TEST OK` with the new tests.
- Open the sheet with two fake backups in a test files folder and look at each case.
