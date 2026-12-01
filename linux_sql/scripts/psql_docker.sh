#!/bin/bash

# Capture command-line arguments
cmd=$1
db_username=$2
db_password=$3

# Start Docker if needed
sudo systemctl is-active --quiet docker ||
  sudo systemctl start docker || exit 1

# Confirm the current user can access Docker
docker info > /dev/null || exit 1

# Check whether the container exists
docker container inspect jrvs-psql > /dev/null 2>&1
container_status=$?

case "$cmd" in
  create)
    if [ "$container_status" -eq 0 ]; then
      echo "Container already exists"
      exit 1
    fi

    if [ "$#" -ne 3 ] ||
       [ -z "$db_username" ] ||
       [ -z "$db_password" ]; then
      echo "Usage: $0 create db_username db_password"
      exit 1
    fi

    docker volume create pgdata || exit 1

    docker run --name jrvs-psql \
      -e POSTGRES_USER="$db_username" \
      -e POSTGRES_PASSWORD="$db_password" \
      -d \
      -v pgdata:/var/lib/postgresql/data \
      -p 127.0.0.1:5432:5432 \
      postgres:16-alpine

    exit $?
    ;;

  start|stop)
    if [ "$#" -ne 1 ]; then
      echo "Usage: $0 start|stop"
      exit 1
    fi

    if [ "$container_status" -ne 0 ]; then
      echo "Container does not exist. Run create first."
      exit 1
    fi

    docker container "$cmd" jrvs-psql
    exit $?
    ;;

  *)
    echo "Usage: $0 create db_username db_password"
    echo "       $0 start|stop"
    exit 1
    ;;
esac
