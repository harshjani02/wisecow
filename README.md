
# AccuKnox DevOps Engineer Trainee Practical Assessment

**Candidate:** Harsh Jani

This repository contains solutions for both problem statements
of the AccuKnox DevOps Engineer Trainee Practical Assessment.

## Repository Structure

```text
wisecow/
├── .github/
│   └── workflows/
│       └── ci-cd.yml
├── problem-statement-1/
│   ├── wisecow.sh
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── LICENSE
│   ├── k8s/
│   │   ├── namespace.yml
│   │   ├── deployment.yml
│   │   ├── service.yml
│   │   └── ingress.yml
│   └── argocd/
│       └── application.yml
├── problem-statement-2/
│   ├── system_health_monitor.sh
│   └── application_health_checker.sh
├── .gitignore
└── README.md
```

---

# Problem Statement 1

## Containerization and Deployment of Wisecow on Kubernetes

### Objective

Containerize the Wisecow application and deploy it to
Kubernetes using an automated CI/CD pipeline with secure
TLS communication.

### Technology Stack

| Technology | Purpose |
|---|---|
| Docker | Application containerization |
| Kubernetes (Kind) | Container orchestration |
| GitHub Actions | Continuous integration |
| GHCR | Container image registry |
| Argo CD | GitOps continuous deployment |
| Helm | Ingress controller installation |
| Traefik | Ingress routing and TLS termination |
| OpenSSL | TLS certificate generation |

### Architecture

```mermaid
flowchart TD
    A[Developer] --> B[GitHub Main Branch]
    B --> C[GitHub Actions]
    C --> D[Build and Test Docker Image]
    D --> E[Push Image to GHCR]
    E --> F[Update Deploy Branch]
    F --> G[Argo CD]
    G --> H[Kubernetes Deployment]
    E -->|Pull Image| H
    H --> I[Wisecow Pods]
    J[HTTPS Client] --> K[Traefik Ingress]
    L[TLS Secret] --> K
    K --> M[ClusterIP Service]
    M --> I
```

### Prerequisites

- Linux or WSL2
- Git
- Docker
- Kubernetes CLI (kubectl)
- Kind
- Helm
- OpenSSL
- curl

### 1. Clone Repository

```bash
git clone https://github.com/harshjani02/wisecow.git
cd wisecow
```

### 2. Build and Run Docker Image

```bash
docker build -t wisecow:v1 problem-statement-1/
```

```bash
docker run -d \
  --name wisecow \
  -p 4499:4499 \
  wisecow:v1
```

Test the application:

```bash
curl --max-time 10 -H "Connection: close" \
  http://localhost:4499/
```

### 3. Create Kubernetes Cluster

```bash
kind create cluster --name wisecow-cluster

kubectl get nodes

kubectl apply -f problem-statement-1/k8s/namespace.yml
```

### 4. Continuous Integration

GitHub Actions automatically triggers the CI pipeline
when changes are pushed to the main branch.

The pipeline performs:

1. Source code checkout.
2. Docker image build.
3. Application smoke testing.
4. GHCR authentication.
5. Image publishing with latest and Git commit SHA tags.

The container image repository is:

```text
ghcr.io/harshjani02/wisecow
```

GitHub's automatically generated GITHUB_TOKEN is used
for authentication without hardcoding credentials.

### 5. Continuous Deployment

The project uses two Git branches:

- main: Source code and infrastructure configuration.
- deploy: Automatically updated Kubernetes manifests.

After CI succeeds, the deployment job synchronizes
the Kubernetes manifests from problem-statement-1/k8s/
to k8s/ on the deploy branch.

The Docker image is updated with the new commit SHA.

Argo CD monitors the deploy branch and automatically
synchronizes the Kubernetes cluster.

#### Install Argo CD

```bash
kubectl create namespace argocd

kubectl apply -n argocd \
  --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
```

Verify that Argo CD components are ready:

```bash
kubectl get pods -n argocd
```

Private repositories or container images require
appropriate repository or registry authentication.

### 6. TLS Implementation

Traefik terminates HTTPS traffic and forwards requests
to the Wisecow Kubernetes Service.

#### Install Traefik

```bash
helm repo add traefik https://traefik.github.io/charts

helm repo update

helm upgrade --install traefik traefik/traefik \
  --namespace traefik \
  --create-namespace \
  --set service.type=ClusterIP \
  --set ingressClass.name=traefik \
  --set ingressClass.isDefaultClass=false \
  --set providers.kubernetesIngress.enabled=true \
  --wait --timeout 5m
```

#### Generate TLS Certificate

```bash
mkdir -p ~/.wisecow-tls

chmod 700 ~/.wisecow-tls

openssl req -x509 \
  -nodes \
  -newkey rsa:2048 \
  -sha256 \
  -days 30 \
  -keyout ~/.wisecow-tls/tls.key \
  -out ~/.wisecow-tls/tls.crt \
  -subj "/CN=wisecow.test" \
  -addext "subjectAltName=DNS:wisecow.test"
```

#### Create Kubernetes TLS Secret

```bash
kubectl create secret tls wisecow-tls \
  --cert="$HOME/.wisecow-tls/tls.crt" \
  --key="$HOME/.wisecow-tls/tls.key" \
  -n wisecow
```

### 7. Deploy Using Argo CD

Ensure the CI/CD workflow has published an image
and updated the deploy branch.

