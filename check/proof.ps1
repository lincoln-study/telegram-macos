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
  [DllImport("user32.dll")] static extern void keybd_event(byte key, byte scan, uint flags, IntPtr extra);
  [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code, uint kind);
  static void Key(byte key, bool down) { keybd_event(key, (byte)MapVirtualKeyW(key, 0), down ? 0u : 2u, IntPtr.Zero); System.Threading.Thread.Sleep(40); }
  public static void Keys(params byte[] keys) { foreach (var key in keys) Key(key, true); Array.Reverse(keys); foreach (var key in keys) Key(key, false); }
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
function Set-Name($dialog, $text) {
  $field = Name-Field $dialog; if (-not $field) { '   no name field'; return }
  if ($field.Id -ne 1001) { [Win]::SetText($field.Handle, $text) | Out-Null; Start-Sleep -Milliseconds 400; return }
  foreach ($try in 1..3) {
    [Win]::SetForegroundWindow($dialog.Handle) | Out-Null
    $a = Window-Area $field.Handle; [Win]::Press($a.X + 40, $a.Y + [int]($a.Height / 2), $false); Start-Sleep -Milliseconds 300
    [Win]::PostMessage($field.Handle, 0xB1, $zero, [IntPtr](-1)) | Out-Null; Start-Sleep -Milliseconds 200
    [Windows.Forms.Clipboard]::SetText($text); [Win]::Keys(17, 86); Start-Sleep -Milliseconds 900
    if ([Win]::Text($field.Handle) -ceq $text) { return }
  }
  "   the name field has '$([Win]::Text($field.Handle))'"
}
function Fill($dialog, $text) {
  Set-Name $dialog $text; $field = Name-Field $dialog
  foreach ($try in 1..3) {
    Press-Button $dialog 1; if (-not $field -or $field.Id -ne 1001) { return }
    Start-Sleep -Milliseconds 1200; $open = @(Dialogs | ForEach-Object Handle)
    if ($open -notcontains $dialog.Handle -or $open.Count -gt 1 -or [Win]::Text($field.Handle) -cne $text) { return }
  }
}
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
function Close-Dialogs {
  foreach ($turn in 1..6) {
    $d = Dialogs | Sort-Object { [int]($_.Title -notlike 'Confirm*') } | Select-Object -First 1; if (-not $d) { return }
    "   left open: '$($d.Title)'"; $no = Child $d { $_.Class -eq 'Button' -and $_.Title.Replace('&', '') -eq 'No' }
    if ($no) { Press-Button $d 0 'No' } else { [Win]::PostMessage($d.Handle, 0x10, $zero, $zero) | Out-Null }
    Start-Sleep -Milliseconds 800
  }
}
function Front { foreach ($place in -1, -2) { [Win]::SetWindowPos($script:main, [IntPtr]$place, 0, 0, 0, 0, 0x13) | Out-Null }; Start-Sleep -Milliseconds 300 }
function Tree($folder) { Get-ChildItem -LiteralPath $folder -ErrorAction SilentlyContinue | ForEach-Object { "     $($_.Name) $($_.Length) $((Get-FileHash -LiteralPath $_.FullName -Algorithm MD5).Hash.Substring(0, 8))" } }
function Close-Notice { $a = Client-Area; $image = Copy-Area (New-Object Drawing.Rectangle ($a.X + 500), ($a.Y + 20), 2, 2); if ($image.GetPixel(0, 0).R -lt 235) { '   a notice of the client is open, OK closes it'; Press 449 352; Start-Sleep -Seconds 1 } }
function Same($image, $other) { [Win]::Diff($image, $other) }
function Waiting { Get-ChildItem $Root -Recurse -Directory -Filter outgoing | Get-ChildItem | ForEach-Object { "     waiting to be sent: $($_.Length) bytes$(if ($_.Length -lt 100) { ", '$([IO.File]::ReadAllText($_.FullName))'" })" } }
function Copy-Area($area) { $image = New-Object Drawing.Bitmap $area.Width, $area.Height; $g = [Drawing.Graphics]::FromImage($image); $g.CopyFromScreen($area.X, $area.Y, 0, 0, $image.Size); $g.Dispose(); $image }

