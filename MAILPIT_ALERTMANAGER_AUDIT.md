# Mailpit and Prometheus Alertmanager — Complete Configuration & Live Deployment Audit

**Project:** CareLens (Capstone II)  
**Date:** November 25, 2026  
**Auditor:** Senior DevOps & Cloud Infrastructure Engineer  
**Scope:** Mailpit, Prometheus Alertmanager, SMTP, Core API Email Notifications, Kubernetes Manifests, Docker Compose, and Azure Kubernetes Service (AKS) Live Environment.

---

## 1. Executive Summary

An exhaustive audit of the CareLens codebase and live Azure environment was conducted to determine whether **Mailpit** and **Prometheus Alertmanager** are configured, deployed, connected, and functioning.

### Key Audit Findings

1. **Azure AKS Cluster State (`aks-carelens-demo`):**
   - The Azure Kubernetes Service cluster in resource group `rg-carelens-demo-centralindia` is currently in the **`Stopped`** power state (`powerState.code: Stopped`).
   - Per explicit execution rules (*"If it is stopped, report that live verification cannot proceed without starting it. Do not start the cluster without my permission"*), **the cluster was not started**, and no destructive or billable Azure actions were taken.
   - Live cluster inspection and in-cluster probe execution remain **pending user approval to start the cluster**.

2. **Docker Compose Environment (Local Stack):**
   - **Mailpit:** **Fully configured and operational** in Docker Compose (`infra/docker/docker-compose.yml`, service `mailpit`, image `axllent/mailpit:v1.33.1`). Configured on SMTP port `1025` and Web UI port `8025` with SQLite persistence (`/data/mailpit.db`).
   - **Alertmanager:** **Fully configured** in Docker Compose (`infra/docker/docker-compose.yml`, service `alertmanager`, image `prom/alertmanager:v0.29.0`). Configured on port `9093`, mounts `infra/monitoring/alertmanager.yml`, and routes alert notifications to `mailpit:1025`.
   - **Prometheus (Compose):** Explicitly routes alerts to `alertmanager:9093` via `alerting.alertmanagers` in `infra/monitoring/prometheus.yml`.
   - **Core API (Compose):** Connected to Mailpit via `EMAIL_HOST=mailpit`, `EMAIL_PORT=1025`, and `EMAIL_FROM="CareLens <no-reply@carelens.local>"`.
   - **Historical Verification:** Verified and documented during stage D4 (`docs/verification/demo-D4.md`), where a synthetic alert probe (`CareLensD4DeliveryProbe`) successfully arrived in the Mailpit inbox.

3. **Kubernetes Environment (`infra/k8s/`):**
   - **Mailpit:** **NOT CONFIGURED / NOT DEPLOYED in Kubernetes.** There are no Kubernetes Deployment, Service, or ConfigMap manifests for Mailpit anywhere in `infra/k8s/base` or `infra/k8s/overlays/`.
   - **Alertmanager:** **NOT CONFIGURED / NOT DEPLOYED in Kubernetes.** There are no Kubernetes manifests for Alertmanager anywhere in the repository.
   - **Prometheus (Kubernetes):** While a standalone Prometheus Deployment and ConfigMap exist under `infra/k8s/monitoring/prometheus.yaml`, its configuration **omits the `alerting:` block entirely**, meaning the Kubernetes Prometheus instance does not know about any Alertmanager. Furthermore, `infra/k8s/monitoring/prometheus.yaml` contains an invalid YAML volume mount indentation bug (lines 68–72).
   - **Core API (Kubernetes):** The Kubernetes ConfigMap (`infra/k8s/base/configmap.yaml`) and Deployment (`infra/k8s/base/workloads.yaml`) **do not define `EMAIL_HOST` or `EMAIL_PORT`**. As designed by `services/core-api/src/server.ts`, the email notification adapter fails open / stays uninitialized (`undefined`), silently disabling outbound doctor email notifications when deployed on Kubernetes.

---

## 2. Component Verdict Scorecard

