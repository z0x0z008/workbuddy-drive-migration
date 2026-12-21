param(
  [string]$OldDir = 'C:\Users\<user>\.workbuddy',
  [string]$NewDir = 'D:\WorkBuddyData\.workbuddy'
)

# Read-only verifier: decides which data dir the running app actually uses.
# Evidence = process CommandLine (cannot lie), plus directory mtimes as secondary signal.

function Line { Write-Host ('=' * 66) -ForegroundColor DarkGray }
function Head($t) { Write-Host ''; Line; Write-Host "  $t" -ForegroundColor Cyan; Line }

Head 'WorkBuddy Data Directory Verification'
Write-Host '  Evidence: .workbuddy path inside each running process CommandLine.'
Write-Host '  This is the real path used at startup - more reliable than settings or file sizes.'

Write-Host ''
Write-Host '[1/3] Scanning WorkBuddy processes...' -ForegroundColor White
$procs = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
           Where-Object { $_.Name -match 'workbuddy' })

if ($procs.Count -eq 0) {
    Write-Host '  [WARN] No WorkBuddy process found. Start the app, then re-run.' -ForegroundColor Yellow
} else {
    $oldHits = @($procs | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($OldDir) })
    $newHits = @($procs | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($NewDir) })
    Write-Host "  Total processes: $($procs.Count)"
    Write-Host "  CommandLine -> OLD dir: $($oldHits.Count)" -ForegroundColor $(if ($oldHits.Count) {'Red'} else {'DarkGray'})
    Write-Host "  CommandLine -> NEW dir: $($newHits.Count)" -ForegroundColor $(if ($newHits.Count) {'Green'} else {'DarkGray'})

    Write-Host ''
    Write-Host '  Evidence (paths extracted from CommandLine):'
    $shown = 0
    foreach ($p in $procs) {
        if ($shown -ge 8) { break }
        if ($p.CommandLine -match '\.workbuddy') {
            $m = [regex]::Match($p.CommandLine, '[A-Za-z]:\\[^\s"]*\.workbuddy')
            if ($m.Success) {
                $isNew = $m.Value.StartsWith($NewDir.Substring(0,2))
                Write-Host "    [$(if($isNew){'NEW'}else{'OLD'})] PID=$($p.ProcessId) $($p.Name)" -ForegroundColor $(if($isNew){'Green'}else{'Red'})
                Write-Host "           $($m.Value)" -ForegroundColor DarkGray
                $shown++
            }
        }
    }
}

Write-Host ''
Write-Host '[2/3] Directory last-write times...' -ForegroundColor White
function DirStamp($p) {
    if (-not (Test-Path -LiteralPath $p)) { return 'NOT FOUND' }
    return (Get-Item -LiteralPath $p -Force).LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
}
Write-Host "  OLD $OldDir : $(DirStamp $OldDir)"
Write-Host "  NEW $NewDir : $(DirStamp $NewDir)"

Write-Host ''
Write-Host '[3/3] Interactive check (optional): change a setting in the app, then press Enter here.' -ForegroundColor White
try { $null = Read-Host '  Press Enter to continue (or just press Enter to skip)' } catch { Write-Host '  (non-interactive, skipped)' -ForegroundColor DarkGray }

Write-Host ''
Line
Write-Host '  VERDICT' -ForegroundColor Cyan
Line
if ($procs.Count -eq 0) {
    Write-Host '  [UNKNOWN] App not running. Start it first.' -ForegroundColor Yellow
} elseif ($newHits.Count -gt 0 -and $oldHits.Count -eq 0) {
    Write-Host '  [SUCCESS] All processes use the NEW data directory.' -ForegroundColor Green
} elseif ($oldHits.Count -gt 0 -and $newHits.Count -eq 0) {
    Write-Host '  [NOT APPLIED] Still using the OLD directory. Check the launch entry point.' -ForegroundColor Red
} else {
    Write-Host '  [MIXED] Some processes on old, some on new. Fully quit and relaunch once.' -ForegroundColor Yellow
}
Write-Host ''
