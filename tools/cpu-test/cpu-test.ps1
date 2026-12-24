# compares the baseline and the AVX2 modules of one darktable package
param([int]$Rounds = 3, [string]$Image = "")

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$cli = Join-Path $root "bin\darktable-cli.exe"
$work = Join-Path $root "test-data\cpu-test"
if($Image -eq "") { $Image = Join-Path $PSScriptRoot "mire1.cr2" }
New-Item -ItemType Directory -Force $work | Out-Null

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class ImageDiff
{
  static byte[] Load(string path, out int w, out int h)
  {
    using(Bitmap b = new Bitmap(path))
    {
      w = b.Width; h = b.Height;
      BitmapData d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
      byte[] a = new byte[d.Stride * h];
      Marshal.Copy(d.Scan0, a, 0, a.Length);
      b.UnlockBits(d);
      return a;
    }
  }
  // largest difference, and percentage of values that differ by more than one level
  public static double[] Compare(string p1, string p2)
  {
    int w1, h1, w2, h2;
    byte[] a = Load(p1, out w1, out h1), b = Load(p2, out w2, out h2);
    if(w1 != w2 || h1 != h2) return new double[] { 255, 100 };
    int max = 0; long over = 0;
    for(int i = 0; i < a.Length; i++)
    {
      int d = Math.Abs(a[i] - b[i]);
      if(d > max) max = d;
      if(d > 1) over++;
    }
    return new double[] { max, 100.0 * over / a.Length };
  }
}
"@

function Export-Once($edit, $level, $out)
{
  $env:DARKTABLE_CPU_LEVEL = $level
  Remove-Item -Force -ErrorAction SilentlyContinue $out
  $log = Join-Path $work "log.txt"
  $arguments = '"{0}" "{1}" "{2}" --core --disable-opencl --library :memory: --configdir "{3}\config" --cachedir "{3}\cache" -d perf -d control' -f $Image, $edit, $out, $work
  $p = Start-Process -FilePath $cli -ArgumentList $arguments -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  $null = $p.Handle
  $p.WaitForExit()
  $text = (Get-Content -Raw $log) + (Get-Content -Raw "$log.err")
  $r = @{ Time = $null; Avx2 = ($text -match "x86-64-v3"); Exit = $p.ExitCode }
  if((Test-Path $out) -and $text -match "pixel pipeline processing took ([\d.,]+) secs")
  {
    $r.Time = [double]::Parse($Matches[1].Replace(",", "."), [Globalization.CultureInfo]::InvariantCulture)
  }
  return $r
}

function Median($list)
{
  $s = @($list | Sort-Object)
  if($s.Count -eq 0) { return $null }
  return $s[[int][math]::Floor(($s.Count - 1) / 2)]
}

function Show($x) { return $x.ToString("0.00", [Globalization.CultureInfo]::InvariantCulture) }

$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$os = Get-CimInstance Win32_OperatingSystem
$report = @(
  "darktable CPU test, " + (Split-Path -Leaf $Image)
  "CPU:     {0}, {1} cores, {2} threads" -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors
  "Memory:  {0} GB" -f [math]::Round($os.TotalVisibleMemorySize / 1MB)
  "Windows: {0} ({1})" -f $os.Caption, $os.Version
  ""
  "{0,-26}{1,10}{2,10}{3,9}   {4}" -f "edit", "today", "AVX2", "gain", "image"
)
$report | ForEach-Object { Write-Host $_ }

$problem = $false
$edits = Get-ChildItem (Join-Path $PSScriptRoot "edits\*.xmp") | Sort-Object Name
foreach($e in $edits)
{
  $times = @{ baseline = @(); avx2 = @() }
  $note = ""
  # round 0 warms up and is not counted
  for($i = 0; $i -le $Rounds; $i++)
  {
    foreach($level in "baseline", "avx2")
    {
      $r = Export-Once $e.FullName $level (Join-Path $work "$level.png")
      if($null -eq $r.Time) { $note = "FAILED with the $level modules, exit code $($r.Exit)"; break }
      if($level -eq "avx2" -and -not $r.Avx2) { $note = "this CPU has no AVX2" }
      if($i -gt 0) { $times[$level] += $r.Time }
    }
    if($note -like "FAILED*") { $problem = $true; break }
  }
  if($note -like "FAILED*")
  {
    $line = "{0,-26}{1}" -f $e.BaseName, $note
  }
  else
  {
    $a = Median $times.baseline; $b = Median $times.avx2
    if($note -eq "")
    {
      $d = [ImageDiff]::Compare((Join-Path $work "baseline.png"), (Join-Path $work "avx2.png"))
      $ok = $d[1] -lt 0.1
      if($ok) { $note = "same" } else { $note = "DIFFERENT"; $problem = $true }
      $note += " (largest difference {0} of 255)" -f $d[0]
    }
    $line = "{0,-26}{1,8} s{2,8} s{3,8}%   {4}" -f $e.BaseName, (Show $a), (Show $b), [math]::Round(100 * ($b - $a) / $a), $note
  }
  $report += $line
  Write-Host $line
}
$end = if($problem) { "Result: there was a problem, please report it." } else { "Result: no problem found." }
$report += "", $end
Write-Host ""
Write-Host $end
$file = Join-Path $root "cpu-test-result.txt"
$report | Set-Content -Encoding UTF8 $file
Write-Host "Saved as $file"
if($problem) { exit 1 }
