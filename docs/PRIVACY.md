# Check it yourself: Nogrammerly makes no network calls

Nogrammerly's promise is that what you type never leaves your device. You don't have to take that on trust. Here is how to watch it yourself.

## Mac

Nogrammerly runs as two processes: the app (`Nogrammerly`) and, from version 1.5, the Harper grammar checker it starts as a helper (`harper-ls`). Harper talks to the app over a local pipe, not a network socket.

### Quick check in Terminal

With the default settings (automatic update checks off, and without clicking **Check for Updates…** during the test), type something in any app, then run:

```sh
lsof -i -a -c Nogrammerly
lsof -i -a -c harper-ls
```

`lsof -i` lists open network connections and `-c` limits it to one process name. **Both commands print nothing**, which means neither process has a network socket open. (`lsof` exits with status 1 when it finds nothing; that is expected.)

`lsof` is a snapshot of the connections open at that moment. To watch over time, run `nettop -P -n` and keep typing. `nettop` lists every process that sends or receives data. Nogrammerly and `harper-ls` never appear in it.

### With a firewall app

Install a network monitor such as [LuLu](https://objective-see.org/products/lulu.html) (free, open source) or [Little Snitch](https://www.obdev.at/products/littlesnitch/), then use Nogrammerly normally, including **Rewrite**. Neither process ever asks to connect.

### What you may see that isn't Nogrammerly

- **Apple Intelligence model downloads.** macOS downloads and updates the on-device language model itself. That traffic comes from system processes, not from Nogrammerly, and happens whether or not Nogrammerly is installed.
- **Spell checking.** Apple's spell checker runs in a local system service (`AppleSpell`). It works offline.
- **Checking for a new version.** On macOS, automatic update checks are **off by default** (`SUEnableAutomaticChecks = false`), so Nogrammerly makes zero network calls on a fresh install. If you click **Check for Updates…** or turn on **Check for updates automatically** in **Settings**, [Sparkle](https://sparkle-project.org/) fetches `appcast.xml` and signed release archives from GitHub Releases only. No text or telemetry is sent. You can also download updates manually from the [releases page](https://github.com/gaurabh-pei/nogrammerly/releases).

Tested on 12 Dec 2026 with Nogrammerly 1.5.1 (with Harper) on macOS 27.2: `lsof` found no sockets for either process, and a 12-second `nettop` sample while editing showed neither of them.

## Windows

1. Open **Resource Monitor**: press Win + R, type `resmon`, press Enter.
2. Open the **Network** tab and tick `Nogrammerly.exe` in **Processes with Network Activity**. If it isn't listed there, it has had no recent network activity.
3. Leave Resource Monitor open while you type and rewrite text in another app, and watch **Network Activity** and **TCP Connections**. Nothing appears for `Nogrammerly.exe`.

Resource Monitor shows what happens while it is open, so keep it running as you work rather than checking once afterwards. For a quick snapshot in PowerShell, check both TCP and UDP:

```powershell
$id = (Get-Process Nogrammerly).Id
Get-NetTCPConnection -OwningProcess $id -ErrorAction SilentlyContinue
Get-NetUDPEndpoint -OwningProcess $id -ErrorAction SilentlyContinue
```

Both print nothing. A snapshot only shows connections open at that moment, which is why the Resource Monitor check above is the better one.

**Phi Silica**, the on-device model on Copilot+ PCs, is part of Windows. If you choose **Set up on-device AI…** in Nogrammerly's tray menu, Nogrammerly asks Windows to make the model ready, and Windows may then download it. That download is Windows fetching its own model from Microsoft; none of your text is part of it. Windows can also download or update the model on its own.

> The Windows steps have not yet been run by a maintainer on real hardware. If you try them, please report what you see in [#22](https://github.com/gaurabh-pei/nogrammerly/issues/22).

## iPhone and iPad

The Nogrammerly keyboard doesn't ask for **Full Access** (`RequestsOpenAccess` is `false` in its [Info.plist](../iOS/Keyboard/Info.plist)). Without Full Access, iOS itself blocks a keyboard from the network. You can confirm this in **Settings › General › Keyboard › Keyboards › Nogrammerly**: there is no **Allow Full Access** switch to turn on.

Apple explains the rule in [Configuring open access for a custom keyboard](https://developer.apple.com/documentation/uikit/keyboards_and_input/creating_a_custom_keyboard/configuring_open_access_for_a_custom_keyboard), which describes what a keyboard can do without open access.

## Read the code

Nogrammerly is open source (MIT). Its own code has no networking code and no analytics SDK. To confirm, search the repository for `URLSession`, `NWConnection` or `HttpClient`. The only networking library linked on macOS is [Sparkle](https://sparkle-project.org/), which stays dormant unless you check for updates manually or opt in under **Settings**.
