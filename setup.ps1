# Sets up TinyFlow on Windows: installs what is missing (after asking), downloads the speech model, builds,
# and adds TinyFlow to the Start menu.
#   powershell -ExecutionPolicy Bypass -File setup.ps1         ask before installing anything
#   powershell -ExecutionPolicy Bypass -File setup.ps1 -Yes    install without asking
param([switch]$Yes)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Stop-Setup($Message) { Write-Host "setup: $Message" -ForegroundColor Red; exit 1 }

function Confirm-Step($Message) {
    Write-Host $Message
    if ($Yes) { return }
    if ((Read-Host 'Continue? [y/N]') -notmatch '^[yY]') { Stop-Setup 'stopped; nothing was changed by this step' }
}

# Windows PowerShell does not stop when a program fails, so check each one.
function Invoke-Checked {
    $program, $rest = $args
    & $program @rest
    if ($LASTEXITCODE -ne 0) { Stop-Setup "this failed: $args" }
}

function Update-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
        [Environment]::GetEnvironmentVariable('Path', 'User') + ";$env:USERPROFILE\.cargo\bin"
}

function Test-Command($Name) { [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Install-Package($Id, $Why, $Extra) {
    if (-not (Test-Command winget)) { Stop-Setup "$Why Please install $Id yourself, then run setup again" }
    Confirm-Step "$Why This runs: winget install $Id"
    $options = @('install', '--exact', '--id', $Id, '--accept-package-agreements', '--accept-source-agreements')
    if ($Extra) { $options += @('--override', $Extra) }
    Invoke-Checked winget @options
    Update-Path
}

function Test-BuildTools {
    $finder = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (-not (Test-Path $finder)) { return $false }
    # Either the Intel/AMD or the ARM compiler will do; Rust picks the one it needs.
    [bool](& $finder -latest -products * -requiresAny -property installationPath `
        -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.Tools.ARM64)
}

# What TinyASR needs: more on Intel and AMD processors, where it uses newer instructions.
$RustMinor = if ("$env:PROCESSOR_ARCHITECTURE$env:PROCESSOR_ARCHITEW6432" -match 'ARM64') { 85 } else { 89 }

function Test-Rust {
    if (-not (Test-Command cargo)) { return $false }
    if ("$(cargo --version)" -notmatch '^cargo (\d+)\.(\d+)') { return $false }
    [int]$Matches[1] -gt 1 -or [int]$Matches[2] -ge $RustMinor
}

function Expand-GzipFile($From, $To) {
    $source = [IO.File]::OpenRead($From)
    $target = [IO.File]::Create($To)
    try {
        $gzip = New-Object IO.Compression.GZipStream($source, [IO.Compression.CompressionMode]::Decompress)
        $gzip.CopyTo($target)
    } finally { $target.Dispose(); $source.Dispose() }
}

# Same as fetch_tinyasr in scripts/common.sh.
function Get-TinyAsr {
    $commit = (Get-Content scripts/tinyasr-commit.txt -Raw).Trim()
    $marker = 'Vendor/tinyasr/COMMIT'
    if ((Test-Path $marker) -and (Get-Content $marker -Raw).Trim() -eq $commit -and
        (Test-Path Vendor/Models/en-ru-uk.tzf) -and (Test-Path Vendor/Models/silero_vad.onnx)) { return }
    Write-Host 'Downloading the speech engine and model (about 35 MB)...'
    $work = Join-Path ([IO.Path]::GetTempPath()) "tinyflow-$([guid]::NewGuid())"
    Invoke-Checked git init -q $work
    Invoke-Checked git -C $work remote add origin https://github.com/dkaraush/tinyasr.git
    Invoke-Checked git -C $work config remote.origin.promisor true
    Invoke-Checked git -C $work config remote.origin.partialclonefilter blob:none
    Invoke-Checked git -C $work sparse-checkout set --no-cone /Cargo.toml /src/ /include/ /LICENSE `
        /models/en-ru-uk.tzf.gz /models/silero_vad.onnx.gz
    Invoke-Checked git -C $work fetch -q --depth 1 --filter=blob:none origin $commit
    Invoke-Checked git -C $work checkout -q FETCH_HEAD
    New-Item -ItemType Directory -Force Vendor/Models | Out-Null
    foreach ($model in 'en-ru-uk.tzf', 'silero_vad.onnx') {
        Expand-GzipFile "$work/models/$model.gz" "$PSScriptRoot/Vendor/Models/$model"
    }
    if (Test-Path Vendor/tinyasr) { Remove-Item -Recurse -Force Vendor/tinyasr }
    New-Item -ItemType Directory Vendor/tinyasr | Out-Null
    foreach ($item in 'Cargo.toml', 'LICENSE', 'src', 'include') { Copy-Item -Recurse "$work/$item" Vendor/tinyasr/ }
    Copy-Item "$work/LICENSE" Vendor/TinyASR-LICENSE
    # Written last, so that an interrupted run starts over.
    Set-Content $marker $commit
    Remove-Item -Recurse -Force $work
}

Update-Path
if (-not (Test-Command git)) { Install-Package 'Git.Git' 'Git is needed to download the speech engine.' }
if (-not (Test-BuildTools)) {
    Install-Package 'Microsoft.VisualStudio.2022.BuildTools' 'The Microsoft C++ build tools are needed (a few GB).' `
        '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
}
if (-not (Test-Rust)) {
    if (Test-Command rustup) {
        Confirm-Step "Rust 1.$RustMinor or newer is needed. This runs: rustup update stable, and makes stable the default."
        Invoke-Checked rustup update stable
        Invoke-Checked rustup default stable
    } else {
        Install-Package 'Rustlang.Rustup' 'Rust is needed to build TinyFlow.'
    }
    if (-not (Test-Rust)) { Stop-Setup 'Rust was installed but is not found yet. Open a new PowerShell window and run setup again' }
}

Get-TinyAsr
# The folder is named, because the user's cargo settings can point elsewhere.
Invoke-Checked cargo build --release --locked --manifest-path desktop/Cargo.toml --target-dir desktop/target
if (Get-Process tinyflow -ErrorAction SilentlyContinue) { Stop-Setup 'TinyFlow is running. Close it, then run setup again' }
$app = "$env:LOCALAPPDATA\Programs\TinyFlow"
New-Item -ItemType Directory -Force "$app\models" | Out-Null
Copy-Item desktop/target/release/tinyflow.exe $app
Copy-Item Vendor/Models/* "$app\models"
Copy-Item Vendor/TinyASR-LICENSE $app
$shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut("$([Environment]::GetFolderPath('Programs'))\TinyFlow.lnk")
$shortcut.TargetPath = "$app\tinyflow.exe"
$shortcut.Arguments = '--window'
$shortcut.WorkingDirectory = $app
$shortcut.Description = 'Voice typing: hold a key, talk, let go'
$shortcut.Save()

Write-Host ''
Write-Host 'Ready. Open TinyFlow from the Start menu.'
