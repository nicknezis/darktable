param([string]$name)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
}
"@
$tmp = "$env:GITHUB_WORKSPACE\tmp-$name"
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:TMP = $tmp; $env:TEMP = $tmp
$env:PATH = "$env:UCRT_BIN;$env:PATH"
$cli = "$env:GITHUB_WORKSPACE\install\bin\darktable-cli.exe"
$png = "$env:GITHUB_WORKSPACE\src\data\pixmaps\256x256\darktable.png"
$a = "`"$png`" `"$tmp\out.png`" --core --disable-opencl --configdir `"$tmp\cfg`" --cachedir `"$tmp\cache`" --library :memory:"
$env:DT_TEST_CRASH = $null
$p = Start-Process $cli $a -PassThru -NoNewWindow -Wait -RedirectStandardError "$tmp\ok.err" -RedirectStandardOutput "$tmp\ok.out"
"control run: exit $($p.ExitCode), output exists: $(Test-Path "$tmp\out.png")"
$env:DT_TEST_CRASH = "1"
$p = Start-Process $cli $a -PassThru -NoNewWindow -RedirectStandardError "$tmp\crash.err" -RedirectStandardOutput "$tmp\crash.out"
$null = $p.Handle
$box = $false
for($i = 0; $i -lt 240 -and -not $p.HasExited; $i++) {
  $h = [W]::FindWindow("#32770", "Error!")
  if($h -ne [IntPtr]::Zero) {
    # WM_CLOSE: the only button of an MB_OK box has the id IDCANCEL, not IDOK
    $box = $true; "$i s: closing the message box"; [void][W]::PostMessage($h, 0x10, [IntPtr]0, [IntPtr]0)
  }
  Start-Sleep 1
}
if(-not $p.HasExited) { "still running after 240 s, stopping it"; $p.Kill() }
"$name crash run: exit $($p.ExitCode), message box: $box"
"--- stderr"; Get-Content "$tmp\crash.err" -Tail 20
"--- backtrace files"
Get-ChildItem "$tmp\darktable_bt_*" | ForEach-Object { "$($_.Name) $($_.Length) bytes"; Get-Content $_ -TotalCount 120 }
exit 0
