# cleanup-source.ps1
# Reboot-safe cleanup of leftover files in the old source directory.
# Place a tiny .bat launcher in the Startup folder that calls this script.
# On success the script deletes the launcher and itself; on failure it stays for the next login.
# Encoding: UTF-8 with BOM + CRLF (PowerShell 5.1 needs the BOM).
# All paths below are placeholders - customize before use.

$ErrorActionPreference = 'SilentlyContinue'

# ---- customize these ----
$target = 'C:\Users\<user>\.workbuddy'
$log    = 'D:\WorkBuddyData\cleanup-source.log'
$launcher = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\cleanup-source.bat'

# Wait for running processes to release file handles after login.
Start-Sleep -Seconds 10

function W($m) {
  [System.IO.File]::AppendAllText($log, ($m + [Environment]::NewLine), [System.Text.Encoding]::UTF8)
}

W ((Get-Date).ToString('s') + ' cleanup start')

if (Test-Path -LiteralPath $target) {
  # Explicit leftover files (mapped DLLs that survived the main purge).
  $files = @(
    'remote\msvcp140.dll',
    'remote\vcruntime140.dll',
    'remote\vcruntime140_1.dll',
    'remote\Some Service.exe'
  )
  foreach ($f in $files) {
    $p = Join-Path $target $f
    if (Test-Path -LiteralPath $p) {
      try { [System.IO.File]::Delete($p) } catch {}
    }
  }
  # Remove the empty directory tree, deepest first.
  Get-ChildItem -LiteralPath $target -Recurse -Directory -Force -ErrorAction SilentlyContinue |
    Sort-Object { $_.FullName.Length } -Descending |
    ForEach-Object { try { [System.IO.Directory]::Delete($_.FullName) } catch {} }
  try { [System.IO.Directory]::Delete($target) } catch {}
}

if (Test-Path -LiteralPath $target) {
  W ((Get-Date).ToString('s') + ' RESULT: still exists, retry next login')
} else {
  W ((Get-Date).ToString('s') + ' RESULT: GONE - self-removing')
  try { [System.IO.File]::Delete($PSCommandPath) } catch {}
  try { [System.IO.File]::Delete($launcher) } catch {}
}
