# macSpace owner guide

This guide is for the person who installs and tries macSpace on a real Mac. The team has no Mac, so every check
that needs real windows lives here. Each task that touches the live system adds a checklist. Checklist T13 (capture)
is below. Checklists T14 (restore) and T15 (end to end) come with those tasks.

## Install

You need macOS 14 or newer and Xcode 15 or newer (the Command Line Tools alone may lack the test framework).

```sh
git clone https://github.com/jwiens-agent/macSpace.git
cd macSpace
git fetch origin
git checkout feat/t13-live-capture      # until this branch is merged; after the merge, stay on main
make install                            # builds a release binary and copies it to ~/.local/bin/macspace
```

If `~/.local/bin` is not on your `PATH`, add it and open a new Terminal window:

```sh
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
```

Check: `macspace --version` prints `0.1.0`.

## Permissions

- **Accessibility** is required. macspace reads window titles, positions and sizes through it. The permission belongs
  to the **terminal app you run macspace from** (Terminal, iTerm, and so on), not to macspace. Grant it in
  System Settings → Privacy & Security → Accessibility → switch on your terminal app. Quit the terminal app
  (Cmd-Q) and open it again afterwards; the permission is only read when the app starts.
- **Screen Recording is not required.** Titles come from Accessibility, and the stacking order uses only window
  positions. Do not grant Screen Recording for macspace.
- **Automation (System Events)** is only needed for exported scripts (T12) and a later feature. `macspace doctor`
  reports it; it never shows a permission prompt.

macspace never opens a permission prompt on its own. `doctor`, `save` and `restore` only check and report.

## Where layouts live

`~/Library/Application Support/macSpace/layouts/<name>.json`. One readable JSON file per layout.
Setting `MACSPACE_LAYOUTS_DIR=/some/folder` uses another folder (useful for testing).

## What you see when the Mac reports something odd

`save` never writes a layout that macspace itself would refuse to read back, and it never makes data up.
If the live snapshot is not a valid layout, `save` prints one line and exits with code 1. Nothing is written.

```
cannot save: the captured window state is not a valid layout: layout is invalid: <layout name>: <what is wrong>
```

Examples of what can be wrong: no display was reported (`displays is empty`), no display or more than one
display is marked main, or a regular app has neither a bundle id nor a bundle path. In that case, tell the team
what the message says. Regular apps are never silently left out to make a snapshot pass.

Two things are skipped, by design, and are not errors: windows that are not standard windows (palettes, sheets,
menu-bar extras) and a window whose position or size macOS will not report.

---

## Checklist T13 (capture)

Needs: a Mac with **2 monitors** connected (the built-in screen counts as one), and an Accessibility-capable
terminal app (these steps say "Terminal"). Do the steps in order. Record Pass or Fail and any notes in the table at
the end. If a step fails, write down what you saw, and carry on with the next one where you can.

Commands are typed in Terminal exactly as shown. `echo "exit=$?"` prints the exit code of the command before it.

### A. Build and install

1. In the macSpace folder run `make install`, then `macspace --version`.
   Expect: it ends without errors and prints `0.1.0`.

### B. doctor without the permission

2. Make sure Terminal is **not** allowed: System Settings → Privacy & Security → Accessibility. If Terminal is in the
   list and switched on, switch it off. Quit Terminal (Cmd-Q) and open it again.
3. Run `macspace doctor; echo "exit=$?"`.
   Expect: no permission dialog pops up. Output says `Accessibility: NOT granted`, tells you to open
   System Settings → Privacy & Security → Accessibility, then `Screen Recording: not required` and an
   `Automation (System Events): ...` line. The last line is `exit=2`.
4. Run `macspace save t13-nope; echo "exit=$?"`.
   Expect: a message that Accessibility permission is missing, and `exit=2`. No file is created
   (`ls ~/Library/Application\ Support/macSpace/layouts/` does not list `t13-nope.json`).

### C. doctor with the permission

5. Switch Terminal **on** in Accessibility. Quit Terminal (Cmd-Q) and open it again.
6. Run `macspace doctor; echo "exit=$?"`.
   Expect: `Accessibility: granted`, `Screen Recording: not required`, an Automation line (any of granted, denied,
   not determined, unknown is fine), and `exit=0`. No permission dialog.
7. Open System Settings → Privacy & Security → Screen & System Audio Recording. Terminal must **not** be switched
   on there for the rest of this checklist. If it is, switch it off and restart Terminal.

### D. Set up something to capture

8. Arrange windows so the capture has something to find. Both monitors connected and extended (not mirrored).
   - At least **3 different apps** with a window each, for example Safari, Notes, TextEdit (and Terminal itself).
   - At least one window of one app on each monitor.
   - In TextEdit open two documents and name them `Alpha` and `Beta` (File → Save) so you know their titles.
     Put `Alpha` on monitor 2.
   - Minimize one window (Cmd-M), for example `Beta`.
   - Hide one app with Cmd-H (for example Notes).
   - Optional: put one app's window in full screen (green button). It lives on its own Space; macOS may not list it
     unless that Space is active. Switch back to the desktop Space before saving. Note what you see in step 17.
   - Overlap two windows on purpose, then click the window you want stacked just below Terminal.
