# Private WebView2 for VODKA v0.9.2

**Experimental • Windows x64 • PowerShell 5.1 or 7**  
[Read the script](VodkaIsolation.ps1) · [Review the tests](VodkaIsolation.Tests.ps1) · [MIT license](LICENSE-WebView2.txt)

**Leave the Windows copy of `msedgewebview2.exe` alone.** Blocking it can break network features in unrelated apps. This helper targets a dedicated Microsoft Fixed Version runtime inside one VODKA installation. It never changes the shared runtime, system proxy, firewall defaults, or global environment variables.

The [MIT license](LICENSE-WebView2.txt) covers the PowerShell scripts, menu launcher and this guide only. VODKA and Microsoft components are separate.

The script sets two WebView2 variables on the launcher process. Its children inherit those values. Firewall rules block outbound traffic on all profiles for these exact paths relative to the installation folder.

| Target | Relative path |
| --- | --- |
| Launcher | `vodka-launcher.exe` |
| Runtime | `vodka.exe` |
| Private WebView2 | `WebView2.Fixed\msedgewebview2.exe` |

**Limits.** Only those three paths are covered. Other programs, including an external browser, can still connect. The launcher can ignore the requested runtime. The child check happens after launch and cannot prevent a first connection or detect every later process. For guaranteed offline operation, use a separate environment with networking disabled. Keep antivirus protection enabled.

## Optional menu

Download or clone this repository to a trusted folder separate from VODKA. Keep [VodkaMenu.cmd](VodkaMenu.cmd), [VodkaMenu.ps1](VodkaMenu.ps1) and [VodkaIsolation.ps1](VodkaIsolation.ps1) together. Review all three before use. The menu requests `RemoteSigned` for its PowerShell process only. It does not change system policy. Follow your organization's rules. If Windows blocks downloaded scripts, stop and verify their source and contents. Avoid running scripts from shared or untrusted directories.

