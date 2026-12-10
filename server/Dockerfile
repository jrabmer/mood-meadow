FROM python:3.13-slim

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
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips", "*"]
