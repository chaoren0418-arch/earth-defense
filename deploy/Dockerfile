# 地球保衛戰 遊戲伺服器（只用 Python 標準函式庫；接 PostgreSQL 時加裝 psycopg，見 WITH_POSTGRES）
# 在專案根目錄建置：docker build -f deploy/Dockerfile -t earth-defense-server .
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    EARTH_DEFENSE_HOST=0.0.0.0 \
    EARTH_DEFENSE_PORT=8787 \
    EARTH_DEFENSE_DB=/data/earth_defense.db \
    EARTH_DEFENSE_PACKS=/app/dist/packs

WORKDIR /app
# 接 PostgreSQL 時（docker-compose.postgres.yml）才裝資料庫套件和 pg_dump；預設的 SQLite 版不用
ARG WITH_POSTGRES=0
RUN if [ "$WITH_POSTGRES" = "1" ]; then \
      pip install --no-cache-dir "psycopg[binary]>=3.2,<4" && \
      apt-get update && apt-get install -y --no-install-recommends postgresql-client && rm -rf /var/lib/apt/lists/*; \
    fi
# 伺服器程式、共用數值、語言包（data/ 是遊戲和伺服器共用的數值檔）
COPY server/*.py server/
COPY data/ data/
COPY dist/packs/ dist/packs/

RUN useradd --system --uid 10001 --home /data earth && mkdir -p /data && chown earth /data
USER earth
VOLUME ["/data"]
EXPOSE 8787

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python3 -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8787/api/v1/ready', timeout=4).status == 200 else 1)"

CMD ["python3", "server/app.py"]
