<#
  fox-patch.ps1 -- foxhound / GTA VI live memory patches (RAM only, nothing on disk).

  Usage:
    fox-patch.ps1                      apply the default set (cap 150 ms + rate 12 fps)
    fox-patch.ps1 -CapMs 200           maximum simulation step in ms (default 150)
    fox-patch.ps1 -Rate 0              do not pin the frame rate
    fox-patch.ps1 -Rate 30             pin the title's frame rate (fps)
    fox-patch.ps1 -Status              read the state back, change nothing
    fox-patch.ps1 -Restore             put everything back to the stock values
    fox-patch.ps1 -WaitSec 900         wait up to N s for the title to be mapped

  Why each patch exists
  --------------------
  1) SIMULATION CAP  (image offset +0x6159EC0, float seconds)
     The title clamps the simulation step to at most 1/15 s.  Below 15 rendered
     fps that makes the world run slower than real time (slow motion).  The
     stock value is 0.06666667; we raise it so the world can advance by the
     whole frame delta.

  2) FRAME RATE PIN  (code sites +0x1e0fc62, +0x224359a, +0x2241fdb)
     The title reads its own "frame rate" setting (30 on Series X) in three
     places.  The layer does exactly this patch when VICTORY_FRAME_INTERVAL_MS
     is set; we do it live instead, with no restart.
         +0x1e0fc62  8B 87 10 02 00 00  ->  B8 <rate> 90     (mov eax, rate)
         +0x224359a  8B 86 10 02 00 00  ->  B8 <rate> 90
         +0x2241fdb  83 B8 10 02 00 00  ->  B8 <rate> EB 0D  (mov eax, rate; jmp)
     Effect: the title's frame time becomes 1/rate (83333 us at 12 fps), so its
     own limiter holds a steady pace and every frame advances the same amount.
     The stock value is 30.

  Verified against the running game: with the cap raised, the simulation step
  (timer at +0xA943788, +0x0C) equals the wall-clock delta between frames
  exactly, i.e. the world advances in real time.
#>
param(
  [double]$CapMs = 150,
  [int]$Rate = 0,
  [switch]$Restore,
  [switch]$RestoreRate,
  [switch]$Status,
  [int]$WaitSec = 0
)

$ErrorActionPreference = 'Stop'
$ImageSize   = [uint32]0xB06D000
$ProcessName = 'victory'
$CAP_OFF     = 0x6159EC0
$FRAME_US    = 0x98f84ac
$RATE_SITES  = @(0x1e0fc62, 0x224359a)
$RATE_SITE3  = 0x2241fdb
$STOCK_CAP   = [single]0.0666666701

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class FoxMem {
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    public struct MODULEENTRY32 {
        public uint dwSize, th32ModuleID, th32ProcessID, GlblcntUsage, ProccntUsage;
        public IntPtr modBaseAddr;
        public uint modBaseSize;
        public IntPtr hModule;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=256)] public string szModule;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=260)] public string szExePath;
    }
    [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern bool Module32FirstW(IntPtr snap, ref MODULEENTRY32 e);
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern bool Module32NextW(IntPtr snap, ref MODULEENTRY32 e);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool ReadProcessMemory(IntPtr h, IntPtr addr, byte[] buf, int size, out IntPtr read);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool WriteProcessMemory(IntPtr h, IntPtr addr, byte[] buf, int size, out IntPtr written);
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool VirtualProtectEx(IntPtr h, IntPtr addr, UIntPtr size, uint newProt, out uint oldProt);
    [DllImport("kernel32.dll", SetLastError=true)] public static extern uint Err();

    public static IntPtr ModuleBase(uint pid, string name, uint imageSize) {
        IntPtr snap = CreateToolhelp32Snapshot(0x18, pid);
        if (snap == new IntPtr(-1)) return IntPtr.Zero;
        MODULEENTRY32 e = new MODULEENTRY32();
        e.dwSize = (uint)Marshal.SizeOf(typeof(MODULEENTRY32));
        IntPtr found = IntPtr.Zero;
        if (Module32FirstW(snap, ref e)) {
            do {
                if (string.Equals(e.szModule, name, StringComparison.OrdinalIgnoreCase)) { found = e.modBaseAddr; break; }
                if (imageSize != 0 && e.modBaseSize == imageSize && e.szModule.StartsWith("victory-image")) { found = e.modBaseAddr; break; }
            } while (Module32NextW(snap, ref e));
        }
        CloseHandle(snap);
        return found;
    }

    public static byte[] Read(IntPtr h, long addr, int len) {
        byte[] b = new byte[len]; IntPtr got;
        if (!ReadProcessMemory(h, new IntPtr(addr), b, len, out got) || got.ToInt64() != len)
            throw new Exception("ReadProcessMemory failed err=" + Err());
        return b;
    }

    public static bool Write(IntPtr h, long addr, byte[] data, out string why) {
        uint old;
        if (!VirtualProtectEx(h, new IntPtr(addr), new UIntPtr((uint)data.Length), 0x40, out old)) {
            why = "VirtualProtectEx err=" + Err(); return false;
        }
        IntPtr written;
        bool ok = WriteProcessMemory(h, new IntPtr(addr), data, data.Length, out written);
        if (!ok) why = "WriteProcessMemory err=" + Err();
        else if (written.ToInt64() != data.Length) why = "short write " + written.ToInt64();
        else why = "";
        uint ignore;
        VirtualProtectEx(h, new IntPtr(addr), new UIntPtr((uint)data.Length), old, out ignore);
        return ok && written.ToInt64() == data.Length;
    }
}
'@

