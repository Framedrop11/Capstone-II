# CareLens — Mailpit Email Functionality Restoration & Azure Connectivity Report

**Project:** CareLens (Capstone II)  
**Date:** November 25, 2026  
**Status:** Prepared & Locally Verified / Awaiting Azure AKS Start Approval  
**Report Target:** `MAILPIT_RESTORATION_REPORT.md`

---

## 1. Executive Summary & Root Cause Analysis

### The Problem
The CareLens Core API application running in the Azure Kubernetes Service (AKS) environment was unable to dispatch patient-to-doctor clinical report sharing notifications via email, and zero messages were arriving in Mailpit.

### Root Cause
An end-to-end trace through `services/core-api/src/server.ts`, `infra/k8s/base/configmap.yaml`, and `infra/k8s/base/network-policies.yaml` revealed three interconnected blockers:

1. **Missing SMTP Environment Variables:**
   In `services/core-api/src/server.ts`, the email adapter is initialized conditionally:
   ```typescript
   const emailNotifications = process.env['EMAIL_HOST']
     ? createEmailNotificationAdapter({ ... })
     : undefined;
   ```
   While Docker Compose defines `EMAIL_HOST: mailpit`, the Kubernetes ConfigMap (`infra/k8s/base/configmap.yaml`) **omitted `EMAIL_HOST` entirely**. As a result, when deployed to AKS, `emailNotifications` was initialized as `undefined`, causing the application to fail open and silently bypass email sending.

2. **Absence of Mailpit in Kubernetes:**
   Mailpit existed exclusively as a local Docker Compose service (`infra/docker/docker-compose.yml`). No Kubernetes Deployment or Service manifests existed for Mailpit in `infra/k8s/`.

3. **Kubernetes Egress NetworkPolicy Enforcement:**
   `infra/k8s/base/network-policies.yaml` applies a strict `default-deny` policy. While Core API is permitted egress to MongoDB (port 27017), Redis (port 6379), and public HTTPS (port 443), **port 1025 (SMTP) was blocked by default**. Any outbound SMTP traffic from Core API would be silently dropped by the CNI.

4. **Network Unreachability of Local Mailpit from AKS:**
   The existing local Docker Compose Mailpit instance runs on `localhost:1025` on the developer's laptop behind NAT/firewall. Azure AKS pods running in `indiasouthcentral` cannot route to a private laptop IP.

---

## 2. Existing Mailpit Implementation Discovered

The existing Mailpit service was preserved without changing its version or port configuration:
- **Image:** `axllent/mailpit:v1.33.1` (Non-root, lightweight, standalone binary)
- **SMTP Port:** `1025`
- **Web UI & API Port:** `8025`
- **Database Engine:** Embedded SQLite (`MP_DATABASE: /data/mailpit.db`)
- **Health Endpoint:** HTTP GET `/readyz` on port 8025

No third-party email services (such as SendGrid or Azure Communication Services) were introduced, adhering strictly to project requirements.

---

## 3. Architecture & Connection Path

### High-Level Architecture

```mermaid
flowchart TD
    subgraph AKSCluster["Azure Kubernetes Service (aks-carelens-demo)"]
        subgraph CarelensNS["Namespace: carelens"]
            API["Core API Deployment (Pod)\n(carelens.io/role: api)"]
            NetPol["NetworkPolicy: core-api-network\n(Permits Egress to monitoring:1025)"]
        end

        subgraph MonitoringNS["Namespace: monitoring"]
            MailpitDep["Mailpit Deployment (Pod)\nImage: axllent/mailpit:v1.33.1\n(app.kubernetes.io/name: mailpit)"]
            MailpitSVC["Mailpit ClusterIP Service\n(mailpit.monitoring.svc.cluster.local)\nPorts: 1025 (SMTP), 8025 (HTTP)"]
            MailpitStorage[("Ephemeral/Local Storage\n/data/mailpit.db")]
        end

        API -- "1. Trigger reportShared(doctor.email)" --> NetPol
        NetPol -- "2. SMTP TCP:1025" --> MailpitSVC
        MailpitSVC --> MailpitDep
        MailpitDep --> MailpitStorage
    end

    subgraph Operator["Operator / Clinician Machine"]
        Browser["Web Browser\nhttp://localhost:8025"]
        PortForward["kubectl port-forward\nservice/mailpit 8025:8025 -n monitoring"]
    end

    PortForward -. "Private Secure Tunnel" .-> MailpitSVC
    Browser --> PortForward

    style MailpitDep fill:#2ecc71,stroke:#27ae60,stroke-width:2px,color:#fff
    style MailpitSVC fill:#3498db,stroke:#2980b9,stroke-width:2px,color:#fff
    style NetPol fill:#f39c12,stroke:#d68910,stroke-width:2px,color:#fff
    style API fill:#9b59b6,stroke:#8e44ad,stroke-width:2px,color:#fff
```

