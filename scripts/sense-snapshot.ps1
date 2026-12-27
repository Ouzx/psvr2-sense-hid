# Prints min/max/last bytes and stick distribution of both PS VR2 Sense controllers over Bluetooth (read-only, shared open).
# Usage: powershell -ExecutionPolicy Bypass -File sense-snapshot.ps1 [-Seconds 2] [-Bytes 16]
param([int]$Seconds = 2, [int]$Bytes = 16)
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Linq; using System.Text; using System.Collections.Generic;
using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class RawHid {
  [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid g);
  [DllImport("setupapi.dll", SetLastError = true)] static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr e, IntPtr h, int flags);
  [StructLayout(LayoutKind.Sequential)] struct SP_DEVICE_INTERFACE_DATA { public int cbSize; public Guid g; public int flags; public IntPtr r; }
  [DllImport("setupapi.dll", SetLastError = true)] static extern bool SetupDiEnumDeviceInterfaces(IntPtr set, IntPtr di, ref Guid g, int idx, ref SP_DEVICE_INTERFACE_DATA d);
  [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool SetupDiGetDeviceInterfaceDetailW(IntPtr set, ref SP_DEVICE_INTERFACE_DATA d, IntPtr detail, int size, out int req, IntPtr di);
  [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern SafeFileHandle CreateFileW(string n, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr t);
  [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr p);
  [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr p);
  [StructLayout(LayoutKind.Sequential)] struct HIDP_CAPS { public ushort Usage, UsagePage, InputLen, OutputLen, FeatureLen; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 27)] public ushort[] Rest; }
  [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr p, out HIDP_CAPS caps);

  public static List<string> Paths(string pidHex) {
    var res = new List<string>(); Guid g; HidD_GetHidGuid(out g);
    IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12);
    var d = new SP_DEVICE_INTERFACE_DATA(); d.cbSize = Marshal.SizeOf(d);
    for (int i = 0; SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, i, ref d); i++) {
      int req; SetupDiGetDeviceInterfaceDetailW(set, ref d, IntPtr.Zero, 0, out req, IntPtr.Zero);
      IntPtr buf = Marshal.AllocHGlobal(req);
      Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
      if (SetupDiGetDeviceInterfaceDetailW(set, ref d, buf, req, out req, IntPtr.Zero)) {
        string p = Marshal.PtrToStringUni(IntPtr.Add(buf, 4));
        if (p.ToLower().Contains("054c") && p.ToLower().Contains("pid&" + pidHex.ToLower())) res.Add(p);
      }
      Marshal.FreeHGlobal(buf);
    }
    SetupDiDestroyDeviceInfoList(set); return res;
  }

  public static string Capture(string path, int ms, int nBytes) {
    var sb = new StringBuilder();
    using (var h = CreateFileW(path, 0x80000000, 3, IntPtr.Zero, 3, 0x40000000, IntPtr.Zero)) {
      if (h.IsInvalid) return "  open failed (error " + Marshal.GetLastWin32Error() + ")";
      IntPtr pp; HIDP_CAPS caps = new HIDP_CAPS();
      if (HidD_GetPreparsedData(h, out pp)) { HidP_GetCaps(pp, out caps); HidD_FreePreparsedData(pp); }
      sb.AppendFormat("  usagePage=0x{0:X4} usage=0x{1:X4} inputLen={2}\n", caps.UsagePage, caps.Usage, caps.InputLen);
      if (caps.InputLen == 0) return sb.ToString();
      var reports = new List<byte[]>();
      using (var fs = new FileStream(h, FileAccess.Read, caps.InputLen, true)) {
        var deadline = DateTime.UtcNow.AddMilliseconds(ms);
        while (DateTime.UtcNow < deadline) {
          var b = new byte[caps.InputLen];
          var t = fs.ReadAsync(b, 0, b.Length);
          int left = (int)(deadline - DateTime.UtcNow).TotalMilliseconds;
          if (left <= 0 || !t.Wait(left)) break;
          reports.Add(b);
        }
      }
      sb.AppendFormat("  {1} reports in {0} ms\n", ms, reports.Count);
      foreach (var grp in reports.GroupBy(r => r[0])) {
        var list = grp.ToList(); int n = Math.Min(nBytes, list[0].Length);
        sb.AppendFormat("  report ID 0x{0:X2}: {1} reports\n", grp.Key, list.Count);
        sb.Append("    byte :"); for (int i = 0; i < n; i++) sb.AppendFormat(" {0,3}", i); sb.Append("\n");
        sb.Append("    last :"); for (int i = 0; i < n; i++) sb.AppendFormat(" {0,3:X2}", list[list.Count - 1][i]); sb.Append("\n");
        sb.Append("    min  :"); for (int i = 0; i < n; i++) sb.AppendFormat(" {0,3:X2}", list.Min(r => r[i])); sb.Append("\n");
        sb.Append("    max  :"); for (int i = 0; i < n; i++) sb.AppendFormat(" {0,3:X2}", list.Max(r => r[i])); sb.Append("\n");
        // Stick X (byte 2) and Y (byte 3) distribution in buckets of 16 (percent)
        foreach (var ax in new[] { new { i = 2, name = "X" }, new { i = 3, name = "Y" } }) {
          var buckets = new int[16]; foreach (var r in list) buckets[r[ax.i] / 16]++;
          sb.AppendFormat("    {0} distribution:", ax.name);
          for (int k = 0; k < 16; k++) if (buckets[k] > 0) sb.AppendFormat(" {0:X2}-{1:X2}=%{2:0}", k * 16, k * 16 + 15, 100.0 * buckets[k] / list.Count);
          sb.Append("\n");
        }
      }
    }
    return sb.ToString();
  }
}
'@
foreach ($c in @(@{ n = 'RIGHT'; pid = '0e46' }, @{ n = 'LEFT'; pid = '0e45' })) {
  $paths = [RawHid]::Paths($c.pid)
  "===== $($c.n) controller ($($paths.Count) HID interfaces) ====="
  foreach ($p in $paths) { "-- " + ($p -replace '^.*?#', '' -replace '#\{.*$', ''); [RawHid]::Capture($p, $Seconds * 1000, $Bytes) }
}
