#!/bin/bash
# Container startup script (PID 1).
# 1. Registers a scheduled job with crond (replaces Windows schtasks).
# 2. Starts crond in the background.
# 3. Hands the terminal to the interactive diagnostic menu.

mkdir -p /app/logs

# Run a reachability check every minute and append it to the shared log
echo "* * * * * /bin/bash /app/diagnostic_tool.sh --scheduled-check" > /etc/crontabs/root

# -b = run in background, -L = crond's own log file
crond -b -L /app/logs/cron_service.log

# Pass any arguments through (e.g. --demo runs every feature automatically)
exec /bin/bash /app/diagnostic_tool.sh "$@"