### Connection Characteristics
- **Transport Security:** Cleartext SMTP internally within cluster boundary; zero exposure to the public internet.
- **Service Discovery:** Kubernetes internal CoreDNS resolves `mailpit.monitoring.svc.cluster.local` to the ClusterIP.
- **UI Access:** Completely private; accessible by the developer/clinician exclusively via `kubectl port-forward service/mailpit 8025:8025 -n monitoring`.

---

## 4. Exact Files Created and Modified

### 4.1 Created: `infra/k8s/monitoring/mailpit.yaml`
A Kubernetes Deployment and ClusterIP Service reusing `axllent/mailpit:v1.33.1`:
- Allocates minimal compute requests: 50m CPU / 64Mi RAM (limits: 200m CPU / 128Mi RAM).
- Exposes port 1025 (SMTP) and port 8025 (Web UI).
- Includes native Kubernetes liveness and readiness probes against `/readyz`.
- Mounts `/data` for the SQLite database.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mailpit
  namespace: monitoring
  labels:
    app.kubernetes.io/name: mailpit
    app.kubernetes.io/part-of: carelens
spec:
  replicas: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: mailpit
  template:
    metadata:
      labels:
        app.kubernetes.io/name: mailpit
        app.kubernetes.io/part-of: carelens
    spec:
      containers:
        - name: mailpit
          image: axllent/mailpit:v1.33.1
          imagePullPolicy: IfNotPresent
          env:
            - name: MP_DATABASE
              value: /data/mailpit.db
          ports:
            - name: smtp
              containerPort: 1025
              protocol: TCP
            - name: http
              containerPort: 8025
              protocol: TCP
          resources:
            requests:
              cpu: 50m
              memory: 64Mi
            limits:
              cpu: 200m
              memory: 128Mi
          volumeMounts:
            - name: data
              mountPath: /data
          livenessProbe:
            httpGet:
              path: /readyz
              port: 8025
            initialDelaySeconds: 5
            periodSeconds: 10
            failureThreshold: 3
          readinessProbe:
            httpGet:
              path: /readyz
              port: 8025
            initialDelaySeconds: 2
            periodSeconds: 5
            failureThreshold: 2
      volumes:
        - name: data
          emptyDir: {}
---
apiVersion: v1
kind: Service
metadata:
  name: mailpit
  namespace: monitoring
  labels:
    app.kubernetes.io/name: mailpit
    app.kubernetes.io/part-of: carelens
spec:
  type: ClusterIP
  selector:
    app.kubernetes.io/name: mailpit
  ports:
    - name: smtp
      port: 1025
      targetPort: 1025
      protocol: TCP
    - name: http
      port: 8025
      targetPort: 8025
      protocol: TCP
```

### 4.2 Modified: `infra/k8s/base/configmap.yaml`
Injected the required SMTP configuration into `carelens-runtime`:
```yaml
  EMAIL_HOST: mailpit.monitoring.svc.cluster.local
  EMAIL_PORT: "1025"
  EMAIL_FROM: "CareLens <no-reply@carelens.local>"
```
Since `core-api` mounts `carelens-runtime` via `envFrom`, these variables automatically initialize the Nodemailer adapter on startup.

### 4.3 Modified: `infra/k8s/base/network-policies.yaml`
Added egress rule under `core-api-network` to allow TCP traffic to port 1025 in the `monitoring` namespace:
```yaml
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: monitoring
          podSelector:
            matchLabels:
              app.kubernetes.io/name: mailpit
      ports:
        - protocol: TCP
          port: 1025
