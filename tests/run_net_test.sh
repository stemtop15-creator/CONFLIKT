#!/bin/sh
# Two-process LAN test: starts a host and a client on this machine (127.0.0.1).
# Usage: GODOT=/path/to/godot sh tests/run_net_test.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.."
$GODOT --headless --path . res://tests/net_test.tscn -- host /tmp/net_host.json > /tmp/net_host.log 2>&1 &
HOST=$!
sleep 4
$GODOT --headless --path . res://tests/net_test.tscn -- client /tmp/net_client.json > /tmp/net_client.log 2>&1
wait $HOST
grep "NET TEST" /tmp/net_host.log /tmp/net_client.log
