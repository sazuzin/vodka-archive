#Requires -Version 5.1
# SPDX-License-Identifier: MIT
# Tests use unregistered firewall objects and an in-memory collection.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'VodkaIsolation.ps1')
$script:passed = 0

function Confirm-VodkaTest([bool] $Condition,[string] $Label) {
    if (-not $Condition) { throw "FAILED - $Label" }
    $script:passed++
    Write-Output "PASS - $Label"
}

function Confirm-VodkaRejection([scriptblock] $Operation,[string] $Expected) {
    $reason = ''
    try { $null = & $Operation } catch { $reason = $_.Exception.Message }
    Confirm-VodkaTest ($reason -like "*$Expected*") "reject $Expected"
}

function New-VodkaTestPolicy {
    $list = [Collections.ArrayList]::new()
    Add-Member -MemberType NoteProperty -Name FailAt -Value -1 -InputObject $list
    Add-Member -InputObject $list -MemberType ScriptMethod -Name Add -Force -Value {
        param($Rule)
        if ($this.Count -eq $this.FailAt) { throw 'Simulated failure' }
        $this.Insert($this.Count,$Rule)
    }
    Add-Member -InputObject $list -MemberType ScriptMethod -Name Remove -Force -Value {
        param($RuleName)
        for ($i=0; $i -lt $this.Count; $i++) {
            if ($this[$i].Name -eq $RuleName) { $this.RemoveAt($i); return }
        }
        throw 'Unknown rule'
    }
    $fake = [pscustomobject]@{ Rules=$list; LocalPolicyModifyState=0; Disabled=0; Excluded=$false }
    $fake | Add-Member -MemberType ScriptMethod -Name FirewallEnabled -Value { param($n) $n -ne $this.Disabled }
    $fake | Add-Member -MemberType ScriptMethod -Name ExcludedInterfaces -Value { param($n) $this.Excluded }
    return $fake
}

$targets = @(Get-VodkaTargets $PSScriptRoot)
Confirm-VodkaTest ($targets.Count -eq 3) 'exactly three targets'
Confirm-VodkaTest ($targets[2].Path -eq (Join-Path $PSScriptRoot 'WebView2.Fixed\msedgewebview2.exe')) 'private runtime path only'
Confirm-VodkaTest ($targets[0].Name -notmatch '[\\/]') 'rule names contain no path'
Confirm-VodkaRejection { Assert-VodkaPrivateRuntime (Join-Path $PSScriptRoot 'msedgewebview2.exe') } 'dedicated WebView2.Fixed'
Confirm-VodkaRejection { Assert-VodkaLocalPath '\\server\share\test' } 'local fixed drive'
$before = $env:WEBVIEW2_BROWSER_EXECUTABLE_FOLDER
$profileBefore = $env:WEBVIEW2_USER_DATA_FOLDER
$info = New-VodkaStartInfo $targets[0].Path $targets[2].Path
Confirm-VodkaTest ($info.EnvironmentVariables['WEBVIEW2_BROWSER_EXECUTABLE_FOLDER'] -eq (Join-Path $PSScriptRoot 'WebView2.Fixed')) 'private runtime in child'
Confirm-VodkaTest ($info.EnvironmentVariables['WEBVIEW2_USER_DATA_FOLDER'] -eq (Join-Path $PSScriptRoot 'WebView2.Profile')) 'private child profile'
Confirm-VodkaTest ($before -eq $env:WEBVIEW2_BROWSER_EXECUTABLE_FOLDER -and $profileBefore -eq $env:WEBVIEW2_USER_DATA_FOLDER) 'parent environment unchanged'
Confirm-VodkaTest (-not $info.UseShellExecute -and $info.FileName -eq $targets[0].Path) 'direct child launch configuration'

