# Practical Exam: SOA & Microservices
## SmartCampus: Containerization and Deployment

**Name:** Nouira Saifeddine

Work done locally on Windows 11 with Docker Desktop, kind v0.33.0 and kubectl. Commands were run in
PowerShell, where `curl.exe` is the real curl.

---

## Part I: Docker and Docker Compose

### Q1. Dockerfile debugging and optimization

| Problem in the original | Correction |
|---|---|
| Heavy base image `python:3.12` | `python:3.12-slim` |
| `COPY . .` before `pip install`: any code change reinstalls all packages | Copy `requirements.txt`, install, then copy `app.py` |
| pip download cache kept in the image | `--no-cache-dir` |
| `EXPOSE 8000`, but the application listens on 5000 | `EXPOSE 5000` |
| Container runs as root | `useradd`, then `USER appuser` |
| `python app.py` starts the Flask development server | Gunicorn, bound to `0.0.0.0:5000` |

Corrected file: [Dockerfile](Dockerfile)

### Q2. Build the Docker image

```powershell
docker build -t ticket-service:1.0.0 .
docker images
docker run --rm ticket-service:1.0.0 id
```

The image `ticket-service:1.0.0` is 220 MB. The last command prints `uid=1000(appuser)`, so the
container does not run as root.

![Q2: image build](screenshots/q2a.png)

![Q2: image list and user](screenshots/q2b.png)

### Q3. Docker Compose debugging

| Problem in the original | Correction |
|---|---|
| `"8000:8000"`: nothing listens on 8000 in the container | `"8000:5000"` (host:container) |
| `DB_HOST: localhost` is the API container itself | `DB_HOST: db`, the Compose service name |
| No volume: data is lost with the container | Named volume `db-data` |
| `depends_on` only waits for the container to start | `healthcheck` with `condition: service_healthy` |
| PostgreSQL published with `"5432:5432"` | `ports` removed from `db` |
| No restart policy | `restart: unless-stopped` |

Corrected file: [compose.yaml](compose.yaml). The password is read from `.env`, which is not committed.

```powershell
docker compose up -d
docker compose ps
```

The API is published on host port 8000. PostgreSQL is healthy and shows only `5432/tcp`, so it is not
published to the host.

To test the restart policy, the main process of the API was stopped with
`docker compose exec api sh -c "kill 1"`. Docker restarted the container automatically.

![Q3: container status](screenshots/q3.png)

### Q4. Functional testing and persistence

```powershell
curl.exe -i http://localhost:8000/health
curl.exe -i -X POST http://localhost:8000/tickets -H 'Content-Type: application/json' -d '{\"student_id\": 101, \"title\": \"Wi-Fi connection problem\"}'
curl.exe http://localhost:8000/tickets
docker compose down
docker compose up -d
curl.exe http://localhost:8000/tickets
```

| Test | Result |
|---|---|
| Health | `200 OK`, `{"status":"ok"}` |
| Create the ticket | `201 CREATED`, ticket `id` 1 |
| List after `down` and `up` | Ticket 1 is still there |

**Why the data was preserved:** PostgreSQL writes its files to the named volume `db-data`, which is
separate from the container. `docker compose down` removes the containers and the network but not the
volume, so the new container finds the same data. `docker compose down -v` would delete it.

![Q4: tests and persistence](screenshots/q4.png)

---

## Part II: Kubernetes Deployment and Management

### Q5. Kubernetes Deployment

Completed values: `replicas: 2`, selector `app: ticket` (same as the Pod label), image
`ticket-service:1.0.0`, `containerPort: 5000`, and a readiness probe on `/health`, port 5000.

Corrected file: [k8s/deployment.yaml](k8s/deployment.yaml)

```powershell
kind load docker-image ticket-service:1.0.0 --name exam
kubectl apply -f k8s/deployment.yaml
kubectl -n exam rollout status deployment/api
kubectl -n exam get pods -l app=ticket
```

![Q5: both Pods running and ready](screenshots/q5.png)

### Q6. Kubernetes Service troubleshooting

