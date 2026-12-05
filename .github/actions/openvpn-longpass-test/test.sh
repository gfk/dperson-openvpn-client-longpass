#!/usr/bin/env bash
# End-to-end long-password test.
#
# Starts an OpenVPN server and a client, both from IMAGE, on a private Docker
# network. The client goes through the image's own entrypoint (openvpn.sh -a
# 'user;password'), like a real user would. The server's auth script checks
# that the password arrived intact, and the client must complete its
# connection.
#
# Usage: test.sh IMAGE [LENGTH]
#   LENGTH   password length in characters (default 1000)
#   TIMEOUT  environment variable: seconds to wait for each side (default 60)
# Needs docker (with /dev/net/tun on the host) and openssl.
set -euo pipefail

image=${1:?usage: test.sh IMAGE [LENGTH]}
length=${2:-1000}
timeout=${TIMEOUT:-60}
here=$(cd "$(dirname "$0")" && pwd)
id="longpass-test-$$-$RANDOM"
work=$(mktemp -d)

cleanup() {
    docker rm -f "$id-server" "$id-client" >/dev/null 2>&1 || true
    docker network rm "$id" >/dev/null 2>&1 || true
    rm -rf "$work"
}
trap cleanup EXIT

# wait_for CONTAINER REGEX: wait until the container's log matches REGEX.
# Fails if the container stops or TIMEOUT expires first. grep reads the whole
# log (no -q) so that pipefail never sees docker logs killed by SIGPIPE.
wait_for() {
    local i
    for ((i = 0; i < timeout; i++)); do
        if docker logs "$1" 2>&1 | grep -E -- "$2" >/dev/null; then
            return 0
        fi
        [ "$(docker inspect -f '{{.State.Running}}' "$1")" = true ] || return 1
        sleep 1
    done
    return 1
}

fail() {
    local c
    for c in server client; do
        echo "----- $c log -----"
        docker logs "$id-$c" 2>&1 | tail -n 80 || true
    done
    echo "FAIL: $*" >&2
    exit 1
}

# Throwaway PKI: a CA and a server certificate. The client presents no
# certificate; it authenticates with the username/password only.
mkdir "$work/server" "$work/client"
cnf="$here/openssl.cnf"
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
    -out "$work/ca.key" 2>/dev/null
openssl req -x509 -new -config "$cnf" -extensions ca -key "$work/ca.key" \
    -subj "/CN=longpass-test-ca" -days 2 -out "$work/server/ca.crt"
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
    -out "$work/server/server.key" 2>/dev/null
openssl req -new -config "$cnf" -key "$work/server/server.key" \
    -subj "/CN=vpn-server" -out "$work/server.csr"
openssl x509 -req -in "$work/server.csr" -CA "$work/server/ca.crt" \
    -CAkey "$work/ca.key" -set_serial 2 -days 2 \
    -extfile "$cnf" -extensions server -out "$work/server/server.crt" 2>/dev/null
cp "$here/server.conf" "$here/verify.sh" "$work/server/"
cp "$work/server/ca.crt" "$work/client/vpn-ca.crt"
cp "$here/client.conf" "$work/client/vpn.conf"

# A random token in the base64url alphabet, like the payload of a JWT.
password=$(openssl rand -base64 "$length" | tr -d '\n=' | tr '+/' '-_' | cut -c "1-$length")
[ "${#password}" -eq "$length" ] || { echo "could not generate the password" >&2; exit 1; }
printf '%s' "$password" >"$work/server/expected-password"

echo "Testing $image with a $length-character password"
docker network create "$id" >/dev/null

docker create --name "$id-server" --network "$id" --network-alias vpn-server \
    --cap-add NET_ADMIN --device /dev/net/tun \
    --entrypoint openvpn "$image" --config /etc/longpass-test/server.conf >/dev/null
docker cp "$work/server" "$id-server:/etc/longpass-test"
docker start "$id-server" >/dev/null
wait_for "$id-server" 'Initialization Sequence Completed' || fail "the server did not start"

docker create --name "$id-client" --network "$id" \
    --cap-add NET_ADMIN --device /dev/net/tun \
    "$image" -D -a "longpass-test;$password" >/dev/null
docker cp "$work/client/." "$id-client:/vpn"
docker start "$id-client" >/dev/null
wait_for "$id-client" 'Initialization Sequence Completed|AUTH_FAILED' ||
    fail "the client did not finish connecting within ${timeout}s"

docker logs "$id-server" 2>&1 | grep -F 'longpass-test: password received intact' >/dev/null ||
    fail "the server did not receive the $length-character password intact"
docker logs "$id-client" 2>&1 | grep -F 'Initialization Sequence Completed' >/dev/null ||
    fail "the client was refused"

echo "PASS: the server received the $length-character password intact and the client connected"
