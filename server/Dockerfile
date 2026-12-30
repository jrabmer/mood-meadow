FROM python:3.13-slim

# curl: for health checks inside the container.
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py privacy.html ./

# Picture sets: mount a folder with one subfolder per set (see app.py).
# ADMIN_PASSWORD turns on the upload page at /admin, PRIVACY_CONTACT the privacy
# policy at /privacy (set them on the server).
ENV IMAGES_DIR=/images \
    PICTURE_SIZE=96
VOLUME ["/images"]

# Fixed uid so the host folder can be chowned to it for uploads (see README).
RUN useradd --system --uid 10001 --no-create-home pictureface
USER pictureface

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD curl -fsS http://127.0.0.1:8000/health || exit 1
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips", "*"]
