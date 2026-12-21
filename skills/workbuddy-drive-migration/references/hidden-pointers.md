# Hidden Pointers — Why a Reboot Fixes Some Things and Not Others

`WORKBUDDY_CONFIG_DIR` is the master pointer that the migration changes. But it is not the only
path-bearing value in a running WorkBuddy. After a successful migration you may find a few files
still being written to the old drive. This reference explains how to reason about that.

## Two kinds of path-bearing state

| Kind | Where it lives | Created by | Survives reboot? |
|---|---|---|---|
| **Persistent pointer** | `HKCU\Environment` (via `setx`) | the user / the switch script | Yes |
| **Process-level variable** | the running process environment | the app at startup, computed from code | No — recomputed each launch |

The master `WORKBUDDY_CONFIG_DIR` is persistent: once set with `setx`, every launch reads it from
the registry.

But some auxiliary pointers are **computed by the app at startup** and never persisted. Example
observed in the wild:

```
WORKBUDDY_ACTIVATION_MARKER_DIR = C:\Users\<user>\.workbuddy\logs
```

This is derived from `homedir() + '\.workbuddy\logs'` — a hardcoded fallback that does **not**
consult `WORKBUDDY_CONFIG_DIR`. So even with the master pointer correctly on the new drive, the
activation/telemetry component keeps writing diagnostic logs to the old C-drive location.

## How to find hidden pointers

Enumerate every environment value (process-level and persisted) that contains the old path:

```powershell
# Current process values pointing at the old dir
Get-ChildItem Env: | Where-Object { $_.Value -like '*\.workbuddy*' } | ForEach-Object {
  "$($_.Name) = $($_.Value)"
}

# Persisted user values pointing at the old dir
(Get-ItemProperty 'HKCU:\Environment').PSObject.Properties |
  Where-Object { $_.Value -like '*\.workbuddy*' } |
  ForEach-Object { "$($_.Name) = $($_.Value)" }
```

Then split the result into two groups:

- Anything in `HKCU\Environment` is a **real persistent leak** — fix it (point it at the new
  drive, or remove it).
- Anything only in the process environment is **app-computed** — a reboot will regenerate it
  with the same hardcoded value. Rebooting will not help.

If the persisted group is clean (only `WORKBUDDY_CONFIG_DIR` → new drive) but files still appear
on the old drive, the data is safe: it is a hardcoded auxiliary path, not a misconfiguration.

## The reboot decision framework

Before restarting a machine to fix a leftover, classify the problem:

| Symptom | Root cause | Does reboot fix it? |
|---|---|---|
| A few DLLs/EXEs won't delete | runtime file mapping (loaded into a process) | **Yes** — process exit releases the handle |
| A session-only `set` pointer reverted | pointer lived only in memory | No — but `setx` fixes it (no reboot needed) |
| Diagnostic logs keep writing to old drive | hardcoded path computed from `homedir()` | **No** — recomputed identically on every launch |
| A background service still uses old path | cached path in a long-lived process | Maybe — only if that process re-initializes on reboot |

The principle: **a reboot resets runtime state, but it faithfully re-executes code.** If the
wrong path is baked into code (or a persisted variable), restarting reproduces the problem.

## When to stop

A hardcoded auxiliary pointer that only writes a few MB of diagnostic logs is low-impact. The
data directory is correct, irreplaceable files are on the new drive, and the persisted
environment is clean. Options, in increasing effort:

1. **Accept it** — record the decision and stop. Rational when the residue is tiny and the data
   is provably safe.
2. **Suppress it** — if the app exposes an override variable for that pointer, `setx` it to the
   new drive (verify from app.asar first; see `finding-the-pointer.md`).
3. **Patch launch** — wrap the launcher so it injects the corrected variable; heavier and may
   break on app updates.

For most migrations, option 1 is the right call. Do not let a few MB of logs justify risky
surgery on a working setup.
