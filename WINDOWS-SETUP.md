# Windows setup and privacy

This guide covers the portable Windows x64 package. Use [the release table](README.md#releases) to choose a version and get its ZIP and SHA-256. The package includes `vodka-launcher.exe`, `vodka.exe`, and the files that go with that release.

## 1. Verify and extract

1. Download the ZIP from the link for your chosen version. In PowerShell, open your download folder and run:

   ```powershell
   (Get-FileHash -LiteralPath 'vodka-win64.zip' -Algorithm SHA256).Hash.ToLowerInvariant()
   ```

2. Compare the entire hash with the entry for that version. If it differs, discard the download and check that you selected the correct package.
3. Extract the whole ZIP to a writable, version-specific folder such as `C:\Games\VODKA\v0.9.2`. Keep the launcher beside the matching runtime. For an existing installation, close VODKA and back up the save and settings locations shown in the launcher before experimenting with another release.

## 2. Block outbound traffic before first launch

Start with a Windows Defender Firewall outbound block for `vodka-launcher.exe`. To cover the runtime as well, add the same kind of rule for the `vodka.exe` in that folder. Each rule applies to one executable at one full path. Add rules for a new folder when switching versions. Keep Windows Firewall enabled for your active network profile.

**Windows interface**

1. With VODKA closed, open **Windows Defender Firewall with Advanced Security** from Start.
2. Select **Outbound Rules → New Rule → Program**. Choose **This program path** and browse to `vodka-launcher.exe` in the extracted folder.
3. Choose **Block the connection**, select **Domain**, **Private**, and **Public**, and name the rule so you can identify its version and executable.
4. For runtime blocking, repeat with that folder’s `vodka.exe`. In **Outbound Rules**, open each new rule and confirm it is enabled, blocks the connection, and targets the intended path under **Programs and Services**. To undo a rule, right-click it and select **Disable Rule**.

**PowerShell alternative**

Open PowerShell as administrator. The example blocks the v0.9.2 launcher. Change the folder and rule name for another version. For the runtime, run it again with `vodka.exe` and a distinct rule name.

```powershell
$program = Get-Item -LiteralPath 'C:\Games\VODKA\v0.9.2\vodka-launcher.exe' -ErrorAction Stop
$ruleName = 'VODKA-v0.9.2-Launcher-Block-Outbound'

New-NetFirewallRule -Name $ruleName -DisplayName $ruleName `
    -Direction Outbound -Action Block -Enabled True -Profile Any -Program $program.FullName

$rule = Get-NetFirewallRule -PolicyStore ActiveStore -Name $ruleName
$rule | Format-List Name, Enabled, Direction, Action, Profile
$rule | Get-NetFirewallApplicationFilter | Format-List Program
```

To undo the example rule from an elevated PowerShell window, run `Disable-NetFirewallRule -Name 'VODKA-v0.9.2-Launcher-Block-Outbound'`. Use the exact rule name you assigned for each executable. [Microsoft Defender Firewall documentation](https://learn.microsoft.com/en-us/windows/security/operating-system-security/network-security/windows-firewall/) · [PowerShell firewall rule reference](https://learn.microsoft.com/en-us/powershell/module/netsecurity/new-netfirewallrule)

Blocking the launcher prevents its online update checks and built-in runtime downloads. Obtain any needed dependencies separately from their official publishers. In releases that expose **Install runtimes automatically** under **Settings → Launcher**, turn it off to avoid attempted downloads. This setting is separate from the firewall rule.

## 3. Configure and launch

1. Run `vodka-launcher.exe` from the extracted folder. If it reports that WebView2 is missing, install Microsoft’s Evergreen WebView2 Runtime. [Microsoft WebView2 download](https://developer.microsoft.com/en-us/microsoft-edge/webview2/#download)
2. Under **Settings → Launcher → Folders**, select the location of your existing compatible game files, if applicable. Review the save, settings, and cache paths before launching, especially if you already have another version installed. Menu labels can vary in older releases.
3. Start with a console profile in **Settings → Graphics**. Choose resolution and frame-rate limit in **Settings → Display**. Leave optional graphics features on their defaults until you have a baseline.
4. If the launcher offers **Shader preparation**, prepare shaders while the game is closed. Choose **Full** if available and you want to prepare pipelines in advance. Then select **Play**. Keep the existing cache until you have confirmed whether the release can reuse it.

## Setup prompt for Codex or Claude

```text
Help me set up a portable Windows x64 VODKA release from this repository.
Ask me which release I want and which local folder to use. Read the catalog
and Windows setup guide. Download the listed package from its mirror,
verify its SHA-256 against the exact release, and stop if it differs.
Extract to a new version-specific folder. Preserve existing saves, settings,
and shader caches. Before starting the launcher, show me the app-specific
outbound firewall rules for the launcher and optional runtime, and ask me
before applying them. Confirm the effective rules and their paths. Then help
me select folders and configure graphics and shader preparation in the
launcher. Keep usernames, local paths, save contents, and logs out of any
published files or messages.
```
