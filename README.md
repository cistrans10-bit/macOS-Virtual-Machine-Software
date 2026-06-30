# MacosVMGUI

A native macOS SwiftUI app that wraps [`macosvm`](https://github.com/s-u/macosvm) (a CLI tool for
running macOS guest VMs on Apple Silicon) with a graphical interface: manage multiple VMs,
download `.ipsw` restore images, create new VMs, edit their config, and start/stop them — all
without touching Terminal.

This is a **wrapper**, not a reimplementation: it shells out to the real `macosvm` binary for every
actual VM operation (create, restore, start). You still need `macosvm` installed.

## Requirements

- macOS 13 (Ventura) or later, on Apple Silicon (M1/M2/M3/M4)
- Xcode 15+
- The `macosvm` binary installed somewhere on your Mac — download a release from
  [github.com/s-u/macosvm/releases](https://github.com/s-u/macosvm/releases) (use `curl`, not a
  browser, to avoid quarantine flags per the upstream README), or build it yourself with `make`.

## Building & running

This is a standard Swift Package Manager executable target, which Xcode can open and run directly
as a Mac app:

1. Open the `MacosVMGUI` folder in Xcode: `File > Open…` and select the folder (the one containing
   `Package.swift`), or just run `xed .` from inside the folder in Terminal.
2. Xcode will resolve the package and show a `MacosVMGUI` scheme. Select **My Mac** as the run
   destination.
3. Press **Run** (⌘R).

The first time you launch it, it'll look for `macosvm` in `/usr/local/bin`, `/opt/homebrew/bin`,
and your `PATH`. If it's not found, go to **MacosVMGUI > Settings…** (⌘,) and point it at the
binary directly.

### Packaging as a standalone `.app` (optional)

Running via Xcode's scheme gives you a real running app, but if you want a double-clickable
`.app` bundle independent of Xcode, the cleanest path is to create a new Xcode **App** target
(macOS, SwiftUI lifecycle) and drag the files from `Sources/MacosVMGUI/` into it instead of using
SPM directly — that gives you Info.plist control, an app icon, and a notarizable build product.
The Swift code itself doesn't need to change.

## What it does

- **VM list (sidebar):** every VM you've created or imported, with a live status dot
  (gray = stopped, yellow = starting/stopping, green = running, red = error).
- **New VM wizard:** download an `.ipsw` (via `URLSession`, which — unlike a browser — won't
  quarantine the file) or point at a local one, then choose disk size, RAM, CPU count, and whether
  to run `--ephemeral`. This runs `macosvm --disk disk.img,size=Ng --aux aux.img --restore
  <ipsw> -c <cpus> -r <ram>g config.json` for you.
- **Overview tab:** read-only summary of the VM's `config.json` (CPUs, RAM, display, storage,
  network).
- **Configuration tab:** edit CPUs, RAM, display resolution/DPI, audio, and network type, and save
  back to `config.json`.
- **Console tab:** live stdout/stderr from the running `macosvm` process.
- **Start with GUI / Start Headless:** runs `macosvm -g config.json` or `macosvm config.json`
  respectively, in the VM's own directory.
- **Stop:** sends `SIGTERM` to the `macosvm` process. As the upstream README notes, macOS guests
  don't honor VM-level stop requests from the host — **shut down properly from inside the guest**
  (`sudo shutdown -h now`) for a clean exit; killing the host process is a last resort.

## Known caveats / things to double-check on your machine

- **PTY connection prompt:** some `macosvm` versions print a pty path and wait for you to connect
  to it before the VM actually starts (this is called out as experimental upstream). The console
  tab will show this output, but there's no special UI for "connect to this pty" — if you see the
  VM hang at "Starting…", check the Console tab for a pty path message.
- **Bridge networking / custom MAC fields:** the README only documents the JSON shape for the
  simple `{"type":"nat"}` case. The field names this app uses for `--net bridge` and `--mac`
  overrides (`interface`, `mac`) are my best guess at what `macosvm` writes, not confirmed from
  source. If editing a bridge/custom-MAC config fails to decode, open `config.json` in a text
  editor and check the actual key names, or just edit it by hand for that case.
- **No code signing / entitlements set up:** Apple's Virtualization framework requires the
  `com.apple.security.virtualization` entitlement for an app that *links against* it — but since
  this app only shells out to the already-signed `macosvm` binary rather than calling the
  Virtualization framework directly, the GUI itself doesn't need that entitlement. `macosvm`
  itself needs to be properly signed/entitled, which the upstream releases already are.
- **Status detection is approximate:** `macosvm` doesn't emit a clean "VM is now running" signal
  on stdout, so the app optimistically marks a VM "Running" ~2 seconds after launch (and corrects
  to "Stopped"/"Error" if the process exits). Treat the Console tab as the source of truth.

## File layout

```
MacosVMGUI/
  Package.swift
  Sources/MacosVMGUI/
    MacosVMGUIApp.swift     – app entry point, menu commands, Settings scene
    ContentView.swift       – top-level NavigationSplitView
    VMListView.swift        – sidebar list + status dots
    VMDetailView.swift      – per-VM header, start/stop controls, Overview tab
    VMConfigTab.swift       – editable config.json form
    VMConsoleTab.swift      – live log viewer
    NewVMSheet.swift        – IPSW download/select + create wizard
    SettingsView.swift      – macosvm binary path setting
    VMStore.swift           – central state: VM registry persistence, lifecycle
    ProcessRunner.swift     – Process wrapper for invoking the macosvm CLI
    IPSWDownloader.swift    – URLSession-based .ipsw downloader with progress
    Models.swift            – VMConfig (mirrors macosvm's JSON schema), VirtualMachine
```

App data (VM registry, settings) lives in
`~/Library/Application Support/MacosVMGUI/`. VMs you create through the app are stored under
`~/Library/Application Support/MacosVMGUI/VMs/<name>/` by default (each with its own
`config.json`, `disk.img`, `aux.img`).
