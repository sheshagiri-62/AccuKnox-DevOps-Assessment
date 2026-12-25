FROM debian:bookworm-slim

ARG APP_UID=10001
ARG APP_GID=10001

ENV PATH="/usr/games:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        fortune-mod \
        fortunes-min \
        cowsay \
        netcat-openbsd \
        curl \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid "${APP_GID}" wisecow \
    && useradd --uid "${APP_UID}" --gid "${APP_GID}" \
        --no-create-home --home-dir /app --shell /usr/sbin/nologin wisecow

WORKDIR /app/runtime

COPY --chown=root:root --chmod=0755 wisecow.sh /app/wisecow.sh
COPY --chown=root:root --chmod=0644 LICENSE /app/LICENSE

RUN mkdir -p /app/runtime \
    && chown "${APP_UID}:${APP_GID}" /app/runtime \
    && chmod 0750 /app/runtime

USER ${APP_UID}:${APP_GID}

EXPOSE 4499

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD curl --fail --silent --show-error --max-time 5 \
        http://127.0.0.1:4499/ | grep -q '<pre>'

ENTRYPOINT ["/app/wisecow.sh"]
