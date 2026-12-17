# The kernel's own start time of a process (proc_pidinfo, PROC_PIDTBSDINFO): whole seconds and microseconds.
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class MeasureMac {
    [DllImport("libproc", SetLastError = true)] static extern int proc_pidinfo(int pid, int flavor, ulong arg, byte[] buffer, int size);
    public static string KernelStart(int pid) {
        var b = new byte[136];
        if (proc_pidinfo(pid, 3, 0, b, 136) != 136) return null;
        return BitConverter.ToUInt64(b, 120) + "." + BitConverter.ToUInt64(b, 128).ToString("D6");
    }
}
'@
function Get-Boot { [pscustomobject]@{ boottime = [string](& sysctl -n kern.boottime); exit1 = $LASTEXITCODE; session = [string](& sysctl -n kern.bootsessionuuid); exit2 = $LASTEXITCODE } }
function Get-ProductStart([int]$Id) { $p = Get-Process -Id $Id -ErrorAction Stop; try { $p.StartTime.ToUniversalTime() } finally { $p.Dispose() } }
function Get-Spread([datetime[]]$Times) { $t = @($Times | ForEach-Object Ticks | Measure-Object -Minimum -Maximum); ($t.Maximum - $t.Minimum) / 10000.0 }
