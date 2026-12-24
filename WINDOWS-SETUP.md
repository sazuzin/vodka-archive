# Windows setup and privacy

This guide covers the portable Windows x64 package. Use [the release table](README.md#releases) to choose a version and get its ZIP and SHA-256. The package includes `vodka-launcher.exe`, `vodka.exe`, and the files that go with that release.

## 1. Verify and extract

1. Download the ZIP from the link for your chosen version. In PowerShell, open your download folder and run:

   ```powershell
   (Get-FileHash -LiteralPath 'vodka-win64.zip' -Algorithm SHA256).Hash.ToLowerInvariant()
   ```

2. Compare the entire hash with the archived entry for that exact version in the [release table](README.md#releases). Use a reference recorded separately from the download. A host that serves a modified ZIP can also serve a matching checksum. Stop if the hash differs or the reference is missing.
3. Extract the whole ZIP to a writable, version-specific folder such as `.\VODKA\v0.9.2`. Keep the launcher beside the matching runtime. For an existing installation, close VODKA and back up the save and settings locations shown in the launcher before experimenting with another release.

## 2. Block outbound traffic before first launch

GitHub took down the original project repository. Archived launchers can still have old update or download addresses built in. If one of those domains expires or changes hands, a new operator could redirect requests, serve a different file, or receive connection data from clients that still use the old address. This is a general risk with abandoned software and its infrastructure. [Original project takedown notice](https://github.com/github/dmca/blob/master/2026/12/2026-12-22-take-two.md) · [ICANN guidance on expired domains](https://www.icann.org/resources/pages/lost-domain-names)

After verifying the ZIP, add a Windows Defender Firewall outbound block for **both** executables in the extracted folder before opening either one. Apply a separate rule to the launcher and the runtime. Each rule covers one full executable path, so add rules for a new folder when switching versions. Keep Windows Firewall enabled for your active network profile. If you need the entire session offline, disconnect the network while VODKA is running. Helper processes can have separate network access.

**Using WebView2?** Do not block the shared `msedgewebview2.exe`. A system-wide block can affect unrelated apps. For the v0.9.2 portable ZIP, the optional [private WebView2 guide](WEBVIEW2.md) covers a dedicated runtime and a third outbound rule. If you choose this experimental setup, use the guide instead of the two manual rules below and always launch through its Start mode.

**Windows interface**

1. With VODKA closed, open **Windows Defender Firewall with Advanced Security** from Start.
2. Select **Outbound Rules → New Rule → Program**. Choose **This program path** and browse to `vodka-launcher.exe` in the extracted folder.
3. Choose **Block the connection**, select **Domain**, **Private**, and **Public**, and name the rule so you can identify its version and executable.
4. Repeat for the runtime in the same folder, `vodka.exe`. In **Outbound Rules**, open each new rule and confirm it is enabled, blocks the connection, and targets the intended path under **Programs and Services**. To undo a rule, right-click it and select **Disable Rule**.

**PowerShell alternative**

Open PowerShell as administrator. From the extracted folder, the example blocks the v0.9.2 launcher. Change the folder and rule name for another version. For the runtime, run it again with `vodka.exe` and a distinct rule name.

```powershell
$program = Get-Item -LiteralPath '.\vodka-launcher.exe' -ErrorAction Stop
$ruleName = 'VODKA-v0.9.2-Launcher-Block-Outbound'

New-NetFirewallRule -Name $ruleName -DisplayName $ruleName `
    -Direction Outbound -Action Block -Enabled True -Profile Any -Program $program.FullName

$rule = Get-NetFirewallRule -PolicyStore ActiveStore -Name $ruleName
$rule | Format-List Name, Enabled, Direction, Action, Profile
$rule | Get-NetFirewallApplicationFilter | Format-List Program
```

To undo the example rule from an elevated PowerShell window, run `Disable-NetFirewallRule -Name 'VODKA-v0.9.2-Launcher-Block-Outbound'`. Use the exact rule name you assigned for each executable. [Microsoft Defender Firewall documentation](https://learn.microsoft.com/en-us/windows/security/operating-system-security/network-security/windows-firewall/) · [PowerShell firewall rule reference](https://learn.microsoft.com/en-us/powershell/module/netsecurity/new-netfirewallrule)

The launcher rule blocks direct outbound connections from that executable. Separate processes can still reach the network. Leave it blocked and use manually verified ZIPs to change versions. Obtain any needed dependencies separately from their official publishers. In releases that expose **Install runtimes automatically** under **Settings → Launcher**, turn it off to avoid attempted downloads. This setting is separate from the firewall rule.

## 3. Configure and launch

1. For a private runtime, follow [Start](WEBVIEW2.md#check-install-and-start) instead of opening the launcher directly. For a standard setup, run `vodka-launcher.exe` from the extracted folder. If it reports that WebView2 is missing, install Microsoft’s Evergreen WebView2 Runtime. [Microsoft WebView2 download](https://developer.microsoft.com/en-us/microsoft-edge/webview2/#download)
2. Under **Settings → Launcher → Folders**, select the location of your existing compatible game files, if applicable. Review the save, settings, and cache paths before launching, especially if you already have another version installed. Menu labels can vary in older releases.
3. Start with a console profile in **Settings → Graphics**. Choose resolution and frame-rate limit in **Settings → Display**. Leave optional graphics features on their defaults until you have a baseline.
4. If the launcher offers **Shader preparation**, prepare shaders while the game is closed. Choose **Full** if available and you want to prepare pipelines in advance. Then select **Play**. Keep the existing cache until you have confirmed whether the release can reuse it.

## Setup prompt for Codex or Claude

```text
Help me set up a portable Windows x64 VODKA release from this repository.
Ask me which release I want and which local folder to use. Read the catalog
and Windows setup guide. Download the listed package from its mirror.
Compare its SHA-256 with the archived hash for that exact release and stop
if the hash differs or is missing.
Extract to a new version-specific folder. Preserve existing saves, settings,
and shader caches. Before launching, show me the outbound firewall rules
for both executables and ask me before applying them. Never block the shared
WebView2 runtime. If using the optional private runtime, follow WEBVIEW2.md
and use its Start mode for every launch. Confirm the effective
rules and paths and leave the built-in updater unused. Then help
me select folders and configure graphics and shader preparation in the
launcher. Keep usernames, local paths, save contents, and logs out of any
published files or messages.
```
