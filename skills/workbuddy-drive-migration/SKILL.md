---
name: workbuddy-drive-migration
description: Relocate WorkBuddy user-data directory (identity, memory, skills, plugins, caches) from C drive to another drive without losing data or fighting file locks. Use when a user asks to move WorkBuddy off C drive, free C drive space by relocating WorkBuddy, copy WorkBuddy data to D drive, or asks why a directory-junction approach fails. Applies to Electron WorkBuddy installs whose data directory is controlled by WORKBUDDY_CONFIG_DIR.
agent_created: true
---

# WorkBuddy Drive Migration

## Overview

WorkBuddy program binaries and user data live in different places. The executable usually
resides on the install drive (e.g. D:\HRSoftstore\Install\WorkBuddy\), while user data —
identity, memory, skills, plugins, runtime caches — defaults to C:\Users\<user>\.workbuddy.

Relocating that data directory is NOT a folder-move problem. It is a pointer-redirection
problem: make the app read its data from a new location on next launch. This skill captures the
battle-tested workflow, including the approaches that fail and why.

## Core Principle

> Do not move the folder the running app is using. Change the road sign, and let the app walk
> to the new house itself on next startup.

The app resolves its data directory like this (extracted from app.asar):

```js
function resolveWorkbuddyConfigDir() {
  return readWorkbuddyConfigDirEnvValue()?.normalized   // 1. env var wins
      || join(homedir(), dataFolderName());              // 2. else C:\Users\<user>\.workbuddy
}
```

WORKBUDDY_CONFIG_DIR is the master switch. All subdirectories derive from it:

| Subdir | Resolved path |
|---|---|
| skills | $WORKBUDDY_CONFIG_DIR\skills |
| logs | $WORKBUDDY_CONFIG_DIR\logs |
| user data | $WORKBUDDY_CONFIG_DIR\app |
| sessions | $WORKBUDDY_CONFIG_DIR\app\session |

Setting one variable moves the entire tree.

## Workflow Decision Tree

- **User wants to free C drive space** → Scan read-only first; WorkBuddy data may be only a fraction.
  See references/scanning.md.
- **User wants WorkBuddy data on another drive** → Follow the full workflow below.
- **User insists on a directory junction (mklink /J)** → Explain the paradox in
  references/why-junction-fails.md before proceeding; offer the env-var method instead.
- **Migration already done, user wants verification** → Jump to Step 5.
- **Source already deleted but logs keep reappearing on old drive** → A hardcoded auxiliary
  pointer, not a failed migration. See references/hidden-pointers.md before touching anything.
- **User wants to delete the old source copy** → Step 6, then references/cleanup-source.md.

## The Migration Workflow

### Step 1 — Read-only reconnaissance (no changes)

Confirm three things before any write:

1. Where the data dir actually is: echo the WORKBUDDY_CONFIG_DIR variable in the live process context.
2. What occupies it: count files and bytes per top-level subdirectory. Typically ~1.5 GB across
   ~43k files, bulk in binaries/plugins/logs/app — all regenerable. Identity, memory, skills are
   only a few MB.
3. How the app finds it: check the process environment and app.asar (see references/finding-the-pointer.md).

Never skip this step. A wrong target path corrupts everything downstream.

### Step 2 — Full backup to the destination

Copy the entire data directory with robocopy, then verify by comparing relative path sets —
not just file counts (the source is live and keeps changing):

```bat
robocopy "C:\Users\<user>\.workbuddy" "D:\WorkBuddyData\.workbuddy" /E /COPY:DAT /DCOPY:DAT /R:0 /W:0 /NFL /NDL /NP /LOG:<logfile>
```

robocopy exit codes 0-15 mean success (8-15 = some copied, some locked/skipped); only >=16 is
fatal. A naive "if %RC% GEQ 8" check aborts a healthy sync — that exact bug wasted a session.
See references/robocopy-gotchas.md.

Expect a few missing files: browser caches, Cookies, Code Cache locked by the running app. They
are disposable and regenerate on next launch. Record them but do not panic.

### Step 3 — Build the one-click switch script

Generate a script that: closes all WorkBuddy processes → waits for lock release → final
incremental sync → permanently writes the pointer via setx → optionally restarts.

Use scripts/switch-to-d.bat as a template. Critical rules:

- Run the script from Explorer by double-click, NEVER from inside the agent session — its first
  step kills WorkBuddy, i.e. its own host.
- Write the pointer with "setx WORKBUDDY_CONFIG_DIR D://..." (persistent in HKCU\Environment),
  not plain set (session-only). A session-only pointer silently reverts to C drive on the next
  launch by any other route.
- Keep the bat file pure ASCII + CRLF line endings. UTF-8 non-ASCII text containing brackets
  makes cmd.exe misparse byte sequences as parentheses, producing "xxx is not recognized" errors.
  See references/bat-encoding-trap.md.
