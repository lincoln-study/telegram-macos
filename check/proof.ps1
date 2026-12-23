param([string]$Mode, [string]$App, [string]$Root)
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type -ReferencedAssemblies System.Drawing @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Drawing;
public class W { public IntPtr Handle; public string Class; public string Title; public IntPtr Owner; public int Id; public bool Visible; }
public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  delegate bool Each(IntPtr window, IntPtr value);
  [DllImport("user32.dll")] static extern bool EnumWindows(Each each, IntPtr value);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, Each each, IntPtr value);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr window);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out int process);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window, uint kind);
  [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr window);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr window, StringBuilder text, int count);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out RECT rect);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out RECT rect);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr window, ref POINT point);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint flags, int x, int y, int data, IntPtr extra);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "SendMessageTimeoutW")] static extern IntPtr SendText(IntPtr window, uint message, IntPtr w, string l, uint flags, uint ms, out IntPtr result);
  [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "SendMessageTimeoutW")] static extern IntPtr ReadText(IntPtr window, uint message, IntPtr w, StringBuilder l, uint flags, uint ms, out IntPtr result);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
  static W Describe(IntPtr window) {
    var kind = new StringBuilder(200); GetClassName(window, kind, 200);
    return new W { Handle = window, Class = kind.ToString(), Title = Text(window), Owner = GetWindow(window, 4), Id = GetDlgCtrlID(window), Visible = IsWindowVisible(window) };
  }
  public static string Text(IntPtr window) { IntPtr result; var text = new StringBuilder(2000); ReadText(window, 0xD, (IntPtr)2000, text, 2, 2000, out result); return text.ToString(); }
  public static bool SetText(IntPtr window, string text) { IntPtr result; return SendText(window, 0xC, IntPtr.Zero, text, 2, 5000, out result) != IntPtr.Zero; }
  public static string Item(IntPtr box, int index) { IntPtr result; var text = new StringBuilder(4000); ReadText(box, 0x148, (IntPtr)index, text, 2, 2000, out result); return text.ToString(); }
  public static int Items(IntPtr box) { IntPtr result; SendText(box, 0x146, IntPtr.Zero, null, 2, 2000, out result); return result.ToInt32(); }
  public static bool Answers(IntPtr window, uint ms) { IntPtr result; return SendText(window, 0, IntPtr.Zero, null, 0, ms, out result) != IntPtr.Zero; }
  public static List<W> Of(int process) {
    var found = new List<W>();
    EnumWindows((window, value) => { int owner; GetWindowThreadProcessId(window, out owner); if (owner == process && IsWindowVisible(window)) found.Add(Describe(window)); return true; }, IntPtr.Zero);
    return found;
  }
  public static List<W> Children(IntPtr parent) { var found = new List<W>(); EnumChildWindows(parent, (window, value) => { found.Add(Describe(window)); return true; }, IntPtr.Zero); return found; }
  public static void Press(int x, int y, bool right) {
    SetCursorPos(x - 3, y - 2); System.Threading.Thread.Sleep(80); SetCursorPos(x, y); System.Threading.Thread.Sleep(120);
    mouse_event(right ? 8u : 2u, 0, 0, 0, IntPtr.Zero); System.Threading.Thread.Sleep(70); mouse_event(right ? 16u : 4u, 0, 0, 0, IntPtr.Zero);
  }
  public static void Wheel(int x, int y, int steps) { SetCursorPos(x, y); System.Threading.Thread.Sleep(80); for (int i = 0; i < Math.Abs(steps); i++) { mouse_event(0x800, 0, 0, steps > 0 ? 120 : -120, IntPtr.Zero); System.Threading.Thread.Sleep(60); } }
  public static Bitmap Print(IntPtr window) {
    RECT r; GetWindowRect(window, out r); var image = new Bitmap(r.Right - r.Left, r.Bottom - r.Top);
    using (var g = Graphics.FromImage(image)) { var dc = g.GetHdc(); PrintWindow(window, dc, 2); g.ReleaseHdc(dc); }
    return image;
  }
  public static int Diff(Bitmap a, Bitmap b) { int count = 0; for (int y = 0; y < Math.Min(a.Height, b.Height); y += 2) for (int x = 0; x < Math.Min(a.Width, b.Width); x += 2) if (a.GetPixel(x, y) != b.GetPixel(x, y)) count++; return count; }
}
"@