```bash
kubectl apply \
  -f problem-statement-1/argocd/application.yml
```

Verify:

```bash
kubectl get applications -n argocd

kubectl get all,ingress -n wisecow
```

### 8. Verify HTTPS

```bash
kubectl port-forward -n traefik svc/traefik 8443:443
```

In a separate terminal:

```bash
curl -v \
  --cacert "$HOME/.wisecow-tls/tls.crt" \
  --resolve wisecow.test:8443:127.0.0.1 \
  -H "Connection: close" \
  --max-time 10 \
  https://wisecow.test:8443/
```

Expected result:

- Successful TLS handshake.
- Verified certificate and hostname.
- HTTP 200 response.
- Wisecow ASCII art and randomly generated quote.

### Security Measures

- Non-root container execution.
- Dedicated runtime user and group.
- Disabled privilege escalation.
- Dropped Linux capabilities.
- RuntimeDefault seccomp profile.
- Resource requests and limits.
- HTTPS with certificate verification.
- GitHub token-based registry authentication.
- Private keys stored outside the repository.

### Troubleshooting

During deployment, Argo CD encountered an internal
Kubernetes DNS timeout.

CoreDNS endpoints and DNS resolution were investigated
using a temporary troubleshooting pod.

DNS worked from the test pod but failed from the Argo CD
Application Controller.

Recreating the Application Controller restored synchronization.
The underlying cause was not conclusively established.

### Limitations

- The deployment runs on a local Kind cluster.
- A self-signed TLS certificate is used for demonstration.
- TLS terminates at Traefik; internal traffic remains HTTP.
- Wisecow uses a sequential Netcat-based HTTP listener.
- Readiness and liveness probes were removed after observed
  probe failures.
- Local port forwarding is required to access the HTTPS endpoint.

### Verification Results

- Two running Wisecow replicas with zero restarts.
- Successful automated image publishing to GHCR.
- Automated deployment through Argo CD.
- Argo CD Synced and Healthy.
- Successful TLS 1.3 handshake and certificate verification.
- HTTP/2 200 response over HTTPS.

---

# Problem Statement 2

## Linux Automation Using Bash

Two objectives were selected from the provided list.

## Objective 1: System Health Monitoring Script

### Description

The script monitors CPU usage, memory utilization,
disk utilization and system processes.

It compares system metrics against configurable thresholds
and generates console alerts when thresholds are reached
or exceeded.

### Default Thresholds

| Metric | Default Threshold |
|---|---|
| CPU usage | 80% |
| Memory usage | 80% |
| Disk usage | 80% |
| Total processes | 300 |

### Implementation

- CPU utilization is calculated using two snapshots
  of /proc/stat.
- Memory utilization is calculated using MemAvailable
  and MemTotal from /proc/meminfo.
- Disk usage is obtained using df.
- Process count is obtained using ps.
- The five highest CPU-consuming processes are displayed.

### Execute Script

From the repository root:

```bash
cd problem-statement-2

chmod +x system_health_monitor.sh

./system_health_monitor.sh
```

### Test Alerts

```bash
CPU_THRESHOLD=0 \
MEM_THRESHOLD=0 \
DISK_THRESHOLD=0 \
PROCESS_THRESHOLD=0 \
./system_health_monitor.sh
```

Exit codes:

- 0: All measured metrics are below their thresholds.
- 1: One or more thresholds were reached.
- 2: Invalid configuration or reported CPU calculation error.

The script measures the Linux environment when executed
inside WSL2.

---

## Objective 4: Application Health Checker

### Description

The Application Health Checker determines application
availability by sending HTTP or HTTPS requests using curl.

It reports whether an application is UP or DOWN,
along with its response time and timestamp.

### Features

- Configurable application URL.
- HTTP status code validation.
- Connection failure detection.
- Connection and request timeouts.
- TLS certificate verification.
- Response time reporting.

HTTP 2xx responses are considered healthy.
Other response classes and connection errors are
reported as DOWN.

### Execute Script

```bash
chmod +x application_health_checker.sh

./application_health_checker.sh http://localhost:8082/
```

Run the Wisecow Service port-forward in another terminal
before executing the HTTP health check.

### Test Wisecow HTTPS

With Traefik port-forwarding active:

```bash
CA_CERT="$HOME/.wisecow-tls/tls.crt" \
RESOLVE="wisecow.test:8443:127.0.0.1" \
./application_health_checker.sh \
  https://wisecow.test:8443/
```

### Test Application Downtime

Use an unused local port:

```bash
./application_health_checker.sh http://127.0.0.1:65534/
```

Exit codes:

- 0: Application is UP.
- 1: Application is DOWN.
- 2: Invalid arguments or missing prerequisites.

The script performs point-in-time health checks rather
than calculating historical uptime percentages.

---

## Assessment Completion

| Requirement | Status |
|---|---|
| Dockerization | Completed |
| Kubernetes Deployment | Completed |
| Kubernetes Service | Completed |
| GitHub Actions CI | Completed |
| Automated Continuous Deployment | Completed |
| TLS Implementation | Completed |
| System Health Monitoring | Completed |
| Application Health Checker | Completed |

## Original Application

https://github.com/nyrahul/wisecow

The original Wisecow application and its license have
been retained in Problem Statement 1.

## Author

Harsh Jani

AccuKnox DevOps Engineer Trainee Practical Assessment
