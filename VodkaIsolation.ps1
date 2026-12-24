#Requires -Version 5.1
# SPDX-License-Identifier: MIT
# Run from the v0.9.2 directory or supply -AppDirectory. See WEBVIEW2.md first.
[CmdletBinding()]
param(
    [ValidateSet('Plan','Install','Check','Start','Remove')]
    [string] $Mode = 'Plan',
    [string] $AppDirectory = (Get-Location).Path
)

function Test-VodkaAdmin {
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-VodkaLocalPath([string] $Path) {
    # Reject network paths, alternate streams, expansion tokens and aliases.
    if ($Path -notmatch '^[a-zA-Z]:\\' -or $Path.Substring(3) -match '[:%*?]' -or
        [IO.DriveInfo]::new($Path.Substring(0,3)).DriveType -ne [IO.DriveType]::Fixed) {
        throw 'Use a local fixed drive and a plain directory name.'
    }
    $node = $Path
    while ($node) {
        $item = Get-Item -LiteralPath $node -Force -ErrorAction Stop
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Junctions, symbolic links and other reparse points are unsupported.'
        }
        $node = [IO.Path]::GetDirectoryName($node)
    }
}

function Get-VodkaTargets([string] $Directory) {
    if ($Directory -match '^[\\/]{2}') { throw 'Use a local fixed drive and a plain directory name.' }
    $folder = Get-Item -LiteralPath $Directory -Force -ErrorAction Stop
    if ($folder -isnot [IO.DirectoryInfo] -or -not $folder.Parent) {
        throw 'Select the extracted application directory.'
    }
    $root = $folder.FullName.TrimEnd('\')
    Assert-VodkaLocalPath $root
    if ($root -match '\\(EdgeWebView|Edge\\Application)(\\|$)') {
        throw 'Do not select an installed browser directory.'
    }
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($root.ToUpperInvariant())
        $id = [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','').Substring(0,24)
    } finally { $hash.Dispose() }
    $paths = [ordered]@{
        'Launcher' = 'vodka-launcher.exe'
        'Runtime'  = 'vodka.exe'
        'WebView'  = 'WebView2.Fixed\msedgewebview2.exe'
    }
    foreach ($kind in $paths.Keys) {
        [pscustomobject]@{
            Kind = $kind
            Path = [IO.Path]::Combine($root,$paths[$kind])
            Name = "VODKA-Private-$id-$kind"
            Marker = 'VODKA Archive private WebView2 outbound rule v1'
        }
    }
}

function Assert-VodkaRelease($Targets) {
    # Derived from the Windows x64 portable ZIP documented in the archive.
    $expected = @{
        Launcher = '8494B6703596CBD0FC3E9E8FF5F7E90700C17421B4F497BA488239847042328A'
        Runtime  = '286FD48DE30C2EE1638CFD88CF37002E3E44A0B69317090CFB2F46845283426D'
    }
    foreach ($t in $Targets) {
        if ($t.Kind -eq 'WebView') { continue }
        if (-not [IO.File]::Exists($t.Path)) { throw 'Both v0.9.2 executables are required.' }
        Assert-VodkaLocalPath $t.Path
        if ((Get-FileHash -LiteralPath $t.Path -Algorithm SHA256).Hash -ne $expected[$t.Kind]) {
            throw 'Executable hash mismatch. Recheck the original portable v0.9.2 ZIP.'
        }
    }
}

function Assert-VodkaPrivateRuntime([string] $Browser) {
    $dir = [IO.Path]::GetDirectoryName($Browser)
    if ([IO.Path]::GetFileName($dir) -ne 'WebView2.Fixed' -or
        [IO.Path]::GetFileName($Browser) -ne 'msedgewebview2.exe') {
        throw 'Only the dedicated WebView2.Fixed subfolder is supported.'
    }
    Assert-VodkaRuntimeFiles $Browser
}

function Assert-VodkaRuntimeFiles([string] $Browser) {
    $dir = [IO.Path]::GetDirectoryName($Browser)
    if (-not [IO.File]::Exists($Browser)) { throw 'Dedicated runtime missing. See the Fixed Version setup guide.' }
    foreach ($file in @($Browser, [IO.Path]::Combine($dir,'msedge.dll'))) {
        Assert-VodkaLocalPath $file
        $sig = Get-AuthenticodeSignature -LiteralPath $file -ErrorAction Stop
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') {
            throw 'The WebView2 executable and DLL must have valid Microsoft signatures.'
        }
    }
    if (-not [IO.File]::Exists([IO.Path]::Combine($dir,'icudtl.dat')) -or
        -not [IO.Directory]::Exists([IO.Path]::Combine($dir,'locales'))) {
        throw 'Incomplete runtime. Extract the entire Microsoft Fixed Version package.'
    }
}

