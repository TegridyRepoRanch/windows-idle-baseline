# Idle memory baseline for Windows 11, before and after a debloat

`baseline.ps1` samples memory a few times a minute apart and prints the medians: how much of the RAM Windows can see is in use, the commit charge, the two kernel pools, and the working set and private bytes of every process, split between the programs you name and everything else. It's read-only, writes nothing and doesn't need admin. Reboot, sign in, open nothing, wait ten minutes for the logon rush to finish, then:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\baseline.ps1 -Mine powershell,pwsh,conhost,OpenConsole,WindowsTerminal
```

The `-Mine` list is the shell you're measuring from. Without it, the `powershell.exe` running the script (78 MB of working set here; 87 MB under PowerShell 7), the shell you started it from and the console window all land in the idle figure. The script's own closing line says to leave `-Mine` off after a clean boot. Name the shell anyway.

Run it before you change anything and again afterwards, with the same wait both times. I trimmed a Windows 11 install in August 2026 without doing that, and four months later the only whole-system before-and-after I had was one script's sum of working sets, which counted the launchers it had closed along with everything it had disabled. This is the script I should have run first.

If you can't reboot, name what you have open as well (process names as Task Manager's Details tab shows them, without `.exe`) and those are reported apart from the rest:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\baseline.ps1 -Mine chrome,Code,WindowsTerminal,OpenConsole,pwsh,conhost
```

`-Samples` (default 5) and `-IntervalSeconds` (default 60) change the count and the gap. I've run it in Windows PowerShell 5.1 and PowerShell 7.6, elevated and not, on one Windows 11 Pro 25H2 machine, and nowhere else.

## The columns

All figures are MB.

| Column | What it is |
|---|---|
| `in use` | Memory Windows can see, minus the `Available MBytes` counter |
| `avail` | The `Available MBytes` counter |
| `commit` | Commit charge: what the system has promised to back with RAM or the page file |
| `nonpaged`, `paged` | The kernel pools |
| `yours`, `WS`, `private` | How many processes matched `-Mine`, and their summed working set and private bytes |
| `rest`, `WS`, `private` | The same for every other process. After a clean boot, with only the shell named in `-Mine`, this is your idle floor |

Working sets are summed per process and shared pages count once for each process that maps them, so both WS columns run high. Private bytes aren't shared, and they can sit far above a working set: memory the process has committed but not touched yet, memory paged out, or, for a process using the GPU, memory allocated through the graphics driver. A sum of working sets misses all of it. Each column's median is taken on its own, so `in use` and `avail` on the median row needn't add up to the total, and with an even `-Samples` you get the lower of the two middle values.

## What the output looks like

This is the test run for this repo, from Windows PowerShell 5.1 with three samples ten seconds apart. It isn't a baseline: the machine had been up 92 hours with a local LLM server, a browser and Steam open, and those are what I named.

```
Up for 92.2 hours. Windows sees 16,025 MB. 3 sample(s), 10 s apart.
Counting these as yours: llama-server, brave, steam, steamwebhelper

time        in use    avail    commit nonpaged    paged  yours        WS   private   rest        WS   private
02:55:47    15,582      443    36,981    1,543      839     26     8,837    24,820    212     7,064     6,593
02:55:57    15,409      616    36,803    1,540      828     26     8,814    24,822    208     6,755     6,464
02:56:07    15,375      650    36,765    1,539      827     26     8,817    24,826    206     6,667     6,441
median      15,409      616    36,803    1,540      828     26     8,817    24,822    208     6,755     6,464

All figures in MB. "rest" is every process you did not name: Windows, drivers' helpers, security software and
whatever starts by itself. After a clean boot with nothing opened, leave -Mine off and "rest" is your idle floor.
```

Those 26 processes held 8.8 GB of working set and 24.8 GB of private bytes, and nearly all of the difference is the LLM server: just before the run, `Get-Process` gave `llama-server` 5,884 MB of working set and 21,704 MB private. I didn't check which of the three cases that gap is. The model runs on the iGPU, so the driver is where I'd look first, with the `\GPU Process Memory(pid_<PID>*)\Shared Usage` and `Dedicated Usage` counters while it's loaded. Either way the commit charge of 36,803 MB is more than twice what Windows can see. Sum working sets and you'd never know.

