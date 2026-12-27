# Records raw PS VR2 Sense HID reports to CSV (read-only, shared open).
# First 3 s (hands off) go to <Out>.rest.csv, then <Seconds> s of movement go to <Out>.
# Usage: powershell -ExecutionPolicy Bypass -File sense-record.ps1 -Out my-test.csv [-Side R|L] [-Seconds 40]
param([string]$Out = 'right.csv', [string]$Side = 'R', [int]$Seconds = 40)
Add-Type -TypeDefinition @"
using System; using System.IO; using System.Text; using System.Diagnostics;
using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class SenseRec {
  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern SafeFileHandle CreateFileW(string n, uint a, uint s, IntPtr sa, uint d, uint f, IntPtr t);
  public static int Run(string path, int ms, string outFile) {
    int n = 0; var sb = new StringBuilder();
    using (var h = CreateFileW(path, 0x80000000, 3, IntPtr.Zero, 3, 0x40000000, IntPtr.Zero)) {
      if (h.IsInvalid) throw new Exception("open failed: " + Marshal.GetLastWin32Error());
      using (var fs = new FileStream(h, FileAccess.Read, 78, true)) {
        var sw = Stopwatch.StartNew();
        while (sw.ElapsedMilliseconds < ms) {
          var b = new byte[78]; var t = fs.ReadAsync(b, 0, 78);
          int left = (int)(ms - sw.ElapsedMilliseconds);
          if (left <= 0 || !t.Wait(left)) break;
          sb.Append(sw.ElapsedMilliseconds).Append(',').Append(BitConverter.ToString(b)).Append('\n'); n++;
        }
      }
    }
    File.WriteAllText(outFile, sb.ToString()); return n;
  }
}
"@
$usbPid = if ($Side -eq 'L') { '0E45' } else { '0E46' }
# USB: report 0x01 (stick X at byte 1). Bluetooth: report 0x31 (stick X at byte 2).
$all = Get-PnpDevice -PresentOnly -Class HIDClass | Where-Object { $_.InstanceId -match "^HID\\.*054C[_&]PID[_&]$usbPid" }
$dev = $all | Sort-Object { $_.InstanceId -notmatch '^HID\\VID_' } | Select-Object -First 1
if (-not $dev) { throw "controller $Side not connected" }
"device: $($dev.InstanceId)"
$path = '\\?\' + ($dev.InstanceId -replace '\\', '#') + '#{4d1e55b2-f16f-11cf-88cb-001111000030}'
$full = Join-Path (Get-Location).Path $Out
[console]::Beep(880, 400)
$n1 = [SenseRec]::Run($path, 3000, "$full.rest.csv")
[console]::Beep(1100, 400)
$n = [SenseRec]::Run($path, $Seconds * 1000, $full)
[console]::Beep(660, 200); [console]::Beep(660, 200)
"rest: $n1 reports, moving: $n reports -> $full"
