param([string]$App, [string]$Result, [string]$Data)
# The client against the test servers while the network adapter is switched off and on again, once with the network service and once without it (as on loom)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Lab -Name Window -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr window, int how);'
function Write-Step($text) { $line = "$((Get-Date).ToString('HH:mm:ss.fff')) -- $text"; Write-Host $line; $line | Out-File -Append -Encoding ascii "$Result\network-$mode-steps.txt" }
function Read-Lines($name) {
    $stream = [System.IO.File]::Open("$Result\network-$name.txt", 'Open', 'Read', 'ReadWrite')
    try { return @((New-Object System.IO.StreamReader $stream).ReadToEnd() -split "`r?`n" | Where-Object { $_ -match '^\d\d:\d\d:\d\d\.\d{3} (connection|network): ' }) } finally { $stream.Dispose() }
}
function Wait-Line($pattern, $after, $seconds) {
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $found = @(Read-Lines $mode | Select-Object -Skip $after | Where-Object { $_ -match $pattern })
        if ($found.Count) { return $found[0] }
        Start-Sleep -Milliseconds 50
    }
    return $null
}
function Get-Connections { @(Get-NetTCPConnection -OwningProcess $client.Id -State Established -ErrorAction SilentlyContinue | Where-Object RemotePort -ne 0).Count }
function Test-Server { $try = New-Object System.Net.Sockets.TcpClient; try { return $try.ConnectAsync('149.154.167.40', 443).Wait(400) } catch { return $false } finally { $try.Dispose() } }
function Save-Screen($name) {
    $size = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $picture = New-Object System.Drawing.Bitmap $size.Width, $size.Height
    [System.Drawing.Graphics]::FromImage($picture).CopyFromScreen(0, 0, 0, 0, $picture.Size)
    $picture.Save("$Result\network-$name.png")
}
function Start-Client($name, $options) { Start-Process $App -NoNewWindow -PassThru -RedirectStandardError "$Result\network-$name.txt" -RedirectStandardOutput "$Result\network-$name-out.txt" -ArgumentList (@('--root', "`"$Data-$name`"", '--size', '640x560') + $options) }
$adapters = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Select-Object -ExpandProperty InterfaceAlias -Unique)
if (-not $adapters.Count) { throw 'no way out' }
Get-NetAdapter | Format-Table Name, InterfaceDescription, Status | Out-String | Out-File -Encoding ascii "$Result\network-adapters.txt"
Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Format-Table | Out-String | Out-File -Append -Encoding ascii "$Result\network-adapters.txt"
$guard = Start-Process powershell -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-Command', '$count = 0; foreach ($turn in 1..60) { Start-Sleep 20; if (Get-NetAdapter | Where-Object Status -eq Disabled) { $count++ } else { $count = 0 }; if ($count -ge 3) { Get-NetAdapter | Where-Object Status -eq Disabled | Enable-NetAdapter -Confirm:$false; $count = 0 } }'
$client = $null; $sample = $null
try {
    foreach ($mode in 'on', 'off') {
        $env:LAB_NETWORK = $mode
        $client = Start-Client $mode @()
        $sample = Start-Client "sample-$mode" @('--sample', 'tg://user?id=3')
        Start-Sleep 3
        Write-Step "network service $mode, adapters $($adapters -join ', '); first state: $(Wait-Line 'connection: online' 0 90)"
        $client.Refresh()
        [void][Lab.Window]::ShowWindowAsync($client.MainWindowHandle, 6)
        Start-Sleep 8
        Save-Screen "$mode-there"
        foreach ($turn in 1..2) {
            $count = (Read-Lines $mode).Count
            Write-Step "the adapter is switched off ($(Get-Connections) open connections)"
            $adapters | ForEach-Object { Disable-NetAdapter -Name $_ -Confirm:$false }
            Write-Step 'it is off'
            Start-Sleep 5
            Write-Step "five seconds later: $(Get-Connections) open connections"
            if ($turn -eq 1) { Save-Screen "$mode-gone" }
            Start-Sleep 15
            Write-Step 'the adapter is switched on'
            $adapters | ForEach-Object { Enable-NetAdapter -Name $_ -Confirm:$false }
            $lines = (Read-Lines $mode).Count
            while (-not (Test-Server)) { Start-Sleep -Milliseconds 50 }
            Write-Step 'a connection of this script to the test server works'
            Write-Step "the client: $(Wait-Line 'connection: online' $count 90)"
            Start-Sleep 10
            Write-Step "ten seconds later: $(Get-Connections) open connections"
            if ($turn -eq 1) { Save-Screen "$mode-back" }
        }
        foreach ($one in $client, $sample) { if ($one) { Stop-Process -Id $one.Id -Force -ErrorAction SilentlyContinue } }
        $sample = $null
    }
} catch { Write-Step "stopped: $_"; throw } finally {
    $adapters | ForEach-Object { Enable-NetAdapter -Name $_ -Confirm:$false }
    foreach ($one in $client, $sample, $guard) { if ($one) { Stop-Process -Id $one.Id -Force -ErrorAction SilentlyContinue } }
}
