#!/usr/bin/env bash

set -u

IMAGE_NAME="${IMAGE_NAME:-wisecow:phase2}"
HOST_PORT="${HOST_PORT:-8080}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-5}"
CONTAINER_NAME="${CONTAINER_NAME:-wisecow-smoke-$$}"
READINESS_SECONDS="${READINESS_SECONDS:-60}"

CONTAINER_CREATED=false
RESPONSE_FILE=""

cleanup() {
    local exit_code=$?

    if [[ "${CONTAINER_CREATED}" == "true" ]]; then
        "${DOCKER_BIN[@]}" rm -f "${CONTAINER_NAME}" >/dev/null 2>&1 || true
    fi

    if [[ -n "${RESPONSE_FILE}" && -f "${RESPONSE_FILE}" ]]; then
        rm -f "${RESPONSE_FILE}"
    fi

    exit "${exit_code}"
}

fail() {
    echo "FAIL: $*" >&2
    if [[ "${CONTAINER_CREATED}" == "true" ]]; then
        echo "--- docker logs ---" >&2
        "${DOCKER_BIN[@]}" logs "${CONTAINER_NAME}" >&2 || true
        echo "--- docker inspect ---" >&2
        "${DOCKER_BIN[@]}" inspect "${CONTAINER_NAME}" >&2 || true
    fi
    exit 1
}

select_docker() {
    if command -v docker >/dev/null 2>&1; then
        DOCKER_BIN=(docker)
    elif command -v docker.exe >/dev/null 2>&1; then
        DOCKER_BIN=(docker.exe)
    else
        echo "FAIL: Docker CLI is unavailable." >&2
        exit 1
    fi
}

wait_for_http() {
    local deadline=$((SECONDS + READINESS_SECONDS))
    local code=""

    while (( SECONDS < deadline )); do
        code=$(curl -sS -o "${RESPONSE_FILE}" -w '%{http_code}' \
            --max-time "${TIMEOUT_SECONDS}" \
            "http://127.0.0.1:${HOST_PORT}/" 2>/dev/null) || code=""

        if [[ "${code}" == "200" ]]; then
            return 0
        fi

        sleep 1
    done

    return 1
}

wait_for_healthy() {
    local deadline=$((SECONDS + READINESS_SECONDS))
    local status=""

    while (( SECONDS < deadline )); do
        status=$("${DOCKER_BIN[@]}" inspect --format '{{.State.Health.Status}}' \
            "${CONTAINER_NAME}" 2>/dev/null) || status=""

        if [[ "${status}" == "healthy" ]]; then
            return 0
        fi

        sleep 1
    done

    return 1
}

select_docker
trap cleanup EXIT

echo "Docker smoke test"
echo "Image: ${IMAGE_NAME}"
echo "Host port: ${HOST_PORT}"
echo "Container: ${CONTAINER_NAME}"

"${DOCKER_BIN[@]}" info >/dev/null 2>&1 \
    || fail "Docker daemon is unavailable."

RESPONSE_FILE=$(mktemp) \
    || fail "Could not create a temporary response file."

"${DOCKER_BIN[@]}" run -d \
    --name "${CONTAINER_NAME}" \
    --publish "127.0.0.1:${HOST_PORT}:4499" \
    "${IMAGE_NAME}" >/dev/null \
    || fail "Could not start the disposable container."

CONTAINER_CREATED=true

wait_for_http \
    || fail "HTTP readiness did not complete within ${READINESS_SECONDS} seconds."

http_code=$(curl -sS -o "${RESPONSE_FILE}" -w '%{http_code}' \
    --max-time "${TIMEOUT_SECONDS}" \
    "http://127.0.0.1:${HOST_PORT}/") \
    || fail "HTTP request failed."

[[ "${http_code}" == "200" ]] \
    || fail "Expected HTTP 200, received ${http_code}."

grep -q '<pre>' "${RESPONSE_FILE}" \
    || fail "Response did not contain the expected <pre> element."

grep -q '\^__\^' "${RESPONSE_FILE}" \
    || fail "Response did not contain cowsay ASCII output."

runtime_uid=$("${DOCKER_BIN[@]}" exec "${CONTAINER_NAME}" id -u) \
    || fail "Could not read the container UID."

runtime_gid=$("${DOCKER_BIN[@]}" exec "${CONTAINER_NAME}" id -g) \
    || fail "Could not read the container GID."

[[ "${runtime_uid}" == "10001" && "${runtime_gid}" == "10001" ]] \
    || fail "Expected UID/GID 10001/10001, received ${runtime_uid}/${runtime_gid}."

wait_for_healthy \
    || fail "Docker health status did not become healthy."

"${DOCKER_BIN[@]}" restart "${CONTAINER_NAME}" >/dev/null \
    || fail "Could not restart the container."

wait_for_http \
    || fail "HTTP readiness failed after container restart."

wait_for_healthy \
    || fail "Health status did not become healthy after restart."

echo "PASS: Docker daemon is available."
echo "PASS: Container started and returned HTTP 200."
echo "PASS: Response contains HTML and cowsay output."
echo "PASS: Container runs as UID/GID 10001/10001."
echo "PASS: Docker health status became healthy."
echo "PASS: Container restart preserved application availability."
echo "SUMMARY: All Docker smoke tests passed."
