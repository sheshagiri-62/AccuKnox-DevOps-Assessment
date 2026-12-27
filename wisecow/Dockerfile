FROM debian:bookworm-slim

LABEL org.opencontainers.image.description="Wisecow fortune and cowsay HTTP service with bounded concurrent request handling"

ARG APP_UID=10001
ARG APP_GID=10001

ENV PATH="/usr/games:${PATH}" \
    SOCAT_VERBOSE="0" \
    MAX_CHILDREN="10" \
    SOCKET_TIMEOUT="5" \
    REQUEST_TIMEOUT_SECONDS="5" \
    PROCESS_TIMEOUT_SECONDS="10" \
    FORTUNE_TIMEOUT_SECONDS="5" \
    COWSAY_TIMEOUT_SECONDS="5" \
    REQUEST_LINE_MAX="8192" \
    HEADER_LINE_MAX="8192" \
    HEADER_SIZE_MAX="32768" \
    HEADER_COUNT_MAX="100"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        fortune-mod \
        fortunes-min \
        cowsay \
        socat \
        curl \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid "${APP_GID}" wisecow \
    && useradd --uid "${APP_UID}" --gid "${APP_GID}" \
        --no-create-home --home-dir /app --shell /usr/sbin/nologin wisecow

WORKDIR /app/runtime

COPY --chown=root:root --chmod=0755 wisecow-reliable.sh /app/wisecow-reliable.sh
COPY --chown=root:root --chmod=0755 handle-request.sh /app/handle-request.sh
COPY --chown=root:root --chmod=0755 wisecow.sh /app/wisecow.sh
COPY --chown=root:root --chmod=0644 LICENSE /app/LICENSE

RUN mkdir -p /app/runtime \
    && chown "${APP_UID}:${APP_GID}" /app/runtime \
    && chmod 0750 /app/runtime

USER ${APP_UID}:${APP_GID}

EXPOSE 4499

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD curl --fail --silent --show-error --max-time 4 \
        -o /app/runtime/health.response \
        http://127.0.0.1:4499/ \
        && grep -q '<pre>' /app/runtime/health.response \
        && grep -q '</pre>' /app/runtime/health.response \
        && test -s /app/runtime/health.response; \
    rc=$?; rm -f /app/runtime/health.response; exit $rc

ENTRYPOINT ["/app/wisecow-reliable.sh"]