## Numbers from my own trim

One machine: a Ryzen AI 9 HX 470 mini PC with 32 GB, Windows 11 Pro 25H2, trimmed on 1 August 2026 (16 services, 20 policy values, 16 Store apps, 14 scheduled tasks and the autostart entries) and read back on 30 November. What I have from it is one idle reading from 30 November and a handful of process figures from August.

The 30 November reading used the same sampling, before I'd tidied it into this script, and it's the can't-reboot kind: up 12.7 hours, with a game client, a browser and terminal sessions named as mine. Medians of five samples a minute apart:

| | MB |
|---|---|
| In use, of 16,025 visible | 10,797 |
| Commit charge | 16,579 |
| Non-paged / paged pool | 1,299 / 922 |
| Mine (game client, browser, terminals): WS / private | 5,344 / 9,076 |
| The other 165 processes: WS / private | 2,702 / 2,467 |

About 550 MB of that last row was the compressed-memory store and about 350 MB was Defender. It's the nearest thing I have to a floor for that install, and it's rough, because working sets shift with whatever else is running.

The biggest number in the whole exercise wasn't a service. This machine has 32 GB installed and Windows sees 15.65 GB of it, because the iGPU's dedicated memory is carved out by firmware before Windows starts and the size is a setting. At the 4 GB default Windows saw about 28 GB. I raised it to 12 GB that first evening (19.65 GB visible), set 8 GB the next day (23.65 GB), and it's at 16 GB now for local models. One setting moved 12 GB back and forth while I was counting megabytes in services. `baseline.ps1` prints what Windows sees on its first line, and these two give installed and visible (here, `32` and `15.6492805480957`):

```powershell
(Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum / 1GB
(Get-CimInstance Win32_OperatingSystem).TotalVisibleMemorySize / 1MB
```

The process figures that survive from August, largest first:

| What | Memory | Note |
|---|---|---|
| AI model host (`WSAIFabricSvc`, eight `WorkloadsSessionHost.exe`) | 1.34 GB resident, 3.77 GB commit | With Recall and Copilot already off. Task Manager-grade: I kept the totals, not the method. Not running since I disabled the service and set the WindowsAI policies |
| Discord at logon | 972 MB across six processes | Had no Run entry on day one for my script to flag. Disabling it in Task Manager's Startup tab would have dealt with it |
| Widgets | about 170 MB | Back two weeks after I'd hidden the taskbar button. Hiding it unloads nothing; removing the package ended it |
| Radeon Software | about 141 MB WS, 337 MB commit | Measured before I disabled the logon task that starts it |

`SysMain`, which I disabled on 1 August, has a host process that held about 6.5 MB on 30 November. While it was off, Prefetch stopped updating. I'd leave it alone.

Defender's engine read about 1.6 GB before I added exclusions and about 356 MB after, and I don't believe that as cause and effect: on 30 November the same process ran from 226 to 390 MB within two hours.

The figure I quoted to myself in August was a 5.0 GB drop in total working set, printed by the script that disabled the AI host. It summed `WorkingSet64` over all processes before and after, and in between it force-killed Steam, the Epic launcher, the Riot client, Widgets and the shell's WebView2 processes as well as disabling services. So 1.34 GB was the AI host and the other 3.7 GB or so was a mix of launchers I could have quit by hand, Widgets, webviews and small services, in proportions I didn't record. The change that cost me most saved nothing at all: I disabled the Edge and Brave updater tasks to keep them out of logon, and both browsers sat on July's builds for four months. An updater that isn't running holds no memory.

## The rest of it

The memory is the small part. The guide, [What survived four months: a Windows 11 trim, re-audited](https://tegridyreporanch.gumroad.com/l/lean-windows-mini-pc) ($9), reads every one of those changes back after five cumulative updates (what held, what applications put back and when, the start type Windows' component manifests define for each service against what my undo scripts would have written) and comes with a read-only audit script that snapshots service start types, scheduled tasks, autostart entries, Store packages and browser builds, so a run a month later shows what moved.

## License

MIT. See [LICENSE](LICENSE).
