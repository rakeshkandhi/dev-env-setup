# agy/statusline.ps1 - Antigravity CLI (agy) status line for Windows PowerShell.
# Prints the same bytes as agy/statusline.sh for the same input; change both
# together. Session time is counted from the first time a conversation id is
# seen (recorded under %TEMP%\agy-statusline\). Keep this file ASCII-only:
# PowerShell 5.1 may parse a BOM-less file in the OEM code page.
$ErrorActionPreference = 'SilentlyContinue'
$__input = [Console]::In.ReadToEnd()
try { $j = $__input | ConvertFrom-Json } catch { $j = $null }

function __get($obj, [string]$path) {
  $cur = $obj
  foreach ($p in $path.Split('.')) {
    if ($null -eq $cur) { return $null }
    $prop = $cur.PSObject.Properties[$p]
    if ($null -eq $prop) { return $null }
    $cur = $prop.Value
  }
  return $cur
}
function __str($v) { if ($null -eq $v) { return '' } return [string]$v }
function __roundAway([double]$x) { return [int64][math]::Round($x, [MidpointRounding]::AwayFromZero) }

$__stdout = [Console]::OpenStandardOutput()
function __write([string]$text) {
  $b = [System.Text.Encoding]::UTF8.GetBytes($text)
  $script:__stdout.Write($b, 0, $b.Length)
}
function __emit([string]$codes, [string]$text) {
  $out = ''
  if ($codes) { $out += "$([char]27)[${codes}m" }
  $out += $text
  if ($codes) { $out += "$([char]27)[0m" }
  __write $out
}
function __normInt($v) {
  $s = __str $v
  $i = $s.IndexOf('.'); if ($i -ge 0) { $s = $s.Substring(0, $i) }
  $n = [int64]0
  if (-not [int64]::TryParse($s, [ref]$n) -or $n -lt 0) { return [int64]0 }
  return $n
}
function __fmtTokenCompact($v) {
  $n = __normInt $v
  if ($n -lt 1000) { return [string]$n }
  if ($n -lt 1000000) {
    $whole = [int64][math]::Floor($n / 1000); $dec = [int64][math]::Floor(($n - $whole * 1000) / 100)
    if ($dec -eq 0) { return ('{0}k' -f $whole) } return ('{0}.{1}k' -f $whole, $dec)
  }
  $whole = [int64][math]::Floor($n / 1000000); $dec = [int64][math]::Floor(($n - $whole * 1000000) / 100000)
  if ($dec -eq 0) { return ('{0}M' -f $whole) } return ('{0}.{1}M' -f $whole, $dec)
}
function __bar($v, [int]$width) {
  $p = __normInt $v
  if ($p -gt 100) { $p = 100 }
  $n = [int][math]::Floor(($p * $width + 50) / 100)
  return ([string][char]0x2588 * $n) + ([string][char]0x2591 * ($width - $n))
}
function __countdown($v) {
  $d = [int64](__normInt $v)
  if ($d -le 0) { return '' }
  if ($d -lt 60) { return ('T-{0}s' -f $d) }
  if ($d -lt 3600) { return ('T-{0}m{1:D2}s' -f [int64][math]::Floor($d / 60), [int64]($d % 60)) }
  return ('T-{0}h{1:D2}m' -f [int64][math]::Floor($d / 3600), [int64][math]::Floor(($d % 3600) / 60))
}
function __durHuman([int64]$total) {
  if ($total -lt 60) { return ('{0}s' -f $total) }
  $m = [int64][math]::Floor($total / 60); $s = [int64]($total % 60)
  if ($m -lt 60) { if ($s -gt 0) { return ('{0}m {1}s' -f $m, $s) } return ('{0}m' -f $m) }
  $h = [int64][math]::Floor($m / 60); $mm = [int64]($m % 60)
  if ($mm -gt 0) { return ('{0}h {1}m' -f $h, $mm) } return ('{0}h' -f $h)
}
function __now() {
  $o = [int64]0
  if ($env:STATUSLINE_CLOCK_OVERRIDE -and [int64]::TryParse($env:STATUSLINE_CLOCK_OVERRIDE, [ref]$o)) { return $o }
  return [DateTimeOffset]::Now.ToUnixTimeSeconds()
}
function __sessionSecs([string]$id) {
  if (-not $id) { return [int64]0 }
  $dir = Join-Path $env:TEMP 'agy-statusline'
  $file = Join-Path $dir ($id -replace '[^A-Za-z0-9_-]', '_')
  $now = __now
  if (-not (Test-Path $file) -or ((Get-Item $file).Length -eq 0)) {
    New-Item -ItemType Directory -Force $dir | Out-Null
    [System.IO.File]::WriteAllText($file, [string]$now)
  }
  $start = __normInt ([System.IO.File]::ReadAllText($file))
  if ($start -eq 0 -or $start -gt $now) { return [int64]0 }
  return [int64]($now - $start)
}
function __quotaUsed($q) {
  if ($null -eq $q) { return '' }
  $rf = __get $q 'remaining_fraction'
  if ($null -eq $rf) { return '' }
  return [string](__roundAway ((1 - [double]$rf) * 100))
}

