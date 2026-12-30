# What's new in Plugd

Plugd shows the newest section in its update window and in "What's New" after an update.
Keep each line plain text, one change per "- " line.

## 0.5.1
- Try FORScan without Rosetta, on Apple Silicon Macs with macOS 27 or later. It is a separate copy, so your current FORScan and its license stay as they are. Turn it on in Settings
- New in 0.5 if you come from an older version: a whole new design, live readings you pick yourself, your car's history, your own list of changed settings, and 13 languages

## 0.5.0
- A whole new design, with a sidebar that shrinks to icons and shows if your Mac, adapter and car are connected
- Live readings: pick any standard reading your car has, and drag it where you want it
- History: codes, clears, low battery, backups and recorded drives with their graphs, by date
- My changes: your own list of FORScan settings with the computer each one is in (BdyCM, IPMA and others) and the old and new values in words or hex, filled in by comparing two backups
- After FORScan closes, Plugd can remind you to save a backup and shows what is different
- Add a car by hand and switch between cars. Each car keeps its own codes and history
- 13 languages, and miles and Fahrenheit
- Engine codes and live readings work without setting up FORScan
- When FORScan closes right after it opens, Plugd tries again and offers to install it again
- A damaged reply from the adapter is asked again and never shown as "No codes"
- Problem reports: a failed send keeps your text and offers to try again
- Fixed Bluetooth adapters like the OBDLink MX+ answering in Plugd but not in FORScan: both now use the same connection

## 0.4.4
- Adapters set to 500000 or 2000000 now work. FORScan can't use those speeds on a Mac by itself, so Plugd passes everything between them
- Bluetooth adapters are woken up before FORScan opens, so FORScan finds them on its first try
- Set Up explains how to allow Plugd in an antivirus app, with a Copy Folder Path button
- Set Up tries forscan.org again when the connection fails, and says what to do if your network blocks it
- The Mac's own BLTH port is no longer offered as an adapter
- Problem reports show the time of each step

## 0.4.3
- Bluetooth adapters get up to 15 seconds to wake up and answer. When one stays silent, Home says what to try
- When a USB adapter doesn't answer, Home says so and tells you what to check
- Set Up says when an antivirus app blocked a download, and what to do about it
- Privacy: problem reports could still contain the name on your FORScan license. It is now removed
- Settings > Language shows which language Automatic picks

## 0.4.2
- The connect steps on Home and in the guide now say what to do when FORScan asks about demo mode: click Yes
- Settings are in groups: Adapter, General, Reminders and updates, Storage
- The ? menu is shorter. The other links moved to the bottom of Settings
- Support Plugd is now at the bottom of the sidebar
- What's New shows pictures again

## 0.4.1
- Set Up no longer stops when a download is cut off. It tries again and continues where it stopped
- Home shows how to connect to your car, step by step, until FORScan connects for the first time
- Set Up, Home and the guide now use simpler words and say what to do next. The Arabic text is clearer too
- How to use now explains how to read and clear engine codes, and how to change a setting
- Plugd finds any USB adapter that shows up as a serial port, whatever its name. If it misses yours, pick it from a list on Home
- Bluetooth adapters get more time to answer, and a second try
- Plugd says an adapter is in use only when it really is
- Privacy: problem reports could still contain FORScan's hardware id and your computer name. Both are now removed, also from the copy saved on your Desktop
- FORScan's demo car no longer counts as your car
- When a FORScan update fails, Plugd tells you why

## 0.4.0
- Compare two As-Built backups and see which settings changed: Files & backups > Compare Backups
- Engine codes: 98 Ford-only codes (P1xxx) now say what they mean, marked "Ford:". They are hidden for a Mazda
- Engine codes remember when each code first showed up on your car, and on how many days. Forget Code History clears it
- Plugd warns you when the car battery is low, in the menu bar and on Home
- Before FORScan opens, Plugd reminds you to save an As-Built backup until you have one. You can turn it off in Settings
- Remove never deletes your files and backups folder
- Clicking Open FORScan twice no longer starts FORScan twice
- Problem reports now keep the end of FORScan's log. Before, most of it could be cut off
- Clicking Send on a report no longer freezes the window

