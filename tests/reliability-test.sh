#!/usr/bin/env bash

set -u

IMAGE_NAME="${IMAGE_NAME:-wisecow:release-precheck-v1.0.1}"
HOST_PORT="${HOST_PORT:-8090}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-5}"
CONTAINER_NAME="${CONTAINER_NAME:-wisecow-reliability-$$}"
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

select_curl() {
    if command -v curl.exe >/dev/null 2>&1; then
        CURL_BIN=(curl.exe)
    elif command -v curl >/dev/null 2>&1; then
        CURL_BIN=(curl)
    else
        echo "FAIL: curl unavailable." >&2
        exit 1
    fi
}

fail() {
    echo "FAIL: $*" >&2
    if [[ "${CONTAINER_CREATED}" == "true" ]]; then
        "${DOCKER_BIN[@]}" logs "${CONTAINER_NAME}" >&2 || true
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
        echo "FAIL: Docker CLI unavailable." >&2
        exit 1
    fi
}

http_request() {
    "${CURL_BIN[@]}" -sS -o "${RESPONSE_FILE}" -w '%{http_code} %{time_total}' \
        --max-time "${TIMEOUT_SECONDS}" \
        "http://127.0.0.1:${HOST_PORT}/"
}

raw_request() {
    local mode="$1"

    powershell.exe -NoProfile -File "$(pwd -W)/tests/raw-request.ps1" \
        -Port "${HOST_PORT}" -Mode "${mode}"
}

wait_for_http() {
    local deadline=$((SECONDS + READINESS_SECONDS))
    local result=""

    while (( SECONDS < deadline)); do
        result=$(http_request 2>/dev/null) || result=""
        if [[ "${result}" == 200* ]]; then
            return 0
        fi
        sleep 1
    done

    return 1
}

wait_for_healthy() {
    local deadline=$((SECONDS + READINESS_SECONDS))
    local status=""

    while (( SECONDS < deadline)); do
        status=$("${DOCKER_BIN[@]}" inspect --format '{{.State.Health.Status}}' \
            "${CONTAINER_NAME}" 2>/dev/null) || status=""
        if [[ "${status}" == "healthy" ]]; then
            return 0
        fi
        sleep 1
    done

    return 1
}

run_sequential() {
    local count="$1"
    local delay_seconds="$2"
    local i result code total_time
    local success=0 failures=0
    local min=999 max=0 sum=0

    for ((i=1; i<=count; i++)); do
        result=$(http_request 2>/dev/null) || result=""
        code="${result%% *}"
        total_time="${result#* }"

        if [[ "${code}" == "200" ]]; then
            success=$((success + 1))
            sum=$(awk -v a="${sum}" -v b="${total_time}" 'BEGIN { print a+b }')
            min=$(awk -v a="${min}" -v b="${total_time}" 'BEGIN { print (b<a ? b : a) }')
            max=$(awk -v a="${max}" -v b="${total_time}" 'BEGIN { print (b>a ? b : a) }')
        else
            failures=$((failures + 1))
        fi

        if (( i < count )) && [[ "${delay_seconds}" != "0" ]]; then
            sleep "${delay_seconds}"
        fi
    done

    echo "SEQUENTIAL count=${count} success=${success} failures=${failures} min=${min} max=${max} average=$(awk -v s="${sum}" -v n="${success}" 'BEGIN { print (n ? s/n : 0) }')"
    [[ "${success}" -eq "${count}" ]]
}

run_concurrent() {
    local count="$1"
    local output

    output=$(powershell.exe -NoProfile -File "$(pwd -W)/tests/concurrency-test.ps1" \
        -Count "${count}" -Port "${HOST_PORT}" -TimeoutSeconds "${TIMEOUT_SECONDS}") \
        || fail "Concurrent test ${count} failed."

    echo "${output}"
    grep -q "CONCURRENT count=${count} success=${count} failures=0" <<< "${output}" \
        || fail "Concurrent test ${count} did not return all successes."
}

test_http_headers() {
    local header_file body_file length body_bytes

    header_file=$(mktemp) || fail "Could not create header file."
    body_file=$(mktemp) || fail "Could not create body file."

    "${CURL_BIN[@]}" -sS -D "${header_file}" -o "${body_file}" \
        --max-time "${TIMEOUT_SECONDS}" \
        "http://127.0.0.1:${HOST_PORT}/" \
        || fail "Could not retrieve candidate headers."

    grep -q '^HTTP/1.1 200 OK' "${header_file}" \
        || fail "Expected HTTP/1.1 200 OK."
    grep -q '^Content-Type: text/html; charset=utf-8' "${header_file}" \
        || fail "Expected text/html Content-Type."
    grep -q '^Connection: close' "${header_file}" \
        || fail "Expected Connection: close."
    od -An -tx1 "${header_file}" | grep -q '0d' \
        || fail "Expected CRLF header line endings."

    length=$(awk 'tolower($1) == "content-length:" { gsub("\r", "", $2); print $2 }' "${header_file}")
    body_bytes=$(wc -c < "${body_file}")

    [[ "${length}" == "${body_bytes}" ]] \
        || fail "Content-Length ${length} did not match body bytes ${body_bytes}."

    grep -q '<pre>' "${body_file}" \
        || fail "Response did not contain <pre>."
    grep -q '</pre>' "${body_file}" \
        || fail "Response did not contain </pre>."
    grep -q '\^__\^' "${body_file}" \
        || fail "Response did not contain cowsay output."

    rm -f "${header_file}" "${body_file}"
    echo "PASS: GET headers, CRLF, Content-Length, and body are valid."
}

