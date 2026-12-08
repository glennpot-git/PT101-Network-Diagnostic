#!/bin/bash
# ============================================================================
# PT 101 - PLATFORM TECHNOLOGIES
# Network Diagnostic Workstation - Containerized CLI Toolset (Phase 2)
#
# Linux port of 01_CLI_Toolset/diagnostic_tool.bat, built to run inside a
# lightweight Alpine Linux Docker container.
#
# Command mapping from the Windows (Phase 1) version:
#   ipconfig /all  ->  ip addr / ip route / resolv.conf
#   ping -n 4      ->  ping -c 4
#   tasklist       ->  ps aux   (and ps -eLf for thread view)
#   dir            ->  ls -la
#   copy / del     ->  cp / rm
#   timeout /t     ->  sleep
#   schtasks       ->  crond (scheduled job set up in entrypoint.sh)
# ============================================================================

# ---- Configuration ---------------------------------------------------------
LOGDIR="${LOGDIR:-/app/logs}"                 # bind-mounted to the host PC
LOGFILE="$LOGDIR/system_diagnostic_log.txt"   # main diagnostic log
MONITOR_LOG="$LOGDIR/monitor_log.txt"         # written by background monitor
MONITOR_PIDFILE="/tmp/ndw_monitor.pid"        # PID of background monitor
MONITOR_INTERVAL="${MONITOR_INTERVAL:-10}"    # seconds between samples

mkdir -p "$LOGDIR" || { echo "[!] Cannot create log directory $LOGDIR"; exit 1; }

# ---- Helper functions --------------------------------------------------------
ts() { date '+%Y-%m-%d %H:%M:%S'; }

line() { echo "============================================================================"; }

log_entry() {
    # Writes a framed entry header to the main log (same format as Phase 1)
    {
        echo "----------------------------------------------------------------------------"
        echo "[LOG ENTRY - $(ts)] $1"
        echo "----------------------------------------------------------------------------"
    } >> "$LOGFILE"
}

pause() { echo; read -rp "Press Enter to continue..." _ || no_input; }

invalid() {
    echo
    echo "[!] Invalid selection! $1"
    sleep 2
}

valid_host() {
    # Error handling: only allow hostname / IP characters (blocks command injection)
    [[ "$1" =~ ^[A-Za-z0-9.:-]+$ ]]
}

# ---- Scheduled check (run by crond, not by a user) ---------------------------
scheduled_check() {
    {
        echo "[SCHEDULED CHECK - $(ts)] Gateway/DNS reachability probe"
        if ping -c 2 -W 2 8.8.8.8 > /dev/null 2>&1; then
            echo "    Result: 8.8.8.8 reachable"
        else
            echo "    Result: [!] 8.8.8.8 UNREACHABLE"
        fi
    } >> "$LOGFILE"
}

if [ "$1" = "--scheduled-check" ]; then
    scheduled_check
    exit 0
fi

# ---- Background monitor (concurrent worker) ----------------------------------
monitor_running() {
    [ -f "$MONITOR_PIDFILE" ] && kill -0 "$(cat "$MONITOR_PIDFILE")" 2>/dev/null
}

monitor_loop() {
    # Runs as a separate background process while the menu stays usable.
    # It writes to its OWN file so it never interleaves with the main log.
    while true; do
        load=$(cut -d' ' -f1-3 /proc/loadavg)
        mem=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)
        procs=$(ps -e --no-headers | wc -l)
        echo "[MONITOR - $(ts)] load(1/5/15m): $load | free mem: ${mem} MB | processes: $procs" >> "$MONITOR_LOG"
        sleep "$MONITOR_INTERVAL"
    done
}

stop_monitor() {
    if monitor_running; then
        kill "$(cat "$MONITOR_PIDFILE")" 2>/dev/null
        rm -f "$MONITOR_PIDFILE"
        log_entry "Background monitor stopped"
        return 0
    fi
    return 1
}

# Clean up the background worker if the tool exits or is interrupted
trap 'stop_monitor >/dev/null; exit 0' INT TERM

