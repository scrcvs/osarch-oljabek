# Lab 6 — Live processes and memory pressure

> **TODO** marks the places where the figures have to come from my own VMs. Fill them in, then delete every TODO.

## 1. The process I watched

**Process:** `VBoxService` — the VirtualBox Guest Additions service. *(TODO: if you use VMware, it is `vmtoolsd`.)*
It runs on both guests, so the same program can be compared in all three tools:
Task Manager and Process Explorer on the Windows guest (`VBoxService.exe`) and htop on the Linux guest (`VBoxService`).

Screenshots: `evidence/task-manager.png`, `evidence/process-explorer.png`, `evidence/htop.png`.

## 2. What each tool reported

| Property | Task Manager (Details tab) | Process Explorer | htop (Linux guest) |
|---|---|---|---|
| PID | TODO | TODO | TODO |
| Parent | **not shown** (no parent column) | TODO: name + PID (tree view / Image tab) | TODO: PPID column (`F2 > Columns > PPID`) or tree view `F5` |
| Memory, column 1 | TODO: "Memory (active private working set)" | TODO: Private Bytes | TODO: VIRT |
| Memory, column 2 | — | TODO: Working Set | TODO: RES |
| Memory, column 3 | — | — | TODO: SHR |
| Handles / FDs | TODO: Handles column (add it) | TODO: Handles count; lower pane `Ctrl+H` lists them | TODO: `ls /proc/<PID>/fd \| wc -l` (or `l` in htop = lsof) |

## 3. Where the tools disagree

1. **"Memory" is not one number.** Task Manager shows by default *Memory (active private working set)*. That is only the private pages that are in RAM right now. Process Explorer's *Private Bytes* counts all private committed memory, including what is paged out. Its *Working Set* includes shared DLL pages. For the same PID I saw TODO MB vs TODO MB vs TODO MB.
2. **Linux names the same ideas differently.** htop `RES` ≈ Windows *Working Set* (resident, shared pages included). `VIRT` is the whole address space, mostly never touched. It is not comparable to *Private Bytes*, which is committed memory. `SHR` has no default column in Task Manager.
3. **The parent.** Task Manager cannot show the parent PID at all. Process Explorer shows it as a tree (`VBoxService.exe` under `services.exe`). On Linux, htop shows the parent as `systemd` (PID 1). TODO: confirm with your values.
4. **Handles vs file descriptors.** Windows *handles* cover files, registry keys, events, mutexes, threads and more. A Linux fd covers only things that are "files" (sockets and pipes count). So TODO handles vs TODO fds is not a like-for-like count.
5. **Units.** Task Manager rounds to MB (×1024 KB), Process Explorer shows K, and htop uses KiB/MiB with a `M`/`G` suffix.

## 4. Memory pressure experiment (Linux guest)

Before the run I took a VM snapshot. The run itself is `scripts/memory-pressure.sh`, using `sudo bash memory-pressure.sh`. A Python child allocates and writes 100 MiB every 0.5 s. A loop records `free -h` and the swap-in/out counters every 3 s until the child dies. Full output is in `evidence/memory-pressure.txt`.

| | Used RAM | Free RAM | Swap used | Notes |
|---|---|---|---|---|
| Before | TODO | TODO | TODO | |
| During (peak) | TODO | TODO | TODO | TODO: time from start |
| After | TODO | TODO | TODO | |

What I saw:

- **Swap figure:** TODO: when swap started growing, and how full it got.
- **Responsiveness:** TODO: e.g. the mouse/terminal stalled for N s, htop updates froze, and `pswpout` jumped from X to Y.
- **The process itself:** TODO: it was killed after N s at about N MiB, with exit status 137 (SIGKILL).

## 5. What the kernel did (`evidence/kernel-log-extract.txt`)

TODO: paste the 2–3 key lines, e.g.

```
python3 invoked oom-killer: gfp_mask=..., order=0, oom_score_adj=0
Out of memory: Killed process <PID> (python3) total-vm:...kB, anon-rss:...kB ...
```

Explanation: once RAM and swap were both exhausted, the kernel's **OOM killer** picked the process with the highest `oom_score`. That was my hog, because it held almost all anonymous memory. The kernel sent it SIGKILL and freed the memory. The PID in the log matches the hog PID recorded in `memory-pressure.txt`.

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