test_http_correctness() {
    local header_file body_file response status

    header_file=$(mktemp) || fail "Could not create HEAD header file."
    body_file=$(mktemp) || fail "Could not create HEAD body file."

    status=$("${CURL_BIN[@]}" -sS -X HEAD -D "${header_file}" -o "${body_file}" \
        -w '%{http_code}' --max-time "${TIMEOUT_SECONDS}" \
        "http://127.0.0.1:${HOST_PORT}/") \
        || fail "HEAD request failed."

    [[ "${status}" == "200" ]] || fail "Expected HEAD status 200."
    grep -q '^HTTP/1.1 200 OK' "${header_file}" \
        || fail "HEAD response did not contain HTTP 200."
    grep -q '^Content-Type: text/html; charset=utf-8' "${header_file}" \
        || fail "HEAD response did not contain Content-Type."
    if grep -q '^Content-Length:' "${header_file}"; then
        fail "HEAD response incorrectly included Content-Length."
    fi
    [[ ! -s "${body_file}" ]] || fail "HEAD response included a body."

    rm -f "${header_file}" "${body_file}"

    header_file=$(mktemp) || fail "Could not create 405 header file."
    body_file=$(mktemp) || fail "Could not create 405 body file."

    status=$("${CURL_BIN[@]}" -sS -X POST -D "${header_file}" -o "${body_file}" \
        -w '%{http_code}' --max-time "${TIMEOUT_SECONDS}" \
        "http://127.0.0.1:${HOST_PORT}/") \
        || fail "POST request failed."

    [[ "${status}" == "405" ]] || fail "Expected POST status 405."
    grep -q '^Allow: GET, HEAD' "${header_file}" \
        || fail "405 response did not include Allow: GET, HEAD."

    rm -f "${header_file}" "${body_file}"

    response=$(raw_request malformed-head)
    grep -q '^HTTP/1.1 400' <<< "${response}" \
        || fail "HEAD malformed request did not return 400."
    error_body=$(printf '%s' "${response}" \
        | awk 'BEGIN { body=0 } body { print } /^\\r?$/{ body=1 }')
    if [[ -n "${error_body}" ]]; then
        fail "HEAD error response incorrectly included a body."
    fi
    if grep -q '^Content-Length:' <<< "${response}"; then
        fail "HEAD error response incorrectly included Content-Length."
    fi

    response=$(raw_request invalid-version)
    grep -q '^HTTP/1.1 400' <<< "${response}" \
        || fail "Invalid HTTP version did not return 400."

    echo "PASS: HEAD, 405 Allow, malformed, and incomplete request behavior is correct."
}

test_request_limits() {
    local response

    response=$(raw_request oversized-line)
    grep -q '^HTTP/1.1 414' <<< "${response}" \
        || fail "Oversized request line did not return 414."

    response=$(raw_request oversized-header)
    grep -q '^HTTP/1.1 431' <<< "${response}" \
        || fail "Oversized header line did not return 431."

    response=$(raw_request oversized-total)
    grep -q '^HTTP/1.1 431' <<< "${response}" \
        || fail "Oversized total headers did not return 431."

    response=$(raw_request header-count)
    grep -q '^HTTP/1.1 431' <<< "${response}" \
        || fail "Oversized header count did not return 431."

    echo "PASS: Request-line, header-line, total-header, and header-count limits are enforced."
}

test_idle_and_incomplete_clients() {
    timeout 7 bash -c "exec 3<>/dev/tcp/127.0.0.1/${HOST_PORT}; sleep 7" \
        >/dev/null 2>&1
    idle_status=$?

    timeout 7 bash -c "exec 3<>/dev/tcp/127.0.0.1/${HOST_PORT}; printf 'GET / HTTP/1.1\r\nHost: localhost\r\n' >&3; sleep 7" \
        >/dev/null 2>&1
    incomplete_status=$?

    [[ "${idle_status}" -eq 124 ]] \
        || fail "Idle client timeout was not enforced."
    [[ "${incomplete_status}" -eq 124 ]] \
        || fail "Incomplete request timeout was not enforced."

    local result
    result=$(http_request 2>/dev/null) || result=""
    [[ "${result}" == 200* ]] \
        || fail "Application did not recover after idle/incomplete clients."

    echo "PASS: Idle and incomplete clients timed out safely."
}