function Assert-VodkaPolicy($Policy) {
    foreach ($profile in 1,2,4) {
        if (-not $Policy.FirewallEnabled($profile)) { throw 'Enable all firewall profiles before continuing.' }
        if ($Policy.ExcludedInterfaces($profile)) { throw 'Review firewall interface exclusions first.' }
    }
    if ($Policy.LocalPolicyModifyState -ne 0) { throw 'Local firewall rules may be ineffective under this policy.' }
}

function Get-VodkaOwnedRule($Policy,$Target) {
    # Never adopt or remove another rule, even a matching block for this program.
    $found = @($Policy.Rules | Where-Object { $_.Name -eq $Target.Name })
    if ($found.Count -gt 1 -or ($found.Count -eq 1 -and
        ($found[0].Description -ne $Target.Marker -or $found[0].ApplicationName -ne $Target.Path))) {
        throw 'Firewall rule collision. Review existing rules manually.'
    }
    if ($found.Count -eq 1) { return $found[0] }
}

function Test-VodkaBlock($Rule,$Target) {
    return ($null -ne $Rule -and $Rule.Name -eq $Target.Name -and
        $Rule.Description -eq $Target.Marker -and $Rule.ApplicationName -eq $Target.Path -and
        $Rule.Enabled -and $Rule.Direction -eq 2 -and $Rule.Action -eq 0 -and
        ($Rule.Profiles -band 7) -eq 7 -and $Rule.Protocol -eq 256 -and
        $Rule.LocalAddresses -eq '*' -and $Rule.RemoteAddresses -eq '*' -and
        $Rule.InterfaceTypes -eq 'All' -and -not $Rule.Interfaces -and -not $Rule.ServiceName)
}

function New-VodkaBlock($Target) {
    $rule = New-Object -ComObject HNetCfg.FWRule
    $rule.Name = $Target.Name
    $rule.Description = $Target.Marker
    $rule.ApplicationName = $Target.Path
    $rule.Direction = 2           # outbound
    $rule.Protocol = 256          # any
    $rule.Profiles = 2147483647   # all
    $rule.Action = 0              # block
    $rule.Enabled = $true
    return $rule
}

function Assert-VodkaBlocks($Policy,$Targets) {
    Assert-VodkaPolicy $Policy
    foreach ($t in $Targets) {
        $rule = Get-VodkaOwnedRule $Policy $t
        if (-not (Test-VodkaBlock $rule $t)) { throw "Missing or incomplete $($t.Kind) block. Run Install or review the rules." }
    }
}

function Set-VodkaBlocks($Policy,$Targets,[switch] $Remove) {
    $pending = @()
    foreach ($t in $Targets) {
        $existing = Get-VodkaOwnedRule $Policy $t
        if ($Remove) {
            if ($existing) { $pending += $t }
        } elseif ($existing) {
            if (-not (Test-VodkaBlock $existing $t)) { throw 'An existing block was modified. Review it before reinstalling.' }
        } else { $pending += $t }
    }
    if ($Remove) {
        foreach ($t in $pending) {
            if (Get-VodkaOwnedRule $Policy $t) { $Policy.Rules.Remove($t.Name) }
            if (Get-VodkaOwnedRule $Policy $t) { throw 'Removal incomplete. Review the firewall.' }
        }
        return
    }
    Assert-VodkaPolicy $Policy
    $added = @()
    try {
        foreach ($t in $pending) {
            $rule = New-VodkaBlock $t
            if (-not (Test-VodkaBlock $rule $t)) { throw 'Invalid block definition.' }
            $Policy.Rules.Add($rule)
            $added += $t
        }
        Assert-VodkaBlocks $Policy $Targets
    } catch {
        foreach ($t in $added) {
            try { if (Get-VodkaOwnedRule $Policy $t) { $Policy.Rules.Remove($t.Name) } }
            catch { Write-Warning 'Rollback incomplete. Review the VODKA-Private rules.' }
        }
        throw 'Install failed. Check administrator privileges and firewall policy.'
    }
}

function New-VodkaStartInfo([string] $Launcher,[string] $Browser) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $Launcher
    $info.WorkingDirectory = [IO.Path]::GetDirectoryName($Launcher)
    $info.UseShellExecute = $false
    # Only this child and its descendants inherit these values.
    $info.EnvironmentVariables['WEBVIEW2_BROWSER_EXECUTABLE_FOLDER'] = [IO.Path]::GetDirectoryName($Browser)
    $info.EnvironmentVariables['WEBVIEW2_USER_DATA_FOLDER'] = [IO.Path]::Combine($info.WorkingDirectory,'WebView2.Profile')
    return $info
}

function Select-VodkaWebViewChild($Processes,[int] $LauncherId) {
    foreach ($view in $Processes) {
        if ($view.ProcessName -eq 'msedgewebview2' -and $view.Parent.Id -eq $LauncherId) {
            [pscustomobject]@{ ExecutablePath = $view.Path }
        }
    }
}