# ---- locate the title image -------------------------------------------------
# The layer (foxhound's victory.exe, Skunk's skunk.exe, ...) maps the title's
# image as a module named "victory-image-<hash>.dll" whose size is the title's
# SizeOfImage.  So we look for that module in every process instead of trusting
# the host executable's name.
$target = $null
$deadline = (Get-Date).AddSeconds($WaitSec)
do {
    $target = $null
    foreach ($p in Get-Process -ErrorAction SilentlyContinue) {
        if ($p.ProcessName -eq 'foxhound' -or $p.ProcessName -eq 'Foxhound') { continue }
        try {
            $b = [FoxMem]::ModuleBase([uint32]$p.Id, 'game_scarlett_master.exe', $ImageSize)
        } catch { continue }
        if ($b -ne [IntPtr]::Zero) {
            $target = [pscustomobject]@{ Pid = $p.Id; Base = $b.ToInt64(); Host = $p.ProcessName }
            break
        }
    }
    if (-not $target -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 3 }
} while (-not $target -and (Get-Date) -lt $deadline)

if (-not $target) {
    Write-Host "title not mapped (is the game running?).  Use -WaitSec 900 to wait for it." -ForegroundColor Yellow
    exit 1
}

$h = [FoxMem]::OpenProcess(0x0438, $false, [uint32]$target.Pid)   # VM_OPERATION|VM_READ|VM_WRITE|QUERY_INFO
if ($h -eq [IntPtr]::Zero) { Write-Host "OpenProcess failed" -ForegroundColor Red; exit 1 }
$base = $target.Base

function ReadAt([long]$off, [int]$len) { [FoxMem]::Read($h, $base + $off, $len) }
function F32([long]$off) { [BitConverter]::ToSingle((ReadAt $off 4), 0) }
function U32([long]$off) { [BitConverter]::ToUInt32((ReadAt $off 4), 0) }

function WriteAt([long]$off, [byte[]]$bytes) {
    $why = ""
    if ([FoxMem]::Write($h, $base + $off, $bytes, [ref]$why)) { return $true }
    Write-Host ("  0x{0:X}: FAILED ({1})" -f $off, $why) -ForegroundColor Red
    return $false
}

function Hex([long]$off, [int]$n) {
    (ReadAt $off $n | ForEach-Object { $_.ToString('X2') }) -join ' '
}

Write-Host ("title base 0x{0:X}   PID {1}  (host: {2})" -f $base, $target.Pid, $target.Host) -ForegroundColor Cyan
Write-Host ""

# ---- state ------------------------------------------------------------------
$capNow = F32 $CAP_OFF
$frameUs = U32 $FRAME_US
$site1 = Hex 0x1e0fc62 6
$site2 = Hex 0x224359a 6
$site3 = Hex 0x2241fdb 7
$rateNow = if ($site1.StartsWith('B8')) { [BitConverter]::ToUInt32([byte[]]($site1 -split ' ' | ForEach-Object { [Convert]::ToByte($_,16) }), 1) } else { $null }

