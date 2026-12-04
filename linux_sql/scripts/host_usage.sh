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

# Collect a one-second usage sample
hostname=$(hostname -f) || exit 1
vmstat_out=$(LC_ALL=C vmstat --unit M 1 2 | tail -n 1)

memory_free=$(echo "$vmstat_out" | awk '{print $4}')
cpu_idle=$(echo "$vmstat_out" | awk '{print $15}')
cpu_kernel=$(echo "$vmstat_out" | awk '{print $14}')

# Collect current I/O count for this VM's disk
disk_io=$(LC_ALL=C vmstat -d |
    awk '$1=="sda" {print $10}')

disk_available=$(LC_ALL=C df -BM --output=avail / |
    awk 'NR==2 {gsub(/M/, "", $1); print $1}')

timestamp=$(date -u '+%Y-%m-%d %H:%M:%S')

# Check collected values
for value in "$memory_free" "$cpu_idle" "$cpu_kernel" \
             "$disk_io" "$disk_available"; do
    if [[ ! "$value" =~ ^[0-9]+$ ]]; then
        echo "Failed to collect valid usage data" >&2
        exit 1
    fi
done

# Insert usage data for the registered host
export PGPASSWORD="$psql_password"

psql -X -w \
    -h "$psql_host" -p "$psql_port" \
    -d "$db_name" -U "$psql_user" \
    -v ON_ERROR_STOP=1 \
    -v hostname="$hostname" \
    -v timestamp="$timestamp" \
    -v memory_free="$memory_free" \
    -v cpu_idle="$cpu_idle" \
    -v cpu_kernel="$cpu_kernel" \
    -v disk_io="$disk_io" \
    -v disk_available="$disk_available" <<'SQL'
INSERT INTO public.host_usage (
    "timestamp", host_id, memory_free,
    cpu_idle, cpu_kernel, disk_io, disk_available
)
VALUES (
    :'timestamp',
    (SELECT id FROM public.host_info WHERE hostname = :'hostname'),
    :'memory_free',
    :'cpu_idle',
    :'cpu_kernel',
    :'disk_io',
    :'disk_available'
);
SQL

exit $?