# ---- 1. Network diagnostics --------------------------------------------------
network_diag() {
    while true; do
        clear
        line
        echo "                           NETWORK DIAGNOSTICS"
        line
        echo "[+] Current Timestamp: $(ts)"
        echo "[+] Container hostname: $(hostname)"
        echo
        echo "  [1] Display Network Configuration (ip addr / ip route / DNS)"
        echo "  [2] Test Host / Gateway Connectivity (ping)"
        echo "  [3] Return to Main Menu"
        echo
        read -rp "Enter Choice [1-3]: " NET_CHOICE || no_input

        case "$NET_CHOICE" in
            1)
                echo
                echo "[+] Capturing network configuration..."
                log_entry "Network configuration (ip addr / ip route / resolv.conf)"
                # tee: show on screen AND append to log in a single pass
                {
                    echo "## Interfaces"; ip addr show
                    echo; echo "## Routing table"; ip route show
                    echo; echo "## DNS servers"; grep nameserver /etc/resolv.conf
                } 2>&1 | tee -a "$LOGFILE"
                echo
                echo "[+] Network configuration captured and logged to $LOGFILE"
                pause
                ;;
            2)
                echo
                read -rp "Enter Target Host/IP (Default: google.com): " TARGET || no_input
                TARGET="${TARGET:-google.com}"
                if ! valid_host "$TARGET"; then
                    echo "[!] '$TARGET' is not a valid hostname or IP address."
                    pause
                    continue
                fi
                echo
                echo "[+] Executing connectivity check to $TARGET..."
                log_entry "Ping test to $TARGET"
                ping -c 4 -W 3 "$TARGET" 2>&1 | tee -a "$LOGFILE"
                if [ "${PIPESTATUS[0]}" -ne 0 ]; then
                    echo "[!] Host $TARGET is unreachable or could not be resolved." | tee -a "$LOGFILE"
                fi
                echo
                echo "[+] Ping results saved to $LOGFILE"
                pause
                ;;
            3) return ;;
            *) invalid "Please enter 1-3." ;;
        esac
    done
}

# ---- 2. Process & thread monitoring ------------------------------------------
process_mgmt() {
    while true; do
        clear
        line
        echo "                     ACTIVE PROCESS & THREAD MONITORING"
        line
        echo "  [1] Process snapshot (ps aux)          - like tasklist"
        echo "  [2] Thread view (ps -eLf, LWP = thread) "
        echo "  [3] Return to Main Menu"
        echo
        read -rp "Enter Choice [1-3]: " P_CHOICE || no_input

        case "$P_CHOICE" in
            1)
                echo
                log_entry "Process List Snapshot"
                ps aux 2>&1 | tee -a "$LOGFILE"
                echo
                echo "[+] Process list captured and recorded to $LOGFILE"
                pause
                ;;
            2)
                echo
                log_entry "Thread List Snapshot"
                ps -eLf 2>&1 | tee -a "$LOGFILE"
                echo
                echo "[+] Each row is one thread (LWP). NLWP = threads in that process."
                pause
                ;;
            3) return ;;
            *) invalid "Please enter 1-3." ;;
        esac
    done
}

# ---- 3. Log file management (file I/O) ---------------------------------------
file_mgmt() {
    while true; do
        clear
        line
        echo "                         LOG FILE MANAGEMENT"
        line
        echo "Log Directory Contents ($LOGDIR - shared with host PC):"
        ls -la "$LOGDIR"
        echo
        echo "  [1] Backup Current Diagnostic Log (timestamped copy)"
        echo "  [2] Clear Current Diagnostic Log"
        echo "  [3] View Last 20 Lines of Log"
        echo "  [4] Return to Main Menu"
        echo
        read -rp "Enter Choice [1-4]: " FILE_CHOICE || no_input

        case "$FILE_CHOICE" in
            1)
                if [ -f "$LOGFILE" ]; then
                    BACKUP="$LOGDIR/backup_diagnostic_log_$(date '+%Y%m%d_%H%M%S').txt"
                    if cp "$LOGFILE" "$BACKUP"; then
                        log_entry "Created log backup $(basename "$BACKUP")"
                        echo; echo "[+] Log file backed up to $BACKUP"
                    else
                        echo; echo "[!] Backup failed (disk full or permission denied)."
                    fi
                else
                    echo; echo "[!] Primary log file does not exist to back up."
                fi
                pause
                ;;
            2)
                if [ -f "$LOGFILE" ]; then
                    read -rp "Are you sure you want to delete the log? (y/n): " CONFIRM || no_input
                    if [ "$CONFIRM" = "y" ] || [ "$CONFIRM" = "Y" ]; then
                        rm -f "$LOGFILE" && echo "[+] Primary diagnostic log deleted successfully."
                    else
                        echo "[+] Cancelled."
                    fi
                else
                    echo; echo "[!] No active log file found to delete."
                fi
                pause
                ;;
            3)
                echo
                if [ -f "$LOGFILE" ]; then tail -n 20 "$LOGFILE"; else echo "[!] Log is empty."; fi
                pause
                ;;
            4) return ;;
            *) invalid "Please enter 1-4." ;;
        esac
    done
}