# Quota buckets, soonest reset first (same order as the bash script).
$buckets = @()
$quota = __get $j 'quota'
if ($null -ne $quota) {
  foreach ($p in $quota.PSObject.Properties) {
    if ((__get $p.Value 'disabled') -ne $true) { $buckets += $p.Value }
  }
}
$buckets = @($buckets | Sort-Object { $r = __get $_ 'reset_in_seconds'; if ($null -eq $r) { 1e15 } else { [double]$r } })
$q1 = $null; $q2 = $null
if ($buckets.Count -ge 1) { $q1 = $buckets[0] }
if ($buckets.Count -ge 2) { $q2 = $buckets[1] }

$dir = __str (__get $j 'workspace.current_dir')
if (-not $dir) { $dir = __str (__get $j 'cwd') }
$branch = ''
if ($dir -and (Get-Command git -ErrorAction SilentlyContinue)) {
  $b = & git -C "$dir" rev-parse --abbrev-ref HEAD 2>$null
  if ($b) { $branch = $b.Trim() }
}
$folder = $dir
$idx = [Math]::Max($dir.LastIndexOf('/'), $dir.LastIndexOf('\'))
if ($idx -ge 0) { $folder = $dir.Substring($idx + 1) }

$ctxRaw = __get $j 'context_window.used_percentage'
$ctx = ''
if ($null -ne $ctxRaw) { $ctx = [string](__roundAway ([double]$ctxRaw)) }
$cost = 0.0
$costRaw = __get $j 'cost.total_usd'
if ($null -ne $costRaw) { $cost = [double]$costRaw }
$conv = __str (__get $j 'conversation_id')
if (-not $conv) { $conv = __str (__get $j 'session_id') }

__emit '38;2;203;166;247' (__str (__get $j 'model.display_name'))
__emit '38;2;88;91;112' ' | '
__emit '38;2;137;180;250' $folder
__emit '38;2;88;91;112' ' | '
__emit '38;2;166;227;161' $branch
__emit '38;2;88;91;112' ' | '
__emit '38;2;205;214;244' (__str (__get $j 'model.effort'))
__emit '38;2;88;91;112' ' | '
__emit '38;2;245;194;231' (__quotaUsed $q1)
__emit '38;2;245;194;231' ' % '
__emit '38;2;245;194;231' (__countdown (__get $q1 'reset_in_seconds'))
__emit '' ' | '
__emit '' (__quotaUsed $q2)
__emit '' ' %'
__write ("$([char]27)[0m" + "`n" + "$([char]27)[0m")
__emit '38;2;116;199;236' (__bar $ctx 10)
__emit '38;2;116;199;236' $ctx
__emit '38;2;116;199;236' ' %'
__emit '38;2;88;91;112' ' | '
__emit '38;2;205;214;244' ((__fmtTokenCompact (__get $j 'context_window.total_input_tokens')) + '/' + (__fmtTokenCompact (__get $j 'context_window.context_window_size')))
__emit '38;2;88;91;112' ' | '
__emit '38;2;250;179;135' ('$' + $cost.ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture))
__emit '38;2;88;91;112' ' | '
__emit '38;2;127;132;156' (__durHuman (__sessionSecs $conv))

$__stdout.Flush()
exit 0
