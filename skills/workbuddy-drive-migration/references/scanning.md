# Read-Only Space Reconnaissance

Before any migration or cleanup, produce a space picture. Never delete or move based on guesses.

## Top-level occupancy

```text
Get-ChildItem -LiteralPath C:/ -Directory -Force -ErrorAction SilentlyContinue |
  ForEach-Object {
    $files = @(Get-ChildItem -LiteralPath $_.FullName -File -Recurse -Force -ErrorAction SilentlyContinue)
    [PSCustomObject]@{ Name=$_.Name; Files=$files.Count;
      SizeGB=[math]::Round(($files|Measure-Object Length -Sum).Sum/1GB,2) }
  } | Sort-Object SizeGB -Descending | Format-Table -AutoSize
```

## Identify recycled vs irreplaceable split

For the WorkBuddy data dir, binaries/runtime/plugins/logs dominate volume while
identity/memory/skills are tiny. State this explicitly: "the bulk is regenerable; the real me
is a few MB." This reframes risk and guides what truly needs careful backup.

## Never-touch list

- WinSxS (~10 GB): system component store. Do NOT delete manually; use DISM only.
- Currently written logs and crash dumps: decide separately with the user.
- Anything the user has not explicitly approved.

## Cleanup discipline (when approved)

1. Scan -> report -> get explicit per-item approval.
2. Back up to another drive BEFORE deleting; verify byte counts.
3. Prefer Recycle Bin; if APIs are blocked, say so and ask before permanent deletion.
4. Re-measure free space afterward - realized gain is usually less than the nominal number
   because the running system writes new data concurrently.
