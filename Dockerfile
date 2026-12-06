FROM node:24-bookworm-slim@sha256:8e12e31d005d7c14673383bdc64449a483168ec397230792c493fce5c28013e8 AS frontend
WORKDIR /build
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

FROM python:3.12-slim-trixie@sha256:4a68d3169325c47e1bafbb86425220f03fbdff6f079a419e8d39407183288217 AS runtime
LABEL org.opencontainers.image.source="https://github.com/0x5t4l1n/Attackgraph" \
      org.opencontainers.image.description="Local application assessment evidence, graphs, and reports" \
      org.opencontainers.image.licenses="AGPL-3.0-only"
ENV ATTACKGRAPH_MODE=browser \
    ATTACKGRAPH_DATA_DIR=/data \
    ATTACKGRAPH_STATIC_DIR=/app/frontend \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY backend/requirements-runtime.txt /tmp/requirements-runtime.txt
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade libssl3t64 libzstd1 openssl openssl-provider-legacy \
    && rm -rf /var/lib/apt/lists/* \
    && pip install --no-cache-dir -r /tmp/requirements-runtime.txt \
    && python -m pip uninstall --yes pip \
    && rm -rf /usr/local/lib/python3.12/ensurepip /tmp/requirements-runtime.txt \
    && install -d -m 0700 -o 10001 -g 10001 /data
COPY backend/ /app/backend/
COPY --from=frontend /build/dist/ /app/frontend/
COPY LICENSE /usr/share/licenses/attackgraph/LICENSE
USER 10001:10001
VOLUME ["/data"]
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD ["python", "-c", "from urllib.request import urlopen; urlopen('http://127.0.0.1:8000/api/health', timeout=3).close()"]
CMD ["python", "-m", "uvicorn", "backend.browser:app", "--host", "0.0.0.0", "--port", "8000", "--no-proxy-headers", "--no-access-log", "--timeout-graceful-shutdown", "20"]
