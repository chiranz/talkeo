# Holds the real key, plays speech into the default microphone, and checks what lands in another app's text box.
# For test machines: it needs a virtual sound card that feeds the speakers into the microphone.
$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot/../.."
$out = Join-Path ([IO.Path]::GetTempPath()) "tinyflow-test-$([guid]::NewGuid())"
New-Item -ItemType Directory $out | Out-Null
$typed = "$out\typed.txt"; $log = "$out\log.txt"; $errors = "$out\errors.txt"
$recording = "$PWD\Tests\TinyFlowCoreTests\Fixtures\dictation.wav"

Add-Type -Namespace Test -Name Keys -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
'@
function Send-RightCtrl([bool]$Down) { [Test.Keys]::keybd_event(0xA3, 0x1D, $(if ($Down) { 1 } else { 3 }), [UIntPtr]::Zero) }
function Send-Escape { foreach ($flags in 0, 2) { [Test.Keys]::keybd_event(0x1B, 0x01, $flags, [UIntPtr]::Zero) } }
function Wait-For($What, $Seconds, $Condition) {
    $end = (Get-Date).AddSeconds($Seconds)
    while (-not (& $Condition)) {
        if ((Get-Date) -gt $end) { throw "timed out waiting for: $What" }
        Start-Sleep -Milliseconds 100
    }
}
function Read-Log { "$(Get-Content $log -Raw -ErrorAction SilentlyContinue)" }
function Read-Typed { "$(Get-Content $typed -Raw -ErrorAction SilentlyContinue)" }
function Get-ListeningCount { [regex]::Matches((Read-Log), 'listening').Count }

$window = Start-Process powershell -PassThru -ArgumentList '-STA', '-ExecutionPolicy', 'Bypass', '-File', "$PSScriptRoot\window.ps1", $typed
$app = $null
# The program behind the Start menu entry.
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Programs'))\TinyFlow.lnk")
try {
    Wait-For 'the text box' 30 { Test-Path $typed }
    $app = Start-Process $shortcut.TargetPath $shortcut.Arguments -PassThru -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError $errors
    Wait-For 'TinyFlow to start' 30 { (Read-Log) -match 'is running' }
    Start-Sleep 1
    $second = Start-Process $shortcut.TargetPath -PassThru -Wait -WindowStyle Hidden -RedirectStandardError "$out\second.txt"
    if ($second.ExitCode -ne 1 -or (Get-Content "$out\second.txt" -Raw) -notmatch 'already running') { throw 'a second copy started' }
    Set-Clipboard 'old clipboard'

    foreach ($round in 1, 2) {
        Send-RightCtrl $true
        Wait-For 'recording to start' 10 { (Get-ListeningCount) -eq $round }
        (New-Object Media.SoundPlayer $recording).PlaySync()
        Send-RightCtrl $false
        Wait-For "dictation $round in the text box" 30 { [regex]::Matches((Read-Typed), 'pull request').Count -eq $round }
    }
    Start-Sleep 2
    if ((Get-Clipboard -Raw).Trim() -ne 'old clipboard') { throw "the clipboard was not given back: $(Get-Clipboard -Raw)" }

    $before = Read-Typed
    Send-RightCtrl $true
    Wait-For 'the third recording to start' 10 { (Get-ListeningCount) -eq 3 }
    # With speech, or nothing would be typed even if Esc did not work.
    (New-Object Media.SoundPlayer $recording).PlaySync()
    Send-Escape
    Send-RightCtrl $false
    Start-Sleep 3
    if ((Read-Typed) -ne $before) { throw 'Esc did not cancel' }
    Write-Host 'PASS: two dictations pasted, clipboard given back, Esc cancels'
} finally {
    Write-Host "--- typed:`n$(Read-Typed)`n--- log:`n$(Read-Log)`n--- errors:`n$(Get-Content $errors -Raw -ErrorAction SilentlyContinue)"
    foreach ($process in $app, $window) { if ($process) { Stop-Process $process -Force -ErrorAction SilentlyContinue } }
}