Part 'files to send' {
  Remove-Item $album, "$downloads\*" -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $files, $album | Out-Null
  foreach ($one in @('kite.png', 'field.jpg')) {
    $image = New-Object Drawing.Bitmap 640, 420; $g = [Drawing.Graphics]::FromImage($image)
    $brush = New-Object Drawing.Drawing2D.LinearGradientBrush (New-Object Drawing.Rectangle 0, 0, 640, 420), ([Drawing.Color]::SkyBlue), ([Drawing.Color]::SeaGreen), 80
    $g.FillRectangle($brush, 0, 0, 640, 420)
    $color = if ($one -eq 'kite.png') { [Drawing.Brushes]::OrangeRed } else { [Drawing.Brushes]::Gold }
    $g.FillPolygon($color, [Drawing.Point[]]@((New-Object Drawing.Point 320, 60), (New-Object Drawing.Point 420, 180), (New-Object Drawing.Point 320, 340), (New-Object Drawing.Point 220, 180)))
    $g.Dispose(); $image.Save("$files\$one", $(if ($one -like '*.png') { [Drawing.Imaging.ImageFormat]::Png } else { [Drawing.Imaging.ImageFormat]::Jpeg }))
  }
  [IO.File]::WriteAllText("$files\plan.pdf", '%PDF-1.4 made up')
  [IO.File]::WriteAllText("$files\Überblick привет 🎁.txt", 'Saturday, ten o''clock')
  Tree $files
}

Part 'start' {
  $shell.MinimizeAll(); Start-Sleep -Seconds 1
  $script:process = Start-Process $App -PassThru -NoNewWindow -RedirectStandardOutput "C:\proof\client-$Mode.txt" -RedirectStandardError "C:\proof\client-$Mode-errors.txt" -ArgumentList '--root', $Root, '--sample', '--size', '900x671', '--scale', '1', '--theme', 'Day'
  foreach ($i in 1..240) { Start-Sleep -Milliseconds 500; $script:process.Refresh(); $w = [Win]::Of($script:process.Id) | Where-Object { $_.Owner -eq $zero -and $_.Class -ne 'ConsoleWindowClass' } | Select-Object -First 1; if ($w) { $script:main = $w.Handle; break } }
  "   window $($script:main) class '$($w.Class)' title '$($w.Title)'"
  Start-Sleep -Seconds 12
  $a = Window-Area $script:main; $c = Client-Area
  [Win]::SetWindowPos($script:main, $zero, 12, 8, 900 + $a.Width - $c.Width, 640 + $a.Height - $c.Height, 4) | Out-Null
  Start-Sleep -Seconds 3; Front
  "   the content is $((Client-Area).Width)x$((Client-Area).Height) at $((Client-Area).X),$((Client-Area).Y)"
  Screen 'start' -Small
}
if ($script:main -eq $zero) { 'the client has no window'; exit 1 }

$whole = Window-Area $script:main
$wait = if ($Mode -eq 'after') { 15 } else { 2 }

Part 'the paper clip, File' {
  Press 160 265; Start-Sleep -Seconds 4
  Press 331 614; Start-Sleep -Milliseconds 1500; Screen 'menu' -Small
  Press 380 613; $d = Wait-Dialog -seconds $wait; Describe $d; if (-not $d) { Screen 'no-dialog' -area $whole }
  if ($d) {
    Screen 'file-dialog-first' -Small
    Set-Name $d $files; Press-Button $d 1; Start-Sleep -Seconds 2
    "   listed: $(Listed $d)"; Screen 'file-dialog'
    Set-Name $d '"plan.pdf" "Überblick привет 🎁.txt"'; Press-Button $d 1; "   closed: $(Wait-Closed $d.Handle)"
  }
  Start-Sleep -Seconds 3; Screen 'files-chosen' -area $whole
  "   client's window enabled: $([Win]::IsWindowEnabled($script:main)), in front: $([Win]::GetForegroundWindow() -eq $script:main)"
  if (-not $d) { Press 449 338; Start-Sleep -Seconds 1; Screen 'closed' -Small }
}
Close-Dialogs