9. Click the Terminal window so it is the frontmost window, and run the next steps from it.

### E. save

10. Run `time macspace save t13-test; echo "exit=$?"`.
    Expect: `Saved layout 't13-test': A apps, W windows, 2 displays → /Users/<you>/Library/Application Support/macSpace/layouts/t13-test.json`,
    A at least 3, W at least 3, `exit=0`. Write down the `real` time. A normal run takes about a second or two.
11. Run `ls -l ~/Library/Application\ Support/macSpace/layouts/t13-test.json`.
    Expect: the file exists and is not empty.

### F. show

12. Run `macspace show t13-test`. Check each of these against what you see on your screens:
    - **Displays (2)** lists both monitors with their real names (compare with System Settings → Displays). The
      main display (the one with the menu bar) is marked `(main)` and its frame starts at `0,0`.
    - The second display's frame starts where your arrangement puts it (for a monitor to the right of a 1512 wide
      main display: x is `1512`; a monitor above or below has a negative or large y). Sizes look like the monitor's
      resolution in points.
    - `visible frame` is a little smaller than `frame` (menu bar at the top of the main display, and the Dock if it
      is on that screen).
    - **Each window is on the right display**: `Alpha` says `on <name of monitor 2>`, windows you left on the main
      screen say `on <main name>`.
    - **Titles are correct** (for example `"Alpha"`, `"Beta"`, your Terminal title), with Screen Recording switched
      off for Terminal. A missing title shows as `""`.
    - `Beta` has `[minimized]`. The hidden app (Notes) has `[hidden]` after its name. A full-screen window, if it
      was listed, has `[full screen]`.
    - **Stacking**: the numbers before the titles run from `0`. The Terminal window you typed in is `0`. The window
      you clicked just before it has the next-lowest number among windows that were on screen.
    - Apps with no windows (if any) say `(no windows)`.
13. Run `macspace show t13-test | grep -c '^    [0-9]'`.
    Expect: the number of window lines; it equals W from step 10.

### G. Existing name, list

14. Run `macspace save t13-test; echo "exit=$?"`.
    Expect: an error saying the layout exists and to use `--force`, and `exit=1`. Check the file's time did not
    change (`ls -l` as in step 11 shows the same time as before).
15. Run `macspace list`.
    Expect: a table with a header `NAME CAPTURED APPS WINDOWS` and a row for `t13-test` with today's date and the
    A and W values from step 10.

### H. restore --dry-run

16. Run `macspace restore t13-test --dry-run; echo "exit=$?"`.
    Expect: `exit=0` and a plan with the sections `Displays:`, `Apps:` and `Actions:`. Each saved display maps to the
    same display (`same display`); each app says `running`; windows say `matched by title` or `matched by order`;
    the action list is numbered. Nothing on screen moves, no app is launched or hidden.
17. Look at your windows. Expect: they are exactly where they were. (Restoring for real is T14.)

### I. Wall-clock check with an unresponsive app

Each Accessibility request to an app or one of its windows waits at most 1 second. That is a per-request limit, not
a deadline for the whole `save`, so an unresponsive app can still cost that for several requests. This step shows how
much. A fully frozen app times out on its first request, its window list, so steps 18-20 save it with no windows;
they do not test a window that freezes later.

18. Open TextEdit. In Terminal run `pgrep -x TextEdit` and note the number (the pid).
19. Freeze it: `kill -STOP <pid>`. (TextEdit now ignores clicks.)
20. Run `time macspace save t13-frozen; echo "exit=$?"`.
    Expect: it finishes, `exit=0`. Write down the `real` time. A few seconds is fine; more than about 10 seconds is a
    problem, report it. Frozen TextEdit is saved with no windows.
21. Unfreeze it: `kill -CONT <pid>`. Then clean up with step 23.

### J. Clean up

22. Switch Terminal back on or off in Accessibility as you prefer.
23. Run `macspace delete t13-test` and `macspace delete t13-frozen`. Expect: each prints a deleted message.
    `macspace list` no longer shows them.

### Record your results

| Step | Pass / Fail | Notes (what you saw) |
|---|---|---|
| 1 build and install | | |
| 2-4 doctor without permission (exit 2) | | |
| 5-7 doctor with permission (exit 0, Screen Recording not required) | | |
| 10-11 save, file at documented path | | |
| 12 show: displays, names, frames | | |
| 12 show: window on the right display | | |
| 12 show: titles without Screen Recording | | |
| 12 show: minimized, hidden, full screen flags | | |
| 12 show: stacking, frontmost window is 0 | | |
| 14 save again without --force (exit 1) | | |
| 15 list shows the layout | | |
| 16-17 restore --dry-run plan, nothing moved | | |
| 20 save with a frozen app: time (seconds) | | |

Record the results as a comment on the pull request before it is merged.