# ---- 4. Automated diagnostic loop --------------------------------------------
scheduled_exec() {
    clear
    line
    echo "                     AUTOMATED DIAGNOSTIC SEQUENCE"
    line
    echo "[+] Running 3-cycle diagnostic sequence (5 s interval)..."
    echo "[+] Press CTRL+C at any time to interrupt."
    echo
    for I in 1 2 3; do
        echo "[Sequence $I/3] Timestamp: $(ts)"
        echo "[+] Executing network probe..."
        echo "[AUTOMATED LOOP $I - $(ts)]" >> "$LOGFILE"
        if ping -c 2 -W 2 8.8.8.8 >> "$LOGFILE" 2>&1; then
            echo "[+] Cycle $I completed and saved."
        else
            echo "[!] Cycle $I: probe failed (no network). Logged."
        fi
        echo "----------------------------------------------------------------------------"
        [ "$I" -lt 3 ] && sleep 5
    done
    echo
    echo "[+] Automated diagnostic report sequence complete!"
    echo "[i] A background scheduled check (crond) also runs every minute - see the log."
    pause
}

# ---- 5. Background monitor control (concurrency) -----------------------------
monitor_menu() {
    while true; do
        clear
        line
        echo "                   BACKGROUND RESOURCE MONITOR"
        line
        if monitor_running; then
            echo "Status: RUNNING (PID $(cat "$MONITOR_PIDFILE"), every ${MONITOR_INTERVAL}s -> monitor_log.txt)"
        else
            echo "Status: STOPPED"
        fi
        echo
        echo "  [1] Start background monitor"
        echo "  [2] Stop background monitor"
        echo "  [3] View latest monitor samples"
        echo "  [4] Return to Main Menu"
        echo
        read -rp "Enter Choice [1-4]: " M_CHOICE || no_input

        case "$M_CHOICE" in
            1)
                if monitor_running; then
                    echo "[!] Monitor is already running."
                else
                    monitor_loop &                 # fork a background worker
                    echo $! > "$MONITOR_PIDFILE"
                    log_entry "Background monitor started (PID $!)"
                    echo "[+] Monitor started as PID $!. The menu stays usable while it runs."
                fi
                pause
                ;;
            2)
                if stop_monitor; then echo "[+] Monitor stopped."; else echo "[!] Monitor is not running."; fi
                pause
                ;;
            3)
                echo
                if [ -f "$MONITOR_LOG" ]; then tail -n 10 "$MONITOR_LOG"; else echo "[!] No samples yet."; fi
                pause
                ;;
            4) return ;;
            *) invalid "Please enter 1-4." ;;
        esac
    done
}