if ($Mode -eq 'after') {
  Part 'the paper clip, Photo' {
    Press 331 614; Start-Sleep -Milliseconds 1500
    Press 386 585; $d = Wait-Dialog; Describe $d
    if ($d) {
      Set-Name $d $files; Press-Button $d 1; Start-Sleep -Seconds 2
      "   listed: $(Listed $d)"; Screen 'photo-dialog' -Small
      Set-Name $d '"kite.png" "field.jpg"'; Press-Button $d 1; "   closed: $(Wait-Closed $d.Handle)"
    }
    Start-Sleep -Seconds 4; Screen 'photos-chosen' -area $whole
  }
  Close-Dialogs

  Part 'cancelling' {
    Press 840 90; Start-Sleep -Seconds 2
    $area = Client-Area; $area = New-Object Drawing.Rectangle ($area.X + 301), ($area.Y + 300), 598, 296; $old = Copy-Area $area
    Press 331 614; Start-Sleep -Milliseconds 1500; Press 380 613; $d = Wait-Dialog
    if ($d) { Press-Button $d 2; "   closed by Cancel: $(Wait-Closed $d.Handle)" } else { Describe $d }
    Press 840 90; Start-Sleep -Seconds 2
    "   points of the chat that differ after Cancel: $(Same $old (Copy-Area $area))"
  }
  Close-Dialogs

  Part 'the window while a dialog is open' {
    Press 160 195; Start-Sleep -Seconds 6
    Press 331 614; Start-Sleep -Milliseconds 1500; Press 380 613; $d = Wait-Dialog
    if ($d) {
      $shots = @(foreach ($i in 1..8) { [Win]::Print($script:main); Start-Sleep -Milliseconds 220 })
      $moved = @(foreach ($i in 1..7) { Same $shots[$i - 1] $shots[$i] })
      "   points that changed between eight pictures of the covered window: $($moved -join ', ')"
      Send-Picture 'covered' $shots[7] -Small
      [Win]::SetWindowPos($d.Handle, $zero, 540, 300, 480, 400, 0x14) | Out-Null; Start-Sleep -Milliseconds 700
      $c = Client-Area; $duck = New-Object Drawing.Rectangle ($c.X + 316), ($c.Y + 90), 180, 150
      $shots = @(foreach ($i in 1..8) { Copy-Area $duck; Start-Sleep -Milliseconds 220 })
      "   points that changed in the sticker beside the dialog: $((1..7 | ForEach-Object { Same $shots[$_ - 1] $shots[$_] }) -join ', ')"
      Screen 'beside' -Small
      Latency 3
      Press-Button $d 2; "   closed: $(Wait-Closed $d.Handle)"
    } else { Describe $d }
  }
  Close-Dialogs
}

Part 'Show Folder' {
  Close-Explorers; Press 160 545; Start-Sleep -Seconds 5; Screen 'noor' -Small
  Press 471 300; Latency 6; Start-Sleep -Seconds 2; Explorers; Screen 'show-folder'
}
if ($Mode -eq 'after') {
  Part 'Show Folder of another file in the folder that is already open' {
    Front; Press 458 401; Start-Sleep -Seconds 12; Front; Screen 'downloaded' -Small
    Press 458 401; Latency 4; Start-Sleep -Seconds 2; Explorers
    Tree $downloads
  }
}
Close-Explorers

