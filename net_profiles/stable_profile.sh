#!/system/bin/sh
# stable_profile: prioriza estabilidad y bajo riesgo

LOG_OUT="${SERVICES_LOGS:-/dev/null}"
echo "[PROFILE] stable start" >> "$LOG_OUT"

apply_param_set <<'EOF'
cubic|/proc/sys/net/ipv4/tcp_congestion_control|Cubic estable
0|/proc/sys/net/core/busy_poll|Ahorro de CPU
64|/proc/sys/net/core/dev_weight|Balance estándar
4194304|/proc/sys/net/core/rmem_max|rmem_max 4MB
4096 87380 4194304|/proc/sys/net/ipv4/tcp_rmem|Buffer lectura 4MB
4096 65536 16777216|/proc/sys/net/ipv4/tcp_wmem|Buffer escritura balanceado (16MB)
1|/proc/sys/net/ipv4/tcp_sack|SACK habilitado
1|/sys/module/tcp_cubic/parameters/hystart|hystart on: far fewer upload retransmissions
0|/proc/sys/net/ipv4/tcp_slow_start_after_idle|Evitar penalización tras idle WiFi/LTE
3|/proc/sys/net/ipv4/tcp_fastopen|TFO cliente+servidor
EOF

echo "[PROFILE] stable done" >> "$LOG_OUT"