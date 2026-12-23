param([string]$App, [string]$Result, [string]$Data)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Desk {
    [StructLayout(LayoutKind.Sequential)] struct Last { public uint Size; public uint Time; }
    [StructLayout(LayoutKind.Sequential)] public struct Box { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Last last);
    [DllImport("kernel32.dll")] static extern uint GetTickCount();
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr window, int how);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr window, int x, int y, int width, int height, bool paint);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Box box);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, int data, UIntPtr extra);
    [DllImport("user32.dll")] static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr window, StringBuilder text, int size);
    public static double Idle() { var last = new Last { Size = 8 }; GetLastInputInfo(ref last); return unchecked(GetTickCount() - last.Time) / 1000.0; }
    public static string Front() { var text = new StringBuilder(200); GetWindowText(GetForegroundWindow(), text, 200); return text.ToString(); }
    public static void Control() { keybd_event(0x11, 0x1D, 0, UIntPtr.Zero); keybd_event(0x11, 0x1D, 2, UIntPtr.Zero); }
    public static void Click(int x, int y) { SetCursorPos(x, y); mouse_event(1, 1, 0, 0, UIntPtr.Zero); mouse_event(2, 0, 0, 0, UIntPtr.Zero); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
}
'@
function Write-Step($text) { "$((Get-Date).ToString('HH:mm:ss.fff')) -- $text (front: $([Desk]::Front()), idle $([Desk]::Idle().ToString('0.0')))" | Out-File -Append -Encoding ascii "$Result\presence-steps.txt" }
function Save-Screen($name) {
    $size = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $picture = New-Object System.Drawing.Bitmap $size.Width, $size.Height
    [System.Drawing.Graphics]::FromImage($picture).CopyFromScreen(0, 0, 0, 0, $picture.Size)
    $picture.Save("$Result\presence-$name.png")
}
function Wait-Window($process, $title) { foreach ($turn in 1..90) { Start-Sleep 1; $process.Refresh(); if ($process.MainWindowHandle -ne 0 -and $process.MainWindowTitle -like $title) { return $process.MainWindowHandle } }; throw "no window $title" }
$client = $null
$start = New-Object System.Diagnostics.ProcessStartInfo "$env:SystemRoot\System32\notepad.exe"
$start.UseShellExecute = $false
$note = [System.Diagnostics.Process]::Start($start)
try {
    Write-Step "session $((Get-Process -Id $PID).SessionId), interactive $([Environment]::UserInteractive), Notepad $($note.Id)"
    $noteWindow = Wait-Window $note '*Notepad'
    Write-Step "Notepad has the window $noteWindow"
    [void][Desk]::MoveWindow($noteWindow, 0, 0, 300, 200, $true)
    [void][Desk]::SetCursorPos(650, 360)
    Write-Step 'the pointer is where the client opens'
    $client = Start-Process $App -NoNewWindow -PassThru -RedirectStandardError "$Result\presence-client.txt" -RedirectStandardOutput "$Result\presence-out.txt" -ArgumentList '--root', "`"$Data`"", '--sample', '--size', '640x560', 'tg://user?id=3'
    $window = Wait-Window $client 'Telegram'
    Write-Step "the client has the window $window"
    [void][Desk]::MoveWindow($window, 320, 60, 660, 600, $true)
    Start-Sleep 8
    Write-Step 'both windows are open, and nobody touched anything'
    Save-Screen 'open'
    [Desk]::Click(150, 12); Start-Sleep 3
    Write-Step 'clicked Notepad'
    [Desk]::SetCursorPos(800, 300); foreach ($turn in 1..5) { [Desk]::mouse_event(0x800, 0, 0, -120, [UIntPtr]::Zero); Start-Sleep -Milliseconds 200 }
    Write-Step 'scrolled over the client while Notepad has the focus'
    Start-Sleep 3; Save-Screen 'away'
    [Desk]::Click(600, 75); Start-Sleep 3
    Write-Step 'clicked the title of the client'
    Save-Screen 'back'
    [void][Desk]::SetCursorPos(800, 300); [Desk]::mouse_event(1, 2, 0, 0, [UIntPtr]::Zero); Start-Sleep 1
    Write-Step 'no input for 40 seconds from now'
    Start-Sleep 40
    Write-Step 'moving the mouse over the client'
    [Desk]::mouse_event(1, 6, 4, 0, [UIntPtr]::Zero); Start-Sleep 3
    Write-Step 'pressing control every two seconds for 40 seconds'
    foreach ($turn in 1..20) { [Desk]::Control(); Start-Sleep 2 }
    Write-Step 'clicking Notepad'
    [Desk]::Click(150, 12); Start-Sleep 3
    Write-Step 'clicking the title of the client'
    [Desk]::Click(600, 75); Start-Sleep 3
    Write-Step 'minimizing the client'
    [void][Desk]::ShowWindow($window, 6); Start-Sleep 3
    Write-Step 'end'
} catch { Write-Step "stopped: $_"; try { Save-Screen 'stopped' } catch { Write-Step "no picture: $_" }; throw } finally {
    if ($client) { Stop-Process -Id $client.Id -Force -ErrorAction SilentlyContinue }
    Stop-Process -Id $note.Id -Force -ErrorAction SilentlyContinue
}
