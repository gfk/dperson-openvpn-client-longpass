#!/bin/sh
# auth-user-pass-verify script of the test server (via-env): OpenVPN passes the
# credentials in the $username and $password environment variables.
expected=$(cat /etc/longpass-test/expected-password)
# shellcheck disable=SC2154 # $password is set by OpenVPN
if [ "$password" = "$expected" ]; then
    echo "longpass-test: password received intact (${#password} characters)"
    exit 0
fi
echo "longpass-test: password mismatch: received ${#password} characters, expected ${#expected}"
exit 1
