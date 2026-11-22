# Lab 6 — Live processes and memory pressure

## 1. The process I watched

**Process:** `vmtoolsd` — the VMware Tools core service.
It runs on both guests, so the same program can be compared in all three tools:
Task Manager and Process Explorer on the Windows guest (`Ticket1-Windows11`) (`vmtoolsd.exe`, service "VMware Tools") and htop on the Linux guest (`ubuntu-lab1`, `vmtoolsd` from open-vm-tools).
On Windows there are **two** `vmtoolsd.exe` processes: the service, PID 3300 running as SYSTEM, and a per-user one, PID 7912 running as `muha`, started at logon. I used the service instance.

Screenshots: `evidence/task-manager.png`, `evidence/process-explorer.png`, `evidence/htop.png`.

## 2. What each tool reported

| Property | Task Manager (Details tab) | Process Explorer | htop (Linux guest) |
|---|---|---|---|
| PID | 3300 (SYSTEM instance) | 3300 | 1058 |
| Parent | **not shown** (no parent column) | `services.exe` (PID 828), from Properties > Image > Parent | `systemd` (PID 1), seen in tree view `F5` |
| Memory, column 1 | Memory (active private working set) 5 628 K | Private Bytes 9 980 K | VIRT 111M |
| Memory, column 2 | — | Working Set 25 344 K | RES 11 004 KiB (≈10.7 MiB) |
| Memory, column 3 | — | — | SHR 9 388 KiB |
| Handles / FDs | 397 handles, 14 threads | 401 handles | 9 fds (`sudo ls /proc/1058/fd \| wc -l`) |

## 3. Where the tools disagree

1. **"Memory" is not one number.** Task Manager shows by default *Memory (active private working set)*. That is only the private pages that are in RAM right now. Process Explorer's *Private Bytes* counts all private committed memory, including what is paged out. Its *Working Set* includes shared DLL pages. For PID 3300 the three tools/columns gave **5 628 K** (Task Manager), **9 980 K** Private Bytes and **25 344 K** Working Set (Process Explorer). That is a ×4.5 spread for one process. Task Manager's figure also moved: it read 8 008 K a few minutes earlier, because Windows trims pages the process has not touched recently out of its working set. Private Bytes does not drop when that happens.
2. **Linux names the same ideas differently.** htop `RES` ≈ Windows *Working Set* (resident, shared pages included). `VIRT` is the whole address space, mostly never touched. It is not comparable to *Private Bytes*, which is committed memory. `SHR` has no default column in Task Manager.
3. **The parent.** Task Manager cannot show the parent PID at all. Process Explorer shows it on the *Image* tab as `services.exe(828)`, together with the user (NT AUTHORITY\SYSTEM), the path and the autostart location. On Linux, htop shows the parent as `systemd` (PID 1).
4. **Handles vs file descriptors.** Windows *handles* cover files, registry keys, events, mutexes, threads and more. A Linux fd covers only things that are "files" (sockets and pipes count). So ~400 handles on Windows vs 9 fds on Linux for the same program is not a like-for-like count. Even the two Windows tools disagreed (397 vs 401), because the handle count changes from second to second and the screenshots were taken at different moments.
5. **Threads.** htop lists every thread as its own green row: `vmtoolsd` 1058 has threads 1125, 1314 and 1315, all with the same VIRT/RES because they share one address space. Task Manager shows only a *Threads* count, and Process Explorer shows them on the *Threads* tab of the process properties.
6. **Units.** Task Manager rounds to MB (×1024 KB), Process Explorer shows K, and htop uses KiB/MiB with a `M`/`G` suffix.

## 4. Memory pressure experiment (Linux guest)

Guest `ubuntu-lab1`: Ubuntu 26.04.1, kernel 7.0.0-38-generic, 5.2 GiB RAM, 4 GiB swap file `/swap.img`, `vm.swappiness = 60`. I took a VM snapshot before the run.

The run is `scripts/memory-pressure.sh`, started with `sudo bash memory-pressure.sh`. A Python child (PID **2585**) allocates and writes 100 MiB every 0.5 s. A loop records `free -h` and the kernel's swap-in/out page counters (`pswpin`/`pswpout` from `/proc/vmstat`) every 3 s until the child dies. Full output is in `evidence/memory-pressure.txt`. Guest clock is UTC.

