#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-im
uri='ldaps://directory.sa7.test'
export LDAPTLS_REQCERT=demand
printf 'Root DSE over LDAPS:\n'
ldapsearch -LLL -x -H "$uri" -s base -b '' namingContexts |
    grep -Fx 'namingContexts: dc=lab,dc=local'

printf 'Bind as absent test user:\n'
if ldapwhoami -x -H "$uri" -D 'uid=sa7-absent,ou=people,dc=lab,dc=local' \
    -w 'invalid-test-value'; then
    printf 'Unexpectedly accepted\n' >&2
    exit 1
else
    code=$?
    printf 'LDAP exit: %s\n' "$code"
    test "$code" = 49
fi
