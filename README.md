# PT101-Network-Diagnostic
Automated Platform Administration & CPU Scheduling Simulation

Target platform: **Network Diagnostic Workstation**

## Repository layout

| Folder | Phase | Contents |
| --- | --- | --- |
| `01_CLI_Toolset/` | Phase 1 (Midterm) | `diagnostic_tool.bat` - Windows batch automation & diagnostic toolkit |
| `02_CPU_Scheduling/` | Phase 1 (Midterm) | `CpuSimulator.java` - FCFS vs SJF simulation (waiting time, turnaround time, throughput) |
| `03_Containerized_Platform/` | Phase 2 (Finals) | Docker deployment of the toolkit and the simulator |

## Phase 1 - run on Windows

```
cd 01_CLI_Toolset
diagnostic_tool.bat
```

## Phase 2 - containerized platform (Docker)

Requires Docker Desktop (WSL 2). From the repository folder:

```
cd 03_Containerized_Platform
docker compose build
docker compose run --rm toolkit          # interactive diagnostic menu
docker compose run --rm toolkit --demo   # runs every feature automatically
docker compose run --rm scheduler        # CPU scheduling simulation
```

Logs written inside the container appear in `03_Containerized_Platform/logs` on the host.
