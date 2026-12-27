# Summarizes a recording made with sense-record.ps1: stick range, rest position and button presses.
# Usage: powershell -ExecutionPolicy Bypass -File sense-analyze.ps1 ..\data\after-bt-moving.csv
param([Parameter(Mandatory = $true)][string]$Path)

$rows = foreach ($line in [IO.File]::ReadAllLines((Resolve-Path $Path))) {
  $p = $line.Split(','); $b = $p[1].Split('-')
  # Bluetooth reports (0x31) carry one extra byte before the stick data.
  $o = if ($b[0] -eq '31') { 2 } else { 1 }
  $v = foreach ($i in 0, 1, 2, 7, 8, 9) { [Convert]::ToInt32($b[$o + $i], 16) }
  [pscustomobject]@{ id = $b[0]; t = [int]$p[0]; x = $v[0]; y = $v[1]; trigger = $v[2]; b1 = $v[3]; b2 = $v[4]; touch = $v[5] }
}
if (-not $rows) { throw "no reports in $Path" }
$rows = @($rows)

"{0} reports, id 0x{1}" -f $rows.Count, $rows[0].id
foreach ($axis in 'x', 'y', 'trigger') {
  $m = $rows.$axis | Measure-Object -Minimum -Maximum
  '{0,-8} {1,3} - {2,3}' -f $axis, $m.Minimum, $m.Maximum
}

''
'Presses / touches'
$signals = @(
  @('Cross', 'b1', 0x02), @('Circle', 'b1', 0x04), @('R1', 'b1', 0x20), @('R2', 'b1', 0x80),
  @('Options', 'b2', 0x02), @('R3', 'b2', 0x08), @('PS', 'b2', 0x10), @('Trigger touch', 'b2', 0x80),
  @('Face touch 0x01', 'touch', 0x01), @('Face touch 0x02', 'touch', 0x02),
  @('Stick touch', 'touch', 0x04), @('Grip touch', 'touch', 0x08)
)
foreach ($s in $signals) {
  $count = 0; $was = $false
  foreach ($r in $rows) { $on = [bool]($r.($s[1]) -band $s[2]); if ($on -and -not $was) { $count++ }; $was = $on }
  '{0,-16} {1}' -f $s[0], $count
}

''
'Positions held for ~120 ms or longer (reports)'
$min = if ($rows[0].id -eq '31') { 16 } else { 30 }
$held = @{}; $start = $rows[0]; $run = 0
foreach ($r in $rows + $null) {
  if ($r -and [math]::Abs($r.x - $start.x) -le 1 -and [math]::Abs($r.y - $start.y) -le 1) { $run++; continue }
  if ($run -ge $min) { $held["X=$($start.x) Y=$($start.y)"] += $run }
  $start = $r; $run = 1
}
$held.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 10 | ForEach-Object { '{0,-14} {1}' -f $_.Key, $_.Value }