function Get-VodkaWebViewChild([int] $LauncherId) {
    # PowerShell 7 exposes Parent directly. Keep the CIM path for Windows PowerShell.
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $self = Get-Process -Id $PID -ErrorAction Stop
        if ($self.PSObject.Properties['Parent'] -and $self.Path -and $self.Parent.Id) {
            $views = @(Get-Process -Name 'msedgewebview2' -ErrorAction SilentlyContinue)
            Select-VodkaWebViewChild $views $LauncherId
            return
        }
    }
    Get-CimInstance -ClassName Win32_Process -Filter "Name='msedgewebview2.exe' AND ParentProcessId=$LauncherId" -ErrorAction Stop
}

function Confirm-VodkaWebView($Children,[string] $Browser) {
    if (-not $Children) { return $false }
    foreach ($child in $Children) {
        if ($child.ExecutablePath -ne $Browser) { throw 'Unexpected or unreadable WebView2 path.' }
    }
    return $true
}

function Start-VodkaPrivate($Targets) {
    if (Test-VodkaAdmin) { throw 'Use a non-elevated PowerShell window for Start.' }
    if (Get-Process -Name 'vodka-launcher','vodka' -ErrorAction SilentlyContinue) {
        throw 'Close any running VODKA instance first.'
    }
    try { $null = Get-VodkaWebViewChild $PID } catch { throw 'Cannot inspect child processes. Launch cancelled.' }
    $browser = $Targets[2].Path
    $info = New-VodkaStartInfo $Targets[0].Path $browser
    $profile = $info.EnvironmentVariables['WEBVIEW2_USER_DATA_FOLDER']
    if (Test-Path -LiteralPath $profile) { Assert-VodkaLocalPath $profile }
    $process = [Diagnostics.Process]::Start($info)
    $confirmed = $false
    try {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while (-not $process.HasExited -and $timer.Elapsed.TotalSeconds -lt 20) {
            $children = @(Get-VodkaWebViewChild $process.Id)
            if (Confirm-VodkaWebView $children $browser) {
                $confirmed = $true
                Write-Output 'Dedicated WebView2 child observed. This is a startup check only.'
                return
            }
            Start-Sleep -Milliseconds 300
        }
        throw 'Could not confirm a dedicated WebView2 child. Check the setup guide.'
    } finally {
        # Never terminate a shared browser or any unrelated process.
        if (-not $confirmed -and -not $process.HasExited) { $process.Kill() }
        $process.Dispose()
    }
}

function Invoke-VodkaIsolation([string] $Action,[string] $Directory) {
    $ErrorActionPreference = 'Stop'
    if ($env:OS -ne 'Windows_NT') { throw 'Windows is required.' }
    if ($Action -in 'Install','Remove' -and -not (Test-VodkaAdmin)) {
        throw 'Use an administrator PowerShell window only for Install or Remove.'
    }
    $targets = @(Get-VodkaTargets $Directory)
    $policy = New-Object -ComObject HNetCfg.FwPolicy2
    if ($Action -eq 'Remove') {
        Set-VodkaBlocks $policy $targets -Remove
        Write-Output 'No managed rules remain for this directory. Local files were kept.'
        return
    }
    Assert-VodkaRelease $targets
    Write-Output 'Both v0.9.2 executable hashes match the archive reference.'
    Assert-VodkaPolicy $policy
    if ($Action -eq 'Plan') {
        foreach ($t in $targets) {
            $present = Test-VodkaBlock (Get-VodkaOwnedRule $policy $t) $t
            Write-Output "$($t.Kind) managed block present = $present"
        }
    }
    Assert-VodkaPrivateRuntime $targets[2].Path
    if ($Action -eq 'Plan') {
        try { $null = Get-VodkaWebViewChild $PID } catch { throw 'Cannot inspect child processes. Check process permissions or try PowerShell 7.' }
        Write-Output 'Preflight passed. No changes made.'
        return
    }
    if ($Action -eq 'Install') { Set-VodkaBlocks $policy $targets }
    Assert-VodkaBlocks $policy $targets
    Write-Output 'All three outbound rules are present. Network isolation is not guaranteed.'
    if ($Action -eq 'Start') { Start-VodkaPrivate $targets }
}

# Dot-sourcing for the offline tests only defines functions.
if ($MyInvocation.InvocationName -ne '.') {
    try { Invoke-VodkaIsolation $Mode $AppDirectory }
    catch {
        $message = 'Operation stopped. Check paths, access rights and the setup guide.'
        if ($_.FullyQualifiedErrorId -eq $_.Exception.Message -and $_.Exception.Message -notmatch '[/\\]') {
            $message = $_.Exception.Message
        }
        [Console]::Error.WriteLine($message)
        exit 1
    }
}