Part 'Save As' {
  Front; $before = @(Get-ChildItem $downloads -Name)
  Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Screen 'message-menu' -Small
  Press 515 364; $d = Wait-Dialog -seconds $wait; Describe $d
  if ($d) {
    Screen 'save-dialog'
    "   suggested: '$((Name-Field $d).Title)'"
    Press-Button $d 1; "   closed: $(Wait-Closed $d.Handle)"; Start-Sleep -Seconds 3
    Front; Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Press 515 364; $d = Wait-Dialog
    Fill $d 'kept ✓ привет.txt'; "   closed: $(Wait-Closed $d.Handle)"
  }
  if ($d) { Start-Sleep -Seconds 3 }; Screen 'saved' -area $whole
  Close-Notice
  "   new in the download folder: $((Get-ChildItem $downloads -Name | Where-Object { $before -notcontains $_ }) -join ', ')"
}
if ($Mode -eq 'after') {
  Part 'Save As with a name that exists' {
    $kept = "$downloads\kept ✓ привет.txt"; $right = (Get-FileHash -LiteralPath $kept).Hash
    [IO.File]::WriteAllText($kept, 'changed by hand')
    foreach ($answer in 'No', 'Yes') {
      Front; Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Press 515 364; $d = Wait-Dialog
      Fill $d 'kept ✓ привет.txt'; $ask = Wait-Dialog @($d.Handle) 6
      if ($ask) { "   asks: '$($ask.Title)'"; if ($answer -eq 'No') { Screen 'replace' -Small } } else { '   does not ask' }
      if ($ask) { Press-Button $ask 0 $answer; Start-Sleep -Seconds 1 }
      if ($answer -eq 'No') { "   still open after No: $([bool](Dialogs | Where-Object { $_.Handle -eq $d.Handle }))"; Press-Button $d 2; "   closed by Cancel: $(Wait-Closed $d.Handle)" } else { "   closed: $(Wait-Closed $d.Handle)" }
      Start-Sleep -Seconds 2
      $now = Get-FileHash -LiteralPath $kept
      "   after ${answer}: $(if ($now.Hash -eq $right) { 'the file from the chat' } elseif ([IO.File]::ReadAllText($kept) -eq 'changed by hand') { 'the file is untouched' } else { 'something else' })"
    }
  }
}
Close-Dialogs

Part 'Save All Photos' {
  Front; Press 160 610; Start-Sleep -Seconds 6
  $a = Client-Area; [Win]::Wheel($a.X + 600, $a.Y + 300, $env:ALBUM_WHEEL); Start-Sleep -Seconds 3; Screen 'album' -Small
  $x, $y = $env:ALBUM_AT.Split(',') | ForEach-Object { [int]$_ }
  Press $x $y -Right; Start-Sleep -Milliseconds 1500; Screen 'album-menu' -Small
  $x, $y = $env:ALBUM_ITEM.Split(',') | ForEach-Object { [int]$_ }
  Press $x $y; $d = Wait-Dialog -seconds $wait; Describe $d
  if ($d) {
    Set-Name $d $album; Screen 'folder-dialog' -Small
    Press-Button $d 1; "   closed: $(Wait-Closed $d.Handle)"
  }
  if ($d) { Start-Sleep -Seconds 4 }; Screen 'album-saved' -area $whole
  Close-Notice
  '   saved:'; Tree $album
}
Close-Dialogs