| | Time | RAM used | RAM available | buff/cache | Swap used | pswpout (pages) |
|---|---|---|---|---|---|---|
| Before | 13:35:46 | 581 MiB | 4.7 GiB | 406 MiB | 0 B | 0 |
| Swap starts | 13:36:34 (+48 s) | 5.1 GiB | 163 MiB | 202 MiB | 144 MiB | 36 757 |
| Peak | 13:37:02 (+76 s) | 5.2 GiB | 61 MiB | 58 MiB | **4.0 GiB (full)** | 1 048 487 |
| After | 13:37:10 | 487 MiB | 4.8 GiB | 102 MiB | 14 MiB | — |

What happened, in order:

1. **0–45 s: RAM only.** Used memory grew by about 300 MiB per sample. Swap stayed at 0 and `pswpout` stayed at 0, because there was still free RAM.
2. **~45 s: the kernel reclaims cache first.** Once *available* dropped under ~400 MiB, `buff/cache` shrank from 406 MiB to 202 MiB, and later to 58 MiB. Clean page-cache pages are cheaper to drop than writing anonymous memory out to disk.
3. **48–76 s: swapping.** Swap filled at about 0.5 GiB per 3 s. `pswpout` rose from 36 757 to 1 048 487 pages, which is about 4 GiB written out at 4 KiB per page. `pswpin` stayed almost flat (51 → 83). Pages went out to disk but were hardly read back, because the hog never re-read its old blocks.
4. **76 s: OOM.** With RAM and swap both full, the next allocation could not be satisfied, and the kernel killed the hog. The script recorded exit status **137** (128 + 9 = SIGKILL). The last line the hog printed was "allocated 8900 MiB".
5. **After:** used RAM fell back to 487 MiB and swap to 14 MiB. Everything the hog held was freed at once.

**Responsiveness.** I did not notice the console stalling. I was not typing during the run, and this is a server with no desktop, so there was little to slow down. The samples confirm it: they stayed 3 s apart all the way through. The single exception is one 4 s gap (13:36:55 → 13:36:59) when swap was over 75 % full. The hog also kept allocating at the same rate while swapping, so the virtual disk was fast enough to absorb about 170 MB/s of swap writes. On a slower disk, or with an interactive desktop, this phase is where the machine would start thrashing.

## 5. What the kernel did (`evidence/kernel-log-extract.txt`)

```
Nov 22 13:37:02 ubuntu-lab1 kernel: python3 invoked oom-killer: gfp_mask=0x440dc0(GFP_KERNEL_ACCOUNT|__GFP_ZERO|__GFP_COMP), order=0, oom_score_adj=0
Nov 22 13:37:02 ubuntu-lab1 kernel: oom-kill:constraint=CONSTRAINT_NONE,...,global_oom,task_memcg=/user.slice/user-1000.slice/session-4.scope,task=python3,pid=2585,uid=0
Nov 22 13:37:02 ubuntu-lab1 kernel: Out of memory: Killed process 2585 (python3) total-vm:9234792kB, anon-rss:5001784kB, file-rss:2468kB, shmem-rss:0kB, UID:0 pgtables:18036kB oom_score_adj:0
```

Reading it:

- **`python3 invoked oom-killer`**: the hog itself triggered the OOM killer. Its own page request (`order=0`, a single 4 KiB page) could not be met.
- **`constraint=CONSTRAINT_NONE ... global_oom`**: the whole machine was out of memory. It was not a cgroup or container limit.
- **`Killed process 2585 (python3)`**: the PID matches the hog PID in `memory-pressure.txt`. The kernel chose it because it had the highest `oom_score`: it owned almost all anonymous memory, and `oom_score_adj:0` means nobody protected or penalised it.
- **`anon-rss:5001784kB`** ≈ 4.8 GiB was still in RAM, and the rest of its ~8.9 GiB was in swap. `total-vm` of 9.2 GB is the whole address space.
- The time **13:37:02** is exactly the sample where swap reached 4.0 GiB used / 0 B free.

## 6. The same class of event on Windows

Run `scripts/windows-events.ps1` (with `-Trigger` if nothing is logged yet). Output is in `evidence/windows-event-log.txt`.

Windows has no OOM killer. When the **commit limit** (RAM + page file) is nearly reached, the allocation simply fails inside the program. *Resource-Exhaustion-Detector* then writes **Event ID 2004** to the System log. It names the programs that used the most memory and warns the user, but it **kills nothing**.

TODO: time of the event and the top process it listed.

| | Linux | Windows |
|---|---|---|
| Trigger | RAM + swap exhausted | commit charge reaches the commit limit |
| Who acts | kernel OOM killer | the allocating program gets a failure |
| Result | process killed with SIGKILL | warning, Event 2004 in the System log |
| Where logged | kernel ring buffer / `journalctl -k` | Event Viewer > Windows Logs > System |