- Include a rollback command in the script's printed help.

### Step 4 — Redirect launch entry points (requires user consent)

Changing autostart and shortcuts is a system-settings change — ask the user first. Point both
the registry Run key and the Start Menu shortcut at the switch script. Back up the originals
before editing (WorkBuddy.lnk.bak, and record the original registry value).

If COM is blocked by the environment security policy, call CoCreateInstance + IShellLinkW via
Python ctypes — this works where COM object instantiation from a shell fails.

### Step 5 — Verify in the live process (the only trustworthy evidence)

Settings and file copies can lie; a running process command line cannot. Inspect each WorkBuddy
process CommandLine and count how many contain the old vs new data-dir path. Success requires
old-path hits = 0 AND new-path hits > 0. A mixed result means some background service still uses
the old path — treat it as incomplete. Use scripts/verify-location.ps1 for a ready-to-run verifier.
Secondary signals: destination directory mtime advances with use while source copy stops changing;
a setting changed after restart persists on the new drive.

### Step 6 — Clean up the source copy (only after confirmation)

Keep the original source directory for several days as a rollback safety net. Delete it only
after the user confirms stable operation on the new drive. This is a multi-step operation with
its own traps — see references/cleanup-source.md for the full procedure. In brief:

1. **Verify first**: a robocopy `/L` dry-run must prove the destination is newer/more complete
   and that source-only files are all disposable runtime scratch. Never delete on "they look alike."
2. **Observe**: a frozen source-directory mtime across several days is the cleanest signal.
3. **Purge fast**: a Python per-file loop is far too slow for ~43k files. Use the robocopy
   empty-directory `/MIR` mirror trick instead.
4. **Expect a few mapped DLLs**: if delete returns `UnauthorizedAccessException` even with
   FullControl and the file opens exclusively, it is mapped into a running process — only a
   reboot releases it. Do not kill the host (your own session) for a few MB.
5. **Prefer the Recycle Bin**; if the environment blocks recycle-bin APIs, say so and ask before
   permanent deletion. For reboot-only leftovers, deploy a self-removing startup cleanup script
   (scripts/cleanup-source.ps1).

## What a Reboot Does and Does Not Fix

After cleanup, leftover symptoms must be classified before deciding to reboot:

| Symptom | Root cause | Reboot fixes it? |
|---|---|---|
| A few DLLs/EXEs won't delete | runtime file mapping | **Yes** — process exit releases the handle |
| A session-only `set` pointer reverted | pointer lived only in memory | No — use `setx` instead |
| Diagnostic logs still write to old drive | hardcoded path from `homedir()` | **No** — recomputed every launch |

The principle: **a reboot resets runtime state but faithfully re-executes code.** If the wrong
path is baked into code (e.g. `WORKBUDDY_ACTIVATION_MARKER_DIR` computed as
`homedir() + \.workbuddy\logs`), restarting reproduces it. See references/hidden-pointers.md.

## Non-Negotiable Constraints

- NEVER run the switch script from inside the agent session. The agent lives in the processes
  that script terminates — the "can't lift the chair you're sitting on" paradox. Verification
  can be done in-session; switching cannot.
- NEVER delete the source original until the user explicitly confirms the new drive works.
- Before deleting, prove the destination is a superset with a robocopy `/L` dry-run; source-only
  files must all be confirmed disposable.
- NEVER kill the host process just to delete a few mapped DLLs — that ends your own session.
  Defer to a reboot or a startup cleanup script.
- Ask before any system-settings change (autostart, shortcuts, persistent environment vars,
  rebooting the machine).
- Ask before uploading or publishing anything — this is a standing user rule.
- Record the decision if you choose to stop chasing a low-impact hardcoded log path.

## Resources

### scripts/
- switch-to-d.bat — ready-to-customize one-click migration script (pure ASCII/CRLF).
- verify-location.ps1 — read-only verifier inspecting live process command lines.
- cleanup-source.ps1 — reboot-safe self-removing cleanup script for leftover mapped files.

### references/
- finding-the-pointer.md — extracting config-dir resolution logic from app.asar.
- why-junction-fails.md — the lock paradox and why mklink /J cannot solve it from inside a session.
- bat-encoding-trap.md — UTF-8 + brackets cmd.exe parsing trap and its fix.
- robocopy-gotchas.md — exit codes, live-source drift, locked-file handling.
- scanning.md — read-only space reconnaissance and backup-sizing procedure.
- cleanup-source.md — verifying before delete, fast purge, mapped-DLL diagnosis, reboot-safe cleanup.
- hidden-pointers.md — persistent vs hardcoded pointers, and the reboot decision framework.