## 0.3.9
- Report a problem from Plugd in one click: Help > Report a Problem. No email or account needed. Plugd removes your VIN, license key and hardware id before sending
- When Set Up fails or Plugd shows an error, a "Report This Problem" button fills in the report for you
- After FORScan first connects to your car, Plugd asks once if it worked. Your answer shows other owners which cars work. You can turn it off in Settings
- Support Plugd and Follow @1lnch on X, in the Help menu
- A failed Set Up step now stays red instead of going back to grey
- Update FORScan and Remove now wait until FORScan is closed
- A cut-short Wine unpack no longer leaves a broken setup
- Adapter alerts like BUFFER FULL are now caught, and Plugd says when the adapter cut a reply short
- Dashboard recordings saved in the same minute no longer overwrite each other. Quitting Plugd while recording saves the recording
- Reports no longer open a public GitHub page. If sending fails, Plugd saves the report and opens an email draft

## 0.3.8
- Set Up works again. The Wine download moved, so 0.3.7 stopped with "error 404". Plugd now also finds the file if it moves again
- Pick Plugd's language in Settings: English or Arabic, whatever the Mac uses. Code meanings are in Arabic too
- Plugd's code is now under the GPL-3.0 license. Versions up to 0.3.7 stay MIT
- Engine codes now shows the car's self-checks: how many have finished since the last clear, and which are still waiting
- New Copy button on Engine codes: the codes, their meanings and the saved readings as text, ready to send to a mechanic
- If your adapter is plugged in but macOS has no driver for its chip, Plugd now says so and links to the driver, instead of "No adapter plugged in"
- Plugd's own pages (Dashboard, Engine codes, battery reading) now also try adapters that talk at 9600 and 230400 baud
- The window no longer stutters every 2 seconds while Plugd checks for the adapter and for FORScan
- Arabic: Plugd now speaks Arabic when your Mac does. The log and the copied codes text stay in English
- Wi-Fi adapters: pick "Wi-Fi adapter" in Settings > Adapter. New and not tested with a real adapter yet, so tell me how it goes
- Engine codes now say what a code means, for the common standard codes
- Clear the engine's codes from Plugd, after a warning about what that does
- Each Dashboard reading has a small line showing how it changed over the last minutes
- Open FORScan is faster: Plugd gets Wine ready in the background while its window is open
- Homebrew: brew tap lncch/plugd https://github.com/lncch/Plugd, then brew trust lncch/plugd (newer Homebrew asks once), then brew install --cask plugd

## 0.3.7
- Your Mac no longer goes to sleep while FORScan is open, so a long write doesn't get cut off. Closing a MacBook's lid still sleeps it
- Plugd warns you when the car battery is under 12.4 V, so you put a charger on before changing settings
- Fixed "Adapter changed" showing when no adapter was plugged in
- Record the Dashboard to a CSV file you can open in Numbers or Excel
- Engine codes now show what the engine was doing when a code was set (freeze frame)
- Backups you save in FORScan show which car they came from
- Settings > Remove Wine and FORScan frees about 1 GB before you delete Plugd

## 0.3.6
- Plugd now runs on macOS 12 Monterey, so older Macs like a 2015 MacBook Air work too. On macOS 12 there's no menu bar icon or Open at login

## 0.3.5
- Bluetooth adapters: pair one in System Settings and Plugd finds it. This is new and not tested with a real adapter yet, so tell me how it goes
- If Plugd doesn't find your adapter, pick it in Settings > Adapter
- Plugd now updates itself. When a new version is out, click Update and it installs and reopens

## 0.3.4
- Notarized by Apple, so it opens like any other app. No more Open Anyway

## 0.3.3
- Fixed setup freezing on Intel Macs

## 0.3.2
- One download for Apple Silicon and Intel
- New gradient icon

## 0.3.1
- Live Dashboard: RPM, speed, temperatures and more while FORScan is closed
- Menu bar icon, and a Settings page with Open at login

## 0.3.0
- Welcome pages and a sidebar with Home, Engine codes, Files & backups and How to use
