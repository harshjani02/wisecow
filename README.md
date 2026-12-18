
# Wisecow — DevOps Practical Assessment

AccuKnox DevOps Engineer Trainee Practical Assessment — Problem Statement 1.

## Project Overview

This project demonstrates the containerization and deployment of the Wisecow application on Kubernetes using an automated CI/CD pipeline and TLS-secured communication.

The original Wisecow application uses Bash, Fortune, Cowsay and Netcat to serve randomly generated quotes over HTTP.

## Technology Stack

| Technology | Purpose |
|---|---|
| Docker | Application containerization |
| Kubernetes (Kind) | Container orchestration |
| GitHub Actions | Continuous integration |
| GHCR | Container image registry |
| Argo CD | GitOps-based continuous deployment |
| Helm | Ingress controller installation |
| Traefik | Ingress routing and TLS termination |
| OpenSSL | TLS certificate generation |

## Architecture

```mermaid
flowchart TD
    A[Developer] --> B[GitHub Main Branch]
    B --> C[GitHub Actions]
    C --> D[Build and Test Docker Image]
    D --> E[GitHub Container Registry]
    E --> F[Update Deployment Branch]
    F --> G[Argo CD]
    G --> H[Kubernetes Deployment]
    E -->|Pull Image| H
    H --> I[Wisecow Pods]
    J[HTTPS Client] --> K[Traefik Ingress]
    L[TLS Secret] --> K
    K --> M[ClusterIP Service]
    M --> I
```

## Repository Structure

```text
wisecow/
├── wisecow.sh
├── Dockerfile
├── .dockerignore
├── .gitignore
├── README.md
├── LICENSE
├── k8s/
│   ├── namespace.yml
│   ├── deployment.yml
│   ├── service.yml
│   └── ingress.yml
├── argocd/
│   └── application.yml
└── .github/
    └── workflows/
        └── ci-cd.yml
```

## Prerequisites

- Docker
- Git
- kubectl
- Kind
- Helm
- OpenSSL
- GitHub account

## Local Docker Setup

Clone the repository:

```bash
git clone https://github.com/harshjani02/wisecow.git
cd wisecow
```

Build the Docker image:

```bash
docker build -t wisecow:v1 .
```

Run the container:

```bash
docker run -d --name wisecow -p 4499:4499 wisecow:v1
```

Test the application:

```bash
curl --max-time 10 -H "Connection: close" http://localhost:4499/
```

## Kubernetes Cluster Setup

Create a local Kind cluster:

```bash
kind create cluster --name wisecow-cluster
kubectl get nodes
```

Create the application namespace:

```bash
kubectl apply -f k8s/namespace.yml
```

## Continuous Integration

The GitHub Actions workflow triggers automatically when changes are pushed to the main branch.

The CI job performs the following operations:

1. Checkout application source code.
2. Build the Docker image.
3. Start a temporary container.
4. Verify the application returns HTTP 200.
5. Authenticate to GitHub Container Registry.
6. Publish the image with latest and Git commit SHA tags.

Container images are published to:

```text
ghcr.io/harshjani02/wisecow
```

The workflow uses GitHub's automatically generated GITHUB_TOKEN for authentication.

## Continuous Deployment

The project implements GitOps-based continuous deployment using Argo CD.

Two Git branches are maintained:

- main: Application source code and infrastructure manifests.
- deploy: Automatically updated Kubernetes deployment manifests.

After a successful CI job, the deployment job:

1. Checks out both branches.
2. Synchronizes Kubernetes manifests.
3. Updates the container image with the new commit SHA.
4. Commits and pushes the changes to the deploy branch.

Argo CD monitors the deploy branch and automatically synchronizes the Kubernetes cluster.

### Install Argo CD

```bash
kubectl create namespace argocd

kubectl apply -n argocd \
  --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
```

Wait for the components to become ready:

```bash
kubectl get pods -n argocd
```

If the Git repository or container package is private,
configure the required read-only repository or registry
authentication before deployment.

## TLS Configuration

Traefik is used as the Kubernetes Ingress Controller
to provide HTTPS communication.

### Install Traefik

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

### Generate a Self-Signed Certificate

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

### Create the TLS Secret

```bash
kubectl create secret tls wisecow-tls \
  --cert="$HOME/.wisecow-tls/tls.crt" \
  --key="$HOME/.wisecow-tls/tls.key" \
  -n wisecow
```

Private keys and credentials are not intended to be
stored in the Git repository.

## Deploy the Application

Ensure the deploy branch contains the successfully
published GHCR image tag.

Apply the Argo CD Application manifest:

```bash
kubectl apply -f argocd/application.yml
```

Argo CD automatically deploys the Kubernetes resources.

Verify the deployment:

```bash
kubectl get applications -n argocd
kubectl get all,ingress -n wisecow
```

## Access the Application

Forward the Traefik HTTPS port:

```bash
kubectl port-forward -n traefik svc/traefik 8443:443
```

In another terminal, verify HTTPS:

```bash
curl -v \
  --cacert "$HOME/.wisecow-tls/tls.crt" \
  --resolve wisecow.test:8443:127.0.0.1 \
  -H "Connection: close" \
  --max-time 10 \
  https://wisecow.test:8443/
```

Expected results:

- Successful TLS handshake.
- Valid hostname and certificate verification.
- HTTP 200 response.
- Wisecow ASCII art with a randomly generated quote.

## Security Implementations

- Non-root container execution.
- Dedicated runtime user and group.
- Disabled privilege escalation.
- Linux capabilities dropped.
- RuntimeDefault seccomp profile.
- Kubernetes resource requests and limits.
- HTTPS with TLS certificate verification.
- GitHub token-based registry authentication.
- No hardcoded application credentials.

## Troubleshooting

### Argo CD DNS Resolution Error

During deployment, Argo CD encountered an internal
Kubernetes DNS timeout while resolving argocd-repo-server.

The issue was investigated by checking CoreDNS,
DNS endpoints and DNS resolution from a temporary pod.

DNS resolution worked from the test pod but failed
from the Application Controller.

Recreating the Application Controller pod restored
synchronization. The underlying cause was not conclusively
established.

### Application Connection Handling

The original Wisecow application uses a sequential
Netcat-based HTTP listener.

Readiness and liveness probes were removed after
observed probe failures during testing. Application
availability is instead verified using HTTP smoke tests.

## Limitations

- The Kubernetes environment is a local Kind cluster.
- The TLS certificate is self-signed and valid for 30 days.
- TLS terminates at Traefik; internal traffic uses HTTP.
- The original application handles connections sequentially.
- Runtime readiness and liveness probes are not configured.
- The ingress endpoint is accessed using local port forwarding.

## Verification Results

The implementation was successfully verified with:

- Two running Wisecow replicas with zero restarts.
- Automated Docker image publishing to GHCR.
- Automated GitOps deployment using Argo CD.
- Argo CD reporting Synced and Healthy.
- Traefik Ingress and Kubernetes TLS Secret.
- Successful TLS 1.3 certificate verification.
- HTTP/2 200 response over HTTPS.

## Original Application

https://github.com/nyrahul/wisecow

The original application source and license have been
retained.

## Author

Harsh Jani

AccuKnox DevOps Engineer Trainee Practical Assessment