if ($Mode -eq 'after') {
  Part 'a file on a network share' {
    $share = '\\localhost\C$\proof\share'; $real = 'C:\proof\share'
    foreach ($place in $real, 'C:\C$\proof\share', 'D:\C$\proof\share') {
      New-Item -ItemType Directory -Force $place | Out-Null
      [IO.File]::WriteAllText("$place\shared.txt", $(if ($place -eq $real) { 'from the share' } else { 'A WRONG LOCAL FILE' }))
    }
    [IO.File]::WriteAllText("$real\mapped.txt", 'behind a drive letter')
    net use Z: \\localhost\C$\proof | Out-Null
    Front; Press 160 195; Start-Sleep -Seconds 5
    foreach ($path in "$share\shared.txt", 'Z:\share\mapped.txt') {
      Press 331 614; Start-Sleep -Milliseconds 1500; Press 380 613; $d = Wait-Dialog
      if ($d) { Fill $d $path; "   $path chosen, closed: $(Wait-Closed $d.Handle)" } else { Describe $d }
      Start-Sleep -Seconds 4; Close-Dialogs; Close-Notice
    }
    Screen 'share-chosen' -Small; Waiting
    Front; Press 160 545; Start-Sleep -Seconds 5; Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Press 515 364; $d = Wait-Dialog
    if ($d) { Fill $d "$share\kept ✓.txt"; "   closed: $(Wait-Closed $d.Handle)" } else { Describe $d }
    Start-Sleep -Seconds 3
    Front; Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Press 515 364; $d = Wait-Dialog
    if ($d) {
      Fill $d 'Z:\share\mapped.txt'; $ask = Wait-Dialog @($d.Handle) 6
      if ($ask) { "   asks: '$($ask.Title)'"; Press-Button $ask 0 'Yes' } else { '   does not ask' }
      "   closed: $(Wait-Closed $d.Handle)"
    } else { Describe $d }
    Start-Sleep -Seconds 3; Screen 'share-saved' -Small
    '   on the share:'; Tree $real; '   at the wrong places:'; Tree 'C:\C$\proof\share'; Tree 'D:\C$\proof\share'
  }
  Close-Dialogs

  Part 'a path with more than 260 signs' {
    $steps = @(('deep folder ' * 9).Trim(), ('дальше ' * 18).Trim())
    $far = "$files\$($steps -join '\')"; $name = 'plan far away.txt'
    "   the path has $("$far\$name".Length) signs"
    [IO.File]::WriteAllText('C:\proof\far.py', "import os, sys`nfar = '\\\\?\\' + sys.argv[1]`nos.makedirs(far, exist_ok=True)`nopen(far + '\\' + sys.argv[2], 'w').write('far away')`n")
    python -X utf8 C:\proof\far.py $far $name
    Front; Press 160 195; Start-Sleep -Seconds 5
    Press 331 614; Start-Sleep -Milliseconds 1500; Press 380 613; $d = Wait-Dialog
    if ($d) {
      foreach ($step in @($files) + $steps) { Fill $d $step; Start-Sleep -Seconds 2 }
      "   listed: $(Listed $d)"; Screen 'far-dialog' -Small
      Fill $d $name; "   closed: $(Wait-Closed $d.Handle)"
    } else { Describe $d }
    Start-Sleep -Seconds 4; Screen 'far-chosen' -Small
    Waiting
    Close-Dialogs

    Front; Press 160 545; Start-Sleep -Seconds 5; Press 450 310 -Right; Start-Sleep -Milliseconds 1500; Press 515 364; $d = Wait-Dialog
    if ($d) {
      foreach ($step in @($files) + $steps) { Fill $d $step; Start-Sleep -Seconds 2 }
      Fill $d 'kept far away.txt'; "   closed: $(Wait-Closed $d.Handle)"
    } else { Describe $d }
    Start-Sleep -Seconds 3; Screen 'far-saved' -Small
    [IO.File]::WriteAllText('C:\proof\near.py', "import os, sys`nfar = '\\\\?\\' + sys.argv[1]`nfor name in sorted(os.listdir(far)): print('     there:', name, os.path.getsize(far + '\\' + name), 'bytes')`n")
    python -X utf8 C:\proof\near.py $far
  }
  Close-Dialogs
}

"   the client still runs: $(-not $script:process.HasExited)"
[Win]::PostMessage($script:main, 0x10, $zero, $zero) | Out-Null
Start-Sleep -Seconds 4
"   it ended after closing its window: $($script:process.HasExited)"
if (-not $script:process.HasExited) { Stop-Process -Id $script:process.Id -Force }
