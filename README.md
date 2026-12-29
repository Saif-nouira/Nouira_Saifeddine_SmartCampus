# SmartCampus: Containerization and Deployment

Practical exam, SOA & Microservices. A Flask ticket service with PostgreSQL, run with
Docker Compose, then deployed to Kubernetes (kind) behind an NGINX API gateway.

The answers, commands and screenshots for Q1 to Q9 are in [REPORT.md](REPORT.md).

| Path | Content |
|---|---|
| `Dockerfile` | Image of the ticket service (Q1, Q2) |
| `compose.yaml`, `.env.example` | API and PostgreSQL with Docker Compose (Q3, Q4) |
| `k8s/deployment.yaml` | API Deployment (Q5, Q7, Q8) |
| `k8s/service.yaml` | API Service (Q6) |
| `k8s/gateway-config.yaml` | NGINX gateway configuration (Q9) |
| `app.py`, `requirements.txt` | Application, supplied by the teacher |

## Run with Docker Compose

```bash
docker build -t ticket-service:1.0.0 .
cp .env.example .env        # then set the lab password
docker compose up -d
curl http://localhost:8000/health
```

## Deploy to Kubernetes

Needs the `exam` kind cluster prepared with the `setup.sh` supplied by the teacher.

```bash
kind load docker-image ticket-service:1.0.0 --name exam
kubectl apply -f k8s/
kubectl -n exam rollout restart deployment/gateway
kubectl -n exam port-forward service/gateway 8080:80
curl -H "X-API-Key: campus-key" http://localhost:8080/api/tickets
```
