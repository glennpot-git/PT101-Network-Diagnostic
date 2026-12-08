# Network Diagnostic Workstation - toolkit service
# Alpine Linux base: ~8 MB, suitable for low-spec hosts and edge devices.
FROM alpine:3.20

# Diagnostic utilities the toolkit depends on
#   bash      - script interpreter
#   iputils   - ping
#   iproute2  - ip addr / ip route (ipconfig equivalent)
#   procps    - ps with thread view (tasklist equivalent)
#   tzdata    - correct local timestamps in logs
RUN apk add --no-cache bash iputils iproute2 procps tzdata

ENV TZ=Asia/Manila \
    LOGDIR=/app/logs \
    MONITOR_INTERVAL=10

WORKDIR /app
COPY diagnostic_tool.sh entrypoint.sh ./

# Strip Windows line endings (in case files were edited on Windows) and make executable
RUN sed -i 's/\r$//' *.sh && chmod +x *.sh && mkdir -p /app/logs

# Logs live outside the container so they survive restarts and are visible on the host
VOLUME ["/app/logs"]

ENTRYPOINT ["/app/entrypoint.sh"]
