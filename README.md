# WorkBuddy Drive Migration Skill

A battle-tested WorkBuddy skill for relocating WorkBuddy's user-data directory (identity,
memory, skills, plugins, caches) from the C drive to another drive — without losing data and
without fighting the "directory is locked by the running app" deadlock.

> Verified on a real Windows machine, 2026-12-21. The migration succeeded: all WorkBuddy
> processes now read their data from the new drive, and the original C-drive copy was kept
> intact as a rollback safety net.

## The core idea

WorkBuddy's executable and its data live in different places. The executable is on the install
drive; the data defaults to `C:/Users/<user>/.workbuddy`. The app finds that data through a
**pointer** — the `WORKBUDDY_CONFIG_DIR` environment variable:

```js
function resolveWorkbuddyConfigDir() {
  return readEnvValue()?.normalized      // env var wins
      || join(homedir(), '.workbuddy');   // otherwise C drive
}
```

So the job is **not** to move a folder. It is to **change the road sign** and let the app walk
to the new house on next launch. No rename, no junction, no lock conflict.

## What is in this skill

```
workbuddy-drive-migration/
├── SKILL.md                          # workflow + decision tree + hard rules
├── scripts/
│   ├── switch-to-d.bat               # one-click switch (pure ASCII + CRLF)
│   ├── verify-location.ps1           # read-only verifier using process command lines
│   └── cleanup-source.ps1            # reboot-safe self-removing cleanup script
└── references/
    ├── finding-the-pointer.md        # extract the resolution logic from app.asar
    ├── why-junction-fails.md         # the lock paradox and why mklink /J cannot fix it
    ├── bat-encoding-trap.md          # UTF-8 + brackets cmd.exe parsing trap
    ├── robocopy-gotchas.md           # exit codes, live-source drift, locked files
    ├── scanning.md                   # read-only space reconnaissance
    ├── cleanup-source.md             # verify-before-delete, fast purge, mapped-DLL handling
    └── hidden-pointers.md            # persistent vs hardcoded pointers, reboot decision framework
```

## Quick start

1. Copy the `workbuddy-drive-migration/` folder into your WorkBuddy skills directory
   (`~/.workbuddy/skills/` for user scope, or `<project>/.workbuddy/skills/` for project scope).
2. Ask WorkBuddy to "move my WorkBuddy data from C drive to D drive" — the skill triggers
   automatically.
3. Follow the guided workflow: read-only scan → full backup → switch script → redirect launch
   entry points → verify → (much later) clean up the source copy.

## The six steps (summary)

| Step | Action | Safe while app running? |
|---|---|---|
| 1 | Read-only reconnaissance | Yes |
| 2 | Full backup via robocopy to destination | Yes (skip locked temp files) |
| 3 | Build one-click switch script | Yes (just writing a file) |
| 4 | Redirect autostart + Start Menu shortcut | Requires consent |
| 5 | Verify via live process command lines | Yes |
| 6 | Verify-then-delete the source copy | Only after user confirms stable operation |

## Hard-won lessons captured here

- **You cannot move the folder the running app is using**, and an agent living inside the app
  cannot run the switch script itself — step 1 kills the app, i.e. its own host. The switch
  must be double-clicked from Explorer by the user.
- **robocopy exit codes 0-15 are success**; only >=16 is fatal. A `>= 8` check aborts a healthy
  sync.
- **A session-only `set` pointer silently reverts.** Use `setx` to persist it in
  `HKCU\Environment`.
- **Batch files must be pure ASCII + CRLF.** Non-ASCII text with brackets makes cmd.exe parse
  byte sequences as parentheses and emit `xxx is not recognized` errors.
- **Verification must inspect the live process command line** — settings and file copies can
  lie; a running process's path cannot.
- **Deleting the source is its own project** — verify with a robocopy `/L` dry-run first, purge a
  huge tree with the robocopy empty-`/MIR` trick (not a Python per-file loop), and expect a few
  mapped DLLs that only a reboot can release.
- **A reboot resets runtime state but re-executes code** — it frees mapped DLLs, but a hardcoded
  pointer like `WORKBUDDY_ACTIVATION_MARKER_DIR` (computed from `homedir()`) keeps writing to the
  old drive no matter how many times you restart.

## Paths shown in this skill are placeholders

`<user>`, `D:/WorkBuddyData/.workbuddy`, and version numbers are illustrative. Always confirm
the actual pointer and install paths on the target machine before running anything.

## License

MIT — use and adapt freely.