Write-Host "STATE"
Write-Host ("  sim-step cap       +0x6159EC0 = {0} s   ({1} ms)" -f $capNow, [math]::Round($capNow * 1000, 2))
Write-Host ("  title frame time   +0x98f84ac = {0} us  ({1} fps)" -f $frameUs, [math]::Round(1000000.0 / [Math]::Max(1, $frameUs), 2))
Write-Host ("  rate read site 1   +0x1e0fc62 = {0}" -f $site1)
Write-Host ("  rate read site 2   +0x224359a = {0}" -f $site2)
Write-Host ("  rate read site 3   +0x2241fdb = {0}" -f $site3)
if ($null -ne $rateNow) { Write-Host ("  -> the title currently believes it runs at {0} fps" -f $rateNow) }
else { Write-Host "  -> the title reads its own setting (rate 30 on Series X)" }

if ($Status) { exit 0 }

# ---- apply ------------------------------------------------------------------
Write-Host ""
if ($RestoreRate) {
    # put the three rate reads back to the game's own setting (30 fps on Series X)
    WriteAt 0x1e0fc62 ([byte[]](0x8B, 0x87, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    WriteAt 0x224359a ([byte[]](0x8B, 0x86, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    WriteAt 0x2241fdb ([byte[]](0x83, 0xB8, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    Write-Host "rate pin removed: the title reads its own frame-rate setting again" -ForegroundColor Green
}
if ($Restore) {
    WriteAt $CAP_OFF ([BitConverter]::GetBytes($STOCK_CAP)) | Out-Null
    WriteAt 0x1e0fc62 ([byte[]](0x8B, 0x87, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    WriteAt 0x224359a ([byte[]](0x8B, 0x86, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    WriteAt 0x2241fdb ([byte[]](0x83, 0xB8, 0x10, 0x02, 0x00, 0x00)) | Out-Null
    Write-Host "restored: cap 0.0666667 s, rate reads back to the game's own setting" -ForegroundColor Green
} else {
    $capVal = [single]($CapMs / 1000.0)
    if (WriteAt $CAP_OFF ([BitConverter]::GetBytes($capVal))) {
        Write-Host ("sim-step cap -> {0} ms  (read back {1})" -f $CapMs, [math]::Round((F32 $CAP_OFF) * 1000, 2)) -ForegroundColor Green
    }
    if ($Rate -gt 0) {
        $r = [BitConverter]::GetBytes([uint32]$Rate)
        $p1 = New-Object byte[] 6; $p1[0] = 0xB8; [Array]::Copy($r, 0, $p1, 1, 4); $p1[5] = 0x90
        $p2 = New-Object byte[] 7; $p2[0] = 0xB8; [Array]::Copy($r, 0, $p2, 1, 4); $p2[5] = 0xEB; $p2[6] = 0x0D
        $ok = $true
        if (WriteAt 0x1e0fc62 $p1) { } else { $ok = $false }
        if (WriteAt 0x224359a $p1) { } else { $ok = $false }
        if (WriteAt 0x2241fdb $p2) { } else { $ok = $false }
        if ($ok) { Write-Host ("frame rate -> {0} fps  (title frame time {1} us)" -f $Rate, [int](1000000.0 / $Rate)) -ForegroundColor Green }
    }
}

Start-Sleep -Seconds 2
Write-Host ""
Write-Host "AFTER"
Write-Host ("  sim-step cap       +0x6159EC0 = {0} s" -f (F32 $CAP_OFF))
Write-Host ("  title frame time   +0x98f84ac = {0} us  ({1} fps)" -f (U32 $FRAME_US), [math]::Round(1000000.0 / [Math]::Max(1, (U32 $FRAME_US)), 2))
Write-Host ("  rate read site 1   +0x1e0fc62 = {0}" -f (Hex 0x1e0fc62 6))
Write-Host ("  rate read site 2   +0x224359a = {0}" -f (Hex 0x224359a 6))
Write-Host ("  rate read site 3   +0x2241fdb = {0}" -f (Hex 0x2241fdb 7))

# ---- simulation-step check --------------------------------------------------
try {
    $b = ReadAt 0xA943788 0x18
    $now = [BitConverter]::ToUInt32($b, 0)
    $last = [BitConverter]::ToUInt32($b, 8)
    $step = [BitConverter]::ToSingle($b, 0x0C)
    $frames = [BitConverter]::ToUInt32($b, 4)
    Write-Host ""
    Write-Host ("  timer: clock {0} ms, last frame {1} ms -> frame delta {2} ms" -f $now, $last, ($now - $last))
    Write-Host ("  timer: simulation step {0} ms   (frame counter {1})" -f [math]::Round($step * 1000, 2), $frames)
    if (($now - $last) -gt 0) {
        $ratio = ($step * 1000) / ($now - $last)
        Write-Host ("  -> the world advances {0:F0}% of real time on this frame" -f ($ratio * 100))
    }
} catch { }
