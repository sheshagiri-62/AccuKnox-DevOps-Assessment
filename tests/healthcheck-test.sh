#!/usr/bin/env bash

set -u

IMAGE_NAME="${IMAGE_NAME:-wisecow:release-precheck-v1.0.1}"
COMPLETE_NAME="${COMPLETE_NAME:-wisecow-health-complete-$$}"
PARTIAL_NAME="${PARTIAL_NAME:-wisecow-health-partial-$$}"
FAILED_NAME="${FAILED_NAME:-wisecow-health-failed-$$}"

CONTAINERS=()

cleanup() {
    local exit_code=$?

    if (( ${#CONTAINERS[@]} > 0)); then
        "${DOCKER_BIN[@]}" rm -f "${CONTAINERS[@]}" >/dev/null 2>&1 || true
    fi

    exit "${exit_code}"
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

select_docker() {
    if command -v docker >/dev/null 2>&1; then
        DOCKER_BIN=(docker)
    elif command -v docker.exe >/dev/null 2>&1; then
        DOCKER_BIN=(docker.exe)
    else
        echo "FAIL: Docker CLI unavailable." >&2
        exit 1
    fi
}

wait_for_health() {
    local container="$1"
    local deadline=$((SECONDS + 60))
    local status=""

    while (( SECONDS < deadline)); do
        status=$("${DOCKER_BIN[@]}" inspect --format '{{.State.Health.Status}}' \
            "${container}" 2>/dev/null) || status=""

        if [[ "${status}" == "healthy" ]]; then
            return 0
        fi

        sleep 1
    done

    return 1
}

select_docker
trap cleanup EXIT

"${DOCKER_BIN[@]}" info >/dev/null 2>&1 \
    || fail "Docker daemon unavailable."

HEALTH_COMMAND=$("${DOCKER_BIN[@]}" image inspect "${IMAGE_NAME}" \
    | grep -m1 'curl --fail' \
    | sed 's/^ *"//; s/"$//') \
    || fail "Could not read candidate health-check command."

[[ -n "${HEALTH_COMMAND}" ]] \
    || fail "Candidate health-check command was empty."

"${DOCKER_BIN[@]}" run -d \
    --name "${COMPLETE_NAME}" \
    --read-only \
    --tmpfs "/app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001,mode=0750" \
    "${IMAGE_NAME}" >/dev/null \
    || fail "Could not start complete-response container."

CONTAINERS+=("${COMPLETE_NAME}")

wait_for_health "${COMPLETE_NAME}" \
    || fail "Complete-response container did not become healthy."

"${DOCKER_BIN[@]}" exec "${COMPLETE_NAME}" sh -c "${HEALTH_COMMAND}" \
    || fail "Complete-response health command failed."

PARTIAL_COMMAND='printf "%s\n" "#!/bin/sh" "printf \"%b\" \"HTTP/1.1 200 OK\\r\\nContent-Length: 100\\r\\n\\r\\n<pre>partial\"" > /app/runtime/partial.sh; chmod +x /app/runtime/partial.sh; exec socat TCP-LISTEN:4499,reuseaddr,fork EXEC:/app/runtime/partial.sh'

"${DOCKER_BIN[@]}" run -d \
    --name "${PARTIAL_NAME}" \
    --entrypoint=//bin/sh \
    --read-only \
    --tmpfs "/app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001,mode=0750" \
    "${IMAGE_NAME}" -c "${PARTIAL_COMMAND}" >/dev/null \
    || fail "Could not start partial-response container."

CONTAINERS+=("${PARTIAL_NAME}")

sleep 2

if "${DOCKER_BIN[@]}" exec "${PARTIAL_NAME}" sh -c "${HEALTH_COMMAND}"; then
    fail "Partial-response health command incorrectly succeeded."
fi

"${DOCKER_BIN[@]}" run -d \
    --name "${FAILED_NAME}" \
    --entrypoint=//bin/sh \
    --read-only \
    --tmpfs "/app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001,mode=0750" \
    "${IMAGE_NAME}" -c 'sleep 60' >/dev/null \
    || fail "Could not start failed-request container."

CONTAINERS+=("${FAILED_NAME}")

sleep 2

if "${DOCKER_BIN[@]}" exec "${FAILED_NAME}" sh -c "${HEALTH_COMMAND}"; then
    fail "Failed-request health command incorrectly succeeded."
fi

echo "PASS: Complete response passed the candidate health command."
echo "PASS: Partial response failed the candidate health command."
echo "PASS: Failed request failed the candidate health command."
echo "SUMMARY: Docker health-check regression tests passed."