1. Verify the original ZIP and download the [Microsoft Fixed Version x64 CAB](https://developer.microsoft.com/en-us/microsoft-edge/webview2/#download). Keep its original filename. Use a fresh package from Microsoft. The script checks two Microsoft signatures after extraction, so a filename alone is insufficient.
2. Open **VodkaMenu.cmd** normally. Choose **1** to prepare the runtime and select the launcher and CAB. Confirm with **PREPARE**. This extracts the CAB inside the application directory, checks the files, and runs Plan. On Windows 10 it also grants the app-container permissions described below to the new runtime folder. It never replaces an existing runtime. A failed extraction may leave a local `WebView2-Setup-*` staging folder. If you already prepared the runtime, choose **2** for Plan.
3. Once Plan passes, right-click **VodkaMenu.cmd** and choose **Run as administrator**. Choose **1** and confirm **Install**. This window can only install or remove firewall rules. Close it when done.
4. Open the menu normally, choose **3** to check, then reopen and choose **4** to start. Do the first test offline. Always use this Start option. To undo, use **2** in the administrator menu and confirm **Remove** before deleting the app.

The menu asks for the launcher every time and saves no selection. Windows may remember file dialogs. The menu does not download packages or accept licenses. The procedure below offers the same controls without the menu.

## Set up once

1. [Verify the complete portable ZIP](README.md#verify-a-zip-on-windows) first. Use a clean, writable folder on a fixed local drive. Avoid junctions, symlinks, network drives, synced folders and shared installs. Close VODKA. Keep the application files outside your Git checkout.
2. Download the current **Fixed Version, x64** package from [Microsoft](https://developer.microsoft.com/en-us/microsoft-edge/webview2/#download). Extract the whole CAB with Windows `expand.exe` or an archive tool that preserves the layout. For example, in the download folder with just one matching package:

   ```powershell
   $cab = @(Get-ChildItem -File -Filter 'Microsoft.WebView2.FixedVersionRuntime.*.x64.cab')
   if ($cab.Count -ne 1) { throw 'Expected one Microsoft x64 Fixed Version CAB.' }
   $dest = New-Item -ItemType Directory -Path '.\WebView2-Unpacked' -ErrorAction Stop
   expand.exe $cab[0].FullName '-F:*' $dest.FullName
   if ($LASTEXITCODE -ne 0) { throw 'Extraction failed.' }
   ```

3. Move the entire extracted directory containing `msedgewebview2.exe` beside `vodka-launcher.exe` and rename that directory `WebView2.Fixed`. Keep all its DLLs and subdirectories. Only VODKA should use this copy. Do not point it at the shared Edge installation. Fixed Version needs manual security updates from Microsoft.
4. On **Windows 10** with Fixed Version 120 or newer, follow [Microsoft's AppContainer permission instructions](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution#the-fixed-version-runtime-distribution-mode). From the VODKA folder, grant read and execute access **only to the freshly extracted runtime folder**. Skip this step on Windows 11. Never grant these permissions to your application, profile or home directory.

   ```powershell
   icacls.exe '.\WebView2.Fixed' /grant '*S-1-15-2-2:(OI)(CI)(RX)'
   icacls.exe '.\WebView2.Fixed' /grant '*S-1-15-2-1:(OI)(CI)(RX)'
   ```

5. Review and save [VodkaIsolation.ps1](VodkaIsolation.ps1) in a separate trusted folder. Run the following commands from that script folder. Replace `..\VODKA` with your local application folder. Keep the same argument throughout. Use a normal PowerShell window unless indicated. Follow your organization's script policy.

## Check, install and start

**1. Preview without changes.** Plan checks the two v0.9.2 executable hashes, Microsoft signatures on the private browser and its main DLL, the runtime layout, local firewall policy and access to process information. A missing managed rule is normal before installation. If Windows PowerShell cannot inspect processes through CIM, run Plan and Start from a normal PowerShell 7 window. The helper can use the Parent property there without changing Windows permissions. If neither check works, do not launch. The hash check only covers the two VODKA executables. Keep verifying the ZIP separately.

```powershell
.\VodkaIsolation.ps1 -Mode Plan -AppDirectory '..\VODKA'
```

**2. Install the rules once** in an administrator PowerShell window. This never launches the app. Existing manual rules stay in place. Repeating Install skips matching rules and rejects conflicts. If creation fails, the script attempts to roll back the rules it just added.

```powershell
.\VodkaIsolation.ps1 -Mode Install -AppDirectory '..\VODKA'
```

**3. Close the administrator window.** Back in a normal shell, check the rules. In Windows Firewall with Advanced Security, confirm that all three `VODKA-Private-` outbound blocks target the expected folder and apply to Domain, Private and Public networks. On managed machines, effective policy can differ.

```powershell
.\VodkaIsolation.ps1 -Mode Check -AppDirectory '..\VODKA'
```

**4. Use Start every time.** Do the first test in an offline environment. Opening the launcher directly skips the private WebView2 settings. If you get an error, stop and investigate before reconnecting.

```powershell
.\VodkaIsolation.ps1 -Mode Start -AppDirectory '..\VODKA'
```

Start requires a normal user token. It looks for a direct WebView2 child under the new launcher for up to 20 seconds. If the path is wrong, unreadable or unconfirmed, it attempts to stop only the launcher it started. A helper may remain running. Check Task Manager before going online. The script never kills a shared WebView2 process. A separate browser profile can make launcher preferences look new.

## Remove the rules

Close the app and use an administrator window **before moving or deleting the installation folder**. Use the original directory. Rules are tied to that location.

```powershell
.\VodkaIsolation.ps1 -Mode Remove -AppDirectory '..\VODKA'
```

Remove checks the rule name, description and program path. It leaves manual rules, files, runtime folder permissions and the local browser profile in place. For a new folder, repeat the setup.

## Privacy and validation

The helper has no telemetry, uploads, downloads or persistent logs of its own. It publishes nothing. Windows stores full program paths in local firewall rules and may perform certificate checks. WebView2 can write cookies and cache to `WebView2.Profile`. Keep that folder private. Never post profiles, logs, local paths or unredacted screenshots in issues.

Run `.\VodkaIsolation.Tests.ps1` from the script folder to check rule construction, rollback, removal, process settings and child-path checks. Tests use in-memory rules and never start VODKA. They do not prove live traffic blocking. End-to-end launcher compatibility and effects on other apps still need a live test.

[Microsoft WebView2 environment options](https://learn.microsoft.com/en-us/microsoft-edge/webview2/reference/win32/webview2-idl#createcorewebview2environmentwithoptions) · [Windows Firewall rule properties](https://learn.microsoft.com/en-us/windows/win32/api/netfw/nn-netfw-inetfwrule)
