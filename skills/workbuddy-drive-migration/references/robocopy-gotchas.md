# robocopy Gotchas for Live-Source Migration

## Exit codes

robocopy returns a bitmask, not a simple 0/1:

| Code | Meaning |
|---|---|
| 0 | No files copied, no errors |
| 1 | Files copied successfully |
| 2 | Extra files/dirs deleted |
| 3 | 1 + 2 |
| 4-7 | Mismatch/error combinations |
| 8-15 | Some files could not be copied (usually locked) |
| >=16 | Fatal error - no copy performed |

Correct check: treat 0-15 as success, abort only on >=16. In batch:

```bat
robocopy ... /NFL /NDL /NP /NJH /NJS >nul
set "RC=%ERRORLEVEL%"
if %RC% GEQ 16 (
  echo Fatal sync failure
  exit /b 1
)
```

## Live-source drift

The source directory keeps changing while being copied (logs, caches, session data):

- Destination file count can EXCEED source - stale files remain because plain /E never deletes.
- A missing-files list shrinks across repeated incremental runs; normal convergence.
- Compare by relative path sets, not raw counts, to judge completeness.

## Locked files

Browser caches, Cookies, Code Cache are held open by the running app. Use /R:0 /W:0 to avoid
long retries. These are disposable and regenerate. Do not treat them as data loss.

## Verification technique

Build a set of destination relative paths, then check each source relative path against it:

```text
$dset = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($f in $df) { [void]$dset.Add($f.FullName.Substring($dst.Length)) }
$missing = @($sf | Where-Object { -not $dset.Contains($_.FullName.Substring($src.Length)) })
```

Group $missing by top-level directory to see whether leftovers are only temp/runtime data.