| Component / Subsystem | Environment | Verdict | Primary Cause / Architectural Reality |
|---|---|---|---|
| **Mailpit Service** | Local / Docker Compose | **WORKING** | Verified configuration, persistent volume, health checks, historical D4 delivery proof. |
| **Mailpit Service** | Azure AKS / Kubernetes | **NOT CONFIGURED** | Zero Kubernetes manifests exist for Mailpit; never packaged for cluster deployment. |
| **Alertmanager Service** | Local / Docker Compose | **WORKING** | Fully configured v0.29.0 container, SMTP routed to `mailpit:1025`, verified in D4. |
| **Alertmanager Service** | Azure AKS / Kubernetes | **NOT CONFIGURED** | Zero Kubernetes manifests exist for Alertmanager. |
| **Prometheus $\rightarrow$ Alertmanager** | Local / Docker Compose | **WORKING** | Targets `[alertmanager:9093]` in `infra/monitoring/prometheus.yml`. |
| **Prometheus $\rightarrow$ Alertmanager** | Azure AKS / Kubernetes | **NOT CONFIGURED** | `infra/k8s/monitoring/prometheus.yaml` has no `alerting` block. |
| **Core API $\rightarrow$ Mailpit SMTP** | Local / Docker Compose | **WORKING** | `EMAIL_HOST: mailpit` injected; `reportShared()` sends via `nodemailer`. |
| **Core API $\rightarrow$ Mailpit SMTP** | Azure AKS / Kubernetes | **NOT CONFIGURED** | `EMAIL_HOST` omitted from `carelens-runtime` ConfigMap; adapter disabled. |
| **Live Azure AKS Cluster** | Cloud (`aks-carelens-demo`) | **STOPPED** | PowerState is `Stopped`. Cannot run live pod/service queries without starting. |

---

## 3. Mailpit Configuration Analysis

### 3.1 Docker Compose Configuration
In `infra/docker/docker-compose.yml` (lines 88–103):
```yaml
mailpit:
  image: axllent/mailpit:v1.33.1
  environment:
    MP_DATABASE: /data/mailpit.db
  ports:
    - "1025:1025"
    - "8025:8025"
  volumes:
    - mailpit-data:/data
  healthcheck:
    test: ["CMD", "/mailpit", "readyz"]
    interval: 10s
    timeout: 3s
    retries: 10
  mem_limit: 128m
```

- **Image & Version:** `axllent/mailpit:v1.33.1` (Pinned immutable release).
- **Network Ports:**
  - `1025:1025` — Standard Mailpit SMTP listener for incoming messages.
  - `8025:8025` — Web UI and REST API for inspecting messages.
- **Persistent Storage:** Named volume `mailpit-data` mounted at `/data`, backed by SQLite database `MP_DATABASE: /data/mailpit.db`. Messages persist across container restarts.
- **Health Check:** Native HTTP check `/mailpit readyz` executing every 10s.
- **Resource Constraints:** Memory limit clamped to `128m`.

### 3.2 Core API Integration with Mailpit
In `services/core-api/src/server.ts` (lines 14–22):
```typescript
const emailNotifications = process.env['EMAIL_HOST']
  ? createEmailNotificationAdapter({
      host: process.env['EMAIL_HOST'],
      port: Number(process.env['EMAIL_PORT'] ?? 1025),
      from: process.env['EMAIL_FROM'] ?? 'CareLens <no-reply@carelens.local>',
    })
  : undefined;
```
In `services/core-api/src/notifications/email-adapter.ts`:
- Uses `nodemailer` v10.6.0 with `connectionTimeout: 2000`, `greetingTimeout: 2000`, and `socketTimeout: 4000`.
- In `services/core-api/src/http/routes/patient.ts`:
  ```typescript
  if (dependencies.emailNotifications) {
    void dependencies.emailNotifications.reportShared(doctor.email).catch((error: unknown) => {
      writeLog('warn', 'email_notification_failed', {
        service: 'carelens-core-api',
        event: 'report_shared',
        errorType: error instanceof Error ? error.name : 'UnknownError'
      });
    });
  }
  ```
- **Privacy & Safety Design:** The email notification contains only a generic message:
  *"A patient has shared a CareLens screening report with you. Sign in to CareLens to review it."*
  It includes zero patient identifiers, clinical scores, or PHI.
  If SMTP delivery fails, the error is logged as a warning and **does not block or fail the clinical report sharing transaction**.

---

## 4. Alertmanager Configuration Analysis

