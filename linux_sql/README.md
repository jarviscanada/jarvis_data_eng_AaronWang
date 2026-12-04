This project collects hardware specifications and resource usage data from Linux hosts and 
stores the results in a PostgreSQL database. It is designed to help system administrators 
review host configurations and monitor resource availability over time. Bash scripts collect 
CPU, memory, and disk information using Linux command-line tools. PostgreSQL runs in a 
Docker container, with a named volume used to retain database files. The host information 
script registers each machine, while a separate usage script records periodic measurements. 
A cron job runs the usage script every minute to automate collection. The current 
implementation has been tested on one Rocky Linux virtual machine. Git is used to track the 
project¡¯s scripts, database definitions, and documentation.


## Quick Start

Run the following commands from the `linux_sql` directory.

### Create the PostgreSQL container

```bash
./scripts/psql_docker.sh create postgres '<DB_PASSWORD>'
```

### Create the database

```bash
psql -h localhost -p 5432 -U postgres -d postgres -W \
  -c "CREATE DATABASE host_agent;"
```

### Create the tables

```bash
psql -h localhost -p 5432 -U postgres -d host_agent -W \
  -v ON_ERROR_STOP=1 -f sql/ddl.sql
```

### Register the host

```bash
./scripts/host_info.sh localhost 5432 host_agent postgres '<DB_PASSWORD>'
```

### Collect a usage sample

```bash
./scripts/host_usage.sh localhost 5432 host_agent postgres '<DB_PASSWORD>'
```
![Linux monitoring architecture](./assets/architecture.png)
### Database Modeling

#### host_info

Stores hardware specifications for each registered host.
Each hostname is unique.

| Column | Type | Description |
| --- | --- | --- |
| id | SERIAL | Auto-generated primary key |
| hostname | VARCHAR | Unique fully qualified hostname |
| cpu_number | INT2 | Number of logical CPUs |
| cpu_architecture | VARCHAR | CPU architecture |
| cpu_model | VARCHAR | CPU model |
| cpu_mhz | FLOAT8 | CPU frequency in MHz |
| l2_cache | INT4 | L2 cache size in KiB |
| timestamp | TIMESTAMP | Collection time in UTC |
| total_mem | INT4 | Total usable memory in KiB |

#### host_usage

Stores resource usage measurements collected every minute.
Each measurement references a registered host.

| Column | Type | Description |
| --- | --- | --- |
| timestamp | TIMESTAMP | Sample time in UTC |
| host_id | INT4 | Foreign key referencing host_info.id |
| memory_free | INT4 | Free memory in MiB |
| cpu_idle | INT2 | CPU idle time percentage |
| cpu_kernel | INT2 | CPU kernel time percentage |
| disk_io | INT4 | I/O operations in progress on sda |
| disk_available | INT4 | Available root filesystem space in MiB |

One host_info record can have many host_usage records.
Timestamps are recorded in UTC by the collection scripts.
## Test

The project was tested on one Rocky Linux VM.

- Created the PostgreSQL container and verified that it was running.
- Tested container stop and start operations.
- Executed ddl.sql and verified both table structures.
- Ran host_info.sh and confirmed that the host record was inserted.
- Ran host_usage.sh and verified its relationship with the host record.
- Configured cron and confirmed that usage records were added
  approximately one minute apart.

## Deployment

PostgreSQL runs in the jrvs-psql Docker container.
Database files are stored in the pgdata Docker volume.

The Bash scripts run on a Rocky Linux VM. A cron job owned by
the rocky user executes host_usage.sh every minute and appends
execution output and errors to /home/rocky/host_usage.log.

The current deployment uses localhost:5432 for database access.
Collection continues while the VM, cron service, and database
container remain running.

## Improvements

1. Support hardware updates without creating duplicate host records.
2. Improve credential management to avoid passing database passwords
   directly in command-line arguments and cron entries.
3. Detect disk devices dynamically instead of relying on sda.
4. Add retries and alerts when collection or database insertion fails.
5. Rotate log files to prevent unlimited growth.
### Scripts

Run the following commands from the linux_sql directory.
Replace <DB_PASSWORD> with your database password.

#### psql_docker.sh

Creates, starts, or stops the PostgreSQL Docker container.
Creation requires a database username and password.
The pgdata volume stores database files separately from the container.

```bash
./scripts/psql_docker.sh create postgres '<DB_PASSWORD>'
./scripts/psql_docker.sh stop
./scripts/psql_docker.sh start
```

Run create only when the container does not already exist.
Use start to restart an existing stopped container.

#### host_info.sh

Collects the hostname, CPU specifications, total memory, and
a UTC timestamp, then inserts a record into host_info.

```bash
./scripts/host_info.sh localhost 5432 host_agent postgres '<DB_PASSWORD>'
```

Register each host before collecting usage data.
The unique hostname constraint prevents duplicate registrations.

#### host_usage.sh

Collects free memory, CPU idle and kernel time percentages,
current I/O operations on sda, and available root filesystem space.
It finds the registered host ID by hostname and inserts a
timestamped record into host_usage.

```bash
./scripts/host_usage.sh localhost 5432 host_agent postgres '<DB_PASSWORD>'
```

Each successful execution adds one usage record.

#### ddl.sql

Creates the host_info and host_usage tables, including their
primary key, unique constraint, and foreign key.
The host_agent database must already exist.

```bash
psql -h localhost -p 5432 -U postgres -d host_agent -W \
  -v ON_ERROR_STOP=1 -f sql/ddl.sql
```

Existing tables are skipped rather than recreated.
The script does not update the structure of existing tables.

#### Crontab

A cron job runs host_usage.sh every minute.

```bash
crontab -e
```

Example configuration:

```cron
PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
* * * * * /bin/bash /absolute/path/to/linux_sql/scripts/host_usage.sh localhost 5432 host_agent postgres '<DB_PASSWORD>' >> /home/rocky/host_usage.log 2>&1
```

Replace the script and log paths with paths for your environment.
Do not add a second identical job if collection is already configured.

Check the installed schedule and recent execution output:

```bash
crontab -l
tail -n 10 /home/rocky/host_usage.log
```

#### queries.sql

Reserved for analytical queries over the collected monitoring data.
The queries and their business purposes will be documented after
implementation.
