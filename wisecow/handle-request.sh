#!/usr/bin/env bash

set -u

readonly RUNTIME_DIR="/app/runtime"
readonly REQUEST_TIMEOUT_SECONDS="${REQUEST_TIMEOUT_SECONDS:-5}"
readonly PROCESS_TIMEOUT_SECONDS="${PROCESS_TIMEOUT_SECONDS:-10}"
readonly FORTUNE_TIMEOUT_SECONDS="${FORTUNE_TIMEOUT_SECONDS:-5}"
readonly COWSAY_TIMEOUT_SECONDS="${COWSAY_TIMEOUT_SECONDS:-5}"
readonly REQUEST_LINE_MAX="${REQUEST_LINE_MAX:-8192}"
readonly HEADER_LINE_MAX="${HEADER_LINE_MAX:-8192}"
readonly HEADER_SIZE_MAX="${HEADER_SIZE_MAX:-32768}"
readonly HEADER_COUNT_MAX="${HEADER_COUNT_MAX:-100}"

body_file=""

cleanup_handler() {
    if [[ -n "${body_file}" ]]; then
        rm -f -- "${body_file}"
    fi
}

trap cleanup_handler EXIT
trap 'exit 0' TERM INT

html_escape() {
    local value="$1"

    value="${value//&/\&amp;}"
    value="${value//</\&lt;}"
    value="${value//>/\&gt;}"
    value="${value//\"/\&quot;}"
    value="${value//\'/\&#39;}"

    printf '%s' "${value}"
}

send_error() {
    local status="$1"
    local reason="$2"
    local head_request="${3:-false}"
    local body="${reason}"
    local length="${#body}"

    printf 'HTTP/1.1 %s %s\r\n' "${status}" "${reason}"
    printf 'Content-Type: text/plain; charset=utf-8\r\n'

    if [[ "${status}" == "405" ]]; then
        printf 'Allow: GET, HEAD\r\n'
    fi

    if [[ "${head_request}" == "false" ]]; then
        printf 'Content-Length: %s\r\n' "${length}"
    fi

    printf 'Connection: close\r\n\r\n'

    if [[ "${head_request}" == "false" ]]; then
        printf '%s' "${body}"
    fi
}

send_response() {
    local response_body_file="$1"
    local body_length="$2"

    printf 'HTTP/1.1 200 OK\r\n'
    printf 'Content-Type: text/html; charset=utf-8\r\n'
    printf 'Content-Length: %s\r\n' "${body_length}"
    printf 'Connection: close\r\n\r\n'
    cat "${response_body_file}"
}

read_bounded_line() {
    local limit="$1"
    local timeout_seconds="$2"
    local output_variable="$3"
    local line="" extra="" extra2="" read_status

    IFS= read -r -n "${limit}" -t "${timeout_seconds}" line
    read_status=$?

    if (( read_status > 128)); then
        return 124
    fi

    if (( read_status != 0)); then
        return 1
    fi

    if (( ${#line} < limit)); then
        printf -v "${output_variable}" '%s' "${line}"
        return 0
    fi

    IFS= read -r -n 1 -t "${timeout_seconds}" extra
    read_status=$?

    if (( read_status > 128)); then
        return 124
    fi

    if (( read_status != 0)); then
        return 1
    fi

    if [[ "${extra}" == $'\r' ]]; then
        IFS= read -r -n 1 -t "${timeout_seconds}" extra2
        read_status=$?

        if (( read_status > 128)); then
            return 124
        fi

        if (( read_status != 0 )) || [[ "${extra2}" != $'\n' ]]; then
            return 2
        fi
    elif [[ "${extra}" != $'\n' ]]; then
        return 2
    fi

    printf -v "${output_variable}" '%s' "${line}"
    return 0
}

request_start=$SECONDS
head_request=false

read_bounded_line "${REQUEST_LINE_MAX}" "${REQUEST_TIMEOUT_SECONDS}" request_line
read_status=$?

if (( read_status == 124)); then
    send_error 408 "Request Timeout" "${head_request}"
    exit 0
elif (( read_status == 2)); then
    send_error 414 "URI Too Long" "${head_request}"
    exit 0
elif (( read_status != 0)); then
    exit 0
fi

request_line="${request_line%$'\r'}"
read -r method request_target http_version extra <<< "${request_line}"

if [[ "${method:-}" == "HEAD" ]]; then
    head_request=true
fi

if [[ -z "${method:-}" || -z "${request_target:-}" || -z "${http_version:-}" || -n "${extra:-}" ]]; then
    send_error 400 "Bad Request" "${head_request}"
    exit 0
fi

case "${method}" in
    HEAD)
        head_request=true
        ;;
    GET)
        ;;
    *)
        send_error 405 "Method Not Allowed" "${head_request}"
        exit 0
        ;;
esac

case "${http_version}" in
    HTTP/1.0|HTTP/1.1)
        ;;
    *)
        send_error 400 "Bad Request" "${head_request}"
        exit 0
        ;;
esac

header_count=0
header_size=0
headers_complete=false

while true; do
    read_bounded_line "${HEADER_LINE_MAX}" "${REQUEST_TIMEOUT_SECONDS}" header
    read_status=$?

    if (( read_status == 124)); then
        send_error 408 "Request Timeout" "${head_request}"
        exit 0
    elif (( read_status == 2)); then
        send_error 431 "Headers Too Large" "${head_request}"
        exit 0
    elif (( read_status != 0)); then
        send_error 400 "Bad Request" "${head_request}"
        exit 0
    fi

    header="${header%$'\r'}"

    if [[ -z "${header}" ]]; then
        headers_complete=true
        break
    fi

    header_count=$((header_count + 1))
    header_size=$((header_size + ${#header} + 2))

    if (( header_count > HEADER_COUNT_MAX || header_size > HEADER_SIZE_MAX)); then
        send_error 431 "Headers Too Large" "${head_request}"
        exit 0
    fi
done

if [[ "${headers_complete}" != "true" ]]; then
    send_error 400 "Bad Request" "${head_request}"
    exit 0
fi

if (( SECONDS - request_start >= PROCESS_TIMEOUT_SECONDS)); then
    send_error 408 "Request Timeout" "${head_request}"
    exit 0
fi

if [[ "${head_request}" == "true" ]]; then
    printf 'HTTP/1.1 200 OK\r\n'
    printf 'Content-Type: text/html; charset=utf-8\r\n'
    printf 'Connection: close\r\n\r\n'
    exit 0
fi

body_file=$(mktemp "${RUNTIME_DIR}/body.XXXXXX") || {
    send_error 500 "Internal Server Error" false
    exit 0
}

fortune_text=$(timeout --signal=TERM "${FORTUNE_TIMEOUT_SECONDS}s" fortune) || {
    send_error 503 "Service Unavailable" false
    exit 0
}

cow_text=$(timeout --signal=TERM "${COWSAY_TIMEOUT_SECONDS}s" cowsay "${fortune_text}") || {
    send_error 503 "Service Unavailable" false
    exit 0
}

if (( SECONDS - request_start >= PROCESS_TIMEOUT_SECONDS)); then
    send_error 408 "Request Timeout" false
    exit 0
fi

{
    printf '<pre>'
    html_escape "${cow_text}"
    printf '</pre>'
} > "${body_file}"

body_length=$(wc -c < "${body_file}") || {
    send_error 500 "Internal Server Error" false
    exit 0
}

send_response "${body_file}" "${body_length}"

printf 'handle-request status=200 bytes=%s\n' "${body_length}" >&2