test_cleanup() {
    sleep 2

    leftovers=$("${DOCKER_BIN[@]}" exec "${CONTAINER_NAME}" sh -c \
        'find /app/runtime -maxdepth 1 -type f -name "body.*" -print') \
        || fail "Could not inspect temporary body files."

    if [[ -n "${leftovers}" ]]; then
        fail "Temporary body files remained after requests: ${leftovers}"
    fi

    process_output=$("${DOCKER_BIN[@]}" top "${CONTAINER_NAME}" \
        -eo pid,ppid,stat,args) \
        || fail "Could not inspect candidate process tree."

    if grep -q ' Z' <<< "${process_output}"; then
        fail "Zombie process detected."
    fi

    echo "PASS: Temporary body files and zombie processes were absent."
}

select_docker
select_curl
trap cleanup EXIT

echo "Reliability candidate v2 test"
echo "Image: ${IMAGE_NAME}"
echo "Host port: ${HOST_PORT}"
echo "Container: ${CONTAINER_NAME}"

"${DOCKER_BIN[@]}" info >/dev/null 2>&1 \
    || fail "Docker daemon unavailable."

RESPONSE_FILE=$(mktemp) || fail "Could not create response file."

"${DOCKER_BIN[@]}" run -d \
    --name "${CONTAINER_NAME}" \
    --publish "127.0.0.1:${HOST_PORT}:4499" \
    --memory=128m \
    --cpus=0.25 \
    --cap-drop=ALL \
    --security-opt=no-new-privileges \
    --read-only \
    --tmpfs "/app/runtime:rw,noexec,nosuid,size=16m,uid=10001,gid=10001,mode=0750" \
    "${IMAGE_NAME}" >/dev/null \
    || fail "Could not start candidate container."

CONTAINER_CREATED=true

wait_for_http || fail "HTTP readiness did not complete."
wait_for_healthy || fail "Docker health did not become healthy."

run_sequential 20 0.2 || fail "Twenty delayed sequential requests failed."
run_sequential 50 0 || fail "Fifty immediate sequential requests failed."
run_concurrent 2 || fail "Two concurrent requests failed."
run_concurrent 5 || fail "Five concurrent requests failed."
run_concurrent 10 || fail "Ten concurrent requests failed."
run_concurrent 20 || fail "Twenty concurrent requests failed."

test_http_headers
test_http_correctness
test_request_limits
test_idle_and_incomplete_clients
test_cleanup

for path in / /favicon.ico; do
    code=$("${CURL_BIN[@]}" -sS -o "${RESPONSE_FILE}" -w '%{http_code}' \
        --max-time "${TIMEOUT_SECONDS}" \
        "http://127.0.0.1:${HOST_PORT}${path}") \
        || fail "Browser-style request failed for ${path}."
    [[ "${code}" == "200" ]] || fail "Expected 200 for ${path}, got ${code}."
done

runtime_uid=$("${DOCKER_BIN[@]}" exec "${CONTAINER_NAME}" id -u) \
    || fail "Could not read runtime UID."
runtime_gid=$("${DOCKER_BIN[@]}" exec "${CONTAINER_NAME}" id -g) \
    || fail "Could not read runtime GID."

[[ "${runtime_uid}" == "10001" && "${runtime_gid}" == "10001" ]] \
    || fail "Expected UID/GID 10001/10001."

"${DOCKER_BIN[@]}" restart "${CONTAINER_NAME}" >/dev/null \
    || fail "Could not restart candidate container."

wait_for_http || fail "HTTP readiness failed after restart."
wait_for_healthy || fail "Health failed after restart."

"${DOCKER_BIN[@]}" stop --time 5 "${CONTAINER_NAME}" >/dev/null \
    || fail "Could not stop candidate container."

stop_exit=$("${DOCKER_BIN[@]}" inspect --format '{{.State.ExitCode}}' \
    "${CONTAINER_NAME}") \
    || fail "Could not read candidate stop exit code."

[[ "${stop_exit}" == "0" ]] \
    || fail "Expected graceful stop exit code 0, received ${stop_exit}."

"${DOCKER_BIN[@]}" start "${CONTAINER_NAME}" >/dev/null \
    || fail "Could not start candidate container after graceful stop."

wait_for_http || fail "HTTP readiness failed after graceful stop/start."
wait_for_healthy || fail "Health failed after graceful stop/start."

"${DOCKER_BIN[@]}" stats --no-stream --format '{{.MemUsage}} {{.CPUPerc}}' \
    "${CONTAINER_NAME}"

echo "PASS: Candidate container started with 128Mi and 250m CPU."
echo "PASS: Candidate ran as UID/GID 10001/10001."
echo "PASS: Candidate remained healthy after restart."
echo "PASS: Candidate stopped gracefully with exit code 0."
echo "SUMMARY: Reliability candidate v2 local tests passed."