# ---- Demo mode: runs every feature automatically (no menu input needed) -------
demo_mode() {
    step() { echo; line; echo "  DEMO STEP $1"; line; }
    log_entry "DEMO MODE started (container: $(hostname))"

    step "1/6 - Network configuration (ip addr / ip route / DNS)"
    { echo "## Interfaces"; ip -brief addr show
      echo "## Routing table"; ip route show
      echo "## DNS servers"; grep nameserver /etc/resolv.conf; } 2>&1 | tee -a "$LOGFILE"

    step "2/6 - Connectivity test (ping google.com)"
    log_entry "Ping test to google.com"
    ping -c 4 -W 3 google.com 2>&1 | tee -a "$LOGFILE" \
        || echo "[!] google.com unreachable" | tee -a "$LOGFILE"

    step "3/6 - Background monitor (concurrent process) - started"
    MONITOR_INTERVAL=3   # sample faster during the short demo
    monitor_loop &
    echo $! > "$MONITOR_PIDFILE"
    log_entry "Background monitor started (PID $!)"
    echo "[+] Monitor running in background as PID $! (sampling every ${MONITOR_INTERVAL}s)"
    echo "[+] Meanwhile, the main process keeps working..."

    step "4/6 - Process & thread view while monitor runs (ps)"
    log_entry "Process / Thread Snapshot"
    echo "## Processes (ps aux)"
    ps aux 2>&1 | tee -a "$LOGFILE"
    echo
    echo "## Threads (ps -eLf: each row is one thread, LWP = thread ID, NLWP = thread count)"
    ps -eLf 2>&1 | tee -a "$LOGFILE"

    step "5/6 - Automated diagnostic loop (3 cycles) + log backup"
    for I in 1 2 3; do
        echo "[AUTOMATED LOOP $I - $(ts)]" >> "$LOGFILE"
        if ping -c 2 -W 2 8.8.8.8 >> "$LOGFILE" 2>&1; then
            echo "[+] Cycle $I/3 completed and saved. ($(ts))"
        else
            echo "[!] Cycle $I/3 probe failed. Logged."
        fi
        [ "$I" -lt 3 ] && sleep 5
    done
    BACKUP="$LOGDIR/backup_diagnostic_log_$(date '+%Y%m%d_%H%M%S').txt"
    cp "$LOGFILE" "$BACKUP" && log_entry "Created log backup $(basename "$BACKUP")" \
        && echo "[+] Log backed up to $(basename "$BACKUP")"

    step "6/6 - Background monitor results, then stop"
    sleep 2
    echo "[+] Samples the background monitor wrote while steps 4-5 ran:"
    cat "$MONITOR_LOG"
    stop_monitor && echo "[+] Background monitor stopped."
    echo
    echo "[+] Files written to the shared logs folder (visible on the host PC):"
    ls -la "$LOGDIR"
    log_entry "DEMO MODE finished"
    echo
    echo "[+] DEMO COMPLETE. Every feature ran inside container '$(hostname)'."
}

if [ "$1" = "--demo" ]; then
    demo_mode
    exit 0
fi

# ---- No keyboard attached? (e.g. started from Docker Desktop's Run button) ----
# The menu needs typed input. Without a terminal, every read would fail and the
# menu would repeat "Invalid selection" forever, so run the demo once instead.
if [ ! -t 0 ]; then
    echo "[i] No interactive terminal detected (container started without a keyboard)."
    echo "[i] Running automatic demo mode instead. For the menu, use: docker compose run --rm toolkit"
    demo_mode
    exit 0
fi

# Safety net: if keyboard input closes mid-session, exit instead of looping
no_input() { echo; echo "[!] Keyboard input closed. Exiting."; stop_monitor >/dev/null; exit 1; }

# ---- Main menu ---------------------------------------------------------------
log_entry "Diagnostic workstation started (container: $(hostname))"

while true; do
    clear
    line
    echo "         PLATFORM MANAGEMENT AND DIAGNOSTIC TOOLKIT v2.0 (Containerized)"
    line
    echo "  [1] Run Network Diagnostics (ip / ping)"
    echo "  [2] Monitor Active System Processes & Threads (ps)"
    echo "  [3] Log File Management Operations"
    echo "  [4] Run Automated Diagnostic Loop Sequence"
    echo "  [5] Background Resource Monitor (start/stop)"
    echo "  [6] Exit Diagnostic Workstation"
    line
    echo
    read -rp "Enter Choice [1-6]: " CHOICE || no_input

    case "$CHOICE" in
        1) network_diag ;;
        2) process_mgmt ;;
        3) file_mgmt ;;
        4) scheduled_exec ;;
        5) monitor_menu ;;
        6)
            clear
            line
            echo "[+] Logging exit event..."
            stop_monitor >/dev/null
            log_entry "Diagnostic workstation exited."
            echo "[+] Exiting toolkit..."
            sleep 1
            exit 0
            ;;
        *) invalid "Please enter a number between 1 and 6." ;;
    esac
done
