#!/bin/sh
# Run the daemon with fake wg, logger and curl in a temp directory.
# Needs jq, but no root, network or WireGuard. Takes under a minute.

[ -e /etc/openwrt_release ] && { echo "not for OpenWrt" >&2; exit 1; }
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d) || exit 1
export T PEERS CURL_DELAY CURL_FAIL
pid=''
failed=0

stop() {
	[ -n "$pid" ] && kill "$pid" 2>/dev/null && wait "$pid" 2>/dev/null
	pid=''
}
trap 'stop; rm -rf "$T"' EXIT
trap 'exit 1' INT TERM

mkdir "$T/bin"
sed "s|STATE=/run/|STATE=$T/run/|" wireguard-endpoint-log > "$T/daemon"

cat > "$T/bin/wg" <<'STUB'
#!/bin/sh
[ ! -e "$T/fail" ] && cat "$T/endpoints"
STUB
cat > "$T/bin/logger" <<'STUB'
#!/bin/sh
shift 4
echo "$*" >> "$T/syslog"
STUB
cat > "$T/bin/curl" <<'STUB'
#!/bin/sh
[ -n "$CURL_FAIL" ] && exit 22
sleep "${CURL_DELAY:-0}"
echo '{"ip":"x","org":"AS64500 Example Inc","city":"Flagstaff","region":"Arizona","country":"US"}'
STUB
chmod +x "$T/bin/"*

# start <daemon arguments>
start() {
	stop
	rm -rf "${T:?}/run"
	: > "$T/syslog"
	PATH="$T/bin:$PATH" sh "$T/daemon" "$@" 2>> "$T/stderr" &
	pid=$!
}

# peers <key number> <endpoint> ...: what the fake wg reports
peers() {
	while [ $# -ge 2 ]; do
		printf 'wg0\t%s\t%s\n' "$(key "$1")" "$2"
		shift 2
	done > "$T/endpoints.new"
	mv "$T/endpoints.new" "$T/endpoints"
}

key() { printf '%043d=' "$1"; }

count() { grep -cF -- "$1" "$T/syslog"; }

# is <description> <actual> <expected>
is() {
	if [ "$2" = "$3" ]; then
		echo "ok    $1"
	else
		echo "FAIL  $1: got '$2', expected '$3'"
		failed=1
	fi
}

PEERS="
$(key 1) my phone
$(key 2) laptop
"
peers 1 192.0.2.1:1000 2 '[2001:db8::1]:1000' 3 192.0.2.3:1000 4 '(none)'
start 1 1 "$T/log" 0 0
sleep 3
is "named peer, logged once" "$(count 'peer=myphone endpoint=192.0.2.1 ')" 1
is "IPv6 peer" "$(count 'peer=laptop endpoint=2001:db8::1 ')" 1
is "unlisted peer" "$(count 'peer=unnamed endpoint=192.0.2.3 ')" 1
is "peer without endpoint" "$(count "pubkey=$(key 4)")" 0
is "valid PEERS accepted" "$(count 'PEERS has a line')" 0
is "LOG_FILE mode" "$(ls -l "$T/log" | cut -c1-10)" -rw-------

peers 1 192.0.2.1:2000
sleep 2
is "port change ignored" "$(count 'endpoint=192.0.2.1 ')" 1
peers 1 192.0.2.9:2000
sleep 2
is "address change logged" "$(count 'endpoint=192.0.2.9 ')" 1

touch "$T/fail"
peers 1 192.0.2.9:2000 5 192.0.2.5:1000
sleep 3
rm "$T/fail"
sleep 2
is "wg failure reported once" "$(count 'wg show failed')" 1
is "wg recovery reported once" "$(count 'wg show working again')" 1
is "new peer logged after failure" "$(count 'endpoint=192.0.2.5 ')" 1
is "old peer not repeated" "$(count 'endpoint=192.0.2.9 ')" 1

rm -rf "${T:?}/run"
peers 1 192.0.2.9:2000 6 192.0.2.6:1000
sleep 2
is "new peer logged after state is deleted" "$(count 'endpoint=192.0.2.6 ')" 1

peers 1 198.51.100.5:1000 2 10.1.2.3:1000
start 1 1 '' 0 0 198.51.100.0/24 10.0.0.0/x 010.0.0.0/8
sleep 2
is "ignored range" "$(count 'endpoint=198.51.100.5 ')" 0
is "address outside range" "$(count 'endpoint=10.1.2.3 ')" 1
is "invalid ranges reported" "$(count 'invalid ignore_cidr')" 2

set --
for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
	set -- "$@" "$n" "8.8.8.$n:1000"
done
peers "$@"
CURL_DELAY=1
start 1 1 '' 1 1
sleep 11
found=$(count 'City=Flagstaff,Arizona Country=US ISP=Example ASN=AS64500 ')
is "slow lookups lose no peers" "$(count 'endpoint=8.8.8.')" 12
is "slow lookups stop early" "$([ "$found" -ge 1 ] && [ "$found" -lt 12 ] && echo yes)" yes

peers 1 8.8.8.8:1000
CURL_DELAY=0 CURL_FAIL=1
start 1 1 '' 1 1
sleep 2
is "failed lookup still logs" "$(count 'City= Country= ISP= ASN= endpoint=8.8.8.8 ')" 1

PEERS="
$(key 1) myphone
LOG_FILE=/var/log/x"
start 1 1 '' 0 0
sleep 1
is "missing PEERS quote reported" "$(count 'PEERS has a line')" 1

PEERS=''
start '' '' '' '' ''
sleep 1
is "empty settings reported" "$(count 'no settings read')" 1
is "fallback defaults" "$(count 'started interval=2s ip_only=1 asn=0 geoip=0')" 1

is "nothing on stderr" "$(cat "$T/stderr")" ''

exit "$failed"
