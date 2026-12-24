#!/usr/bin/env bash

docker network inspect rabbitmq_network >/dev/null 2>&1 || docker network create rabbitmq_network
docker network inspect app_network >/dev/null 2>&1 || docker network create app_network