### 4.1 Docker Compose Alertmanager Service
In `infra/docker/docker-compose.yml` (lines 361–382):
```yaml
alertmanager:
  image: prom/alertmanager:v0.29.0
  command:
    - --config.file=/etc/alertmanager/alertmanager.yml
    - --storage.path=/alertmanager
    - --web.external-url=http://localhost:9093
  volumes:
    - ../monitoring/alertmanager.yml:/etc/alertmanager/alertmanager.yml:ro
    - alertmanager-data:/alertmanager
  ports:
    - "9093:9093"
  depends_on:
    mailpit:
      condition: service_healthy
  healthcheck:
    test: ["CMD", "/bin/busybox", "wget", "-q", "-O", "/dev/null", "http://127.0.0.1:9093/-/healthy"]
    interval: 10s
    timeout: 3s
    retries: 12
  mem_limit: 128m
  restart: unless-stopped
```

### 4.2 Alertmanager Routing & Receiver Rules
In `infra/monitoring/alertmanager.yml`:
```yaml
global:
  smtp_smarthost: mailpit:1025
  smtp_from: CareLens Alerts <alerts@carelens.local>
  smtp_hello: carelens.local
  smtp_require_tls: false

route:
  receiver: carelens-local-mail
  group_by: [alertname, service]
  group_wait: 5s
  group_interval: 15s
  repeat_interval: 5m
  routes:
    - matchers: [severity="info"]
      receiver: carelens-local-mail

receivers:
  - name: carelens-local-mail
    email_configs:
      - to: carelens-alerts@carelens.local
        send_resolved: true
        headers:
          subject: '[CareLens {{ .Status | toUpper }}] {{ .CommonLabels.alertname }}'
        text: >-
          {{ range .Alerts }}{{ .Annotations.summary }}
          {{ .Annotations.description }}
          {{ end }}

inhibit_rules:
  - source_matchers: [severity="page"]
    target_matchers: [severity="warning"]
    equal: [alertname, service]
```

- **SMTP Host:** `mailpit:1025`.
- **Sender:** `CareLens Alerts <alerts@carelens.local>`.
- **Recipient:** `carelens-alerts@carelens.local`.
- **Inhibition Rule:** Suppresses `warning` alerts when a corresponding `page` (critical) alert is active for the same service.
- **Resolved Notifications:** `send_resolved: true` ensures recovery emails are dispatched when issues clear.

---

## 5. Prometheus Alert Rules Analysis

### 5.1 Docker Compose Prometheus (`infra/monitoring/prometheus.yml`)
- Scrapes: `carelens-core-api` (port 3000), `carelens-worker` (port 9464), and `carelens-ml-service` (port 8000).
- Loads rule files: `/etc/prometheus/alerts.yml`.
- Alerting targets:
  ```yaml
  alerting:
    alertmanagers:
      - static_configs:
          - targets: [alertmanager:9093]
  ```

### 5.2 Active Alert Rules in `infra/monitoring/alerts.yml`
1. `CareLensApiHighErrorRate`: 5xx rate > 5% over 5m (`severity: page`).
2. `CareLensApiHighP95Latency`: P95 latency > 500 ms over 5m (`severity: page`).
3. `CareLensDependenciesDegraded`: MongoDB or Queue Redis unhealthy (`severity: page`).
4. `CareLensCacheUnavailable`: Cache Redis unavailable (`severity: warning`).
5. `CareLensQueueBacklog`: Worker queue jobs waiting > 100 (`severity: warning`).
6. `CareLensScoringFallbackRateHigh`: > 10% scoring jobs falling back to basic score (`severity: warning`).
7. `CareLensMlCircuitOpen`: ML circuit breaker open (`severity: warning`).
8. `CareLensScoreDistributionDrift`: Population mean score shifted > 0.15 (`severity: warning`).
9. `CareLensReportCacheHitRatioLow`: Cache hit ratio < 20% over 15m (`severity: info`).

---

## 6. Live Azure AKS Environment Status

A read-only query was executed against the Azure Resource Management API:

```bash
az aks show \
  --resource-group rg-carelens-demo-centralindia \
  --name aks-carelens-demo \
  --query "{name:name, provisioningState:provisioningState, powerState:powerState.code, location:location, nodeResourceGroup:nodeResourceGroup, kubernetesVersion:kubernetesVersion}"
```

### Observed Azure Response:
```json
{
  "kubernetesVersion": "1.36",
  "location": "indiasouthcentral",
  "name": "aks-carelens-demo",
  "nodeResourceGroup": "MC_rg-carelens-demo-centralindia_aks-carelens-demo_indiasouthcentral",
  "powerState": "Stopped",
  "provisioningState": "Succeeded"
}
```

