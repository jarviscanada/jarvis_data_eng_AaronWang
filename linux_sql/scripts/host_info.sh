#!/bin/bash

# Validate arguments
if [ "$#" -ne 5 ]; then
    echo "Usage: $0 host port database user password" >&2
    exit 1
fi

psql_host=$1
psql_port=$2
db_name=$3
psql_user=$4
psql_password=$5

# Collect hardware information
hostname=$(hostname -f) || exit 1
lscpu_out=$(LC_ALL=C lscpu) || exit 1

cpu_number=$(echo "$lscpu_out" |
    awk -F: '/^CPU\(s\):/ {gsub(/[[:space:]]/, "", $2); print $2}')

cpu_architecture=$(echo "$lscpu_out" |
    awk -F: '/^Architecture:/ {gsub(/[[:space:]]/, "", $2); print $2}')

cpu_model=$(echo "$lscpu_out" |
    awk -F: '/^Model name:/ {sub(/^[[:space:]]+/, "", $2); print $2}')

cpu_mhz=$(LC_ALL=C awk -F: '/^cpu MHz/ {
    gsub(/[[:space:]]/, "", $2)
    print $2
    exit
}' /proc/cpuinfo)

# This VM reports L2 cache in KiB
l2_cache=$(echo "$lscpu_out" |
    awk '/^L2 cache:/ {print $3}')

total_mem=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
timestamp=$(date -u '+%Y-%m-%d %H:%M:%S')

# Check required integer values
for value in "$cpu_number" "$l2_cache" "$total_mem"; do
    if [[ ! "$value" =~ ^[0-9]+$ ]]; then
        echo "Failed to collect valid hardware data" >&2
        exit 1
    fi
done

if [[ ! "$cpu_mhz" =~ ^[0-9]+([.][0-9]+)?$ ]] ||
   [ -z "$hostname" ] ||
   [ -z "$cpu_architecture" ] ||
   [ -z "$cpu_model" ]; then
    echo "Missing or invalid CPU information" >&2
    exit 1
fi

# Insert hardware information
export PGPASSWORD="$psql_password"

psql -X -w \
    -h "$psql_host" -p "$psql_port" \
    -d "$db_name" -U "$psql_user" \
    -v ON_ERROR_STOP=1 \
    -v hostname="$hostname" \
    -v cpu_number="$cpu_number" \
    -v cpu_architecture="$cpu_architecture" \
    -v cpu_model="$cpu_model" \
    -v cpu_mhz="$cpu_mhz" \
    -v l2_cache="$l2_cache" \
    -v total_mem="$total_mem" \
    -v timestamp="$timestamp" <<'SQL'
INSERT INTO public.host_info (
    hostname, cpu_number, cpu_architecture, cpu_model,
    cpu_mhz, l2_cache, total_mem, "timestamp"
)
VALUES (
    :'hostname', :'cpu_number', :'cpu_architecture', :'cpu_model',
    :'cpu_mhz', :'l2_cache', :'total_mem', :'timestamp'
);
SQL

exit $?