$sample = @(
    [pscustomobject]@{ ProcessName='msedgewebview2'; Parent=@{Id=17}; Path=$targets[2].Path }
    [pscustomobject]@{ ProcessName='msedgewebview2'; Parent=@{Id=99}; Path='other' }
    [pscustomobject]@{ ProcessName='another'; Parent=@{Id=17}; Path='unrelated' }
    [pscustomobject]@{ ProcessName='msedgewebview2'; Parent=$null; Path='unknown' }
)
$selected = @(Select-VodkaWebViewChild $sample 17)
Confirm-VodkaTest ($selected.Count -eq 1 -and $selected[0].ExecutablePath -eq $targets[2].Path) 'ignore unrelated WebView2 processes'
Confirm-VodkaTest (@(Select-VodkaWebViewChild $sample 123).Count -eq 0) 'no match for another launcher'
Confirm-VodkaTest (@(Select-VodkaWebViewChild @() 17).Count -eq 0) 'empty process list'
$validChild = [pscustomobject]@{ ExecutablePath=$targets[2].Path }
$otherChild = [pscustomobject]@{ ExecutablePath=(Join-Path $PSScriptRoot 'shared\msedgewebview2.exe') }
$unknownChild = [pscustomobject]@{ ExecutablePath=$null }
Confirm-VodkaTest (Confirm-VodkaWebView @($validChild) $targets[2].Path) 'dedicated child confirmed'
Confirm-VodkaTest (-not (Confirm-VodkaWebView @() $targets[2].Path)) 'empty list cannot verify runtime'
Confirm-VodkaRejection { Confirm-VodkaWebView @($validChild,$otherChild) $targets[2].Path } 'Unexpected'
Confirm-VodkaRejection { Confirm-VodkaWebView @($unknownChild) $targets[2].Path } 'unreadable'
Confirm-VodkaRejection { Get-VodkaTargets '\\server\share\test' } 'local fixed drive'

$fake = New-VodkaTestPolicy
$unrelated = [pscustomobject]@{ Name='User rule'; ApplicationName=$targets[0].Path }
$fake.Rules.Add($unrelated)
Set-VodkaBlocks $fake $targets
Confirm-VodkaTest ($fake.Rules.Count -eq 4) 'install alongside an existing rule'
Set-VodkaBlocks $fake $targets
Confirm-VodkaTest ($fake.Rules.Count -eq 4) 'repeated install adds nothing'
foreach ($target in $targets) {
    Confirm-VodkaTest (Test-VodkaBlock (Get-VodkaOwnedRule $fake $target) $target) "all-profile outbound block for $($target.Kind)"
}
$fake.Rules[1].Enabled=$false
Confirm-VodkaRejection { Assert-VodkaBlocks $fake $targets } 'Missing or incomplete'
$fake.Rules[1].Enabled=$true
$fake.Rules[1].RemoteAddresses='127.0.0.1'
Confirm-VodkaRejection { Set-VodkaBlocks $fake $targets } 'modified'
$fake.Rules[1].RemoteAddresses='*'
$fake.Rules[2].Description='Someone else'
Confirm-VodkaRejection { Set-VodkaBlocks $fake $targets -Remove } 'collision'
Confirm-VodkaTest ($fake.Rules.Count -eq 4) 'collision stops removal before any edits'
$fake.Rules[2].Description=$targets[1].Marker
Set-VodkaBlocks $fake $targets -Remove
Set-VodkaBlocks $fake $targets -Remove
Confirm-VodkaTest ($fake.Rules.Count -eq 1 -and $fake.Rules[0] -eq $unrelated) 'manual rule survives repeated removal'

$fake.Rules.FailAt=2
Confirm-VodkaRejection { Set-VodkaBlocks $fake $targets } 'Install failed'
Confirm-VodkaTest ($fake.Rules.Count -eq 1 -and $fake.Rules[0] -eq $unrelated) 'rollback preserves existing rules'
$fake.Disabled=2
Confirm-VodkaRejection { Set-VodkaBlocks $fake $targets } 'Enable all'
$fake.Disabled=0
$fake.Excluded=$true
Confirm-VodkaRejection { Assert-VodkaPolicy $fake } 'exclusions'
$fake.Excluded=$false
$fake.LocalPolicyModifyState=1
Confirm-VodkaRejection { Assert-VodkaPolicy $fake } 'ineffective'
. (Join-Path $PSScriptRoot 'VodkaMenu.ps1') -TestMenu
Confirm-VodkaRejection { Get-VodkaCabFolder $PSScriptRoot } 'Unexpected CAB layout'
Confirm-VodkaRejection { Assert-VodkaRuntimeFiles (Join-Path $PSScriptRoot 'missing.exe') } 'Dedicated runtime missing'
Write-Output "$script:passed checks passed. No firewall changes or app launches."