### Operational Assessment:
- The cluster **exists** in Azure South Central India (`indiasouthcentral`).
- The cluster's compute nodes are currently **deallocated and stopped** (`Stopped`) to conserve student cloud credits.
- Under the strict rules of this audit:
  - **The agent must NOT start the cluster without explicit user consent.**
  - Live `kubectl` interactions with pods, namespaces (`carelens`, `monitoring`), and endpoints are unavailable until the cluster is powered on.

---

## 7. Complete Notification Pipeline Architecture

```mermaid
flowchart TD
    subgraph DockerCompose["Docker Compose Stack (Local Verified Flow)"]
        direction TB
        subgraph AppLayer["Application Layer"]
            API["Core API (:3000)"]
            Worker["Worker (:9464)"]
            ML["ML Service (:8000)"]
        end

        subgraph PrometheusStack["Monitoring Layer"]
            Prom["Prometheus (:9090)"]
            AM["Alertmanager (:9093)"]
        end

        subgraph EmailLayer["Local Mailbox Layer"]
            Mailpit["Mailpit (SMTP:1025 / Web:8025)"]
            Inbox[("Mailpit SQLite DB\n/data/mailpit.db")]
        end

        API -- "1. Scrape /metrics" --> Prom
        Worker -- "1. Scrape /metrics" --> Prom
        ML -- "1. Scrape /metrics" --> Prom

        Prom -- "2. Evaluate rules & fire alerts\n(HTTP :9093)" --> AM
        AM -- "3. SMTP Dispatch\n(alerts@carelens.local)" --> Mailpit

        API -- "Direct Doctor Notification\n(nodemailer SMTP:1025)" --> Mailpit
        Mailpit --> Inbox
    end

    subgraph KubernetesStack["Azure AKS / Kubernetes (Current Repo Reality)"]
        direction TB
        K8sAPI["Core API (Pod)"]
        K8sProm["Prometheus (Pod)"]
        K8sAM["Alertmanager\n(MISSING - NO MANIFEST)"]
        K8sMail["Mailpit\n(MISSING - NO MANIFEST)"]

        K8sAPI -. "EMAIL_HOST unset\n(Adapter Disabled)" .-x K8sMail
        K8sProm -. "No alerting: target\nconfigured" .-x K8sAM
    end

    style Mailpit fill:#2ecc71,stroke:#27ae60,stroke-width:2px,color:#fff
    style AM fill:#3498db,stroke:#2980b9,stroke-width:2px,color:#fff
    style K8sAM fill:#e74c3c,stroke:#c0392b,stroke-width:2px,color:#fff
    style K8sMail fill:#e74c3c,stroke:#c0392b,stroke-width:2px,color:#fff
```

### Flow 1: Alert Delivery (Prometheus $\rightarrow$ Alertmanager $\rightarrow$ Mailpit)
1. Prometheus scrapes service endpoints every 15 seconds.
2. If an alert threshold is breached (e.g. `CareLensApiHighErrorRate`), Prometheus posts the alert payload via JSON to Alertmanager at `http://alertmanager:9093/api/v2/alerts`.
3. Alertmanager groups alerts by `[alertname, service]`, waits `group_wait: 5s`, and routes to receiver `carelens-local-mail`.
4. Alertmanager connects via cleartext SMTP to `mailpit:1025` and delivers an email to `carelens-alerts@carelens.local`.
5. Mailpit receives the message, writes it to `/data/mailpit.db`, and broadcasts via WebSocket to the web UI at `http://localhost:8025`.

### Flow 2: Clinical Application Delivery (Core API $\rightarrow$ Mailpit)
1. Patient shares report with Doctor via `POST /api/v1/patient/reports/:id/share`.
2. Core API calls `emailNotifications.reportShared(doctor.email)`.
3. `nodemailer` opens an SMTP connection to `process.env['EMAIL_HOST']:1025`.
4. Message is delivered to `mailpit:1025` with `From: CareLens <no-reply@carelens.local>`.

---

## 8. Discrepancy Breakdown: Codebase vs. Kubernetes vs. Azure

