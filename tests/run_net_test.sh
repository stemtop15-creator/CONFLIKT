#!/bin/sh
# Two-process network test: starts a host and a client on this machine.
#   GODOT=/path/to/godot sh tests/run_net_test.sh                   (LAN / ENet)
#   NET_TRANSPORT=relay GODOT=... sh tests/run_net_test.sh          (online room code via relay/server.js)
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.."
RELAY_PID=""
rm -f /tmp/net_code.txt
if [ "$NET_TRANSPORT" = "relay" ] && [ -z "$RELAY_URL" ]; then
	PORT=8090 node relay/server.js > /tmp/relay.log 2>&1 &
	RELAY_PID=$!
	sleep 1
fi
$GODOT --headless --path . res://tests/net_test.tscn -- host /tmp/net_host.json > /tmp/net_host.log 2>&1 &
HOST=$!
sleep 4
$GODOT --headless --path . res://tests/net_test.tscn -- client /tmp/net_client.json > /tmp/net_client.log 2>&1
wait $HOST
[ -n "$RELAY_PID" ] && kill $RELAY_PID
grep "NET TEST" /tmp/net_host.log /tmp/net_client.log
