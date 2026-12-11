FROM python:3.13-slim

# curl: for health checks inside the container.
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .

# Picture sets: mount a folder with one subfolder per set (see app.py).
ENV IMAGES_DIR=/images \
    PICTURE_SIZE=96
VOLUME ["/images"]

RUN useradd --system --no-create-home pictureface
USER pictureface

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD curl -fsS http://127.0.0.1:8000/health || exit 1
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips", "*"]