$zero = [IntPtr]::Zero
$shell = New-Object -ComObject Shell.Application
$out = 'C:\proof\pictures'
New-Item -ItemType Directory -Force $out | Out-Null
$downloads = "$env:USERPROFILE\Downloads"
$files = "$env:USERPROFILE\Pictures\Kite club"
$album = "$env:USERPROFILE\Pictures\Cloud album"
$script:main = $zero
$script:process = $null

function Step($text) { "== [$Mode] $text" }
function Part($text, [scriptblock]$body) { Step $text; try { & $body } catch { "   FAILED: $($_.Exception.Message) at line $($_.InvocationInfo.ScriptLineNumber)" } }
function Send-Picture($name, $image, [switch]$Small) {
  $full = "$Mode-$name"
  if ($Small) {
    $codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
    $quality = New-Object Drawing.Imaging.EncoderParameters 1; $quality.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 60L
    $path = "$out\$full.jpg"; $image.Save($path, $codec, $quality)
  } else { $path = "$out\$full.png"; $image.Save($path) }
  "   picture $full $($image.Width)x$($image.Height) $((Get-Item $path).Length) bytes"
}
function Screen($name, [switch]$Small, $area = (New-Object Drawing.Rectangle 0, 0, 1024, 728)) {
  $image = New-Object Drawing.Bitmap $area.Width, $area.Height
  $g = [Drawing.Graphics]::FromImage($image); $g.CopyFromScreen($area.X, $area.Y, 0, 0, $image.Size); $g.Dispose()
  Send-Picture $name $image -Small:$Small
}
function Client-Area { $p = New-Object Win+POINT; [Win]::ClientToScreen($script:main, [ref]$p) | Out-Null; $r = New-Object Win+RECT; [Win]::GetClientRect($script:main, [ref]$r) | Out-Null; New-Object Drawing.Rectangle $p.X, $p.Y, $r.Right, $r.Bottom }
function Window-Area($handle) { $r = New-Object Win+RECT; [Win]::GetWindowRect($handle, [ref]$r) | Out-Null; New-Object Drawing.Rectangle $r.Left, $r.Top, ($r.Right - $r.Left), ($r.Bottom - $r.Top) }
function Press($x, $y, [switch]$Right) { $a = Client-Area; [Win]::Press($a.X + $x, $a.Y + $y, [bool]$Right) }
function Dialogs { [Win]::Of($script:process.Id) | Where-Object Class -eq '#32770' }
function Wait-Dialog($known = @(), $seconds = 15) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) {
    $found = Dialogs | Where-Object { $known -notcontains $_.Handle } | Select-Object -First 1
    if ($found) { Start-Sleep -Milliseconds 1200; return $found }
    Start-Sleep -Milliseconds 150
  }
}
function Wait-Closed($handle, $seconds = 10) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) { if (-not (Dialogs | Where-Object { $_.Handle -eq $handle })) { return $true }; Start-Sleep -Milliseconds 100 }
  $false
}
function Child($dialog, [scriptblock]$test) { [Win]::Children($dialog.Handle) | Where-Object { $_.Visible } | Where-Object $test | Select-Object -First 1 }
function Press-Button($dialog, $id, $text) {
  $button = Child $dialog { $_.Class -eq 'Button' -and (($id -and $_.Id -eq $id) -or ($text -and $_.Title.Replace('&', '') -like $text)) }
  if (-not $button) { "   no button $id $text"; [Win]::Children($dialog.Handle) | Where-Object Visible | ForEach-Object { "     $($_.Class) $($_.Id) '$($_.Title)'" }; return }
  [Win]::SetForegroundWindow($dialog.Handle) | Out-Null
  $a = Window-Area $button.Handle
  [Win]::Press($a.X + [int]($a.Width / 2), $a.Y + [int]($a.Height / 2), $false)
}
function Name-Field($dialog) { Child $dialog { $_.Class -eq 'Edit' -and $_.Id -in 1148, 1001, 1152 } }
function Set-Name($dialog, $text) { $field = Name-Field $dialog; if ($field) { [Win]::SetText($field.Handle, $text) | Out-Null; Start-Sleep -Milliseconds 400 } else { '   no name field' } }
function Listed($dialog) {
  $item = New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::ControlTypeProperty), ([Windows.Automation.ControlType]::ListItem)
  $view = Child $dialog { $_.Class -eq 'SHELLDLL_DefView' }
  if (-not $view) { return 'no list' }
  ([Windows.Automation.AutomationElement]::FromHandle($view.Handle).FindAll('Descendants', $item) | ForEach-Object { $_.Current.Name }) -join ', '
}
function Describe($dialog) {
  if (-not $dialog) { '   NO DIALOG, windows of the client:'; [Win]::Of($script:process.Id) | ForEach-Object { "     $($_.Class) '$($_.Title)'" }; return }
  "   title '$($dialog.Title)', owned by the client's window: $($dialog.Owner -eq $script:main), client's window enabled: $([Win]::IsWindowEnabled($script:main)), dialog in front: $([Win]::GetForegroundWindow() -eq $dialog.Handle)"
  foreach ($c in [Win]::Children($dialog.Handle)) {
    if (-not $c.Visible) { continue }
    if ($c.Class -eq 'ComboBox') { $n = [Win]::Items($c.Handle); "     ComboBox $($c.Id) '$($c.Title)' items: $((0..([Math]::Min(5, [Math]::Max(0, $n - 1))) | ForEach-Object { [Win]::Item($c.Handle, $_) }) -join ' | ')" }
    elseif ($c.Class -in 'Button', 'Edit', 'ToolbarWindow32' -and $c.Title) { "     $($c.Class) $($c.Id) '$($c.Title)'" }
  }
}
function Latency($seconds) {
  $watch = [Diagnostics.Stopwatch]::StartNew(); $worst = 0.0; $count = 0
  while ($watch.Elapsed.TotalSeconds -lt $seconds) {
    $before = $watch.Elapsed.TotalMilliseconds; $ok = [Win]::Answers($script:main, 8000); $took = $watch.Elapsed.TotalMilliseconds - $before
    if (-not $ok) { $took = 8000 }; if ($took -gt $worst) { $worst = $took }; $count++; Start-Sleep -Milliseconds 4
  }
  "   the client's window answered $count messages in $seconds s, the slowest after $([Math]::Round($worst)) ms"
}
function Explorers { foreach ($w in @($shell.Windows())) { try { $d = $w.Document; "   Explorer '$($d.Folder.Self.Path)' selected: '$((@($d.SelectedItems()) | ForEach-Object { Split-Path $_.Path -Leaf }) -join ', ')'" } catch {} } }
function Close-Explorers { foreach ($w in @($shell.Windows())) { try { $w.Quit() } catch {} }; Start-Sleep -Milliseconds 800 }
function Close-Dialogs { foreach ($turn in 1..4) { $d = Dialogs | Select-Object -First 1; if (-not $d) { return }; [Win]::PostMessage($d.Handle, 0x10, $zero, $zero) | Out-Null; Start-Sleep -Milliseconds 600 } }
function Front { foreach ($place in -1, -2) { [Win]::SetWindowPos($script:main, [IntPtr]$place, 0, 0, 0, 0, 0x13) | Out-Null }; Start-Sleep -Milliseconds 300 }
function Tree($folder) { Get-ChildItem -LiteralPath $folder -ErrorAction SilentlyContinue | ForEach-Object { "     $($_.Name) $($_.Length) $((Get-FileHash -LiteralPath $_.FullName -Algorithm MD5).Hash.Substring(0, 8))" } }
function Same($image, $other) { [Win]::Diff($image, $other) }
function Waiting { Get-ChildItem $Root -Recurse -Directory -Filter outgoing | Get-ChildItem | ForEach-Object { "     waiting to be sent: $($_.Length) bytes$(if ($_.Length -lt 100) { ", '$([IO.File]::ReadAllText($_.FullName))'" })" } }
function Copy-Area($area) { $image = New-Object Drawing.Bitmap $area.Width, $area.Height; $g = [Drawing.Graphics]::FromImage($image); $g.CopyFromScreen($area.X, $area.Y, 0, 0, $image.Size); $g.Dispose(); $image }

Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text; using System.Threading;
public static class Board {
  delegate IntPtr Proc(IntPtr window, uint message, IntPtr w, IntPtr l);
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Kind { public uint Style; public Proc Proc; public int A, B; public IntPtr Instance, Icon, Cursor, Brush; public string Menu, Name; }
  [StructLayout(LayoutKind.Sequential)] struct Message { public IntPtr Window; public uint Id; public IntPtr W, L; public uint Time; public int X, Y; }
  [DllImport("user32.dll")] static extern bool OpenClipboard(IntPtr window);
  [DllImport("user32.dll")] static extern bool CloseClipboard();
  [DllImport("user32.dll")] static extern bool EmptyClipboard();
  [DllImport("user32.dll")] static extern uint EnumClipboardFormats(uint format);
  [DllImport("user32.dll")] static extern IntPtr SetClipboardData(uint format, IntPtr data);
  [DllImport("user32.dll")] static extern bool IsClipboardFormatAvailable(uint format);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClipboardFormatName(uint format, StringBuilder name, int count);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern ushort RegisterClassW(ref Kind kind);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateWindowExW(uint extended, string kind, string name, uint style, int x, int y, int width, int height, IntPtr parent, IntPtr menu, IntPtr instance, IntPtr value);
  [DllImport("user32.dll")] static extern IntPtr DefWindowProcW(IntPtr window, uint message, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern int GetMessageW(out Message message, IntPtr window, uint from, uint to);
  [DllImport("user32.dll")] static extern IntPtr DispatchMessageW(ref Message message);
  [DllImport("user32.dll")] static extern void keybd_event(byte key, byte scan, uint flags, IntPtr extra);
  [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code, uint kind);
  [DllImport("user32.dll")] public static extern uint GetGuiResources(IntPtr process, uint flags);
  [DllImport("kernel32.dll")] static extern IntPtr GlobalAlloc(uint flags, UIntPtr size);
  [DllImport("kernel32.dll")] static extern IntPtr GlobalLock(IntPtr handle);
  [DllImport("kernel32.dll")] static extern bool GlobalUnlock(IntPtr handle);
  static Proc kept; static byte[] late; static int delay; public static volatile int Asked;
  static IntPtr Memory(byte[] data) { var handle = GlobalAlloc(2, (UIntPtr)(ulong)data.Length); Marshal.Copy(data, 0, GlobalLock(handle), data.Length); GlobalUnlock(handle); return handle; }
  static bool Open(IntPtr window) { for (int i = 0; i < 50; i++) { if (OpenClipboard(window)) return true; Thread.Sleep(20); } return false; }
  public static void Put(uint format, byte[] data) { if (!Open(IntPtr.Zero)) throw new Exception("the clipboard is busy"); EmptyClipboard(); SetClipboardData(format, Memory(data)); CloseClipboard(); }
  public static void Clear() { if (Open(IntPtr.Zero)) { EmptyClipboard(); CloseClipboard(); } }
  public static string Formats() {
    var names = new List<string>(); if (!Open(IntPtr.Zero)) return "busy";
    for (uint format = EnumClipboardFormats(0); format != 0; format = EnumClipboardFormats(format)) { var name = new StringBuilder(200); names.Add(GetClipboardFormatName(format, name, 200) > 0 ? name.ToString() : "#" + format); }
    CloseClipboard(); return String.Join(", ", names);
  }
  static IntPtr Answer(IntPtr window, uint message, IntPtr w, IntPtr l) {
    if (message == 0x305) { Asked++; Thread.Sleep(delay); SetClipboardData((uint)w, Memory(late)); return IntPtr.Zero; }
    return DefWindowProcW(window, message, w, l);
  }
  public static void Late(uint format, byte[] data, int milliseconds) {
    late = data; delay = milliseconds; Asked = 0; var ready = new ManualResetEvent(false);
    new Thread(() => {
      kept = Answer; var kind = new Kind { Proc = kept, Name = "late-" + Guid.NewGuid() }; RegisterClassW(ref kind);
      var window = CreateWindowExW(0, kind.Name, null, 0, 0, 0, 0, 0, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
      Open(window); EmptyClipboard(); SetClipboardData(format, IntPtr.Zero); CloseClipboard(); ready.Set();
      Message message; while (GetMessageW(out message, IntPtr.Zero, 0, 0) > 0) DispatchMessageW(ref message);
    }) { IsBackground = true }.Start();
    ready.WaitOne(5000);
  }
  public static void Key(byte key, bool down) { keybd_event(key, (byte)MapVirtualKeyW(key, 0), down ? 0u : 2u, IntPtr.Zero); Thread.Sleep(40); }
  public static void Keys(params byte[] keys) { foreach (var key in keys) Key(key, true); Array.Reverse(keys); foreach (var key in keys) Key(key, false); }
}
"@
$control, $enter, $escape, $printScreen, $alt = 0x11, 0x0D, 0x1B, 0x2C, 0x12
$C, $V, $A, $X = 0x43, 0x56, 0x41, 0x58

function Picture($width, $height, $color, [switch]$Clear) {
  $image = New-Object Drawing.Bitmap $width, $height, ([Drawing.Imaging.PixelFormat]::Format32bppArgb); $g = [Drawing.Graphics]::FromImage($image)
  if (-not $Clear) { $g.Clear([Drawing.Color]::SkyBlue) }
  $brush = New-Object Drawing.SolidBrush ([Drawing.Color]::FromName($color))
  $g.FillPolygon($brush, [Drawing.PointF[]]@((New-Object Drawing.PointF ($width / 2), ($height / 8)), (New-Object Drawing.PointF ($width * 3 / 4), ($height / 2)), (New-Object Drawing.PointF ($width / 2), ($height * 7 / 8)), (New-Object Drawing.PointF ($width / 4), ($height / 2))))
  $g.Dispose(); $image
}
function Dib($width, $height, $claimed = $height) {
  $row = [int]([Math]::Ceiling($width * 3 / 4) * 4); $data = New-Object byte[] (40 + $row * $height)
  [BitConverter]::GetBytes(40).CopyTo($data, 0); [BitConverter]::GetBytes([int]$width).CopyTo($data, 4); [BitConverter]::GetBytes([int]$claimed).CopyTo($data, 8); $data[12] = 1; $data[14] = 24
  for ($i = 40; $i -lt $data.Length; $i += 997) { $data[$i] = 200 }
  , $data
}
function Paste { Press 600 614; Start-Sleep -Milliseconds 500; [Board]::Keys($control, $V) }
function Waiting {
  Get-ChildItem $Root -Recurse -Directory -Filter outgoing -ErrorAction SilentlyContinue | ForEach-Object {
    foreach ($one in Get-ChildItem $_.FullName -Recurse -File | Sort-Object LastWriteTime) {
      $bytes = [IO.File]::ReadAllBytes($one.FullName)
      $what = if ($bytes.Length -gt 3 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xD8) { $picture = [Drawing.Image]::FromFile($one.FullName); "JPEG $($picture.Width)x$($picture.Height)"; $picture.Dispose() } elseif ($bytes.Length -lt 60) { "'$([Text.Encoding]::UTF8.GetString($bytes))'" } else { "$($bytes.Length) bytes" }
      "     waits: $what$(if ($one.Directory.Name -ne 'outgoing') { " in $($one.Directory.Name.Split('-')[0])\$($one.Name)" })"
    }
  }
}
function Last-Photo($name) {
  $folder = Get-ChildItem $Root -Recurse -Directory -Filter outgoing | Select-Object -First 1
  $one = Get-ChildItem $folder.FullName -File | Sort-Object LastWriteTime | Select-Object -Last 1
  $picture = [Drawing.Image]::FromFile($one.FullName); $small = New-Object Drawing.Bitmap $picture, ([int]($picture.Width / 2)), ([int]($picture.Height / 2)); $picture.Dispose(); Send-Picture $name $small -Small
}
function Remove-All { foreach ($i in 1..12) { if (-not (Get-ChildItem $Root -Recurse -Directory -Filter outgoing | Get-ChildItem)) { return }; foreach ($x in 365, 501) { Press $x 536; Start-Sleep -Milliseconds 400 } } }

function Handles { $script:process.Refresh(); "$($script:process.HandleCount) kernel, $([Board]::GetGuiResources($script:process.Handle, 1)) user, $([Board]::GetGuiResources($script:process.Handle, 0)) GDI" }
function Notepad($path) {
  $one = if ($path) { Start-Process notepad.exe $path -PassThru } else { Start-Process notepad.exe -PassThru }
  foreach ($i in 1..40) { Start-Sleep -Milliseconds 250; $w = [Win]::Of($one.Id) | Where-Object Class -eq 'Notepad' | Select-Object -First 1; if ($w) { break } }
  Start-Sleep -Milliseconds 800; [Win]::SetForegroundWindow($w.Handle) | Out-Null; Start-Sleep -Milliseconds 600
  $one | Add-Member -NotePropertyName Window -NotePropertyValue $w.Handle -PassThru
}
function Erase { Press 600 614; Start-Sleep -Milliseconds 300; [Board]::Keys($control, $A); [Board]::Key(8, $true); [Board]::Key(8, $false) }

Part 'files to send' {
  New-Item -ItemType Directory -Force $files | Out-Null
  (Picture 640 420 'OrangeRed').Save("$files\1 kite.png", [Drawing.Imaging.ImageFormat]::Png)
  (Picture 640 420 'Gold').Save("$files\2 field.jpg", [Drawing.Imaging.ImageFormat]::Jpeg)
  [IO.File]::WriteAllText("$files\3 plan.pdf", '%PDF-1.4 made up')
  [IO.File]::WriteAllText("$files\4 Überblick привет 🎁.txt", 'Saturday, ten o''clock')
  Tree $files
}

Part 'start' {
  $shell.MinimizeAll(); Start-Sleep -Seconds 1; [Board]::Clear()
  $script:process = Start-Process $App -PassThru -NoNewWindow -RedirectStandardOutput "C:\proof\client-$Mode.txt" -RedirectStandardError "C:\proof\client-$Mode-errors.txt" -ArgumentList '--root', $Root, '--sample', '--size', '900x671', '--scale', '1', '--theme', 'Day'
  foreach ($i in 1..240) { Start-Sleep -Milliseconds 500; $script:process.Refresh(); $w = [Win]::Of($script:process.Id) | Where-Object { $_.Owner -eq $zero -and $_.Class -ne 'ConsoleWindowClass' } | Select-Object -First 1; if ($w) { $script:main = $w.Handle; break } }
  Start-Sleep -Seconds 12
  $a = Window-Area $script:main; $c = Client-Area
  [Win]::SetWindowPos($script:main, $zero, 12, 8, 900 + $a.Width - $c.Width, 640 + $a.Height - $c.Height, 4) | Out-Null
  Start-Sleep -Seconds 3; Front
  "   the content is $((Client-Area).Width)x$((Client-Area).Height) at $((Client-Area).X),$((Client-Area).Y)"
}
if ($script:main -eq $zero) { 'the client has no window'; exit 1 }
$whole = Window-Area $script:main

Part 'files copied in Explorer, Ctrl+V' {
  Press 160 265; Start-Sleep -Seconds 4
  Start-Process explorer.exe "`"$files`""; Start-Sleep -Seconds 6
  $view = @($shell.Windows()) | Where-Object { $_.Document.Folder.Self.Path -eq $files } | Select-Object -First 1
  [Win]::SetForegroundWindow([IntPtr]$view.HWND) | Out-Null; Start-Sleep -Seconds 1
  $first = $true; foreach ($item in $view.Document.Folder.Items()) { $view.Document.SelectItem($item, $(if ($first) { 29 } else { 1 })); $first = $false }
  Start-Sleep -Milliseconds 500; [Board]::Keys($control, $C); Start-Sleep -Seconds 1
  "   the clipboard has: $([Board]::Formats())"; "   files: $(([Windows.Forms.Clipboard]::GetFileDropList() | Split-Path -Leaf) -join ', ')"
  Screen 'explorer' -Small
  $view.Quit(); Start-Sleep -Seconds 1; Front
  Paste; Start-Sleep -Seconds 5; Screen 'files' -area $whole; Waiting
}
Part 'Print Screen, Ctrl+V' {
  if ($Mode -eq 'after') { Remove-All } else { Press 600 614; [Board]::Keys($control, $A); [Board]::Key(8, $true); [Board]::Key(8, $false) }
  [Board]::Clear(); [Board]::Keys($printScreen); Start-Sleep -Seconds 2
  "   the clipboard has: $([Board]::Formats())"
  Paste; Start-Sleep -Seconds 8; Screen 'print-screen' -area $whole; Waiting
  if ($Mode -eq 'after') { Last-Photo 'print-screen-photo' }
}
if ($Mode -eq 'after') {
  Part 'a PNG with a transparent background, Paste in the menu of the field' {
    $data = New-Object Windows.Forms.DataObject; $stream = New-Object IO.MemoryStream; (Picture 600 400 'MediumSeaGreen' -Clear).Save($stream, [Drawing.Imaging.ImageFormat]::Png); $data.SetData('PNG', $false, $stream)
    [Windows.Forms.Clipboard]::SetDataObject($data, $true); "   the clipboard has: $([Board]::Formats())"
    Press 600 614 -Right; Start-Sleep -Milliseconds 1200; Screen 'field-menu' -Small
    $x, $y = $env:PASTE_ITEM.Split(',') | ForEach-Object { [int]$_ }; Press $x $y; Start-Sleep -Seconds 5; Screen 'png' -area $whole; Waiting
    Last-Photo 'png-photo'
  }
  Part 'sent with a text' {
    Press 600 614; Start-Sleep -Milliseconds 400; [Windows.Forms.Clipboard]::SetText("Saturday`r`nПривет 🎁"); [Board]::Keys($control, $V); Start-Sleep -Seconds 1; Screen 'text-and-pictures' -Small
    [Board]::Keys($enter); Start-Sleep -Seconds 5; Screen 'sent' -area $whole; Waiting
  }
  Part 'a round trip with Notepad' {
    $text = "Saturday, ten o'clock`r`nПривет, звіт 🎁`r`n東京 🦋"
    [IO.File]::WriteAllText('C:\proof\text.txt', $text, (New-Object Text.UTF8Encoding $true))
    $one = Notepad 'C:\proof\text.txt'; [Board]::Keys($control, $A); [Board]::Keys($control, $C); Start-Sleep -Milliseconds 700
    "   Notepad copied: $([Board]::Formats())"
    Front; Paste; Start-Sleep -Seconds 1; Screen 'notepad-text' -area $whole
    [Board]::Clear(); [Board]::Keys($control, $A); [Board]::Keys($control, $C); Start-Sleep -Milliseconds 700
    "   the client copied: $([Board]::Formats()), the same text: $([Windows.Forms.Clipboard]::GetText() -ceq $text)"
    $two = Notepad; [Board]::Keys($control, $V); Start-Sleep -Milliseconds 700
    $edit = [Win]::Children($two.Window) | Where-Object Class -eq 'Edit' | Select-Object -First 1
    "   Notepad pasted the same text: $([Win]::Text($edit.Handle) -ceq $text)"; Screen 'notepad-pasted' -Small
    $one, $two | ForEach-Object { Stop-Process -Id $_.Id -Force }; Start-Sleep -Milliseconds 500; Front; Erase
  }
  Part 'one hundred times in the client' {
    [Windows.Forms.Clipboard]::SetText('Kite 🎁'); Press 600 614
    foreach ($i in 1..5) { [Board]::Keys($control, $V); [Board]::Keys($control, $A); [Board]::Keys($control, $C) }
    Start-Sleep -Seconds 2; $before = Handles
    foreach ($i in 1..100) { [Board]::Keys($control, $V); [Board]::Keys($control, $A); [Board]::Keys($control, $C) }
    Start-Sleep -Seconds 3; "   pasted and copied 100 times, still '$([Windows.Forms.Clipboard]::GetText())', handles of the client $before -> $(Handles)"
    Erase
  }
  Part 'text and a picture together, rendered late' {
    $data = New-Object Windows.Forms.DataObject; $data.SetText("Kite`t12`r`nTail`t3"); $data.SetImage((Picture 300 200 'Gold')); [Windows.Forms.Clipboard]::SetDataObject($data, $false)
    "   the clipboard has: $([Board]::Formats())"
    Press 600 614; [Board]::Key($control, $true); [Board]::Key($V, $true); [Board]::Key($V, $false); [Board]::Key($control, $false)
    foreach ($i in 1..40) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
    Screen 'cells' -area $whole; Waiting
    [Board]::Keys($control, $A); [Board]::Key(8, $true); [Board]::Key(8, $false)
  }
  Part 'the search field' {
    $list = New-Object Collections.Specialized.StringCollection; $list.Add("$files\3 plan.pdf") | Out-Null; [Windows.Forms.Clipboard]::SetFileDropList($list)
    Press 150 32; Start-Sleep -Milliseconds 800; [Board]::Keys($control, $V); Start-Sleep -Seconds 1
    [Windows.Forms.Clipboard]::SetImage((Picture 300 200 'Gold')); [Board]::Keys($control, $V); Start-Sleep -Seconds 1; Waiting
    [Windows.Forms.Clipboard]::SetText('Mira'); [Board]::Keys($control, $V); Start-Sleep -Seconds 2; Screen 'search' -Small; Waiting
    [Board]::Keys($escape); Start-Sleep -Seconds 1; Press 160 265; Start-Sleep -Seconds 3
  }
  Part 'damaged and very large bitmaps' {
    foreach ($case in @(@('damaged', (Dib 100 1 100)), @('20000x1000', (Dib 20000 1000)), @('5120x2160', (Dib 5120 2160)))) {
      [Board]::Put(8, $case[1]); "   $($case[0]), $($case[1].Length) bytes: $([Board]::Formats())"
      Paste; Latency 5; Start-Sleep -Seconds 12; Screen "bitmap-$($case[0])" -Small; Waiting; [Board]::Keys($escape); Start-Sleep -Seconds 1
    }
    Press 600 614; [Windows.Forms.Clipboard]::SetText('still here'); [Board]::Keys($control, $V); Start-Sleep -Seconds 1; Screen 'still-usable' -Small
    [Board]::Keys($control, $A); [Board]::Key(8, $true); [Board]::Key(8, $false)
  }
  Part 'a program that needs six seconds for its picture' {
    Remove-All; [Board]::Late(8, (Dib 400 300), 6000)
    Paste; Latency 5; "   asked for the picture: $([Board]::Asked) times"; Screen 'slow-waits' -Small; Start-Sleep -Seconds 5; Screen 'slow-done' -Small; Waiting
  }
}
if ($Mode -eq 'before') {
  Part 'a text with two lines' {
    Press 600 614; [Windows.Forms.Clipboard]::SetText("Saturday`r`nПривет 🎁"); [Board]::Keys($control, $V); Start-Sleep -Seconds 1; Screen 'text' -Small
  }
}

"   the client still runs: $(-not $script:process.HasExited)"
[Win]::PostMessage($script:main, 0x10, $zero, $zero) | Out-Null
Start-Sleep -Seconds 4
"   it ended after closing its window: $($script:process.HasExited)"
if (-not $script:process.HasExited) { Stop-Process -Id $script:process.Id -Force }