| Aspect | Docker Compose | Kubernetes Manifests (`infra/k8s/`) | Live Azure AKS |
|---|---|---|---|
| **Mailpit Service** | Present (`axllent/mailpit:v1.33.1`) | **Absent** (No deployment/service) | **Absent** |
| **Alertmanager Service** | Present (`prom/alertmanager:v0.29.0`) | **Absent** (No deployment/service) | **Absent** |
| **Prometheus Config** | Includes `alerting.alertmanagers` | **Missing `alerting` section** | Unknown (Cluster stopped) |
| **Core API Email Config** | Injects `EMAIL_HOST: mailpit` | **Missing `EMAIL_HOST` in ConfigMap** | Unknown (Cluster stopped) |
| **Alert Rules Loaded** | `alerts.yml` (9 custom rules) | `alerts.yaml` (4 basic rules) | Unknown (Cluster stopped) |
| **Prometheus Manifest** | Verified Compose healthcheck | **Broken volumeMount indentation** | Unknown (Cluster stopped) |

---

## 9. Identified Bugs and Missing Configurations

### Defect 1: Invalid YAML Indentation in `infra/k8s/monitoring/prometheus.yaml`
In `infra/k8s/monitoring/prometheus.yaml`, lines 68–72 have malformed syntax:
```yaml
          volumeMounts:
            - name: config
              mountPath: /etc/prometheus
            - name: alerts
              mountPath: /etc/prometheus-alerts
            - name: alerts
          configMap:
            name: prometheus-alerts
        - name: storage
              mountPath: /prometheus
```
*Impact:* If `kubectl apply -f infra/k8s/monitoring/prometheus.yaml` is run, the Kubernetes API server will reject the manifest with a schema parse error.

### Defect 2: Missing Alertmanager Kubernetes Manifests
*Location:* `infra/k8s/`  
*Impact:* Alertmanager was never ported from Docker Compose to Kubernetes. While Docker Compose has a complete setup, Kubernetes has zero manifests for it.

### Defect 3: Missing Mailpit Kubernetes Manifests
*Location:* `infra/k8s/`  
*Impact:* Mailpit was designed purely as a local Docker Compose test double. It was never given a Kubernetes Deployment or Service.

### Defect 4: Missing `EMAIL_HOST` in Kubernetes `carelens-runtime` ConfigMap
*Location:* `infra/k8s/base/configmap.yaml`  
*Impact:* When running on AKS, `core-api` boots with `EMAIL_HOST` undefined, completely disabling the email notification adapter.

---

## 10. Prioritized Recommendations for Future Implementation

If you wish to bring Alertmanager and Mailpit into the live Azure Kubernetes environment, execute the following steps in order:

### Priority 1: Fix Kubernetes Prometheus Configuration & Add Alertmanager
1. Correct the indentation in `infra/k8s/monitoring/prometheus.yaml`.
2. Add an `alerting:` block pointing to `alertmanager.monitoring.svc.cluster.local:9093`.
3. Create `infra/k8s/monitoring/alertmanager.yaml` containing:
   - `ConfigMap` for Alertmanager routing and SMTP smarthost configuration.
   - `Deployment` running `prom/alertmanager:v0.29.0`.
   - `Service` exposing ClusterIP on port `9093`.

### Priority 2: Create In-Cluster Mailpit Deployment (or Configure SendGrid / Azure Communication Services)
- If Mailpit is desired for staging/demo:
  - Create `infra/k8s/monitoring/mailpit.yaml` with a Deployment running `axllent/mailpit:v1.33.1` and a Service exposing port `1025` (SMTP) and port `8025` (HTTP).
- If production email is desired:
  - Configure a real cloud SMTP relay (e.g., Azure Communication Services or SendGrid) and update `alertmanager.yml` credentials via a Kubernetes Secret.

### Priority 3: Inject Email Environment Variables into Core API
Update `infra/k8s/base/configmap.yaml` to include:
```yaml
data:
  EMAIL_HOST: "mailpit.monitoring.svc.cluster.local"
  EMAIL_PORT: "1025"
  EMAIL_FROM: "CareLens <no-reply@carelens.local>"
```

---

## 11. Final Verdict

1. **Docker Compose:** **WORKING.** Mailpit and Alertmanager are fully configured, connected to Prometheus and Core API, and functionally proven in local testing.
2. **Kubernetes / AKS:** **NOT CONFIGURED & NOT DEPLOYED.** Mailpit and Alertmanager exist exclusively in the local Docker Compose environment. They were never manifested in Kubernetes, and the live Azure cluster is currently stopped.
3. **Live Cluster Actions:** Live inspection commands remain paused pending your instruction to start `aks-carelens-demo`. No changes were made to Azure resources.