```

### 4.4 Created: `tests/unit/email-adapter.test.ts` & Updated `package.json`
Created comprehensive unit tests for `createEmailNotificationAdapter`:
- Validates adapter initialization and graceful socket teardown.
- Validates that unreachable SMTP hosts reject cleanly without crashing the process.
- Runs an in-memory RFC 5321 mock SMTP server to verify actual socket protocol exchange (`EHLO`, `MAIL FROM`, `RCPT TO`, `DATA`, `QUIT`) and message formatting.

---

## 5. Local Verification & Test Results

### Unit Test Execution
All unit tests, including the new email adapter tests, were compiled and executed:

```
> carelens@0.1.0 test
> npm run build:test && node --test ... .test-dist/tests/unit/email-adapter.test.js

# Subtest: createEmailNotificationAdapter initializes with valid configuration and closes transport
ok 23 - createEmailNotificationAdapter initializes with valid configuration and closes transport
# Subtest: email adapter handles delivery failure gracefully when host is unreachable
ok 24 - email adapter handles delivery failure gracefully when host is unreachable
# Subtest: email adapter sends compliant notification message over SMTP
ok 25 - email adapter sends compliant notification message over SMTP

1..32
# tests 32
# pass 32
# fail 0
```

### ESLint & Manifest Verification
- `npm run lint`: **Passed (0 warnings, 0 errors)**.
- `kubectl kustomize infra/k8s/base`: **Passed (Rendered valid Kubernetes manifests)**.
- `kubectl kustomize infra/k8s/overlays/staging`: **Passed (Rendered valid Kubernetes manifests)**.

---

## 6. Azure Environment Status & Constraints

- **Cluster:** `aks-carelens-demo` (`rg-carelens-demo-centralindia`)
- **Status:** **`Stopped`**
- **Action Taken:** Per the explicit execution rules, **the Azure cluster was not started, and no live deployment commands were executed**.
- **Delivery Status to Azure Mailpit:** **PENDING CLUSTER START APPROVAL.** Live end-to-end delivery cannot occur while the AKS cluster's virtual machine scale set is deallocated.

---

## 7. Instructions for Deployment & Live Testing

When you are ready to start the cluster and test live email delivery, execute the following steps in order using PowerShell.

### Step 1: Start the AKS Cluster (Requires User Approval)
```powershell
az aks start --resource-group rg-carelens-demo-centralindia --name aks-carelens-demo
```
*Wait 2–3 minutes for the node pool and API server to become ready.*

### Step 2: Apply the Mailpit Manifest in the Monitoring Namespace
```powershell
kubectl apply -f infra/k8s/monitoring/mailpit.yaml
```
Verify the pod is running:
```powershell
kubectl get pods -n monitoring -l app.kubernetes.io/name=mailpit
```

### Step 3: Update Core API Configuration & Network Policies
Apply the updated base/staging overlays:
```powershell
kubectl apply -k infra/k8s/overlays/staging
```
Restart the Core API rollout so it reloads the new ConfigMap environment variables:
```powershell
kubectl rollout restart deployment/core-api -n carelens
kubectl rollout status deployment/core-api -n carelens
```

### Step 4: Open Mailpit Web UI via Port-Forward
In a separate terminal window:
```powershell
kubectl port-forward service/mailpit 8025:8025 -n monitoring
```
Open **`http://localhost:8025`** in your browser. The Mailpit inbox will load.

### Step 5: Test Report Sharing Notification Flow
1. Open the CareLens frontend (via existing tunnel or `kubectl port-forward service/frontend 18082:8080 -n carelens`).
2. Log in as a patient (or submit a screening questionnaire).
3. Click **"Share Report"** and select a doctor.
4. Immediately refresh **`http://localhost:8025`**.
5. **Expected Result:** An email with subject `"A CareLens report was shared with you"` from `"CareLens <no-reply@carelens.local>"` will appear in the Mailpit inbox.

### Step 6: Stop the Cluster to Conserve Credits When Finished
```powershell
az aks stop --resource-group rg-carelens-demo-centralindia --name aks-carelens-demo
```

