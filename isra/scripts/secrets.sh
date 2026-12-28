#!/bin/sh
# Encrypted file backend & keyring probe for isra Secrets.qml
set -eu

derive_key() {
    mid=$(cat /etc/machine-id 2>/dev/null || cat /var/lib/dbus/machine-id 2>/dev/null || echo nomachineid)
    k=$(printf '%s' "$mid:${USER-}" | openssl dgst -sha256 -binary | od -An -tx1 | tr -d ' \n')
    case "$k" in *[!0-9a-f]*|"") exit 3 ;; esac
    [ "${#k}" -eq 64 ] || exit 3
    printf '%s' "$k" > "$1"
}

keyring="service israshell username secrets"

mark() {
    mkdir -p "$(dirname "$1")"
    : > "$1"
}

case "${1:-}" in
    probe)
        if command -v secret-tool >/dev/null 2>&1 \
            && printf probe | secret-tool store --label='isra probe' service israshell-probe username probe >/dev/null 2>&1; then
            secret-tool clear service israshell-probe username probe >/dev/null 2>&1 || true
            exit 0
        fi
        [ -f "$2" ] && exit 3
        exit 1
        ;;
    read-keyring)
        errf=$(mktemp)
        trap 'rm -f "$errf"' EXIT
        out=$(secret-tool lookup $keyring 2>"$errf") || true
        if [ -n "$out" ]; then
            mark "$2"
            printf '%s' "$out"
        elif [ -s "$errf" ] || [ -f "$2" ]; then
            exit 4
        fi
        ;;
    write-keyring)
        payload=$(head -c "$3")
        if [ "$payload" = "{}" ]; then
            secret-tool clear $keyring
            rm -f "$2"
        else
            printf '%s' "$payload" | secret-tool store --label='isra secrets' $keyring
            mark "$2"
        fi
        ;;
    read-file)
        [ -f "$2" ] || exit 0
        umask 077
        d=$(mktemp -d "${TMPDIR:-/tmp}/israshell-secrets.XXXXXX")
        trap 'rm -rf "$d"' EXIT
        derive_key "$d/pass"
        openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass "file:$d/pass" -in "$2" -base64 2>/dev/null
        ;;
    write-file)
        umask 077
        d=$(mktemp -d "${TMPDIR:-/tmp}/israshell-secrets.XXXXXX")
        trap 'rm -rf "$d"' EXIT
        head -c "$3" > "$d/in"
        derive_key "$d/pass"
        mkdir -p "$(dirname "$2")"
        openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass "file:$d/pass" -in "$d/in" -out "$d/out" -base64
        chmod 600 "$d/out"
        mv -f "$d/out" "$2"
        ;;
    *)
        exit 2
        ;;
esac
