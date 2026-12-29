# Lightweight base image
FROM python:3.12-slim

WORKDIR /app

# Dependencies first: this layer stays cached while only app.py changes
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Run as a non-root user
RUN useradd --create-home appuser
COPY app.py .
USER appuser

# The application listens on 5000 (EXPOSE is documentation only)
EXPOSE 5000

CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "app:app"]
