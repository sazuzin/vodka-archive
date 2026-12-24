#Requires -Version 5.1
# SPDX-License-Identifier: MIT
# Optional interactive front end. All selections stay on this machine.
[CmdletBinding()]
param([switch] $TestMenu)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'VodkaIsolation.ps1')

function Select-VodkaLocalFile([string] $Title,[string] $Filter) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = [Windows.Forms.OpenFileDialog]::new()
    try {
        $picker.Title = $Title
        $picker.Filter = $Filter
        $picker.CheckFileExists = $true
        $picker.RestoreDirectory = $true
        if ($picker.PSObject.Properties['AddToRecent']) { $picker.AddToRecent = $false }
        if ($picker.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { throw 'Cancelled.' }
        return $picker.FileName
    } finally { $picker.Dispose() }
}

function Get-VodkaCabFolder([string] $Stage) {
    $items = @(Get-ChildItem -LiteralPath $Stage -Force)
    if ([IO.File]::Exists([IO.Path]::Combine($Stage,'msedgewebview2.exe'))) { return $Stage }
    if ($items.Count -eq 1 -and $items[0].PSIsContainer -and
        $items[0].Name -match '^Microsoft\.WebView2\.FixedVersionRuntime\.[0-9.]+\.x64$' -and
        -not ($items[0].Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        return $items[0].FullName
    }
    throw 'Unexpected CAB layout. Follow the manual steps in WEBVIEW2.md.'
}

function Install-VodkaFixedFiles([string] $Directory,[string] $Package) {
    if (Test-VodkaAdmin) { throw 'Use a normal window to prepare files.' }
    $targets = @(Get-VodkaTargets $Directory)
    Assert-VodkaRelease $targets
    Assert-VodkaLocalPath $Package
    if ([IO.Path]::GetFileName($Package) -notmatch '^Microsoft\.WebView2\.FixedVersionRuntime\.[0-9.]+\.x64\.cab$') {
        throw 'Select an official Microsoft Fixed Version x64 CAB with its original filename.'
    }
    $dest = [IO.Path]::GetDirectoryName($targets[2].Path)
    if (Test-Path -LiteralPath $dest) { throw 'WebView2.Fixed already exists. No files replaced.' }
    $stage = [IO.Path]::Combine($Directory,('WebView2-Setup-' + [guid]::NewGuid().ToString('N')))
    $null = New-Item -Path $stage -ItemType Directory -ErrorAction Stop
    $system = [Environment]::SystemDirectory
    & (Join-Path $system 'expand.exe') $Package '-F:*' $stage | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cabinet extraction failed.' }
    $src = Get-VodkaCabFolder $stage
    Assert-VodkaLocalPath $src
    $candidate = [IO.Path]::Combine($src,'msedgewebview2.exe')
    Assert-VodkaRuntimeFiles $candidate
    # Both folders are on the same local volume. Directory.Move refuses overwrites.
    [IO.Directory]::Move($src,$dest)
    if ($src -ne $stage) { [IO.Directory]::Delete($stage,$false) }
    Assert-VodkaPrivateRuntime $targets[2].Path
    if ([Environment]::OSVersion.Version.Build -lt 22000) {
        # Microsoft requires app-container read/execute on Win10. Scope it to the new runtime.
        foreach ($sid in '*S-1-15-2-2:(OI)(CI)(RX)','*S-1-15-2-1:(OI)(CI)(RX)') {
            & (Join-Path $system 'icacls.exe') $dest /grant $sid | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Check the Windows 10 runtime permissions in WEBVIEW2.md.' }
        }
    }
    Write-Output 'Private runtime prepared. No firewall rules changed.'
}

if ($TestMenu) { return }
try {
    if (Test-VodkaAdmin) {
        Write-Output 'Administrator mode. Only firewall changes are available.'
        Write-Output '[1] Install blocks    [2] Remove managed blocks    [Enter] Cancel'
        $choice = Read-Host 'Select'
        $action = switch ($choice) { '1' { 'Install' } '2' { 'Remove' } default { return } }
    } else {
        Write-Output 'Normal mode. For Install or Remove, right-click VodkaMenu.cmd and run as administrator.'
        Write-Output '[1] Prepare Microsoft CAB    [2] Plan    [3] Check rules    [4] Start    [Enter] Cancel'
        $choice = Read-Host 'Select'
        $action = switch ($choice) { '1' { 'Prepare' } '2' { 'Plan' } '3' { 'Check' } '4' { 'Start' } default { return } }
    }
    if (-not $action) { return }
    $launcher = Select-VodkaLocalFile 'Select the portable v0.9.2 launcher' 'VODKA launcher|vodka-launcher.exe'
    if ([IO.Path]::GetFileName($launcher) -ne 'vodka-launcher.exe') { throw 'Unexpected filename.' }
    $directory = [IO.Path]::GetDirectoryName($launcher)
    if ($action -eq 'Prepare') {
        Write-Output 'Choose only a fresh x64 Fixed Version CAB downloaded from Microsoft.'
        Write-Output 'Windows 10 also grants app containers read/execute access to the new runtime folder.'
        $cab = Select-VodkaLocalFile 'Select the Microsoft Fixed Version x64 CAB' 'Fixed Version|Microsoft.WebView2.FixedVersionRuntime.*.x64.cab'
        if ((Read-Host 'Type PREPARE to extract beside the selected launcher') -ne 'PREPARE') { return }
        Install-VodkaFixedFiles $directory $cab
        $action = 'Plan'
    }
    if ($action -in 'Install','Remove') {
        if ((Read-Host "Type $action to confirm the firewall operation") -ne $action) { return }
    }
    Invoke-VodkaIsolation $action $directory
} catch {
    if ($_.FullyQualifiedErrorId -eq $_.Exception.Message -and $_.Exception.Message -notmatch '[/\\]') {
        [Console]::Error.WriteLine($_.Exception.Message)
    } else { [Console]::Error.WriteLine('Operation stopped. See WEBVIEW2.md and check local permissions.') }
    exit 1
}
