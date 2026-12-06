FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends tzdata && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir mysql-connector-python "paho-mqtt>=2.0"
COPY collector.py /app/collector.py
CMD ["python", "-u", "/app/collector.py"]
