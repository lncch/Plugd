# Group C: Ford code meanings and code history

Status: draft for the owner's approval. Date: 2026-12-04.

## Why

Plugd reads engine codes itself when FORScan is closed. Standard codes (P0xxx, P2xxx, U0xxx) get a
plain meaning. Ford's own codes (P1xxx) show only "Engine and transmission", so the owner has to search.
People also ask "is this the same code as last month?" and Plugd forgets every check.

## Goals

1. Common Ford P1xxx codes show a meaning, marked as a Ford meaning.
2. Each code on the Codes page says if it is new or seen before: "Seen on 3 days since 12 Nov".
3. A button forgets the history.

## Non-goals

- Mazda-only meanings. Mazda P1 codes often differ from Ford's, and fewer public lists agree. Later.
- B, C and other module codes: mode 03 asks only the engine computer, which sends P and U codes.
- Reading the VIN from the car to know the maker.

## Anti-goals (a failure even if it works)

- A wrong meaning. A missing meaning is fine; the "Look up" link stays.
- A Ford meaning shown as if it were the standard meaning.
- The VIN in the history, or history leaving the Mac.

## Design

### Ford meanings (`Sources/Codes.swift`)

- New table `DTC.fordMeanings`, same `"P1450": "text",` form as `meanings`, so `tools/strings.py` reads
  it and stops the build if one has no Arabic (as today).
- A code goes in only when at least two independent public lists give the same Ford meaning.
  Sources per batch in `tools/ford-codes-sources.md`. Wording follows the existing style: short, plain.
- `DTC.fordMeaning(code, car:)` returns the Ford meaning, or nil when the last car FORScan saw is a Mazda.
  Plugd cannot know the car from the code check alone, and nearly every Plugd user has a Ford, Lincoln or
  Mercury, which share these codes. So the meaning shows with a mark: "Ford: Unable to bleed up fuel tank vacuum".
- `DTC.meaning` stays standard codes only (its self-test still says P1000 has no standard meaning).
- The Copy text gets the same "Ford: " line.

### Code history

- Key: the car label Plugd already builds from FORScan's log (`carLabel`, "Ford Mondeo · VIN …23456":
  model and the last 5 of the masked VIN, as in the backup list). When FORScan never connected, the key is
  empty and the history still works for "this Mac's car".
- Per car, per code: first seen, last seen, count. Count goes up once per day the code shows, so pressing
  Check five times in a row is still "1 day".
- Stored as JSON in UserDefaults (`codeHistory`), like `backupCars`. Never sent anywhere.
- Updated after every check that worked (stored and pending codes). Clearing the car's codes keeps the
  history: "it came back" is the point.
- Codes page row: "New" when first seen today, else "Seen on 3 days since 12 Nov".
- Under the list: "History and Ford meanings are for Ford Focus · VIN …12345, the last car FORScan
  connected to.", because that car may not be the one plugged in now.
- "Forget Code History" button under the list, shown when there is history, with a short confirm.
- Pure function `Engine.mergeHistory(_:codes:now:)`, self-tested.

## Known limits

- AA1Car and TroubleCodes.net are US sites that list US models up to about 2009. Ford's 2007 list has
  columns for North America, Europe and Australia, but nothing checks newer Fords. Some cars may use a P1
  code in another way. The "Ford:" mark and the Look up link stay for that reason.
- History and Ford meanings follow the last car in FORScan's log, which may not be the car plugged in now.
  The Codes page says which car they are for.

## Verification

- `Plugd --self-test` -> `SELF-TEST OK` with new cases: a Ford lookup, no Ford meaning on a Mazda,
  every Ford key is P1xxx and not in the standard table, history merge (new, same day, next day, two cars).
- `NOTARIZE=0 ./build.sh` builds; `python3 tools/strings.py` finds Arabic for every meaning.
- Needs a real car to see a real Ford code on screen: not done by the builder.

## Left to the builder

Exact copy, which codes make the cut (rule above), row layout.
