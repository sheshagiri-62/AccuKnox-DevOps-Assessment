#!/usr/bin/env bash

set -u

readonly SRVPORT="${SRVPORT:-4499}"
readonly MAX_CHILDREN="${MAX_CHILDREN:-10}"
readonly SOCKET_TIMEOUT="${SOCKET_TIMEOUT:-5}"
readonly SOCAT_VERBOSE="${SOCAT_VERBOSE:-0}"

SOCAT_PID=""
SOCAT_LOG_ARGS=()

validate_numeric() {
    local name="$1"
    local value="$2"

    if [[ ! "${value}" =~ ^[0-9]+$ ]]; then
        printf 'Invalid %s value: %s\n' "${name}" "${value}" >&2
        exit 2
    fi
}

validate_numeric "SRVPORT" "${SRVPORT}"
validate_numeric "MAX_CHILDREN" "${MAX_CHILDREN}"
validate_numeric "SOCKET_TIMEOUT" "${SOCKET_TIMEOUT}"
validate_numeric "SOCAT_VERBOSE" "${SOCAT_VERBOSE}"

if (( SRVPORT < 1 || SRVPORT > 65535 )); then
    printf 'SRVPORT must be between 1 and 65535.\n' >&2
    exit 2
fi

if (( MAX_CHILDREN < 1 || MAX_CHILDREN > 100)); then
    printf 'MAX_CHILDREN must be between 1 and 100.\n' >&2
    exit 2
fi

if (( SOCKET_TIMEOUT < 1 || SOCKET_TIMEOUT > 60)); then
    printf 'SOCKET_TIMEOUT must be between 1 and 60.\n' >&2
    exit 2
fi

if (( SOCAT_VERBOSE < 0 || SOCAT_VERBOSE > 4)); then
    printf 'SOCAT_VERBOSE must be between 0 and 4.\n' >&2
    exit 2
fi

for ((i=0; i<SOCAT_VERBOSE; i++)); do
    SOCAT_LOG_ARGS+=("-d")
done

shutdown() {
    trap - TERM INT

    if [[ -n "${SOCAT_PID}" ]]; then
        kill -TERM -- "-${SOCAT_PID}" 2>/dev/null || true
        wait "${SOCAT_PID}" 2>/dev/null || true
    fi

    exit 0
}

trap shutdown TERM INT

printf 'Wisdom reliability candidate served on port=%s...\n' "${SRVPORT}"

setsid socat "${SOCAT_LOG_ARGS[@]}" -T "${SOCKET_TIMEOUT}" \
    "TCP-LISTEN:${SRVPORT},reuseaddr,fork,max-children=${MAX_CHILDREN}" \
    EXEC:/app/handle-request.sh &
SOCAT_PID=$!

wait "${SOCAT_PID}"
exit_code=$?

exit "${exit_code}"