1. The selector `app: student` matches no Pod, so the Service has no endpoints. Corrected to `app: ticket`.
2. `targetPort: 8000` is not the port of the container. Corrected to `5000`.

Corrected file: [k8s/service.yaml](k8s/service.yaml)

```powershell
kubectl apply -f k8s/service.yaml
kubectl -n exam get endpointslices -l kubernetes.io/service-name=api
Start-Process kubectl -ArgumentList '-n exam port-forward service/api 8001:5000' -WindowStyle Hidden
curl.exe -i http://localhost:8001/health
```

The Service has two endpoints, `10.244.0.20` and `10.244.0.21` on port 5000: one per Pod. `/health`
answers `200 OK`. `Start-Process` runs the port-forward in the background.

![Q6: endpoints and health check](screenshots/q6.png)

### Q7. Scaling and self-healing

```powershell
kubectl -n exam scale deployment/api --replicas=3
kubectl -n exam get pods -l app=ticket
kubectl -n exam delete pod api-67c597d44c-9cgm7 --wait=false
kubectl -n exam get pods -l app=ticket
```

```text
NAME                   READY   STATUS              RESTARTS   AGE
api-67c597d44c-9cgm7   1/1     Terminating         0          6s
api-67c597d44c-jvjvw   0/1     ContainerCreating   0          0s
api-67c597d44c-r7xr4   1/1     Running             0          22s
api-67c597d44c-tfr5z   1/1     Running             0          22s
```

**Why Kubernetes creates a new Pod:** the Deployment declares a desired state of three replicas. Its
ReplicaSet constantly compares this with the Pods that really exist. After the deletion only two
remain, so it creates `jvjvw` to return to three.

![Q7: scaling and self-healing](screenshots/q7.png)

### Q8. Rolling update and rollback

```powershell
kubectl -n exam set image deployment/api ticket=ticket-service:2.0.0
kubectl -n exam rollout status deployment/api
kubectl -n exam rollout history deployment/api
kubectl -n exam rollout undo deployment/api
kubectl -n exam rollout status deployment/api
kubectl -n exam get deployment api -o wide
```

| Step | Image in use | Revisions in the history |
|---|---|---|
| After the update | `ticket-service:2.0.0` | 1, 2 |
| After the rollback | `ticket-service:1.0.0` | 2, 3 |

Pods are replaced gradually, so the service stays available during the update. The rollback reuses the
configuration of revision 1, which becomes revision 3. The image now in use is `ticket-service:1.0.0`.

![Q8: rolling update](screenshots/q8a.png)

![Q8: rollback](screenshots/q8b.png)

### Q9. API Gateway

The gateway sent requests to `http://student:5000/`, but no Service has that name. Corrected to
`proxy_pass http://api:5000/;`.

Corrected file: [k8s/gateway-config.yaml](k8s/gateway-config.yaml)

```powershell
kubectl apply -f k8s/gateway-config.yaml
kubectl -n exam rollout restart deployment/gateway
kubectl -n exam rollout status deployment/gateway
Start-Process kubectl -ArgumentList '-n exam port-forward service/gateway 8081:80' -WindowStyle Hidden
curl.exe -i http://localhost:8081/api/tickets
curl.exe -i -H 'X-API-Key: wrong-key' http://localhost:8081/api/tickets
curl.exe -i -H 'X-API-Key: campus-key' http://localhost:8081/api/tickets
```

Local port 8081 was used instead of 8080, because an Oracle Database service already uses 8080 on this
computer.

| Request | HTTP status |
|---|---|
| Without API key | 401 |
| With an incorrect API key | 401 |
| With the correct API key | 200 |

The last request returns an empty list `[]` because the Kubernetes database is independent of the
Compose database.

**Why an API Gateway is useful:** it gives clients a single entry point, so they do not need to know the
address of each microservice. It routes each request to the right service and handles common tasks in
one place, such as authentication, rate limiting and logging. The internal services stay hidden from
the outside.

![Q9: gateway configuration applied](screenshots/q9a.png)

![Q9: tests with and without the API key](screenshots/q9b.png)
