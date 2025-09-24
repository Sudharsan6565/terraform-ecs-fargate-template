FROM python:3.11-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
RUN pip install --no-cache-dir fastapi uvicorn[standard] gunicorn
WORKDIR /app
COPY app ./app
EXPOSE 8080
CMD ["gunicorn","-c","gunicorn_conf.py","app.main:app"]
