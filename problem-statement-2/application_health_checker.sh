#!/usr/bin/env bash

set -euo pipefail

# Validate arguments
if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <http-or-https-url>" >&2
    exit 2
fi

URL=$1

# Validate URL protocol
case "$URL" in
    http://*|https://*) ;;
    *)
        echo "ERROR: URL must start with http:// or https://" >&2
        exit 2
        ;;
esac

# Check curl availability
if ! command -v curl >/dev/null 2>&1; then
    echo "ERROR: curl is required." >&2
    exit 2
fi

# Configure curl options
curl_args=(
    --silent
    --show-error
    --output /dev/null
    --write-out "%{http_code} %{time_total}"
    --connect-timeout 3
    --max-time 10
    -H "Connection: close"
)

# Optional TLS certificate
if [[ -n "${CA_CERT:-}" ]]; then
    curl_args+=(--cacert "$CA_CERT")
fi

# Optional hostname resolution
if [[ -n "${RESOLVE:-}" ]]; then
    curl_args+=(--resolve "$RESOLVE")
fi

timestamp=$(date '+%F %T')

# Perform application health check
if result=$(curl "${curl_args[@]}" -- "$URL"); then

    read -r status response_time <<< "$result"

    if [[ "$status" =~ ^2[0-9]{2}$ ]]; then

        printf '[%s] [UP] %s | HTTP %s | Response time: %ss\n' \
            "$timestamp" "$URL" "$status" "$response_time"

        exit 0

    else

        printf '[%s] [DOWN] %s | HTTP %s | Response time: %ss\n' \
            "$timestamp" "$URL" "$status" "$response_time"

        exit 1

    fi

else

    curl_exit=$?

    printf '[%s] [DOWN] %s | Request failed (curl exit: %s)\n' \
        "$timestamp" "$URL" "$curl_exit"

    exit 1

fi