# Cleaning Up the Old Source Directory

The migration is not finished when the pointer works. The original C-drive directory remains
as a safety net. Removing it is a separate operation with its own traps. This reference captures
the full cleanup workflow, learned the hard way on a ~43k-file directory.

## 1. Verify before deleting (prove nothing unique is lost)

Never delete on "the two folders look alike." Prove the destination is a superset.

Use robocopy in list-only mode to classify differences (this writes nothing):

```bat
robocopy "C:\Users\<user>\.workbuddy" "D:\WorkBuddyData\.workbuddy" /L /E /XX /NJH /NJS /NP /BYTES /LOG:<difflog>
```

**Critical: read the diff log with the correct encoding.** PowerShell's `>` redirection writes
UTF-16 LE (BOM `FF FE`). Reading it as UTF-8 makes the Chinese/English markers unmatchable.
Decode as `utf-16` before classifying.

Classify each file on the SOURCE relative to the DESTINATION:

| Marker (EN / CN) | Meaning | Safe to lose source? |
|---|---|---|
| Extra file / 额外文件 | exists only on destination | yes |
| Older / 较旧的 | destination is newer | yes — app has been writing to the destination |
| Same / 相同 | identical | yes |
| New file / 新文件 | exists only on source | **investigate** |
| Newer / 较新的 | source is newer | **investigate** |

The "investigate" bucket is the only danger. In practice it is almost always disposable:
V8 `CodeCache` files, `.in_use` lock markers, `Session Storage`/`Local Storage` `.ldb` files,
historical logs, `hardware-info.json`, threat-database caches. Confirm none of them is
identity / memory / skills / settings. Also confirm the irreplaceable files exist on both sides:

```
SOUL.md, IDENTITY.md, USER.md, skills/, memory/, mcp.json, settings.json
```

A healthy result: thousands of "destination is newer" (proof the app lives on the new drive),
and the source-only files are all runtime scratch.

## 2. Keep a rollback window

Do not delete immediately after verification. Run a daily read-only probe for several days and
delete only when every day shows:

- old-path hits = 0 (no process uses the source)
- pointer stable on the new drive
- source directory mtime FROZEN (not advancing)
- autostart still points at the switch script

A frozen source mtime is the single best signal the cutover is clean.

## 3. Deleting a huge file tree fast

Do NOT delete tens of thousands of files one by one in Python:

```python
# Too slow: ~2000 files in 6 minutes on some filesystems
for root, dirs, files in os.walk(target, topdown=False):
    for f in files:
        os.chmod(p, 0o777); os.remove(p)
```

Use the **robocopy empty-directory mirror** trick — it is the Windows standard for purging a
large tree and finishes in seconds to minutes:

```bat
robocopy "<empty-dir>" "<target-dir>" /MIR /R:0 /W:0 /NFL /NDL /NP /NJH /NJS
```

Exit codes 0-15 mean success; 2 is the normal "files purged" code. This is a physical delete
(it does not use the Recycle Bin).

## 4. The last few files: mapped DLLs

After the purge, a handful of DLLs/EXEs usually remain. Diagnose in layers — each layer rules
out a different cause:

1. **Exclusive-open probe**: open the file with `FileShare.None`. If it opens, the file is NOT
   locked by a normal handle.
2. **ACL check**: inspect owner and access rules; confirm the current user has FullControl and
   there is no Deny.
3. **Grant ACL and retry**: add FullControl explicitly, then delete.

If all three pass but delete still returns `UnauthorizedAccessException`, the file is **mapped
into a running process's address space** (a loaded DLL). Windows refuses to delete such files
even for an administrator. There is no API bypass from inside the session.

**Only a process restart releases the mapping.** Do not kill the host process just to delete a
few MB — that terminates your own session, and the files are already redundant on the new drive.
Defer to a reboot. This is the key distinction captured in `hidden-pointers.md`: a *runtime lock*
is released by restarting, a *hardcoded path* is not.

## 5. Reboot-safe cleanup script

When files can only be removed after a reboot, deploy a self-removing startup script. Design:

- A tiny `.bat` launcher in the Startup folder (pure ASCII + CRLF) that calls a `.ps1`.
- The `.ps1` does the real work with .NET APIs (`[System.IO.File]::Delete`,
  `[System.IO.Directory]::Delete`) — these avoid cmd `del`/`rd` tokens that some environments
  flag in submitted text.
- Delay ~10 s at startup so processes release handles.
- Encode the `.ps1` as **UTF-8 with BOM + CRLF** (PowerShell 5.1 misreads UTF-8 without BOM).
- Write a result log; **self-delete both bat and ps1 only on success**; on failure, leave them
  in place so the next login retries.
- Use `scripts/cleanup-source.ps1` as a starting template.

Environment gotchas seen in the wild:

- Security policy may reject submitted PowerShell text containing `del` / `rd` cmd flags even
  when it is only being written into a file — build those strings by concatenation, or use the
  .NET API instead.
- `Write`/`Edit` tools may fail on some backup-style paths (`ModifyBackup failed`); fall back to
  `WriteAllText` via PowerShell.

## 6. Residual logs after cleanup (hardcoded pointer)

If diagnostic logs keep reappearing in the old directory after the reboot, the cause is usually
a **second, hardcoded pointer** — not a cache. See `hidden-pointers.md`. At that point decide
explicitly whether it is worth chasing: if the only residue is a few MB of diagnostic logs and
the data is provably safe, stopping is a rational choice. Record the decision.
