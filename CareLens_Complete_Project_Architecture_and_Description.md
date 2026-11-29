# CareLens: Complete Technical Project Architecture, System Analysis, and Operational Blueprint

---

## 1. Executive Summary

**CareLens** is an enterprise-grade, end-to-end healthcare risk screening and clinical preparation platform designed to streamline pre-consultation information gathering and empower physicians with structured, objective health risk assessments. In modern clinical environments, physicians routinely lose the first 10 to 15 minutes of a consultation collecting rudimentary patient history, repeating lifestyle questions, and manually calculating clinical risk indices. CareLens fundamentally solves this bottleneck by providing a secure, patient-controlled digital workflow where patients complete validated medical screening instruments prior to their appointment. The system normalizes and processes these submissions through an asynchronous worker pipeline, evaluates baseline clinical risk using published scoring algorithms (the Finnish Diabetes Risk Score - FINDRISC), refines these assessments using machine learning models when appropriate, and generates a structured clinical report.

The patient retains complete sovereign ownership over their protected health data. Through an explicit, granular consent architecture, the patient can grant a designated doctor temporary, time-bound, read-only access to their report. Doctors review this structured context prior to or at the start of the consultation, eliminating repetitive administrative intake and allowing the encounter to focus immediately on diagnostic nuance, personalized counseling, and targeted intervention. At any moment, the patient can revoke consent with instantaneous effect across all active application sessions and cached data stores.

Technically, CareLens is engineered as a cloud-native, microservices-oriented platform deployed on **Microsoft Azure** via **Azure Kubernetes Service (AKS)** and **Azure Container Registry (ACR)**, with frontend hosting on **Vercel** utilizing same-origin reverse-proxy rewrites. The backend is implemented in modern **TypeScript (Node.js 22)** and **Python 3.12 (FastAPI)**, backed by a **MongoDB 7.0** database cluster with database-enforced audit immutability, and **two independent Redis 7 instances** segregating queue persistence (BullMQ with `noeviction` and AOF) from volatile caching and distributed locking (`allkeys-lru`). Observability is built directly into the core runtime, featuring native **Prometheus** metrics exposition, automated multi-severity alert rules, and pre-provisioned **Grafana** executive dashboards. The release engineering pipeline incorporates automated canary deployment analysis with deterministic rollback criteria, infrastructure validation via `kubeconform`, and container security best practices.

CareLens is explicitly architected as a **clinical decision support and screening aid**. It does not diagnose, prescribe, or replace the professional judgment of a licensed healthcare practitioner. All outputs are presented with prominent clinical disclaimers and transparent factor attributions.

---

## 2. Introduction to CareLens

CareLens is designed around a core philosophy: **healthcare consultations should focus on clinical care, not administrative data retrieval.** 

Healthcare systems worldwide face an unprecedented operational crisis. Outpatient appointments are typically scheduled in 15-to-20-minute intervals. During this constrained window, a general practitioner or specialist must:
1. Establish rapport with the patient.
2. Inquire about the chief complaint and symptom onset.
3. Elicit lifestyle habits (physical activity, dietary patterns, waist circumference, smoking, family history).
4. Review prior lab values or blood glucose history.
5. Manually compute or estimate cardiovascular and metabolic risk scores.
6. Conduct a physical examination.
7. Formulate a diagnostic plan and explain therapeutic options.

Because steps 2 through 5 consume disproportionate cognitive bandwidth and time, consultations frequently feel rushed, patients feel unheard, and vital risk factors can be missed. CareLens introduces a proactive digital paradigm:

```
[ Traditional Encounter: 15 Minutes ]
0m ------------------ 10m ------------------ 15m
|  Intake & History   | Exam & Quick Diagnosis |
| (Repetitive Questions) | (Rushed Decisions)     |

[ CareLens Encounter: 15 Minutes ]
0m ----------------------------------------- 15m
| Immediate Clinical Focus, In-Depth Exam,   |
| Diagnostic Nuance & Personalized Treatment |
```

### Purpose and Real-World Value
CareLens operates before the consultation begins:
- **Patient Empowerment:** Patients complete an intuitive, accessible screening questionnaire at their own pace on any device (mobile, tablet, desktop).
- **Asynchronous Risk Computation:** The platform processes inputs through dual evaluation layers: a deterministic, published clinical algorithm (FINDRISC) and an exploratory machine learning pipeline (Scikit-Learn Logistic Regression).
- **Patient Report Portal:** The patient reviews their personal risk categorization ('low', 'slightly elevated', 'moderate', 'high', 'very high') accompanied by transparent, plain-language contributing factors and lifestyle recommendations.
- **Granular Consent Sharing:** The patient selectively shares their report with their specific physician. The sharing model uses explicit cryptographic scoping and an absolute revocation mechanism.
- **Physician Worklist:** The doctor logs into their specialized workspace, views shared patients, requests on-demand cryptographic access tokens to decrypt the clinical report, reviews the objective risk stratification, and begins the physical consultation with complete contextual awareness.
- **Immutable Clinical Audit:** Every data access, report generation, consent grant, and consent revocation is permanently logged in a tamper-resistant MongoDB collection protected by database-level privilege isolation.

---

## 3. Real-World Problem Statement

The real-world problem CareLens solves addresses systemic inefficiencies across three distinct healthcare dimensions:

### 3.1 The Consultation Friction Problem
In typical primary care practices, patients repeatedly recount basic medical history across multiple visits and clinics. For chronic and progressive conditions such as Type 2 Diabetes Mellitus, early detection is critical. Yet early symptoms are often asymptomatic or insidious. When risk factors (such as waist-to-height ratio, sedentary lifestyle, and subtle family history) are not methodically tracked prior to an acute visit, opportunities for preventative lifestyle intervention are lost.

### 3.2 The Asymmetric Information Problem
Doctors often enter the consultation room with zero structured context regarding the patient's day-to-day metabolic lifestyle. Conversely, patients often search symptoms online, resulting in anxiety or misinformation. CareLens resolves this asymmetry by presenting both parties with an objective, standardized screening instrument recognized internationally by public health authorities.

### 3.3 The Clinical Decision Support Distinction
It is critical to establish the precise boundary of CareLens:
> **CareLens is a screening and pre-consultation workflow tool, NOT a diagnostic engine.**
> 
> The system calculates empirical statistical risk and presents recognized clinical metrics. It does not output diagnostic conclusions (e.g., "Patient has Type 2 Diabetes"), nor does it recommend prescription medications. The software explicitly qualifies all report outputs:
> - *"This assessment is a preliminary risk screening tool based on the Finnish Diabetes Risk Score (FINDRISC). It is designed to assist your healthcare provider and does not constitute a definitive medical diagnosis or treatment plan."*

The physician remains the sole decision-maker. CareLens ensures that when the physician exercises their clinical judgment, they do so with accurate, patient-verified data already in hand.

---

## 4. Real-Life Patient and Doctor Use Case Scenario

To understand how CareLens operates in practical clinical practice, consider the following detailed, realistic scenario featuring fictional patient **Riya Demo** and primary care physician **Dr. Mehta Demo**.

### Stage 1: Pre-Appointment Registration and Intake
- **Patient Background:** Riya Demo, a 42-year-old software architect, has scheduled an annual physical with Dr. Mehta at Metro Community Health. Riya has noticed occasional afternoon fatigue and has a maternal aunt diagnosed with adult-onset diabetes.
- **Accessing the Portal:** Two days before her appointment, Riya receives an email invitation containing a secure link to the CareLens web application (`https://carelens.example.com`).
- **Authentication:** Riya opens the link in her browser. The frontend initiates a secure authentication flow. Riya logs in via Google OIDC single sign-on. The Core API validates her Google identity token, checks that Riya exists in the `users` and `patients` collections, issues an encrypted HTTP-only refresh cookie (`carelensRefresh`), and delivers a short-lived in-memory JWT access token with the role `patient`.
- **Completing the Questionnaire:** Riya navigates to her Patient Workspace and begins the metabolic risk questionnaire (FINDRISC instrument). She enters:
  - Age: `42` years
  - Body Mass Index (BMI): `26.8` (overweight category)
  - Waist Circumference: `84` cm
  - Daily Physical Activity (>= 30 mins): `No` (predominantly sedentary desk work)
  - Daily Consumption of Fruits and Vegetables: `Yes`
  - History of Blood Pressure Medication: `No`
  - Past History of High Blood Glucose (e.g., during pregnancy or routine check): `No`
  - Family History of Diabetes: `Second-degree relative` (maternal aunt)
- **Submission:** Riya reviews her answers and clicks **Submit Health Assessment**. The frontend client generates an idempotent submission containing an `Idempotency-Key` header and posts the payload to `/api/v1/patient/questionnaires`.

### Stage 2: Asynchronous Ingestion, Scoring, and Refinement
- **API Acknowledgment:** The Core API validates the schema using Express OpenAPI Validator. It writes the questionnaire to the MongoDB `questionnaires` collection with a unique compound index on `{ patientId: 1, idempotencyKey: 1 }`.
- **Queue Dispatch:** The API enqueues a background job into the BullMQ scoring queue hosted on the queue Redis instance (`queue-redis:6379`), returning an immediate `202 Accepted` response with the questionnaire ID.
- **Worker Execution:** A dedicated worker process (`services/worker`) running in Kubernetes dequeues the job. 
  1. It retrieves the questionnaire record from MongoDB.
  2. It executes the deterministic FINDRISC algorithm (`calculateFindrisc`), calculating a total of `7` points out of `26` (Normalized Basic Score: `0.2692`), placing Riya in the `slightly_elevated` risk band (estimated 1 in 25 chance of developing type 2 diabetes over 10 years).
  3. The worker invokes the ML Client (`MlClient`), which connects over internal Kubernetes DNS to the FastAPI ML Service (`http://ml-service:8000/predict`).
  4. The ML service normalizes the features (`ageYears: 42`, `obesity: 0`, `sex: female`), evaluates the candidate and stable Logistic Regression models, and returns an inference score of `0.2840` along with model version tag `carelens-logreg-v1`.
  5. The worker stores the combined record in the MongoDB `predictions` collection with `scoreSource: 'ml_refined'`, updates the patient's in-app notification feed (`report_ready`), and logs an immutable audit event (`action: 'score_generated'`).

### Stage 3: Patient Review and Granular Doctor Consent
- **Viewing the Result:** Riya receives an immediate notification in her workspace that her report is ready. She views her interactive risk card displaying:
  - Risk Level: **Slightly Elevated** (Yellow Badge)
  - Baseline FINDRISC Score: **7 / 26 points**
  - Key Drivers: *Waist circumference > 80cm*, *Physical activity < 30 min daily*, *Second-degree family history*.
  - Plain Language Guidance: *"Your responses suggest modest lifestyle opportunities. Increasing daily cardiovascular activity to 30 minutes can significantly decrease long-term metabolic risk."*
- **Granting Consent:** Riya wants Dr. Mehta to have this report ready before her arrival. In the **Care Coordination** panel, she searches for `Dr. Mehta Demo`. She clicks **Share Report**, selecting an access duration of 7 days.
- **Consent Persistence:** The frontend posts to `/api/v1/patient/consents`. The Core API creates an active document in MongoDB `consents` with:
  - `patientId`: Riya's ID
  - `doctorId`: Dr. Mehta's user ID
  - `predictionId`: The prediction ID
  - `scope`: `'report:read'`
  - `expiresAt`: `Now + 7 days`
  - `revoked`: `false`
- **Doctor Notification:** An internal notification (`report_shared`) is queued for Dr. Mehta. If SMTP email delivery is configured (`EMAIL_HOST`), an email alert is dispatched to Dr. Mehta's clinical inbox.

### Stage 4: Doctor Pre-Consultation Review
- **Worklist Access:** On the morning of the appointment, Dr. Mehta logs into the CareLens Doctor Workspace (`/doctor`). His active worklist queries `/api/v1/doctor/shared-patients`.
- **Patient Discovery:** Riya Demo appears in Dr. Mehta's queue with an active consent indicator.
- **Scoped Token Exchange:** When Dr. Mehta clicks **Open Clinical Report**, the frontend issues a POST to `/api/v1/doctor/reports/{predictionId}/access`. The Core API verifies the active consent record and issues a strictly scoped, short-lived JWT token (TTL: 300 seconds / 5 minutes) containing subject claims restricted exclusively to reading Riya's specific prediction ID.
- **Cached Read-Through:** The frontend requests `/api/v1/doctor/reports/{predictionId}` presenting the scoped token. The Core API queries the Redis read cache (`ReportReadCache`) on the cache Redis instance (`cache-redis:6379`). On cache hit, the report is served in under 10 milliseconds; on cache miss, it loads from MongoDB with Redis distributed lock stampede protection and caches the serialized report with randomized TTL jitter.
- **Pre-Encounter Insight:** In under two minutes, Dr. Mehta reviews Riya's score, contributing factors, and lifestyle inputs. He notes that while her BMI is sub-obese, sedentary desk habits and family history are the primary drivers.

### Stage 5: The Informed Clinical Encounter
- **Consultation Execution:** When Riya enters the examination room, Dr. Mehta does not waste time asking basic diet or family history questionnaires. He greets her:
  - *"Hello Riya, I reviewed your CareLens health screening report beforehand. I see your baseline metabolic risk is slightly elevated, primarily driven by long hours at your desk and family background. Let's focus today on practical cardiovascular habits, check your HbA1c to be thorough, and discuss ways to integrate daily movement into your routine."*
- **Patient Experience:** Riya feels respected, validated, and relieved that her preparatory effort was directly utilized.
- **Recording Clinical Outcomes:** Following the physical exam and blood work, Dr. Mehta opens his consultation tab and records a confirmed clinical finding via POST `/api/v1/doctor/outcomes` (`actualOutcome: 'pre_diabetes_screening_negative_lifestyle_counseling_provided'`). This provides valuable ground-truth clinical data for longitudinal research.

### Stage 6: Consent Revocation
- **Patient Control:** Two days later, Riya decides she no longer wishes her report to be accessible on Dr. Mehta's dashboard.
- **One-Click Revoke:** She opens her portal, views **Active Consents**, and clicks **Revoke Access**.
- **Instant Block:** The API patches the consent record (`revoked: true, revokedAt: new Date()`) and writes an audit record. If Dr. Mehta or any browser tab attempts to access the report again, even if holding an unexpired scoped JWT token, the route handler re-evaluates MongoDB active consent status and returns an immediate `409 Conflict: Report consent is no longer active`.

---

## 5. Project Objectives

The CareLens engineering initiative is guided by eight primary architectural and operational objectives:

1. **Eliminate Clinical Ingestion Latency:** Reduce pre-consultation patient intake from 10-15 minutes of manual dialogue to zero in-room minutes by providing an intuitive, asynchronous digital screening pipeline.
2. **Standardize Medical Risk Stratification:** Implement internationally recognized, evidence-based screening algorithms (FINDRISC) as a transparent, reproducible foundation for all patient evaluations.
3. **Decouple Heavy Computation via Asynchronous Queuing:** Ensure the Core API maintains sub-50ms HTTP response times by offloading all scoring, algorithmic calculations, and ML inferences to background workers managed by BullMQ and Redis.
4. **Enforce Uncompromising Patient Data Sovereignty:** Guarantee that patients control who accesses their medical data, for what purpose, and for what duration, with immediate cryptographic and database-level revocation guarantees.
5. **Guarantee Tamper-Resistant Auditability:** Enforce audit log immutability at the database permission layer, ensuring no application process or compromised credential can modify or delete historical access records.
6. **Provide Resilient Machine Learning Integration:** Integrate predictive ML models with an automated circuit breaker and automatic fallback to validated basic clinical scoring, ensuring zero application downtime when ML services are unhealthy.
7. **Cloud-Native Scalability and Orchestration:** Containerize all subsystems into minimal, secure Docker images orchestrated via Kubernetes (AKS) with automated horizontal pod autoscaling, health probes, and structured rolling updates.
8. **Comprehensive Observability and Release Safety:** Instrument every service with Prometheus metrics, enforce measurable canary release thresholds with automated rollback triggers, and visualize system health through pre-provisioned Grafana dashboards.

---

## 6. Complete Technology Stack

CareLens does not rely on a monolithic framework; it employs a modern, polyglot, microservices-oriented technology stack where each component is chosen for its specific operational reliability, type safety, and performance characteristics.

| Category | Technology | Version | Location / Usage | Architectural Rationale & Responsibility |
| :--- | :--- | :--- | :--- | :--- |
| **Frontend Framework** | **React** | `19.1.0` | `frontend/src/` | Component-based user interface providing high-performance virtual DOM updates, concurrent rendering, and reactive state synchronization across patient, doctor, and admin workspaces. |
| **Frontend Build System** | **Vite** | `6.3.5` | `frontend/vite.config.ts` | Lightning-fast ESM-native development server and optimized Rollup production bundler with tree-shaking, code-splitting, and CSS minification. |
| **Frontend Routing** | **React Router** | `7.3.0` | `frontend/src/app/router.tsx` | Declarative, nested client-side routing supporting asynchronous lazy chunk loading and role-based route guard boundaries. |
| **Frontend API Client** | **openapi-fetch** | `0.13.4` | `frontend/src/shared/api/client.ts` | Ultra-lightweight (under 6KB), fully type-safe HTTP client generated directly from OpenAPI 3.1 schemas, featuring transparent token refresh and idempotent retry logic. |
| **Frontend Styling** | **Vanilla CSS + Tokens** | CSS3 | `frontend/src/design/tokens.css` | Zero-runtime CSS design tokens ensuring consistent typography, spacing, clinical risk colors, and WCAG AA accessible contrast without CSS-in-JS overhead. |
| **Backend Runtime** | **Node.js** | `22.17.1` (LTS) | `services/core-api/`, `services/worker/` | High-throughput asynchronous event-driven JavaScript/TypeScript runtime executing core HTTP API routes and background worker jobs. |
| **Backend API Framework** | **Express** | `5.1.0` | `services/core-api/src/http/app.ts` | Minimalist, robust web framework handling HTTP routing, middleware pipelines, error propagation, and HTTP-only cookie serialization. |
| **Programming Languages** | **TypeScript** & **Python** | TS `5.8.2`, Py `3.12.1` | Root, Services, Worker, ML | TypeScript provides static end-to-end type safety across frontend and backend; Python provides rich mathematical and machine learning library ecosystems. |
| **Database** | **MongoDB** | `7.0` | `infra/docker/`, `infra/k8s/` | Document-oriented NoSQL database providing flexible JSON-like document storage, compound index acceleration, strict `$jsonSchema` validation, and replica-set high availability. |
| **ODM / DB Driver** | **Mongoose** | `8.10.1` | `services/core-api/src/data/models.ts` | Schema modeling layer enforcing TypeScript type inference, pre-save hooks, strict cursor pagination queries, and model lifecycle events. |
| **Queue Redis Instance** | **Redis** | `7-alpine` | `queue-redis:6379` | Dedicated Redis instance configured with `noeviction` memory policy and Append-Only File (AOF) persistence, powering BullMQ durable background job processing. |
| **Cache Redis Instance** | **Redis** | `7-alpine` | `cache-redis:6379` | Dedicated volatile Redis instance configured with `allkeys-lru` memory policy and no persistence, powering sliding-window rate limiting, report read caching, and distributed locks. |
| **Background Processing** | **BullMQ** | `5.41.0` | `services/core-api/src/queue/`, `worker/` | Enterprise Redis-backed queue system supporting exponential backoff retries, dead-letter queues (`scoring-dead-letter`), job deduplication, and cron-scheduled nightly scoring. |
| **ML Framework** | **Scikit-Learn** | `1.4.0` | `services/ml-service/src/main/python/` | Machine learning library providing data preprocessing pipelines (`StandardScaler`, `OneHotEncoder`, `ColumnTransformer`) and calibrated `LogisticRegression` classification models. |
| **ML API Server** | **FastAPI** | `0.110.0` | `services/ml-service/src/main/python/` | High-performance Python asynchronous web framework powered by Starlette and Pydantic v2, serving model inference endpoints with automatic OpenAPI documentation. |
| **ML Server Runtime** | **Uvicorn** | `0.28.0` | `services/ml-service/Dockerfile` | Lightning-fast ASGI web server implementation for Python, running asynchronous FastAPI applications. |
| **Authentication Standard** | **OIDC / OAuth 2.0** | RFC 6749, RFC 7636 | `services/core-api/src/auth/` | OpenID Connect standard authentication utilizing Google Identity Services with PKCE verification and state-cookie CSRF defense. |
| **Password / Key Hashing** | **Argon2id** | RFC 9106 | `services/core-api/src/auth/argon.ts` | State-of-the-art memory-hard password hashing algorithm used for securing token hashes and internal credential verification. |
| **Token Cryptography** | **jose** | `6.0.8` | `services/core-api/src/auth/` | High-performance isomorphic JavaScript library implementing JSON Web Tokens (JWT), JSON Web Signatures (JWS), and HMAC-SHA256 signing. |
| **API Validation** | **express-openapi-validator** | `5.4.1` | `services/core-api/src/http/app.ts` | Automated runtime middleware that intercepts incoming HTTP requests and outgoing responses, strictly enforcing compliance against the `openapi.yaml` specification. |
| **API Documentation** | **Swagger UI Express** | `5.0.1` | `services/core-api/src/http/app.ts` | Interactive web-based API documentation interface mounted at `/docs` and `/api/docs`, providing live endpoint inspection, schema visualization, and token authentication testing. |
| **Containerization** | **Docker** | Multi-Stage | `infra/docker/`, `services/*/Dockerfile` | Container engine packaging applications into lightweight, minimal Alpine Linux images running strictly under non-root users (`UID 1000: node`, `UID 10001: carelens`). |
| **Container Registry** | **Azure Container Registry** | Cloud ACR | `carelensacr2026.azurecr.io` | Private, managed enterprise OCI container registry storing immutable tagged images for core-api, worker, ml-service, and frontend. |
| **Container Orchestration**| **Kubernetes (AKS)** | `v1.32.0` | `infra/k8s/` | Cloud-managed container orchestration platform in Azure India South Central managing automated replica scheduling, rolling updates, self-healing, and service discovery. |
| **Ingress Controller** | **NGINX Ingress** | Kubernetes NGINX | `infra/k8s/base/ingress.yaml` | HTTP/HTTPS reverse proxy and load balancer managing SSL/TLS termination, request rate limits (20 RPS), and path-based routing. |
| **Zero-Trust Ingress** | **Cloudflare Tunnel** | `cloudflared` | `infra/k8s/addons/cloudflare-tunnel/` | Secure outbound-only tunnel connecting Kubernetes ingress directly to the Cloudflare edge network without exposing public inbound cluster IP ports. |
| **Frontend Cloud Host** | **Vercel** | Serverless Edge | `vercel.ts` | Global edge distribution network hosting the static Vite bundle with automated same-origin reverse-proxy rewrites to the Azure API origin. |
| **CI / CD Pipeline** | **GitHub Actions** | Ubuntu Runners | `.github/workflows/` | Fully automated continuous integration executing linting, unit testing, Vite building, multi-arch Docker image builds, and `kubeconform` manifest validation. |
| **Monitoring & Metrics** | **Prometheus** | `v3.5.0` | `infra/k8s/monitoring/prometheus.yaml` | Time-series database scraping operational metrics every 15s across Core API, Worker, and ML services, evaluating multi-severity alerting expressions. |
| **Metrics Exposition** | **prom-client** | `15.1.3` | `services/core-api/src/http/metrics.ts` | Node.js metrics collection library instrumenting HTTP request latencies, status codes, dependency readiness, cache hit ratios, and queue depths. |
| **Observability Dashboards**| **Grafana** | `v11.5.0` | `infra/k8s/monitoring/grafana.yaml` | Analytics and visualization platform automatically provisioned with the CareLens Overview dashboard displaying real-time system performance. |
| **Testing Framework** | **Node.js Test Runner** | Native `node:test` | `tests/unit/`, `tests/integration/` | High-performance built-in native test runner executing unit and integration test suites without external test runner dependencies. |
| **Containerized Testing**| **Testcontainers** | `10.18.0` | `tests/api-e2e/`, `tests/integration/` | Programmatic Docker container management spinning up real, isolated MongoDB and Redis instances during automated integration testing. |
| **Load Testing** | **k6** | `0.52.0` | `tests/load/staging-smoke.js` | Developer-centric load testing tool executing synthetic user journeys to measure P95 latency, error rates, and saturation thresholds. |

---

## 7. Overall System Architecture

CareLens is designed as a distributed, decoupled, event-driven architecture organized into four primary structural planes:
1. **Client / Edge Plane:** The end-user browser interacting with the Vercel-hosted React single-page application, routing API traffic through secure same-origin reverse proxies.
2. **Control & Ingress Plane:** Azure-hosted Kubernetes NGINX Ingress and Cloudflare Tunnel zero-trust gateways enforcing transport-layer security and ingress rate limits.
3. **Application & Processing Plane:** The Core API managing synchronous user interactions, authentication, and data persistence; alongside the asynchronous Worker service and Python ML Service.
4. **Data & Observability Plane:** Dedicated MongoDB database clusters, dual isolated Redis instances, Prometheus time-series metric scrapers, and Grafana visualization engines.

### System Architecture Diagram

```mermaid
graph TD
    subgraph Users ["End Users & Roles"]
        P["Patient (Mobile / Desktop)"]
        D["Doctor (Clinical Station)"]
        A["Administrator"]
    end

    subgraph Edge ["Edge & CDN Layer (Vercel)"]
        VFE["Vercel Edge Network<br/>React 19 SPA (Static Assets)"]
        VRW["Vercel Same-Origin Rewrite<br/>/api/* -> Azure Ingress"]
    end

    subgraph Azure ["Microsoft Azure Cloud (AKS: carelens namespace)"]
        subgraph Gateway ["Ingress & Perimeter Security"]
            CFT["Cloudflare Tunnel (cloudflared)<br/>Zero-Trust Ingress"]
            ING["NGINX Ingress Controller<br/>TLS Termination & Rate Limit (20 RPS)"]
        end

        subgraph CoreWorkloads ["Application Workloads"]
            API["CareLens Core API<br/>Node.js 22 / Express (2 Replicas)<br/>Port 3000"]
            WRK["CareLens Worker<br/>Node.js 22 / BullMQ (1-2 Replicas)<br/>Metrics Port 9464"]
            MLS["CareLens ML Service<br/>Python 3.12 / FastAPI (1-2 Replicas)<br/>Port 8000"]
        end

        subgraph DataStores ["Data & Messaging Tier"]
            MDB[("MongoDB 7.0<br/>StatefulSet / PVC Storage<br/>Strict JSON Schema Validation<br/>Port 27017")]
            QRD[("Queue Redis 7<br/>StatefulSet / PVC / AOF<br/>noeviction Policy<br/>Port 6379")]
            CRD[("Cache Redis 7<br/>Deployment / RAM<br/>allkeys-lru Policy<br/>Port 6379")]
        end
    end

    subgraph Monitoring ["Monitoring Namespace (monitoring)"]
        PROM["Prometheus v3.5.0<br/>15s Scrape / Alert Rules<br/>Port 9090"]
        GRAF["Grafana v11.5.0<br/>Pre-provisioned Dashboards<br/>Port 3000"]
    end

    subgraph External ["External Services & Automation"]
        GOOG["Google Identity Services<br/>OIDC OAuth 2.0 PKCE"]
        ACR["Azure Container Registry (ACR)<br/>carelensacr2026.azurecr.io"]
        GHA["GitHub Actions CI/CD<br/>Lint / Test / Build / Validate"]
        SMTP["SMTP Mail Server<br/>(Mailpit / SendGrid)"]
    end

    %% User Connections
    P -->|HTTPS / App Navigation| VFE
    D -->|HTTPS / Doctor Workspace| VFE
    A -->|HTTPS / Admin Workspace| VFE

    VFE -->|Static Assets Handled| P
    VFE -->|Transparent Rewrite| VRW
    VRW -->|HTTPS /api/*| CFT
    CFT --> ING
    ING -->|ClusterIP:3000| API

    %% Authentication
    API <-->|OIDC Token Exchange| GOOG

    %% Synchronous & Asynchronous Flows
    API -->|Read/Write Documents| MDB
    API -->|Enqueue Scoring Job| QRD
    API <-->|Rate Limit, Locks, Report Cache| CRD
    API -->|Dispatch Shared Alert| SMTP

    WRK -->|Dequeue Scoring Job| QRD
    WRK -->|Fetch Questionnaire / Upsert Prediction| MDB
    WRK -->|Invalidate Stale Report| CRD
    WRK -->|Inference via CircuitBreaker| MLS

    MLS -->|Evaluate Model Artifacts| MLS

    %% Metrics Scraping
    PROM -.->|Scrape :3000/metrics| API
    PROM -.->|Scrape :9464/metrics| WRK
    PROM -.->|Scrape :8000/metrics| MLS
    GRAF -->|PromQL Queries| PROM

    %% CI/CD Delivery
    GHA -->|Push Immutable OCI Images| ACR
    ACR -.->|Pull Images on Deployment| CoreWorkloads
```

![Figure 7.1: fig_7_1_system_architecture.png](docs/diagrams/fig_7_1_system_architecture.png)

**Figure 7.1: CareLens Complete High-Level System Architecture Diagram.**  
*This diagram illustrates the comprehensive operational topography of CareLens, tracing client requests from end-users through Vercel edge rewrites, Cloudflare zero-trust ingress tunnels, AKS application pods, dual Redis instances, MongoDB persistence, background ML inference, and the dedicated Prometheus/Grafana monitoring plane.*

---

## 8. Frontend Architecture

The CareLens frontend is an enterprise React 19 single-page application (SPA) optimized for accessibility, minimal runtime overhead, responsive performance, and strict client-side role separation. It is built using **Vite 6** and **React Router v7**, utilizing native CSS custom properties instead of heavy runtime CSS-in-JS libraries.

### 8.1 Build System and Configuration
- **Vite 6 Bundler (`frontend/vite.config.ts`):** Vite serves raw ES modules during development for instant hot module replacement (HMR) and compiles optimized Rollup chunks for production. Asset chunks are written to `frontend/dist`.
- **TypeScript Strictness (`frontend/tsconfig.app.json`):** Configured with `"strict": true`, `"noImplicitAny": true`, and `"isolatedModules": true`, preventing untyped variables from reaching production.
- **Lighthouse CI (`frontend/.lighthouserc.json`):** Enforces automated performance and accessibility standards, requiring minimum scores of 0.90 for accessibility and zero automated contrast violations.

### 8.2 Application Entry Point and Provider Tree
The client initializes in `frontend/src/main.tsx`. The DOM mounts into the root `#root` container, wrapping the tree in global application providers:

```
<React.StrictMode>
  <AuthSessionProvider>
    <RouterProvider router={router} />
  </AuthSessionProvider>
</React.StrictMode>
```

### 8.3 Declarative Routing and Route Guards
Routing is defined in `frontend/src/app/router.tsx` using `createBrowserRouter`. All primary feature workspaces use asynchronous dynamic `import()` to ensure that code for doctor or admin features is never downloaded by a patient until explicitly navigated to:

- `/` -> `PublicPage` (Public landing, marketing overview, authentication trigger)
- `/patient` -> `ProtectedRoute(role="patient")` -> `PatientWorkspace`
- `/doctor` -> `ProtectedRoute(role="doctor")` -> `DoctorWorkspace`
- `/admin` -> `ProtectedRoute(role="admin")` -> `AdminWorkspace`
- `/forbidden` -> `ForbiddenPage` (Rendered when authenticated user attempts unauthorized role escalation)

The `ProtectedRoute` component (`frontend/src/app/ProtectedRoute.tsx`) enforces strict client boundaries. If the session snapshot is `loading`, it renders a non-blocking `Checking your session...` indicator with `role="status"` and `aria-live="polite"`. If `anonymous`, it redirects to `/` saving the referral path in location state. If authenticated but the active role does not match the route's required role, it issues an immediate navigation replace to `/forbidden`.

### 8.4 State Management and Auth Session Store
State management is segregated into local UI state and global session state:
- **`AuthSession` (`frontend/src/shared/auth/session.ts`):** An external store managed via React's `useSyncExternalStore` hook. It maintains:
  - `status`: `'anonymous' | 'loading' | 'authenticated'`
  - `userId`: The authenticated user's database ID
  - `role`: `'patient' | 'doctor' | 'admin'`
  - `accessToken`: The short-lived JWT stored strictly in memory
- **Session Restoration (`session.restore()`):** Upon application boot, the session store issues an initial silent POST to `/api/v1/auth/refresh`. Because the browser automatically delivers the HttpOnly `carelensRefresh` cookie, if an active session exists, the backend returns a fresh access token without requiring manual user re-entry.
- **Popup Authentication:** Login occurs through a secure browser popup (`window.open('/api/v1/auth/login?response_mode=popup')`). The popup executes Google OIDC and returns an HTML callback containing a postMessage bridge (`window.opener.postMessage({ type: 'carelens:auth-complete', accessToken, userId, role }, targetOrigin)`). The main application window listens for this event, validates origin safety, updates the `AuthSession` store, closes the popup, and automatically navigates the user to their designated workspace.

### 8.5 Type-Safe API Client with Automatic Transparent Refresh
Network communication is executed through `openapi-fetch` wrapped in `frontend/src/shared/api/client.ts`. The custom fetch interceptor performs:
1. **Authorization Header Injection:** Automatically binds `Authorization: Bearer <accessToken>`.
2. **401 Interception and Replay:** If the server returns a `401 Unauthorized` (indicating the short-lived access token expired), the client pauses outgoing requests, executes `session.refresh()`, and if successful, replays the original request with the fresh token.
3. **Idempotency Guard (`canReplayAfterRefresh`):** Replay is strictly permitted only for safe HTTP methods (`GET`, `HEAD`, `OPTIONS`) or requests carrying an explicit `Idempotency-Key` header, preventing duplicate form submissions.

### 8.6 Design System and Reusable Components
Located in `frontend/src/design/components/`:
- **`Card`:** Base container with subtle elevation, WCAG-compliant border outlines, and consistent padding tokens (`--cl-space-md`, `--cl-space-lg`).
- **`Button`:** Accessible interactive element supporting primary, secondary, danger, and outline variants with native keyboard navigation support (`Enter`, `Space`).
- **`RiskBadge` (`RiskBadge.tsx`):** Clinical risk indicator rendering semantic colors and text labels based on risk bands:
  - `low`: Green (`--cl-color-risk-low`)
  - `slightly_elevated`: Yellow / Amber (`--cl-color-risk-slightly-elevated`)
  - `moderate`: Orange (`--cl-color-risk-moderate`)
  - `high`: Dark Orange / Red-Orange (`--cl-color-risk-high`)
  - `very_high`: Crimson Red (`--cl-color-risk-very-high`)
- **Motion Tokens (`frontend/src/design/motion.ts`):** Standardized CSS transition easing and duration values (`--cl-transition-fast: 150ms ease`, `--cl-transition-normal: 250ms cubic-bezier(0.16, 1, 0.3, 1)`), automatically disabling transitions when the user's OS requests `prefers-reduced-motion`.

### 8.7 Workspace Implementations
- **Patient Workspace (`frontend/src/features/patient/`):** Contains the metabolic assessment questionnaire form with real-time numeric validation (BMI calculation from height/weight, waist circumference bounds), recent health assessment history cards, active doctor sharing consent manager, and an in-app notification center.
- **Doctor Workspace (`frontend/src/features/doctor/`):** Displays the shared patient worklist with search filtering, one-click report access authorization, decrypted report inspection modal, and clinical outcome recording forms.
- **Admin Workspace (`frontend/src/features/admin/`):** Provides a system health dashboard checking MongoDB and Redis statuses, user management with role escalation (patient/doctor/admin), full-text audit log inspection with cursor pagination, and ML model version canary promotion controls.

### Frontend Architecture Diagram

```mermaid
graph TD
    subgraph Browser ["User Browser Environment"]
        subgraph Boot ["Bootstrap & Global State"]
            INDEX["index.html"] --> MAIN["main.tsx"]
            MAIN --> ASP["AuthSessionProvider<br/>(useSyncExternalStore)"]
            ASP --> AS["AuthSession Store<br/>(In-Memory Access Token)"]
        end

        subgraph Routing ["Declarative Routing (React Router v7)"]
            ROUTER["router.tsx"]
            PROT["ProtectedRoute Guard"]
            
            ROUTER -->|Public Path /| PUB["PublicPage.tsx"]
            ROUTER -->|/patient| PROT
            ROUTER -->|/doctor| PROT
            ROUTER -->|/admin| PROT
            ROUTER -->|/forbidden| FORB["ForbiddenPage.tsx"]
            
            PROT -->|Role: patient| PAT_WS["PatientWorkspace.tsx"]
            PROT -->|Role: doctor| DOC_WS["DoctorWorkspace.tsx"]
            PROT -->|Role: admin| ADM_WS["AdminWorkspace.tsx"]
        end

        subgraph ClientAPI ["API Layer (openapi-fetch)"]
            CLI["createApiClient (client.ts)"]
            INT["Fetch Interceptor<br/>1. Attach Bearer Token<br/>2. Catch 401 Unauthorized<br/>3. Transparent Refresh<br/>4. Idempotent Replay"]
            CLI --> INT
        end

        subgraph UIComponents ["Design System Tokens & Components"]
            CARD["Card.tsx"]
            BTN["Button.tsx"]
            BADGE["RiskBadge.tsx"]
            TOKENS["tokens.css<br/>Design Variables & A11y Colors"]
        end
    end

    subgraph EdgeProxy ["Vercel Edge Distribution"]
        VCL["vercel.ts / Edge Rewrites<br/>/api/* -> Azure API Origin"]
    end

    INT -->|HTTP Requests| VCL
    PAT_WS --> CLI
    DOC_WS --> CLI
    ADM_WS --> CLI
    PAT_WS --- CARD
    DOC_WS --- BADGE
    ADM_WS --- BTN
```

![Figure 8.1: fig_8_1_frontend_architecture.png](docs/diagrams/fig_8_1_frontend_architecture.png)

**Figure 8.1: Frontend Architecture and State Flow Diagram.**  
*This diagram illustrates the React 19 single-page architecture, highlighting route protection boundaries, code-split workspace chunks, in-memory token state synchronization, and the type-safe openapi-fetch interceptor with transparent 401 refresh handling.*

---

## 9. Backend Architecture

The backend of CareLens is implemented in **Node.js 22 LTS** and **TypeScript 5.8** using **Express 5.1**. It acts as the core administrative and business logic orchestrator, managing identity, data persistence, queue dispatch, audit immutability, and caching.

### 9.1 Server Startup Lifecycle (`services/core-api/src/server.ts`)
The server executes an asynchronous boot sequence:
1. **Auth Runtime Initialization (`createAuthComponents`):** Resolves environment variables, constructs the OIDC provider (Google Identity or Mock), initializes `AccessTokenService`, `ScopedReportTokenService`, and `RefreshSessionService`.
2. **Database Connection:** Connects to MongoDB 7 via Mongoose using connection string `MONGODB_URI` and target database name `carelens`. Indexes are built out-of-band via database migration scripts (`autoIndex: false`).
3. **Dual Redis Connection:**
   - Connects to Queue Redis (`QUEUE_REDIS_URL`) with `maxRetriesPerRequest: null` as required by BullMQ.
   - Connects to Cache Redis (`CACHE_REDIS_URL`) with `maxRetriesPerRequest: 1` and a fast-retry strategy capping reconnect attempts.
4. **Queue & Notification Instantiation:** Instantiates `BullMqScoringQueue` and optionally binds `EmailNotificationAdapter` if `EMAIL_HOST` is supplied.
5. **Express App Construction (`createCoreApi`):** Loads the OpenAPI specification, registers middleware pipelines, and binds route groups.
6. **Graceful Shutdown Hooks:** Binds listeners for `SIGINT` and `SIGTERM`. When triggered, the server stops accepting new connections (`server.close()`), closes BullMQ queues, shuts down the SMTP adapter, disconnects Redis connections, and disconnects Mongoose.

### 9.2 Express Middleware Architecture
Every incoming HTTP request passes through a strictly ordered middleware pipeline:
1. **Header Stripping:** `app.disable('x-powered-by')` removes framework fingerprinting.
2. **Correlation ID Middleware (`services/core-api/src/http/correlation.ts`):** Extracts `X-Correlation-ID` from incoming request headers or generates a fresh cryptographically random UUID. It binds this ID to `request.correlationId` and sets `X-Correlation-ID` on the outgoing response header, ensuring end-to-end distributed traceability across API, Worker, and ML services.
3. **HTTP Metrics Middleware (`services/core-api/src/http/metrics.ts`):** Records incoming request counts and tracks execution duration using high-resolution monotonic clocks (`process.hrtime.bigint()`), populating Prometheus metrics:
   - `carelens_http_requests_total{method, route, status_code}`
   - `carelens_http_request_duration_seconds{method, route, status_code}`
4. **JSON Body Parsing:** `express.json({ limit: '256kb' })` parses request bodies while preventing memory-exhaustion denial of service attacks.
5. **OpenAPI Contract Validation:** `express-openapi-validator` validates request parameters, headers, and request bodies against `services/core-api/openapi/openapi.yaml`. If an incoming payload violates the schema, it intercepts execution and returns a structured `400 Bad Request` with exact field error paths.
6. **Rate Limiting Middleware (`services/core-api/src/http/rate-limit.ts`):** Implements a distributed sliding-window counter in Cache Redis:
   - Evaluates client IP address or authenticated user ID.
   - Executes atomic Redis pipelines to maintain sliding-window timestamps.
   - Emits standard rate-limit headers: `RateLimit-Limit`, `RateLimit-Remaining`, `RateLimit-Reset`.
   - Returns `429 Too Many Requests` when limits are exceeded, recording `carelens_rate_limit_exceeded_total`.
7. **Route Handlers:** Authenticated domain handlers executing business logic.
8. **Centralized Error Handler (`app.use(errorHandler)`):** Catches all synchronous and asynchronous errors. Converts domain errors (`NotFoundError`, `ConflictError`, `BadRequestError`, `AuthenticationError`, `ForbiddenError`) to RFC 7807 Problem Details JSON format. Uncaught exceptions are masked with generic `500 Internal Server Error` responses, while complete stack traces and correlation IDs are emitted to internal JSON stdout logs.

### 9.3 Detailed Backend Request Lifecycle
To understand how the backend coordinates its dependencies, consider the submission of a patient health questionnaire:

```mermaid
sequenceDiagram
    autonumber
    actor Patient as Patient Browser
    participant Ingress as NGINX Ingress / Cloudflare
    participant MW as Express Middleware Pipeline
    participant Route as Patient Route Handler
    participant Mongo as MongoDB 7.0 Cluster
    participant QueueRedis as Queue Redis (BullMQ)
    participant CacheRedis as Cache Redis (RateLimit)

    Patient->>Ingress: POST /api/v1/patient/questionnaires<br/>Header: Authorization: Bearer <JWT><br/>Header: Idempotency-Key: <UUID>
    Ingress->>MW: Forward HTTP Request
    Note over MW: 1. Assign X-Correlation-ID<br/>2. Start Latency Timer<br/>3. Verify Content-Type & Parse JSON (<=256kb)<br/>4. Validate against openapi.yaml
    MW->>CacheRedis: Check Sliding Window Rate Limit
    CacheRedis-->>MW: Limit OK (Remaining: 98)
    Note over MW: 5. Verify Access Token Signature & Claims<br/>6. Check Role == 'patient'
    MW->>Route: Dispatch to registerPatientRoutes handler
    Route->>Mongo: Find Patient Record by userId
    Mongo-->>Route: Patient Document (_id: 673...)
    Route->>Mongo: Insert Questionnaire Document<br/>{ patientId, responses, idempotencyKey }
    alt Duplicate Idempotency Key
        Mongo-->>Route: E11000 Duplicate Key Error
        Route->>Mongo: Fetch Existing Questionnaire
        Mongo-->>Route: Return Existing Record
    else New Submission
        Mongo-->>Route: Insert Acknowledged
        Route->>QueueRedis: BullMQ queue.add('score-questionnaire', job)
        QueueRedis-->>Route: Job ID Enqueued
    end
    Route-->>MW: 202 Accepted { questionnaireId, status: 'pending' }
    Note over MW: Record Prometheus Metric<br/>Set Latency Histogram
    MW-->>Ingress: Return HTTP Response with Correlation-ID
    Ingress-->>Patient: 202 Accepted
```

![Figure 9.1: fig_9_1_backend_request_lifecycle.png](docs/diagrams/fig_9_1_backend_request_lifecycle.png)

**Figure 9.1: Backend Request Lifecycle Sequence Diagram.**  
*This diagram illustrates the step-by-step traversal of an incoming HTTP POST request through ingress termination, correlation binding, metric sampling, rate limiting, OpenAPI schema validation, JWT claims verification, MongoDB persistence, and BullMQ queue publication.*


### Backend Component Architecture Diagram

```mermaid
graph TD
    subgraph CoreApiModule ["Core API Service Module Structure"]
        SERVER["server.ts (Process Boot and Dependency Injection)"]
        APP["http/app.ts (Express Application Factory)"]
        
        subgraph MiddlewareStack ["Middleware Pipeline"]
            CORR["correlationIdMiddleware (UUID binding)"]
            METRICS_MW["httpMetricsMiddleware (Prometheus counters)"]
            PARSER["express.json (256kb payload boundary)"]
            VALIDATOR["express-openapi-validator (openapi.yaml contract)"]
            RATELIMIT["createRedisRateLimiter (Sliding Window in Redis)"]
        end

        subgraph RouteControllers ["Domain Route Controllers"]
            R_AUTH["routes/auth.ts (Login, Callback, Refresh, Logout)"]
            R_PAT["routes/patient.ts (Questionnaires, Predictions, Reports, Consents)"]
            R_DOC["routes/doctor.ts (Worklist, Scoped Token Access, Outcomes)"]
            R_ADM["routes/admin.ts (Users, Audit Ledger, Model Promotion, Health)"]
            R_HLT["Health Probes (/healthz, /readyz, /metrics)"]
        end

        subgraph CoreSubsystems ["Core Services and Adapters"]
            AUTH_SVC["auth/auth-service.ts (OIDC Handshake and Token Minting)"]
            SESS_SVC["auth/refresh-sessions.ts (Rotation and Family Tracking)"]
            SCOPED_SVC["auth/scoped-report-tokens.ts (5-min Scoped JWTs)"]
            CACHE_SVC["cache/report-cache.ts (Distributed Lock Stampede Protection)"]
            QUEUE_PUB["queue/scoring-queue.ts (BullMQ Job Producer)"]
            NOTIF_DISP["notifications/email-adapter.ts (SMTP Transporter)"]
        end
    end

    SERVER --> APP
    APP --> CORR --> METRICS_MW --> PARSER --> VALIDATOR --> RATELIMIT
    RATELIMIT --> RouteControllers
    
    R_AUTH --> AUTH_SVC
    R_AUTH --> SESS_SVC
    R_PAT --> QUEUE_PUB
    R_DOC --> SCOPED_SVC
    R_DOC --> CACHE_SVC
    R_PAT --> CACHE_SVC
    R_PAT --> NOTIF_DISP
```

![Figure 9.2: fig_9_2_core_api_components.png](docs/diagrams/fig_9_2_core_api_components.png)

**Figure 9.2: Core API Internal Component and Subsystem Dependency Diagram.**  
*This diagram illustrates the internal modular structure of the Core API, showing how the Express middleware stack delegates to domain route handlers, which orchestrate authentication, caching, BullMQ enqueuing, and notifications.*


---

## 10. Authentication and Authorization Architecture

CareLens implements a defense-in-depth security model separating interactive browser sessions, microservice API calls, and temporary doctor clinical consultations into cryptographically isolated token tiers.

### 10.1 Dual-Token Authentication Model
1. **Access Tokens (In-Memory JWT):**
   - Cryptographic Algorithm: `HS256` (HMAC with SHA-256) via `jose` library.
   - Secret Key: Minimum 32-byte secret loaded from `JWT_SIGNING_SECRET`.
   - Expiration: Short-lived (15 minutes / 900 seconds).
   - Storage: Stored exclusively in browser memory (JavaScript closure in `AuthSession`). Never stored in `localStorage`, `sessionStorage`, or readable cookies, making it completely impervious to Cross-Site Scripting (XSS) token extraction.
   - Claims Payload:
     ```json
     {
       "sub": "673abc1234567890abcdef12",
       "role": "patient",
       "iss": "https://carelens.example.com",
       "aud": "carelens-api",
       "jti": "d3b07384-d113-497b-9c86-8f3b207e7b6d",
       "iat": 1732150000,
       "exp": 1732150900
     }
     ```
2. **Refresh Sessions with Rotation and Reuse Detection (`services/core-api/src/auth/refresh-sessions.ts`):**
   - Token Architecture: High-entropy cryptographically random bytes (64 bytes).
   - Delivery: Serialized as an `HttpOnly`, `Secure`, `SameSite=Strict` cookie named `carelensRefresh`. Path is restricted to `/api/v1/auth`.
   - MongoDB Backing: Each issued refresh token is hashed with SHA-256 and stored in the `refreshTokens` collection:
     - `userId`: Reference to `User`
     - `tokenHash`: SHA-256 hash of token string
     - `familyId`: UUID tracking the session family lineage
     - `expiresAt`: Date (default: 7 days)
     - `revokedAt`: Null if active; timestamp if replaced or revoked
     - `replacedByTokenHash`: Tracks the child token upon rotation
   - **Rotation Mechanism:** Every successful call to `/api/v1/auth/refresh` immediately invalidates the presenting refresh token (`revokedAt: new Date()`) and issues a fresh refresh token with a new token hash within the same `familyId`.
   - **Reuse Detection (ADR-0004):** If an attacker intercepts a previously used refresh token and attempts to refresh it, the server detects that `revokedAt` is not null. This triggers a security breach alert: **all tokens sharing that `familyId` are immediately revoked**, instantly cutting off both the legitimate user and the adversary. The user is forced to re-authenticate cleanly.

### 10.2 Single-Purpose Scoped Doctor Report Tokens (ADR-0005)
A critical security innovation in CareLens is the prevention of physician credential over-privilege. When a doctor is granted access to review a patient's report, the doctor's standard login access token is **not** used to fetch the report.
Instead, the doctor's client executes a token exchange via POST `/api/v1/doctor/reports/{predictionId}/access`. The server verifies that:
1. The caller is an authenticated doctor.
2. An active, unrevoked consent record exists in MongoDB matching `{ doctorId, predictionId, revoked: false, expiresAt: { $gt: now } }`.

Upon verification, the server issues a **Scoped Report Token**:
- Expiration: **300 seconds (5 minutes)**.
- Purpose Claim: `purpose: "report:read"`.
- Scope Binding: Cryptographically bound to the specific `patientId` and `predictionId`.
- Restricted Middleware: The report retrieval route `/api/v1/doctor/reports/:predictionId` is protected by `authenticateScopedReportToken` (`services/core-api/src/auth/scoped-report-middleware.ts`), which refuses standard access tokens.

### 10.3 Immediate Consent Revocation (ADR-0006)
Even though the scoped token has a short 5-minute lifespan, healthcare privacy regulations require instantaneous revocation capability.
When a patient clicks **Revoke Access** on their portal:
1. The API marks the MongoDB consent document as `revoked: true, revokedAt: new Date()`.
2. When the doctor's browser attempts to read the report (or on any subsequent refresh within that 5-minute window), the endpoint handler executes a mandatory database check against the `consents` collection.
3. Because `revoked` is now `true`, the query fails to return an active consent, and the server throws an immediate `409 Conflict: Report consent is no longer active`. Revocation is instantaneous and does not wait for cryptographic token expiry.

### 10.4 Authentication and Token Exchange Flowchart

```mermaid
sequenceDiagram
    autonumber
    actor User as Patient / Doctor Browser
    participant API as Core API (/api/v1/auth)
    participant Google as Google Identity (OIDC)
    participant DB as MongoDB (users & refreshTokens)
    participant Redis as Cache Redis (Sessions)

    User->>API: GET /api/v1/auth/login?response_mode=popup
    Note over API: Generate PKCE code_verifier & state<br/>Set encrypted transaction cookie
    API-->>User: 302 Redirect to Google OAuth consent
    User->>Google: Authenticate & Authorize CareLens
    Google-->>User: 302 Redirect to /api/v1/auth/callback?code=...&state=...
    User->>API: GET /api/v1/auth/callback (with transaction cookie)
    API->>Google: Exchange authorization code for ID Token
    Google-->>API: Validated Identity Claims (email, sub, name)
    API->>DB: Upsert User Document (authProvider: google:<sub>)
    DB-->>API: User Record (_id: 673...)
    API->>DB: Create RefreshToken Document (familyId, tokenHash)
    Note over API: Sign short-lived Access Token (15m JWT)<br/>Set carelensRefresh HttpOnly cookie
    API-->>User: HTML Popup with postMessage({ accessToken, role })
    Note over User: Window.opener receives payload<br/>Stores accessToken in memory<br/>Closes popup & routes to Workspace

    %% Token Refresh Loop
    loop Every 14 Minutes (or on 401 Unauthorized)
        User->>API: POST /api/v1/auth/refresh (Sends HttpOnly Cookie)
        API->>DB: Find RefreshToken by SHA-256(token)
        alt Token Valid & Active
            API->>DB: Mark old token revoked<br/>Insert new rotated RefreshToken
            API-->>User: 200 OK { accessToken: <FreshJWT> }<br/>Set-Cookie: carelensRefresh=<NewToken>
        else Token Reused (Attack Detected!)
            API->>DB: Revoke ALL tokens with matching familyId!
            API-->>User: 401 Unauthorized (Session Terminated)
        end
    end
```

![Figure 10.1: fig_10_1_auth_token_rotation.png](docs/diagrams/fig_10_1_auth_token_rotation.png)

**Figure 10.1: Authentication, Popup OIDC Handshake, and Token Rotation Flowchart.**  
*This diagram illustrates the complete authentication lifecycle from Google OIDC sign-on to in-memory JWT issuance, HttpOnly refresh cookie rotation, and cryptographic session family reuse detection.*

---

## 11. Database Architecture

CareLens utilizes **MongoDB 7.0** as its primary system of record. MongoDB was selected for its high write throughput, native JSON document alignment with healthcare screening schemas, and rich expressive indexing capabilities.

### 11.1 Deployment Topology and Replica Set Configuration
- **Topology (ADR-0015):** Deployed in Kubernetes as a `StatefulSet` with persistent volume claims (`volumeClaimTemplates`) backed by Azure managed disk storage (`storageClassName: default` or `managed-csi`).
- **Replica Set:** Configured as a single-node replica set named `rs0` (`mongo-init-replica.js`). A replica set configuration is strictly required by MongoDB to enable multi-document ACID transactions, change streams, and reliable write concerns (`w: "majority"`).

### 11.2 Database-Enforced Audit Immutability (ADR-0002)
Standard healthcare systems attempt to protect audit logs through application code logic. CareLens goes further by enforcing audit immutability **directly at the MongoDB database privilege layer**:
- Database migration script `services/core-api/migrations/20261112000000-create-carelens-data.js` provisions a dedicated application user (`carelensApplication`) governed by a custom MongoDB database role.
- For all clinical and operational collections (`users`, `patients`, `questionnaires`, `predictions`, `consents`, `notifications`), the application role is granted `['find', 'insert', 'update', 'remove']`.
- For the `auditLogs` collection, the role privileges are strictly restricted to:
  ```javascript
  privileges = [{
    resource: { db: 'carelens', collection: 'auditLogs' },
    actions: ['find', 'insert'] // NO UPDATE, NO REMOVE!
  }]
  ```
Even if an application vulnerability or compromised administrator credential executes an `updateOne`, `deleteMany`, or `dropCollection` on `auditLogs`, the MongoDB database engine rejects the command with an authorization error.

### 11.3 Collections, Schemas, and Indexing Strategy
Every collection is configured with strict `$jsonSchema` BSON validation rules at database creation and mirrors Mongoose models defined in `services/core-api/src/data/models.ts`:

1. **`users`:** Stores core user identities and role assignments.
   - Fields: `name`, `email`, `authProvider` (`'google:<sub>'` or `'mock:<sub>'`), `role` (`'patient' | 'doctor' | 'admin'`), timestamps.
   - Indexes: `{ email: 1 }` (unique), `{ authProvider: 1 }` (unique).
2. **`patients`:** Links a User identity to clinical patient records.
   - Fields: `userId` (ObjectId referencing `users`), timestamps.
   - Indexes: `{ userId: 1 }` (unique), `{ createdAt: -1, _id: -1 }` (cursor pagination).
3. **`consents`:** Manages patient-to-doctor report access delegations.
   - Fields: `patientId`, `doctorId`, `predictionId`, `scope` (`'report:read'`), `expiresAt`, `revoked` (boolean), `revokedAt` (date or null), timestamps.
   - Indexes:
     - `{ patientId: 1, doctorId: 1, revoked: 1, expiresAt: 1 }` (fast active consent lookup)
     - `{ doctorId: 1, revoked: 1, expiresAt: 1, _id: 1 }` (doctor worklist query)
     - `{ patientId: 1, _id: -1 }` (patient consent management cursor)
4. **`questionnaires`:** Immutable storage of patient-submitted screening inputs.
   - Fields: `patientId`, `responses` (JSON object containing FINDRISC features), `idempotencyKey` (string), `submittedAt`, timestamps.
   - Indexes:
     - `{ patientId: 1, submittedAt: -1, _id: -1 }` (patient questionnaire history)
     - `{ patientId: 1, idempotencyKey: 1 }` (unique, partial filter for non-null strings; prevents duplicate enqueuing)
5. **`predictions`:** Stores baseline and ML-refined risk evaluations.
   - Fields: `patientId`, `questionnaireId`, `basicScore` (0.0 to 1.0), `mlScore` (0.0 to 1.0 or null), `scoreSource` (`'basic_only' | 'ml_refined'`), `riskBand` (`'low' | 'slightly_elevated' | 'moderate' | 'high' | 'very_high'`), `modelVersion`, `factors` (array of string driver summaries), `predictionTimestamp`, timestamps.
   - Indexes:
     - `{ questionnaireId: 1 }` (unique; ensures one prediction per questionnaire)
     - `{ patientId: 1, predictionTimestamp: -1, _id: -1 }` (patient report history)
6. **`outcomes`:** Ground-truth clinical outcomes recorded by physicians post-consultation.
   - Fields: `predictionId`, `patientId`, `confirmedByDoctorId`, `actualOutcome`, `confirmedAt`, timestamps.
   - Indexes: `{ predictionId: 1 }` (unique), `{ confirmedAt: -1, _id: -1 }` (training dataset export cursor).
7. **`auditLogs`:** Append-only ledger of every access and state change.
   - Fields: `actorId`, `patientId`, `action` (`'score_generated' | 'issue_scoped_report_token' | 'revoke_consent' | ...`), `modelVersion`, `details` (JSON object), `timestamp`.
   - Indexes:
     - `{ patientId: 1, timestamp: -1, _id: -1 }`
     - `{ actorId: 1, timestamp: -1, _id: -1 }`
     - `{ action: 1, timestamp: -1, _id: -1 }`
     - `{ 'details.questionnaireId': 1, action: 1 }` (unique partial index for idempotent audit logging)
8. **`modelVersions`:** Registry of all trained ML models and canary statuses.
   - Fields: `version`, `status` (`'candidate' | 'canary' | 'stable' | 'retired'`), `canaryTrafficPercent` (0 to 100), `testResults` (metrics JSON: AUC, Brier, recall), `artifactUri`, `promotedAt`, timestamps.
   - Indexes: `{ version: 1 }` (unique), `{ status: 1, createdAt: -1, _id: -1 }`.
9. **`notifications`:** In-app notification feed for patients and doctors.
   - Fields: `recipientId`, `patientId`, `kind` (`'report_ready' | 'report_shared'`), `payload`, `readAt`, `deliveredAt`, timestamps.
   - Indexes: `{ recipientId: 1, createdAt: -1, _id: -1 }`, `{ recipientId: 1, kind: 1, 'payload.questionnaireId': 1 }` (unique partial index).
10. **`refreshTokens`:** Persistent token rotation ledger.
    - Fields: `userId`, `tokenHash` (unique), `familyId`, `expiresAt`, `revokedAt`, `replacedByTokenHash`, timestamps.
    - Indexes: `{ tokenHash: 1 }` (unique), `{ familyId: 1, revokedAt: 1 }`.

### Database Entity-Relationship Diagram

```mermaid
erDiagram
    User ||--o| Patient : "has profile"
    User ||--o{ RefreshToken : "owns sessions"
    User ||--o{ Notification : "receives"
    User ||--o{ Consent : "doctor in"
    User ||--o{ Outcome : "confirmed by"
    
    Patient ||--o{ Questionnaire : "submits"
    Patient ||--o{ Consent : "grants"
    Patient ||--o{ AuditLog : "subject of"
    
    Questionnaire ||--|| Prediction : "evaluated into"
    Prediction ||--o{ Consent : "covered by"
    Prediction ||--o| Outcome : "validated with"
    
    ModelVersion ||--o{ Prediction : "generated with"

    User {
        ObjectId _id PK
        string email UK
        string authProvider UK
        string role
        string name
    }

    Patient {
        ObjectId _id PK
        ObjectId userId FK
    }

    Questionnaire {
        ObjectId _id PK
        ObjectId patientId FK
        object responses
        string idempotencyKey
        date submittedAt
    }

    Prediction {
        ObjectId _id PK
        ObjectId patientId FK
        ObjectId questionnaireId FK,UK
        number basicScore
        number mlScore
        string scoreSource
        string riskBand
        string modelVersion
        array factors
    }

    Consent {
        ObjectId _id PK
        ObjectId patientId FK
        ObjectId doctorId FK
        ObjectId predictionId FK
        string scope
        date expiresAt
        boolean revoked
    }

    Outcome {
        ObjectId _id PK
        ObjectId predictionId FK,UK
        ObjectId patientId FK
        ObjectId confirmedByDoctorId FK
        string actualOutcome
    }

    AuditLog {
        ObjectId _id PK
        ObjectId actorId
        ObjectId patientId FK
        string action
        date timestamp
    }
```

![Figure 11.1: fig_11_1_mongodb_schema_erd.png](docs/diagrams/fig_11_1_mongodb_schema_erd.png)

**Figure 11.1: MongoDB Schema Entity-Relationship Diagram.**  
*This diagram illustrates the core document entities, foreign key references, and relational cardinality across patients, users, questionnaires, predictions, doctor consents, and audit logs.*

---

## 12. Redis Architecture — Explain in Significant Detail

Redis plays a pivotal role in the CareLens infrastructure. A central architectural finding in this repository is **the complete physical and logical separation of Redis into two independent instances** (ADR-0009 and ADR-0016).

```
                      +---------------------------------------+
                      |          CARELENS APPLICATION         |
                      +---------------------------------------+
                             /                                                     /                                    Queue Traffic     /                             \   Cache / Rate-Limit Traffic
                          v                               v
             +-------------------------+     +-------------------------+
             |    QUEUE REDIS (7.0)    |     |    CACHE REDIS (7.0)    |
             |-------------------------|     |-------------------------|
             | - Kubernetes Service:   |     | - Kubernetes Service:   |
             |   queue-redis:6379      |     |   cache-redis:6379      |
             | - Deployment Type:      |     | - Deployment Type:      |
             |   StatefulSet with PVC  |     |   Standard Deployment   |
             | - Eviction Policy:      |     | - Eviction Policy:      |
             |   noeviction            |     |   allkeys-lru           |
             | - Persistence:          |     | - Persistence:          |
             |   Append-Only File (AOF)|     |   None (Pure Volatile)  |
             | - Role: BullMQ Queues   |     | - Role: Report Caching, |
             |   scoring, dead-letter, |     |   Distributed Locks,    |
             |   nightly-rescore cron  |     |   Sliding Rate Limits   |
             +-------------------------+     +-------------------------+
```


### Redis Architecture and Data Flow Diagram

```mermaid
graph TD
    subgraph ProducersConsumers ["Producers and Consumers"]
        API["CareLens Core API Pods"]
        WRK["CareLens Worker Pods"]
    end

    subgraph Instance1 ["Queue Redis Instance (queue-redis:6379)"]
        Q_CONF["Configuration: noeviction / Append-Only File (AOF) on PVC Disk"]
        Q_MAIN["List / Stream: bull:scoring:wait<br/>(Durable Scoring Queue)"]
        Q_ACTIVE["Set: bull:scoring:active<br/>(Jobs In-Flight)"]
        Q_DLQ["List: bull:scoring-dead-letter<br/>(Poison Pill Unrecoverable Jobs)"]
        Q_CRON["Hash: bull:scoring:repeat:*<br/>(Nightly Rescore Scheduler)"]
        
        Q_CONF --- Q_MAIN
        Q_MAIN --> Q_ACTIVE
        Q_ACTIVE -.->|Failed 5x / Unrecoverable| Q_DLQ
    end

    subgraph Instance2 ["Cache and Security Redis Instance (cache-redis:6379)"]
        C_CONF["Configuration: allkeys-lru / Volatile In-Memory (No PVC)"]
        C_REP["String: cache:report:{patientId}:{predictionId}<br/>(Serialized JSON Report, TTL: 300s + Jitter)"]
        C_LOCK["String: cache:report:{patientId}:{predictionId}:lock<br/>(SET NX PX 4000 Distributed Lock)"]
        C_EPOCH["String: cache:epoch:cache:report:...<br/>(Epoch Counter for Cache Busting)"]
        C_RATE["Sorted Set: ratelimit:{clientIp / userId}<br/>(ZSET Millisecond Sliding Window)"]
        
        C_CONF --- C_REP
        C_CONF --- C_LOCK
        C_CONF --- C_RATE
    end

    %% Queue connections
    API -->|1. Enqueue Job: score-questionnaire| Q_MAIN
    WRK -->|2. Dequeue and Process Job| Q_MAIN
    WRK -->|3. Route Fatal Error| Q_DLQ

    %% Cache connections
    API -->|Check Cached Report| C_REP
    API -->|Acquire Lock on Cache Miss| C_LOCK
    API -->|Sliding Window ZADD / ZCARD| C_RATE
    WRK -->|Invalidate Stale Report on New Prediction| C_EPOCH
    WRK -->|DEL Cache Key| C_REP
```

![Figure 12.1: fig_12_1_dual_redis_architecture.png](docs/diagrams/fig_12_1_dual_redis_architecture.png)

**Figure 12.1: Dual Isolated Redis Instances Architecture and Data Structure Diagram.**  
*This diagram illustrates the strict physical separation of the persistent Queue Redis (BullMQ, noeviction, AOF) from the volatile Cache Redis (report caching, distributed locks, sliding-window rate limiting, allkeys-lru).*


### 12.1 The Two Redis Deployments

#### Instance 1: Queue Redis (`queue-redis:6379`)
- **Purpose:** Backs BullMQ asynchronous background job processing.
- **Eviction Policy:** Strictly configured with `maxmemory-policy: noeviction`. Under high memory pressure, Redis will throw an error rather than evicting uncompleted scoring jobs from the queue.
- **Persistence:** Configured with `appendonly yes` (AOF) mapped to persistent storage via a Kubernetes `PersistentVolumeClaim`. If the pod restarts or reschedules, queue state and job payloads are fully restored from disk.
- **Key Namespaces:**
  - `bull:scoring:*`: Active, waiting, delayed, and completed jobs.
  - `bull:scoring-dead-letter:*`: Unrecoverable failed jobs.
  - `bull:scoring:repeat:*`: Nightly cron scheduler metadata (`nightly-rescore`).

#### Instance 2: Cache & Security Redis (`cache-redis:6379`)
- **Purpose:** Ephemeral caching, rate limiting, distributed locking, and cache stampede coalescing.
- **Eviction Policy:** Configured with `maxmemory-policy: allkeys-lru` (Least Recently Used). If memory fills up, volatile cache keys are safely evicted to make room for active traffic without compromising system stability.
- **Persistence:** None (`save ""` and `appendonly no`). Caching is designed to fail open; if this instance restarts or loses power, the application gracefully recalculates values or falls back to direct MongoDB queries.
- **Key Namespaces:**
  - `cache:report:{patientId}:{predictionId}`: Cached serialized clinical reports (TTL: 300s + 60s random jitter).
  - `cache:report:{patientId}:{predictionId}:lock`: Distributed lock key (TTL: 4000ms lease).
  - `cache:epoch:cache:report:{patientId}:{predictionId}`: Invalidation epoch tracker.
  - `ratelimit:{clientIp}` or `ratelimit:{userId}`: Sliding-window timestamp sorted sets.

### 12.2 Detailed Redis Use Cases

#### 1. BullMQ Background Scoring Pipeline
- **Producer:** Core API (`services/core-api/src/queue/scoring-queue.ts`). Upon receiving a valid questionnaire, the API calls `scoringQueue.enqueue({ questionnaireId, patientId, correlationId })`.
- **Job Options:** `attempts: 5`, exponential backoff delay of 1000ms, retaining up to 1000 completed jobs for operational verification.
- **Consumer:** Dedicated Worker process (`services/worker/src/worker.ts`). Workers dequeue jobs, execute FINDRISC scoring, query the ML service, write predictions to MongoDB, and dispatch notifications.
- **Dead-Letter Queue:** If a job encounters an `UnrecoverableError` (such as a malformed questionnaire schema that cannot be scored), the worker bypasses retries and moves the payload directly to `scoring-dead-letter` for administrative review, preventing poison-pill job loops.

#### 2. Report Read Caching with Stampede Protection (`ReportReadCache`)
- **Problem Solved:** When a doctor opens a report, calculating or retrieving report details should be instantaneous. However, if dozens of clinical users or browser tabs request the same report simultaneously, querying MongoDB and recalculating report text causes a "cache stampede."
- **Distributed Locking Implementation (`services/core-api/src/cache/report-cache.ts`):**
  1. The API checks `cache:report:{patientId}:{predictionId}`. On hit, returns cached JSON.
  2. On miss, the API attempts to acquire a distributed lock via:
     `SET cache:report:{patientId}:{predictionId}:lock <uniqueToken> PX 4000 NX`
  3. The request that acquires the lock queries MongoDB, formats the report, and writes it back to Redis with a randomized TTL (`300s + random(0, 60s)`). The random jitter prevents thousands of cached keys from expiring at the exact same second.
  4. Concurrent requests that fail to acquire the lock do not crash; they enter a waiting loop (`lockWaitMilliseconds: 200ms`), polling the cache key until the leader populates it, coalescing multiple requests into a single database read.
  5. The lock is safely released using an atomic Lua script:
     ```lua
     if redis.call('get', KEYS[1]) == ARGV[1] then
       return redis.call('del', KEYS[1])
     else
       return 0
     end
     ```
  6. **Cache Invalidation:** When the worker generates a new prediction for a patient, it calls `reportCache.invalidate(patientId, predictionId)`, which deletes the cache key and increments an epoch counter.

#### 3. Distributed Sliding-Window Rate Limiting (`services/core-api/src/http/rate-limit.ts`)
- Instead of naive fixed-window counters that allow burst attacks at boundary edges, CareLens implements an atomic Redis sorted set (`ZSET`) sliding window:
  - Adds current millisecond timestamp: `ZADD ratelimit:<key> <now> <uuid>`
  - Removes timestamps older than window: `ZREMRANGEBYSCORE ratelimit:<key> 0 <now - windowMs>`
  - Counts remaining items: `ZCARD ratelimit:<key>`
  - Sets key TTL: `PEXPIRE ratelimit:<key> <windowMs>`
- Executed atomically in a Redis pipeline. If count exceeds the limit (e.g., 20 requests per second or 100 requests per minute), the API immediately returns `429 Too Many Requests`.

### 12.3 Failure Handling and Reconnection Strategies
The application enforces strict failure-isolation policies between the two Redis roles:
- **Queue Redis Failure:** If Queue Redis is unreachable, `/readyz` fails (`dependencies.scoringQueue.isReady() == false`). The Core API refuses new questionnaire submissions, reporting `503 Service Unavailable`, because it cannot guarantee durable job enqueuing.
- **Cache Redis Failure:** If Cache Redis becomes unreachable:
  - The Core API **remains online and ready**.
  - Cache operations execute in `try...catch` blocks that catch connection errors and log `fail_open` metrics (`carelens_cache_operations_total{result="fail_open"}`).
  - The application reads directly from MongoDB, ensuring continuous clinical consultation access even during a total cache outage.
  - Connection retries use bounded backoff: `Math.min(attempt * 100, 1000)ms`, capping at 3 retries per request to avoid blocking HTTP worker threads.

---

## 13. AI/ML Architecture

CareLens features a dual-layer risk evaluation architecture:
1. **Layer 1: Clinically Validated Baseline (FINDRISC):** Deterministic, reproducible scoring based on published medical literature (Lindström & Tuomilehto, 2003).
2. **Layer 2: Machine Learning Refinement:** An exploratory statistical machine learning model trained on empirical epidemiological data to detect non-linear risk correlations.

### 13.1 Published Clinical Baseline: FINDRISC Scoring
Implemented in `services/worker/src/scoring/findrisc.ts` (ADR-0011):
- The algorithm calculates points (0 to 26) across 8 validated clinical questions:
  1. **Age:** `<45` (0 pts), `45-54` (2 pts), `55-64` (3 pts), `>=65` (4 pts).
  2. **BMI:** `<25` (0 pts), `25-30` (1 pt), `>30` (3 pts).
  3. **Waist Circumference:** Evaluated by biological sex.
     - Men: `<94cm` (0 pts), `94-102cm` (3 pts), `>102cm` (4 pts).
     - Women: `<80cm` (0 pts), `80-88cm` (3 pts), `>88cm` (4 pts).
  4. **Physical Activity:** `>=30 min/day` (0 pts), `<30 min/day` (2 pts).
  5. **Diet (Fruits/Vegetables):** Daily (0 pts), Not daily (1 pt).
  6. **Antihypertensive Medication:** No (0 pts), Yes (2 pts).
  7. **History of High Blood Glucose:** No (0 pts), Yes (5 pts).
  8. **Family History of Diabetes:** None (0 pts), 2nd degree (3 pts), 1st degree (5 pts).
- Normalized Score: `points / 26` (0.0 to 1.0).
- Risk Bands:
  - `<= 6`: `'low'` (1 in 100 risk)
  - `7 - 11`: `'slightly_elevated'` (1 in 25 risk)
  - `12 - 14`: `'moderate'` (1 in 6 risk)
  - `15 - 20`: `'high'` (1 in 3 risk)
  - `> 20`: `'very_high'` (1 in 2 risk)

### 13.2 Machine Learning Service Architecture (`services/ml-service`)
- **Framework & Serving:** Built in Python 3.12 using FastAPI and Scikit-Learn.
- **Model Architecture (`carelens_ml/models.py`):**
  - Features: `ageYears` (numeric), `obesity` (binary: BMI >= 30), `sex` (categorical: male/female).
  - Pipeline: `ColumnTransformer` with `StandardScaler` on numeric features, `OneHotEncoder(drop='if_binary')` on categorical features, and a calibrated `LogisticRegression` classifier (`solver='liblinear'`, `max_iter=2000`).
  - Serialization: Serialized using `joblib` into standalone files (`models/stable.joblib`, `models/candidate.joblib`).
- **Training Dataset (ADR-0012):** Trained on the UCI Machine Learning Early Stage Diabetes Risk Prediction Dataset (`download_dataset.py`, `train.py`). Fixed holdout validation splits (20%) using deterministic seed `2026`.
- **Model Promotion Criteria (`carelens_ml/training.py`):** A candidate model can only replace the stable model if:
  1. Area Under ROC Curve (`AUC`) is strictly higher than the current stable model.
  2. `Brier score` (calibration loss) is no worse than the stable model.
  3. `Recall` on the positive risk class is no worse than the stable model.

### 13.3 Worker ML Client and Circuit Breaker Resilience
The worker connects to the ML service via an automated three-state Circuit Breaker (`services/worker/src/ml/circuit-breaker.ts`):
- **States:**
  - `closed`: Normal operation. Requests pass to `http://ml-service:8000/predict` with a 3000ms timeout.
  - `open`: Triggered when 3 consecutive inference failures occur (`failureThreshold: 3`). All outbound ML calls are immediately short-circuited for 30 seconds (`resetTimeoutMs: 30000`).
  - `half_open`: After 30 seconds, a single probe request is permitted through. If successful, the breaker resets to `closed`. If it fails, it returns to `open` for another 30 seconds.
- **Graceful Fallback:** When the circuit breaker is open or the ML service returns an error, the worker does **not** fail the job. It logs the failure, increments `carelens_scoring_fallbacks_total`, sets `scoreSource: 'basic_only'`, and stores the validated FINDRISC score as the primary report score. The patient and doctor always receive a clinically valid score, even during a total ML service outage.

### 13.4 In-Process Canary Controller (ADR-0008)
The ML Service includes a deterministic in-process canary evaluation controller (`services/ml-service/src/main/python/carelens_ml/canary.py`):
- **Traffic Ramp Stages:** `5% -> 25% -> 50% -> 75% -> 100%`.
- **Evaluation Windows:** Minimum 5 samples per stage, minimum 60 seconds interval between promotions.
- **Automated Rollback Criteria:** If any evaluation window breaches:
  - Inference error rate > **1%**
  - Fallback rate > **5%**
  - P95 inference latency > **500 ms**
  - Mean score drift against baseline > **0.25**
- The controller instantly drops canary traffic to `0%`, sets `enabled = false`, records action `rolled_back` in history, and alerts operators.
- **Production Safety Gate:** If `CARELENS_ENV == 'prod'`, the auto-canary controller is strictly forbidden at service boot (`raise RuntimeError("ML_AUTO_CANARY_ENABLED is forbidden in prod")`), ensuring automated ramps only execute in staging environments with human approval required for production promotion.

### Machine Learning Architecture & Fallback Diagram

```mermaid
flowchart TD
    subgraph Worker ["CareLens Worker (Node.js 22)"]
        QJ["Dequeue Scoring Job"] --> FIN["calculateFindrisc(responses)<br/>Finnish Diabetes Risk Score<br/>Points 0..26 -> Normalized 0..1"]
        FIN --> CB{"Circuit Breaker<br/>(State: Closed?)"}
        
        CB -- Yes --> REQ["HTTP POST /predict<br/>Timeout: 3000ms"]
        CB -- No / Open --> FB["Fallback Triggered<br/>scoreSource = 'basic_only'<br/>carelens_scoring_fallbacks_total++"]
        
        REQ --> RES{"Inference<br/>Success?"}
        RES -- Success --> ML_REF["scoreSource = 'ml_refined'<br/>Combine Factors"]
        RES -- Fail / Timeout --> CB_FAIL["Record Failure<br/>(3 fails -> Open Circuit)"] --> FB
    end

    subgraph MLService ["CareLens ML Service (Python 3.12 / FastAPI)"]
        REQ --> NORM["normalize_responses()<br/>Extract ageYears, obesity, sex"]
        NORM --> CAN_CHECK{"Canary Controller<br/>Traffic Split"}
        CAN_CHECK -- Stable Path --> STABLE_M["Evaluate stable.joblib<br/>LogisticRegression Pipeline"]
        CAN_CHECK -- Canary Path --> CAN_M["Evaluate candidate.joblib<br/>Candidate Pipeline"]
        
        CAN_M --> OBS["canary_controller.observe()<br/>Track P95, Errors, Drift"]
        OBS --> RECON{"Breached Limits?<br/>Err>1%, P95>500ms, Drift>0.25"}
        RECON -- Yes --> RB["ROLLBACK!<br/>Set Traffic = 0%<br/>Action: rolled_back"]
        RECON -- No --> ADV["Advance Stage<br/>(5%->25%->50%->75%->100%)"]
    end

    ML_REF --> PERSIST["Upsert into MongoDB 'predictions'<br/>Invalidate Cache Redis<br/>Create Patient Notification"]
    FB --> PERSIST
```

![Figure 13.1: fig_13_1_ml_circuit_breaker_canary.png](docs/diagrams/fig_13_1_ml_circuit_breaker_canary.png)

**Figure 13.1: Machine Learning Inference, Circuit Breaker, and Canary Controller Flowchart.**  
*This diagram illustrates the dual-scoring pipeline: the deterministic calculation of FINDRISC baseline scores, the circuit-breaker-protected REST invocation of the Python ML Service, model canary evaluation with automated rollback thresholds, and graceful fallback to basic scoring.*

---

## 14. API Architecture and Swagger / OpenAPI Documentation

CareLens follows an API-first design methodology. The entire interface contract is formally declared in **OpenAPI 3.1.0** format in `services/core-api/openapi/openapi.yaml`.

### 14.1 Swagger UI Interface & Access Points
The Swagger UI interactive documentation is served directly from the Core API:
- Local & Dev URL: `http://localhost:3000/docs` and `http://localhost:3000/api/docs`
- Production Ingress URL: `https://<api-domain>/docs` and `https://<api-domain>/api/docs`
- Configuration Toggle: Enabled automatically in `local`, `dev`, and `staging` environments, or when `SWAGGER_ENABLED="true"`.

### 14.2 Using Swagger UI: Authorize and Try-It-Out
Developers and clinical integration engineers can test every endpoint directly through the browser:
1. **Bearer Authentication (`bearerAuth`):**
   - Click the green **Authorize** button at the top right of the Swagger UI interface.
   - In the `bearerAuth (http, Bearer)` field, paste a valid JWT access token obtained from the `/api/v1/auth/login` flow (omit the `Bearer ` prefix; Swagger UI prepends this automatically).
   - Click **Authorize**. All subsequent calls to patient, doctor, and admin routes will inject the token.
2. **Scoped Report Authentication (`reportToken`):**
   - For `/api/v1/doctor/reports/{predictionId}`, select the `reportToken` field in the Authorize dialog and paste the short-lived 300s token obtained from POST `/api/v1/doctor/reports/{predictionId}/access`.
3. **Executing Requests ("Try it out"):**
   - Expand any endpoint card (e.g., `POST /api/v1/patient/questionnaires`).
   - Click **Try it out**.
   - Modify the pre-populated JSON request body (e.g., adjusting `ageYears` or `waistCm`).
   - Click **Execute**. The browser sends the live HTTP request, displaying the raw curl command, response status code, response headers (including `X-Correlation-ID`), and serialized JSON body.

### 14.3 Complete Verified API Endpoint Inventory

The CareLens Core API implements **31 production endpoints** categorized across five functional tags:

| HTTP Method | Route | Purpose & Description | Auth Scheme | Required Role | Request Body / Parameters | Key Response |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **GET** | `/healthz` | Kubernetes liveness probe; verifies process responsiveness. | None | Public | None | `200 { status: 'ok' }` |
| **GET** | `/readyz` | Kubernetes readiness probe; checks MongoDB and Queue Redis readiness. | None | Public | None | `200 { status: 'ready', database: true, queue: true, cache: true }` |
| **GET** | `/metrics` | Prometheus metrics exposition endpoint. | None | Public / Internal | None | `200 (text/plain; version=0.0.4)` |
| **GET** | `/api/v1/auth/login` | Initiates OIDC login flow; redirects to Google consent or mock provider. | None | Public | Query: `response_mode`, `mock_role` | `302 Redirect to Authorization URL` |
| **GET** | `/api/v1/auth/callback` | OIDC redirect receiver; exchanges code for tokens, sets refresh cookie. | None | Public | Query: `code`, `state` | `200 { accessToken, role, userId }` |
| **POST** | `/api/v1/auth/refresh` | Rotates refresh session cookie; issues a fresh in-memory access token. | Cookie | Public / Active | Cookie: `carelensRefresh` | `200 { accessToken, role, userId }` |
| **POST** | `/api/v1/auth/logout` | Revokes the current refresh session and clears HttpOnly browser cookies. | Cookie | Public / Active | Cookie: `carelensRefresh` | `204 No Content` |
| **POST** | `/api/v1/patient/questionnaires` | Submits metabolic risk questionnaire; enqueues BullMQ scoring job. | `bearerAuth` | `patient` | Body: `FindriscResponses`, Header: `Idempotency-Key` | `202 { questionnaireId, status: 'pending' }` |
| **GET** | `/api/v1/patient/questionnaires/{id}` | Retrieves submitted questionnaire responses by ID. | `bearerAuth` | `patient` | Path: `questionnaireId` | `200 { questionnaireId, responses, submittedAt }` |
| **GET** | `/api/v1/patient/predictions` | Lists historical risk assessments for the authenticated patient. | `bearerAuth` | `patient` | Query: `limit`, `cursor` | `200 { items: [Prediction], nextCursor }` |
| **GET** | `/api/v1/patient/reports/{id}` | Retrieves full structured clinical risk report for patient review. | `bearerAuth` | `patient` | Path: `predictionId` | `200 { predictionId, basicScore, mlScore, riskBand, factors, ... }` |
| **GET** | `/api/v1/patient/doctors` | Searches directory of registered physicians available for sharing. | `bearerAuth` | `patient` | Query: `query`, `limit` | `200 { items: [{ doctorId, name, email }] }` |
| **GET** | `/api/v1/patient/consents` | Lists active and historical sharing consents granted by the patient. | `bearerAuth` | `patient` | Query: `limit`, `cursor` | `200 { items: [Consent], nextCursor }` |
| **POST** | `/api/v1/patient/consents` | Grants temporary report access consent to a designated doctor. | `bearerAuth` | `patient` | Body: `{ doctorId, predictionId, expiresInDays }` | `201 { consentId, doctorName, expiresAt, ... }` |
| **POST** | `/api/v1/patient/consents/{id}/revoke`| Immediately revokes doctor report access consent. | `bearerAuth` | `patient` | Path: `consentId` | `200 { consentId, revoked: true, revokedAt }` |
| **GET** | `/api/v1/patient/notifications` | Lists notifications for the patient (e.g., `report_ready`). | `bearerAuth` | `patient` | Query: `limit`, `cursor` | `200 { items: [Notification], nextCursor }` |
| **POST** | `/api/v1/patient/notifications/{id}/read`| Marks a patient notification as read. | `bearerAuth` | `patient` | Path: `notificationId` | `200 { notificationId, readAt }` |
| **GET** | `/api/v1/patient/audit` | Retrieves patient-scoped audit log history (who viewed data). | `bearerAuth` | `patient` | Query: `limit`, `cursor` | `200 { items: [AuditEntry], nextCursor }` |
| **GET** | `/api/v1/doctor/shared-patients` | Worklist of patients who granted active report consent to this doctor. | `bearerAuth` | `doctor` | Query: `limit`, `cursor` | `200 { items: [DoctorWorklistItem], nextCursor }` |
| **POST** | `/api/v1/doctor/reports/{id}/access` | Exchanges doctor credentials & active consent for a 300s Scoped Token. | `bearerAuth` | `doctor` | Path: `predictionId` | `200 { accessToken, expiresIn: 300, purpose: 'report:read' }` |
| **GET** | `/api/v1/doctor/reports/{id}` | Retrieves decrypted patient report using the Scoped Report Token. | `reportToken` | Scoped Token | Path: `predictionId`, Header: `Authorization: Bearer <Scoped>` | `200 { predictionId, patientId, factors, explanation, ... }` |
| **POST** | `/api/v1/doctor/outcomes` | Records verified clinical outcome findings post-consultation. | `bearerAuth` | `doctor` | Body: `{ predictionId, patientId, actualOutcome }` | `201 { outcomeId, confirmedAt }` |
| **GET** | `/api/v1/doctor/notifications` | Lists notifications for the doctor (e.g., `report_shared`). | `bearerAuth` | `doctor` | Query: `limit`, `cursor` | `200 { items: [Notification], nextCursor }` |
| **POST** | `/api/v1/doctor/notifications/{id}/read`| Marks a doctor notification as read. | `bearerAuth` | `doctor` | Path: `notificationId` | `200 { notificationId, readAt }` |
| **GET** | `/api/v1/doctor/audit/{id}` | Retrieves audit access history for a specific prediction report. | `bearerAuth` | `doctor` | Path: `predictionId` | `200 { items: [AuditEntry] }` |
| **GET** | `/api/v1/admin/system-health` | Detailed dependency diagnostic report (DB, Queue, Cache readiness). | `bearerAuth` | `admin` | None | `200 { status: 'ready', database, queue, cache, degraded }` |
| **GET** | `/api/v1/admin/model-canary` | Inspects live ML service canary controller state and stage progression. | `bearerAuth` | `admin` | None | `200 { status, canaryController: { trafficPercent, ... } }` |
| **GET** | `/api/v1/admin/users` | Administrative user directory with cursor pagination. | `bearerAuth` | `admin` | Query: `limit`, `cursor` | `200 { items: [User], nextCursor }` |
| **PATCH**| `/api/v1/admin/users/{id}/role` | Updates a user's role assignment (`patient`, `doctor`, or `admin`). | `bearerAuth` | `admin` | Path: `userId`, Body: `{ role }` | `200 { userId, role }` |
| **GET** | `/api/v1/admin/audit` | System-wide audit log query with actor, patient, and action filtering. | `bearerAuth` | `admin` | Query: `patientId`, `actorId`, `action`, `from`, `to`, `cursor` | `200 { items: [AuditEntry], nextCursor }` |
| **GET** | `/api/v1/admin/model-versions` | Lists registered ML model versions and canary rollout statuses. | `bearerAuth` | `admin` | Query: `limit`, `cursor` | `200 { items: [ModelVersion], nextCursor }` |
| **POST** | `/api/v1/admin/model-versions/{v}/promote` | Manually promotes an ML model candidate to stable status. | `bearerAuth` | `admin` | Path: `version` | `200 { version, status: 'stable', promotedAt }` |
| **POST** | `/api/v1/admin/model-versions/{v}/rollback`| Manually rolls back an ML model candidate, resetting canary traffic to 0. | `bearerAuth` | `admin` | Path: `version` | `200 { version, status: 'retired', canaryTrafficPercent: 0 }` |

---

## 15. Docker and Container Architecture

CareLens employs a hardened, multi-stage Docker containerization strategy designed around three key tenets: minimal attack surface, deterministic builds, and unprivileged runtime isolation.

### 15.1 Multi-Stage Build Architecture
The Node.js services (`core-api` and `worker`) share a unified, highly optimized Dockerfile (`infra/docker/node-service.Dockerfile`):

1. **Stage 1: Build Stage (`FROM node:22.17.1-alpine3.22 AS build`)**
   - Copies root `package.json` and `package-lock.json`.
   - Executes `npm ci --workspaces=false` to install all dependencies including TypeScript compiler binaries.
   - Copies application source code (`packages`, `services/core-api`, `services/worker`).
   - Compiles TypeScript into JavaScript via `npx tsc -p tsconfig.runtime.json && npm run worker:build`.
   - Emits compiled output to `/app/dist`.
2. **Stage 2: Production Dependencies Stage (`FROM node:22.17.1-alpine3.22 AS production-deps`)**
   - Re-runs `npm ci --workspaces=false --omit=dev && npm cache clean --force`.
   - Strips development dependencies (TypeScript compiler, linters, test harnesses), reducing the `node_modules` directory size by over 75%.
3. **Stage 3: Hardened Runtime Stage (`FROM node:22.17.1-alpine3.22 AS runtime`)**
   - Sets `ENV NODE_ENV=production`.
   - Copies production `node_modules` from Stage 2.
   - Copies compiled `dist` directory from Stage 1.
   - Copies essential static assets: `openapi.yaml`, database migrations, and operational scripts.
   - Sets file ownership strictly to `node:node` (`chown=node:node`).
   - Switches execution user to unprivileged user: `USER node` (UID 1000).
   - Exposes ports: `3000` (HTTP) and `9464` (Prometheus Metrics).
   - Defines native container health check:
     `HEALTHCHECK --interval=15s --timeout=3s --start-period=20s --retries=3 CMD node -e "fetch('http://127.0.0.1:3000/readyz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"`
   - Default entrypoint: `CMD ["node", "dist/core-api/services/core-api/src/server.js"]`.

### 15.2 Shared Image Architecture: Core API and Worker
A crucial engineering design decision is that the Core API and Worker containers share the **exact same immutable Docker image tag**.
- When launched as the API deployment: Kubernetes runs `command: ["node", "dist/core-api/services/core-api/src/server.js"]`.
- When launched as the Worker deployment: Kubernetes overrides the command to `command: ["node", "dist/worker/services/worker/src/index.js"]`.
- **Architectural Benefits:**
  1. Guarantees 100% binary compatibility: The API and Worker are guaranteed to run against the exact same Mongoose schemas, BullMQ queue definitions, and shared utility packages.
  2. Reduces CI/CD build duration: GitHub Actions builds the Node container image once and tags it for both workloads.
  3. Optimizes container registry storage and node pull latencies through Docker layer deduplication.

### 15.3 ML Service Docker Architecture (`services/ml-service/Dockerfile`)
- Base Image: `python:3.12-slim-bookworm`.
- Multi-stage build isolating PyBuilder virtual environment dependencies.
- Non-root user: Executes under `USER carelens` (UID 10001).
- Model Baking (ADR-0019): Stable and candidate model artifacts (`stable.joblib`, `candidate.joblib`) are baked directly into `/app/models/` during the build process, preventing runtime dependency on external network storage or cloud bucket downloads at pod startup.
- Health Check: `CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"`

### Docker Build and Runtime Architecture Diagram

```mermaid
flowchart TD
    subgraph BuildContext ["Git Repository Build Context"]
        SRC_API["services/core-api/"]
        SRC_WRK["services/worker/"]
        SRC_PKG["packages/shared/"]
        CONF["package.json & tsconfig.*"]
    end

    subgraph MultiStage ["infra/docker/node-service.Dockerfile"]
        subgraph Stage1 ["Stage 1: build (node:22-alpine)"]
            NPM_ALL["npm ci (all deps)"] --> TSC["tsc -p tsconfig.runtime.json<br/>& worker:build"]
            TSC --> DIST["dist/ (Compiled JavaScript)"]
        end

        subgraph Stage2 ["Stage 2: production-deps (node:22-alpine)"]
            NPM_PROD["npm ci --omit=dev<br/>npm cache clean --force"]
            NPM_PROD --> PROD_MODS["node_modules/ (Lean Prod Only)"]
        end

        subgraph Stage3 ["Stage 3: runtime (node:22-alpine)"]
            DIST --> RUNTIME_IMG["Copy dist/<br/>Copy prod node_modules/<br/>Copy openapi.yaml & migrations<br/>USER node (UID 1000)"]
            PROD_MODS --> RUNTIME_IMG
        end
    end

    subgraph Registry ["Azure Container Registry (ACR)"]
        RUNTIME_IMG -->|Tag & Push| ACR_IMG["carelensacr2026.azurecr.io/carelens-node:<git-sha>"]
    end

    subgraph K8sExecution ["AKS Cluster (carelens namespace)"]
        ACR_IMG -->|Pull Deployment: core-api| POD_API["Pod: core-api<br/>CMD: node dist/.../server.js<br/>Port 3000"]
        ACR_IMG -->|Pull Deployment: worker| POD_WRK["Pod: worker<br/>CMD: node dist/.../index.js<br/>Port 9464"]
    end

    BuildContext --> Stage1
    CONF --> Stage2
```

![Figure 15.1: fig_15_1_docker_multistage_runtime.png](docs/diagrams/fig_15_1_docker_multistage_runtime.png)

**Figure 15.1: Docker Multi-Stage Build and Shared Image Runtime Topology.**  
*This diagram shows the multi-stage compilation pipeline stripping development dependencies, emitting a non-root runtime image to ACR, and running both the Core API and the Worker from a single unified container image.*

---

## 16. Kubernetes Architecture and Setup

CareLens is designed from the ground up to run on **Azure Kubernetes Service (AKS)** (Kubernetes version `v1.32.0`). The cluster configuration is managed declaratively through Kustomize manifests organized into `infra/k8s/base` and environment overlays (`dev`, `staging`, `prod`).

### 16.1 Namespace Segmentation
The cluster isolates application workloads from operational monitoring tools:
1. **`carelens` Namespace:** Contains all user-facing services (`core-api`, `frontend`), background processing (`worker`), machine learning (`ml-service`), and application data stores (`mongodb`, `queue-redis`, `cache-redis`).
2. **`monitoring` Namespace:** Contains Prometheus metrics collectors, alert manager services, and Grafana visualization dashboards.

### 16.2 Complete Workload Resource Inventory
Inspecting `infra/k8s/base/workloads.yaml` and verified cluster state:

1. **`core-api` (Deployment):**
   - Replicas: `2` (High availability across nodes)
   - Service: ClusterIP `core-api` exposing port `3000` (targetPort: `3000`)
   - Resource Requests: `cpu: 100m, memory: 192Mi` | Limits: `cpu: 500m, memory: 384Mi`
   - Probes:
     - Liveness Probe: HTTP `/healthz` on port 3000 (initialDelay: 10s, period: 10s)
     - Readiness Probe: HTTP `/readyz` on port 3000 (initialDelay: 5s, period: 5s)
   - Topology Spread Constraints: `topologyKey: kubernetes.io/hostname`, `maxSkew: 1`, ensuring replicas are scheduled across distinct worker nodes.
   - Annotations: `prometheus.io/scrape: "true"`, `prometheus.io/port: "3000"`, `prometheus.io/path: "/metrics"`.
2. **`worker` (Deployment):**
   - Replicas: `1` (scalable to `2` based on queue depth)
   - Service: ClusterIP `worker` exposing metrics port `9464`
   - Resource Requests: `cpu: 100m, memory: 192Mi` | Limits: `cpu: 500m, memory: 384Mi`
   - Annotations: `prometheus.io/scrape: "true"`, `prometheus.io/port: "9464"`.
3. **`ml-service` (Deployment):**
   - Replicas: `1` (scalable)
   - Service: ClusterIP `ml-service` exposing port `8000`
   - Resource Requests: `cpu: 100m, memory: 384Mi` | Limits: `cpu: 1000m, memory: 768Mi`
   - Probes: HTTP `/health` on port 8000 (initialDelay: 15s, period: 10s)
4. **`frontend` (Deployment):**
   - Replicas: `1` (In AKS cluster; also deployed globally on Vercel)
   - Service: ClusterIP `frontend` exposing port `80`
   - Resource Requests: `cpu: 25m, memory: 48Mi` | Limits: `cpu: 250m, memory: 96Mi`
5. **`mongodb` (StatefulSet):**
   - Replicas: `1`
   - Service: ClusterIP `mongodb` exposing port `27017`
   - Storage: Backed by `PersistentVolumeClaim` (volume: `mongodb-data`, size: 4Gi)
6. **`queue-redis` (StatefulSet):**
   - Replicas: `1`
   - Service: ClusterIP `queue-redis` exposing port `6379`
   - Storage: Backed by `PersistentVolumeClaim` (volume: `queue-redis-data`, size: 1Gi)
7. **`cache-redis` (Deployment):**
   - Replicas: `1`
   - Service: ClusterIP `cache-redis` exposing port `6379`
   - Storage: Pure volatile in-memory (no PVC required).

### 16.3 Ingress Routing Architecture (`infra/k8s/base/ingress.yaml`)
External ingress traffic is managed by the NGINX Ingress Controller:
- **TLS Configuration:** Terminates HTTPS traffic using secret `carelens-tls` issued for `carelens.example.com`.
- **Ingress Annotations:**
  - `nginx.ingress.kubernetes.io/proxy-read-timeout: "15"`
  - `nginx.ingress.kubernetes.io/proxy-send-timeout: "15"`
  - `nginx.ingress.kubernetes.io/limit-rps: "20"` (Hardware-level perimeter rate limiting)
- **Path Routing Rules:**
  - `/api` (Prefix) -> Routes to internal service `core-api:3000`
  - `/` (Prefix) -> Routes to internal service `frontend:80`


### Ingress Routing and Perimeter Traffic Flowchart

```mermaid
flowchart TD
    CLIENT["Client HTTPS Request (Browser / App)"] --> TLS_TERM{"Ingress Controller<br/>(NGINX Ingress Pod)"}
    
    TLS_TERM --> TLS_OK["1. Terminate TLS via Secret 'carelens-tls'<br/>2. Apply nginx.ingress.kubernetes.io/limit-rps: 20"]
    
    TLS_OK --> PATH_EVAL{"Evaluate Request Path"}
    
    PATH_EVAL -- Path: /api/* --> SVC_API["Forward to ClusterIP Service 'core-api:3000'"]
    PATH_EVAL -- Path: /* (UI) --> SVC_FE["Forward to ClusterIP Service 'frontend:80'"]
    
    SVC_API --> POD_API["core-api Pods<br/>(Endpoint Load Balancing)"]
    SVC_FE --> POD_FE["frontend Pods (NGINX Static Host)"]
```

![Figure 16.2: fig_16_2_ingress_routing_traffic.png](docs/diagrams/fig_16_2_ingress_routing_traffic.png)

**Figure 16.2: Ingress Routing and Traffic Management Flowchart.**  
*This flowchart illustrates perimeter TLS termination, hardware-level ingress rate limiting, and path-based routing to backend APIs versus frontend static assets.*


### 16.4 Pod Security Context and Hardening
All pods strictly enforce Kubernetes Pod Security Standards (Restricted profile):
- `automountServiceAccountToken: false` (prevents token leakage)
- `securityContext.runAsNonRoot: true`
- `securityContext.runAsUser: 1000`
- `securityContext.runAsGroup: 1000`
- `securityContext.seccompProfile.type: RuntimeDefault`
- `securityContext.allowPrivilegeEscalation: false`
- `securityContext.capabilities.drop: ["ALL"]`

### Kubernetes Cluster Architecture Diagram

```mermaid
graph TD
    subgraph AKSCluster ["Azure Kubernetes Service (AKS Cluster: indiasouthcentral)"]
        subgraph NamespaceCareLens ["Namespace: carelens"]
            INGRESS["NGINX Ingress Controller<br/>RateLimit: 20 RPS<br/>TLS: carelens-tls"]
            
            subgraph AppDeployments ["Application Workloads"]
                API1["Pod: core-api-replica-1<br/>Node 1 (Port 3000)"]
                API2["Pod: core-api-replica-2<br/>Node 2 (Port 3000)"]
                SVC_API["Service: core-api<br/>ClusterIP:3000"]
                
                WRK["Pod: worker<br/>Node 1 (Port 9464)"]
                SVC_WRK["Service: worker<br/>ClusterIP:9464"]
                
                MLS["Pod: ml-service<br/>Node 2 (Port 8000)"]
                SVC_MLS["Service: ml-service<br/>ClusterIP:8000"]
                
                FE["Pod: frontend (NGINX)<br/>Node 1 (Port 80)"]
                SVC_FE["Service: frontend<br/>ClusterIP:80"]
            end
            
            subgraph DataServices ["Persistent & Cache Services"]
                MDB["StatefulSet: mongodb<br/>Port 27017"]
                PVC_MDB[("PersistentVolumeClaim<br/>mongodb-data (4Gi Disk)")]
                SVC_MDB["Service: mongodb<br/>ClusterIP:27017"]
                
                QRD["StatefulSet: queue-redis<br/>Port 6379 (AOF on)"]
                PVC_QRD[("PersistentVolumeClaim<br/>queue-redis-data (1Gi Disk)")]
                SVC_QRD["Service: queue-redis<br/>ClusterIP:6379"]
                
                CRD["Deployment: cache-redis<br/>Port 6379 (Volatile)"]
                SVC_CRD["Service: cache-redis<br/>ClusterIP:6379"]
            end
        end

        subgraph NamespaceMonitoring ["Namespace: monitoring"]
            PROM["Deployment: prometheus<br/>v3.5.0 (Port 9090)"]
            SVC_PROM["Service: prometheus<br/>ClusterIP:9090"]
            
            GRAF["Deployment: grafana<br/>v11.5.0 (Port 3000)"]
            SVC_GRAF["Service: grafana<br/>ClusterIP:3000"]
        end
    end

    %% Routing
    INGRESS -->|/api/*| SVC_API
    INGRESS -->|/*| SVC_FE
    SVC_API --> API1
    SVC_API --> API2
    SVC_FE --> FE

    %% Inter-service
    API1 --> SVC_MDB
    API2 --> SVC_MDB
    API1 --> SVC_QRD
    API1 --> SVC_CRD
    
    WRK --> SVC_QRD
    WRK --> SVC_MDB
    WRK --> SVC_CRD
    WRK --> SVC_MLS
    
    MDB --- PVC_MDB
    QRD --- PVC_QRD

    %% Scraping
    PROM -.->|Scrape :3000| SVC_API
    PROM -.->|Scrape :9464| SVC_WRK
    PROM -.->|Scrape :8000| SVC_MLS
    GRAF --> SVC_PROM
```

![Figure 16.1: fig_16_1_k8s_aks_cluster.png](docs/diagrams/fig_16_1_k8s_aks_cluster.png)

**Figure 16.1: Kubernetes AKS Cluster Architecture Diagram.**  
*This diagram illustrates the dual-namespace topology inside AKS, detailing internal ClusterIP service routing, StatefulSet PVC bindings, anti-affinity node distribution, and cross-namespace Prometheus metric scraping.*

---

## 17. Azure Cloud Architecture

CareLens leverages Microsoft Azure for its primary infrastructure. The production/staging architecture is anchored in Azure's India South Central region (`topology.kubernetes.io/region: indiasouthcentral`).

### 17.1 Azure Infrastructure Components
- **Azure Kubernetes Service (AKS):** Managed Kubernetes cluster executing containerized microservices. Node pool utilizes compute-optimized Azure VMs (e.g., `Standard_D4s_v5` or `Standard_D2s_v5` as confirmed via `sku-debug.txt`).
- **Azure Container Registry (ACR):** Private registry (`carelensacr2026.azurecr.io`) configured with native Azure Managed Identity integration (`AcrPull` role assignment), allowing AKS nodes to pull container images without storing static registry credentials.
- **Azure Disk Storage (Managed CSI):** Provides resilient, replicated persistent volumes backing MongoDB (`mongodb-data`) and BullMQ Queue Redis (`queue-redis-data`).
- **Azure Public Load Balancer / Network Security Group (NSG):** Provisions a public IP address mapped to the NGINX Ingress Controller. Ingress rules restrict traffic to ports 80 (HTTP redirect) and 443 (HTTPS), with firewall policies blocking unauthorized access to internal ports (27017, 6379, 9090).
- **Cloudflare Tunnel Gateway (ADR-0017):** In demonstration and staging environments, the cluster can be isolated completely from inbound internet routing by executing a `cloudflared` daemon in the cluster. Outbound secure tunnels connect directly to Cloudflare, eliminating public IP attack vectors entirely.

### 17.2 Relationship Between Vercel and Azure
To achieve optimal global performance and edge caching, CareLens splits frontend static asset delivery from backend clinical compute:
- **Frontend on Vercel:** The React SPA is hosted on Vercel's global edge network. Static assets (JavaScript, HTML, CSS, fonts) are cached at points of presence worldwide, achieving sub-20ms first contentful paint (FCP).
- **Same-Origin Reverse Proxy (`vercel.ts`):** Vercel is configured with an edge rewrite rule:
  `{ source: '/api/:path*', destination: 'https://<azure-ingress-domain>/api/:path*' }`
- **Security Consequence:** The browser interacts with a single origin (`https://carelens.example.com`). This enables strict `SameSite=Strict` and `HttpOnly` security on refresh cookies, completely eliminating Cross-Origin Resource Sharing (CORS) preflight request latency and protecting cookies against third-party domain leakage.

### Azure Cloud Architecture Diagram

```mermaid
graph TD
    subgraph Internet ["Public Internet"]
        USER["Browser Client (Patient / Doctor)"]
    end

    subgraph VercelEdge ["Vercel Global Edge Network"]
        V_CDN["Vercel CDN Edge Nodes<br/>(Static HTML / JS / CSS)"]
        V_REW["Edge Rewrite Engine<br/>/api/* -> Azure Origin"]
    end

    subgraph AzureCloud ["Microsoft Azure Cloud (Region: India South Central)"]
        subgraph Perimeter ["Network Security & Ingress"]
            PIP["Azure Public IP<br/>Standard SKU"]
            ALB["Azure Standard Load Balancer"]
            NSG["Network Security Group (NSG)<br/>Rules: Allow 443, Deny Inbound Direct"]
        end

        subgraph AKS ["Azure Kubernetes Service (AKS Cluster)"]
            ING["NGINX Ingress Pods"]
            
            subgraph AppPods ["CareLens Microservices Workloads"]
                API["core-api Pods (2)"]
                WRK["worker Pods (1-2)"]
                MLS["ml-service Pods (1-2)"]
            end

            subgraph StorageTiers ["Data Tier"]
                MDB["MongoDB Pod (rs0)"]
                QRD["Queue Redis Pod (AOF)"]
                CRD["Cache Redis Pod"]
            end

            subgraph AzureDisks ["Azure Managed Disks (CSI Driver)"]
                DISK_MDB[("Managed Disk: MongoDB (4Gi)")]
                DISK_QRD[("Managed Disk: Queue Redis (1Gi)")]
            end
        end

        subgraph Registry ["Azure Container Registry"]
            ACR["ACR: carelensacr2026.azurecr.io<br/>Managed Identity AcrPull Binding"]
        end
    end

    USER -->|1. Fetch Static App| V_CDN
    USER -->|2. Send API Call /api/v1/*| V_REW
    V_REW -->|3. HTTPS Same-Origin Proxy| NSG
    NSG --> ALB
    ALB --> PIP
    PIP --> ING
    ING --> API
    
    API --> MDB
    API --> QRD
    API --> CRD
    WRK --> QRD
    WRK --> MLS
    WRK --> MDB
    
    MDB --- DISK_MDB
    QRD --- DISK_QRD
    ACR -.->|Secure Pull| AKS
```

![Figure 17.1: fig_17_1_azure_cloud_vercel_topography.png](docs/diagrams/fig_17_1_azure_cloud_vercel_topography.png)

**Figure 17.1: Complete Microsoft Azure Cloud and Vercel Edge Topography.**  
*This diagram illustrates the cloud infrastructure relationship between Vercel edge distribution, Azure Network Security Groups, Standard Load Balancers, AKS compute nodes, Managed CSI storage disks, and Azure Container Registry.*

---

## 18. GitHub Actions Architecture

The CareLens repository incorporates a fully automated continuous integration and testing pipeline orchestrated via **GitHub Actions** under `.github/workflows/`.

### 18.1 Workflow Matrix and Responsibilities

| Workflow Name | File Path | Trigger Events | Target Branches | Runner OS | Primary Responsibilities & Execution Steps |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Basic CI Checks** | `.github/workflows/ci.yml` | `pull_request`, `push` | `demo-rc` | `ubuntu-latest` | 1. Node.js 22 setup with npm caching.<br/>2. `npm ci` clean dependency installation.<br/>3. `npm run lint` executing ESLint across all TypeScript packages.<br/>4. `npm test` running unit test suites.<br/>5. `npm run fe:build` compiling Vite frontend bundle to verify zero build errors. |
| **Docker Build Test**| `.github/workflows/docker-build.yml` | `pull_request`, `workflow_dispatch` | `demo-rc` | `ubuntu-latest` | 1. Docker Buildx setup (`setup-buildx-action@v4`).<br/>2. Parallel build matrix testing three distinct Dockerfiles:<br/>   - `core-api-and-worker` (`infra/docker/node-service.Dockerfile`)<br/>   - `ml-service` (`services/ml-service/Dockerfile`)<br/>   - `frontend` (`frontend/Dockerfile`)<br/>3. Verifies container compilation without pushing (`push: false`). |
| **Kubernetes Validation**| `.github/workflows/kubernetes-check.yml` | `pull_request`, `workflow_dispatch` | `demo-rc` | `ubuntu-latest` | 1. Installs `kubectl v1.32.0` via `azure/setup-kubectl@v5`.<br/>2. Installs Go 1.24 and compiles `kubeconform v0.6.7`.<br/>3. Iteratively renders and validates all Kustomize targets:<br/>   `base`, `overlays/dev`, `overlays/staging`, `overlays/prod`, `demo-data`, `cloudflare-tunnel`.<br/>4. Strict validation against official Kubernetes OpenAPI schemas (`kubeconform -strict -summary`). |

### 18.2 Branch Protection and Quality Gates
- **Target Branch (`demo-rc`):** Acts as the release candidate branch.
- **Required Status Checks:** Pull requests targeting `demo-rc` require passing results from all three workflow jobs (`checks`, `build`, `validate`) before merge authorization.
- **Security Boundaries:** Workflows explicitly declare minimal GitHub token permissions: `permissions: contents: read`. No cloud write tokens or production secrets are exposed during standard PR validation.

### GitHub Actions Workflow Architecture Diagram

```mermaid
flowchart TD
    subgraph Trigger ["GitHub Event Trigger"]
        PR["Pull Request Created / Synchronized"]
        PUSH["Git Push to demo-rc"]
        DISPATCH["Manual workflow_dispatch"]
    end

    subgraph Runner ["GitHub Actions Ubuntu Runner"]
        subgraph WF1 ["Workflow: Basic CI Checks (ci.yml)"]
            CHK_NODE["Setup Node.js 22 (npm cache)"]
            NPM_CI["npm ci"]
            LINT["npm run lint (ESLint 9)"]
            UNIT_TEST["npm test (node:test)"]
            FE_BUILD["npm run fe:build (Vite Rollup)"]
            
            CHK_NODE --> NPM_CI --> LINT --> UNIT_TEST --> FE_BUILD
        end

        subgraph WF2 ["Workflow: Docker Build Test (docker-build.yml)"]
            DOCKER_SETUP["Setup Docker Buildx"]
            subgraph Matrix ["Build Matrix (push: false)"]
                B_NODE["Build node-service.Dockerfile<br/>(core-api & worker)"]
                B_ML["Build services/ml-service/Dockerfile"]
                B_FE["Build frontend/Dockerfile"]
            end
            DOCKER_SETUP --> Matrix
        end

        subgraph WF3 ["Workflow: K8s Validation (kubernetes-check.yml)"]
            SETUP_KUBE["Setup kubectl v1.32.0"]
            SETUP_GO["Setup Go 1.24 & Install kubeconform v0.6.7"]
            
            subgraph KustomizeRender ["Kustomize Render & Validate"]
                K_BASE["Render & Validate base/"]
                K_DEV["Render & Validate overlays/dev/"]
                K_STG["Render & Validate overlays/staging/"]
                K_PRD["Render & Validate overlays/prod/"]
                K_ADD["Render & Validate addons/"]
            end
            
            SETUP_KUBE --> SETUP_GO --> KustomizeRender
        end
    end

    subgraph Gate ["GitHub Quality Gate"]
        FE_BUILD --> GATE_CHECK{"All Jobs Succeeded?"}
        Matrix --> GATE_CHECK
        KustomizeRender --> GATE_CHECK
        GATE_CHECK -- Yes --> MERGE_OK["PR Approved for Merge"]
        GATE_CHECK -- No --> MERGE_BLOCK["PR Blocked / Build Failed"]
    end

    PR --> WF1
    PR --> WF2
    PR --> WF3
    PUSH --> WF1
    DISPATCH --> WF2
    DISPATCH --> WF3
```

![Figure 18.1: fig_18_1_github_actions_pipeline.png](docs/diagrams/fig_18_1_github_actions_pipeline.png)

**Figure 18.1: GitHub Actions Continuous Integration and Validation Pipeline.**  
*This diagram illustrates the parallel execution of code linting, unit testing, Vite bundling, multi-container Docker compilation, and strict kubeconform Kubernetes manifest schema validation on every pull request.*

---

## 19. Continuous Integration and Continuous Deployment (CI/CD)

The journey of code in CareLens moves from a developer's workstation to the cloud through a structured, multi-stage delivery pipeline:

```
[ Developer Commit ] 
       │
       ▼
[ Git Push to Feature Branch ] ──> [ Pull Request to demo-rc ]
                                              │
                                              ▼
                             [ GitHub Actions CI Triggers ]
                             ├── 1. Code Quality & Linting (ESLint)
                             ├── 2. Native Unit Tests (node:test)
                             ├── 3. Production Frontend Build (Vite)
                             ├── 4. Multi-Image Docker Build Check
                             └── 5. Manifest Validation (kubeconform)
                                              │
                                              ▼
                             [ Quality Gate Passed & PR Merged ]
                                              │
                                              ▼
                                 [ Release Engineering ]
                                              │
                                              ├── Push Images to Azure Container Registry (ACR)
                                              │   - carelensacr2026.azurecr.io/carelens-node:<sha>
                                              │   - carelensacr2026.azurecr.io/carelens-ml:<sha>
                                              │   - carelensacr2026.azurecr.io/carelens-frontend:<sha>
                                              │
                                              ├── Frontend Edge Deployment (Vercel)
                                              │   - Immutable static asset deployment
                                              │   - Edge rewrites to Azure API origin
                                              │
                                              └── Kubernetes Staging / Prod Rollout (AKS)
                                                  ├── Run Database Migration Job (001-audit-immutability)
                                                  ├── Apply Kustomize Overlay
                                                  ├── Rolling Update of core-api (2 replicas)
                                                  ├── Rolling Update of worker & ml-service
                                                  └── Automated Health Probes (/healthz, /readyz)
```

### CI vs. CD: Clear Conceptual Distinction
- **Continuous Integration (CI):** The automated process of continuously verifying developer code changes. In CareLens, CI ensures that every pull request compiles, adheres to code formatting rules, passes all unit tests, builds valid container images, and generates valid Kubernetes syntax *before* code is merged into the mainline repository.
- **Continuous Deployment (CD):** The automated or orchestrated process of packaging verified code into immutable release artifacts and rolling them out into target runtime environments (Vercel edge and Azure Kubernetes Service) without downtime.

---


### End-to-End CI/CD Pipeline Flowchart

```mermaid
flowchart LR
    subgraph Dev ["1. Code and Commit"]
        DEV_CODE["Developer Branch"] --> GIT_PUSH["Git Push and PR"]
    end

    subgraph CI ["2. Continuous Integration (GitHub Actions)"]
        PR_TRIG{"PR to demo-rc"} --> LINT["ESLint Linting"]
        PR_TRIG --> TEST["node:test Unit Tests"]
        PR_TRIG --> FE_BUILD["Vite Production Build"]
        PR_TRIG --> DOCKER_BUILD["Docker Build Matrix (3 Images)"]
        PR_TRIG --> KUBE_CHK["kubeconform Strict Manifest Check"]
    end

    subgraph Release ["3. Release Engineering and Registry"]
        MERGE{"Merge to demo-rc"} --> TAG_IMG["Tag Immutable Git SHA"]
        TAG_IMG --> ACR_PUSH["Push OCI Images to Azure ACR"]
        TAG_IMG --> VERCEL_DEP["Deploy Static Edge Assets to Vercel"]
    end

    subgraph CD ["4. Kubernetes Deployment (AKS)"]
        ACR_PUSH --> K8S_MIG["Run MongoDB Migration Job"]
        K8S_MIG --> K8S_ROLL["Kustomize Rolling Update core-api and worker"]
        K8S_ROLL --> HEALTH_PROBES["Automated /readyz and /healthz Verification"]
    end

    GIT_PUSH --> PR_TRIG
    LINT & TEST & FE_BUILD & DOCKER_BUILD & KUBE_CHK --> MERGE
```

![Figure 19.1: fig_19_1_cicd_pipeline.png](docs/diagrams/fig_19_1_cicd_pipeline.png)

**Figure 19.1: End-to-End Continuous Integration and Continuous Deployment (CI/CD) Flowchart.**  
*This flowchart traces code progression from developer pull requests through automated quality gates, container image publishing, and rolling Kubernetes updates.*


## 20. Canary Deployment Strategy

Canary deployment is an advanced release strategy where a new version of software is introduced to a small subset of real traffic before rolling it out across the entire infrastructure. This minimizes release risk by verifying health under real clinical conditions.

### 20.1 Two Distinct Canary Implementations in CareLens
CareLens implements canary capabilities across two distinct architectural tiers:

#### 1. Machine Learning In-Process Canary Ramp (`carelens_ml/canary.py`)
- **Mechanism:** The ML service loads both the current `stable` model artifact and an eligible `candidate` model artifact into memory.
- **Traffic Steps:** Traffic is split dynamically: `5% -> 25% -> 50% -> 75% -> 100%`.
- **Sample Requirements:** Requires a minimum number of live inference observations per step (default: 5 samples) and a minimum observation duration (default: 60 seconds).
- **Automated Analysis:** If error rates, inference latency, or score distribution drift remain within guardrails, the controller advances to the next percentage step.

#### 2. Kubernetes Ingress / Pod Canary Deployment (`infra/k8s/overlays/prod/`)
- **Mechanism:** In production, AKS uses NGINX Ingress annotations (`nginx.ingress.kubernetes.io/canary: "true"`, `nginx.ingress.kubernetes.io/canary-weight: "10"`) to direct 10% of external HTTP requests to a canary deployment of the Core API, while 90% remains on the stable deployment.
- **Verification:** Prometheus monitors the canary deployment's error rates (`status_code=~"5.."`) and latency histograms against the stable baseline.

---


### Canary Traffic Distribution and Progressive Promotion Flowchart

```mermaid
flowchart TD
    subgraph TrafficSource ["Incoming User Workloads"]
        REQ["External User Requests"]
    end

    subgraph SplitRouter ["Traffic Splitting Layer (NGINX / ML Controller)"]
        ROUTER{"Traffic Split Evaluator"}
    end

    subgraph Versions ["Target Workload Versions"]
        V_STABLE["Stable Baseline Deployment (v1.0)<br/>Weight: 95% -> 75% -> 50% -> 0%"]
        V_CANARY["Canary Candidate Deployment (v1.1)<br/>Weight: 5% -> 25% -> 50% -> 100%"]
    end

    subgraph TelemetryGate ["Prometheus Observability Gate"]
        METRICS["Scrape Real-Time Health Signals:<br/>1. Error Rate (5xx Ratio)<br/>2. Latency (P95 Histogram)<br/>3. Dependency Readiness"]
        EVAL{"Threshold Evaluation<br/>Error <= 1% and P95 <= 500ms?"}
    end

    REQ --> ROUTER
    ROUTER -- Dominant Share --> V_STABLE
    ROUTER -- Canary Share --> V_CANARY

    V_CANARY -.-> METRICS
    METRICS --> EVAL
    EVAL -- Healthy --> PROMOTE["Advance to Next Traffic Tier<br/>(e.g., 5% -> 25% -> 50% -> 100%)"]
    EVAL -- Breached --> ROLLBACK_TRIG["Abort Canary & Shift 100% to Stable"]
```

![Figure 20.1: fig_20_1_canary_traffic_split.png](docs/diagrams/fig_20_1_canary_traffic_split.png)

**Figure 20.1: Canary Deployment Traffic Splitting and Progressive Promotion Flowchart.**  
*This flowchart illustrates the distribution of production traffic between stable and canary versions, showing metric evaluation gates controlling progressive promotion.*


## 21. Automatic Rollback Mechanisms

A core requirement of resilient healthcare infrastructure is the ability to automatically recover from faulty deployments without human delay.

### 21.1 ML Canary Automated Rollback Thresholds (ADR-0008)
The in-process canary controller reconciles metrics after each observation. It triggers an **immediate, autonomous rollback to the stable model** if any of four health thresholds are breached:

1. **Error Rate Exceeded:** If candidate inference error rate exceeds **1.0%** (`error_rate > 0.01`).
2. **Fallback Rate Exceeded:** If fallback to basic score exceeds **5.0%** (`fallback_rate > 0.05`).
3. **P95 Latency Exceeded:** If the 95th percentile inference latency exceeds **500 ms** (`p95 > 500.0`).
4. **Statistical Drift Exceeded:** If the mean absolute drift between the candidate model score and the clinical baseline exceeds **0.25** (`mean_drift > 0.25`).

When triggered:
- The controller instantly sets `manager.canary_traffic_percent = 0`.
- It sets `enabled = false`, permanently stopping the ramp.
- It records a structured decision log:
  `{ action: "rolled_back", trafficPercent: 0, reason: "error_rate_exceeded", metrics: {...} }`.
- All subsequent worker scoring calls immediately evaluate the known-good stable model.

### 21.2 Kubernetes Rolling Update Rollback
For application-level regressions in `core-api` or `worker`:
- **Automated Readiness Circuit:** Kubernetes readiness probes (`/readyz`) poll the new replica. If the container crashes or fails to connect to MongoDB/Redis within the startup window, Kubernetes halts the rolling update. The old replica remains active and continues serving 100% of user traffic.
- **Rollback Runbook (`docs/runbooks/rollback.md`):** Operators execute:
  `kubectl rollout undo deployment/core-api -n carelens`
  `kubectl rollout undo deployment/worker -n carelens`
- **Data Safety Guarantee:** Application rollbacks **never** drop MongoDB collections or delete volumes. Schema migrations are strictly forward-compatible, ensuring that rolling back application binaries does not corrupt or erase patient records.

### Automated Canary Evaluation and Rollback Flowchart

```mermaid
flowchart TD
    START["New ML Model Candidate Loaded<br/>canary_traffic_percent = 5%"] --> OBS["Process Live Inference Request"]
    
    OBS --> METRICS["Collect Sample Metrics:<br/>- Latency (ms)<br/>- Error (bool)<br/>- Fallback (bool)<br/>- Score Drift (|mlScore - basicScore|)"]
    
    METRICS --> STAGE_EVAL{"Stage Complete?<br/>samples >= 5 AND duration >= 60s"}
    
    STAGE_EVAL -- No --> OBS
    STAGE_EVAL -- Yes --> THRESHOLD{"Evaluate Health Thresholds:<br/>1. Error Rate <= 1%?<br/>2. Fallback Rate <= 5%?<br/>3. P95 Latency <= 500ms?<br/>4. Mean Drift <= 0.25?"}
    
    THRESHOLD -- FAILED ANY THRESHOLD --> ROLLBACK["TRIGGER AUTOMATIC ROLLBACK!<br/>1. Set canary_traffic_percent = 0<br/>2. Set enabled = false<br/>3. Emit 'rolled_back' Audit Log<br/>4. Route 100% Traffic to Stable Model"]
    
    THRESHOLD -- ALL PASSED --> STEP{"Current Traffic Step"}
    STEP -- 5% --> ADV25["Advance to 25% Traffic"] --> OBS
    STEP -- 25% --> ADV50["Advance to 50% Traffic"] --> OBS
    STEP -- 50% --> ADV75["Advance to 75% Traffic"] --> OBS
    STEP -- 75% --> ADV100["Advance to 100% Traffic"] --> OBS
    STEP -- 100% --> COMP["Rollout Successfully Completed!<br/>Candidate Promoted to New Stable"]
```

![Figure 21.1: fig_21_1_automated_canary_rollback.png](docs/diagrams/fig_21_1_automated_canary_rollback.png)

**Figure 21.1: Automated Canary Health Evaluation and Rollback Flowchart.**  
*This flowchart illustrates the deterministic decision loop executed by the Canary Controller, evaluating inference latency, error rates, and score drift against strict clinical guardrails to trigger automatic rollback.*

---

## 22. Prometheus Monitoring Architecture

CareLens implements native observability directly within the application runtimes. Prometheus acts as the centralized time-series metrics aggregator.

### 22.1 Prometheus Deployment and Scrape Topography
- **Deployment (`infra/k8s/monitoring/prometheus.yaml`):** Deployed as a single-replica Deployment in the dedicated `monitoring` namespace using image `prom/prometheus:v3.5.0`.
- **Storage & Retention:** Configured with 7-day TSDB retention (`--storage.tsdb.retention.time=7d`) on persistent volume `/prometheus`.
- **Global Settings:** `scrape_interval: 15s`, `evaluation_interval: 15s`.
- **Configured Scrape Targets:**
  1. `carelens-core-api`: Scrapes `core-api.carelens.svc.cluster.local:3000/metrics`
  2. `carelens-worker`: Scrapes `worker.carelens.svc.cluster.local:9464/metrics`
  3. `carelens-ml-service`: Scrapes `ml-service.carelens.svc.cluster.local:8000/metrics`

### 22.2 Application Metrics Catalog
CareLens instruments every layer of the system. Inspecting `services/core-api/src/http/metrics.ts` and `services/worker/src/observability.ts`:

| Metric Name | Type | Labels | Purpose & What It Measures |
| :--- | :--- | :--- | :--- |
| `carelens_http_requests_total` | Counter | `method`, `route`, `status_code` | Total HTTP requests handled by the Core API. Used to calculate throughput and HTTP 5xx error ratios. |
| `carelens_http_request_duration_seconds` | Histogram | `method`, `route`, `status_code` | High-resolution HTTP request latency histogram. Buckets: 5ms to 10s. Calculates P95/P99 latencies. |
| `carelens_dependency_ready` | Gauge | `dependency` (`database`, `queue`, `cache`) | Health status of external dependencies (1 = healthy, 0 = unavailable). |
| `carelens_cache_operations_total` | Counter | `cache_type`, `operation`, `result` | Cache performance (`hit`, `miss`, `fail_open`, `coalesced`). Measures cache efficiency and stampede mitigation. |
| `carelens_rate_limit_exceeded_total` | Counter | `key_type` (`ip`, `user`) | Volume of requests blocked by the distributed sliding-window rate limiter. |
| `carelens_worker_jobs_total` | Counter | `status` (`completed`, `failed`) | Volume of scoring jobs processed by the BullMQ worker. |
| `carelens_worker_job_duration_seconds` | Histogram | None | Processing duration for FINDRISC calculation, ML inference, and DB upsert. |
| `carelens_worker_queue_depth` | Gauge | `state` (`waiting`, `active`, `delayed`) | Real-time backlog of scoring jobs waiting in Redis. Alerts when queue exceeds capacity. |
| `carelens_scoring_fallbacks_total` | Counter | None | Incremented every time a worker falls back to basic scoring due to ML service failure or open circuit breaker. |
| `carelens_ml_breaker_state` | Gauge | None | Real-time state of the ML Circuit Breaker (0 = Closed, 1 = Open, 2 = Half-Open). |

### 22.3 Configured Prometheus Alert Rules (`infra/k8s/monitoring/alerts.yaml`)

CareLens includes four production alert rules evaluated continuously:

1. **`CareLensAPIDown` (Critical):**
   - **Expression:** `up{job="carelens-core-api"} == 0`
   - **Duration:** `for: 1m`
   - **Severity:** `critical`
   - **Purpose:** Fires immediately if Prometheus cannot scrape the Core API metrics endpoint, indicating total pod failure or container crash.
2. **`CareLensHighServerErrors` (Warning):**
   - **Expression:**
     ```promql
     (
       sum(rate(carelens_http_requests_total{status_code=~"5.."}[5m]))
       /
       clamp_min(sum(rate(carelens_http_requests_total[5m])), 0.001)
     ) > 0.05
     ```
   - **Duration:** `for: 2m`
   - **Severity:** `warning`
   - **Purpose:** Triggers if HTTP 5xx server errors exceed 5% of total traffic over a 5-minute rolling window.
3. **`CareLensHighLatency` (Warning):**
   - **Expression:**
     ```promql
     histogram_quantile(
       0.95,
       sum by (le) (rate(carelens_http_request_duration_seconds_bucket[5m]))
     ) > 1
     ```
   - **Duration:** `for: 5m`
   - **Severity:** `warning`
   - **Purpose:** Fires if 95% of API requests take longer than 1.0 second (1000ms) to complete.
4. **`CareLensDependencyUnavailable` (Critical):**
   - **Expression:** `carelens_dependency_ready == 0`
   - **Duration:** `for: 2m`
   - **Severity:** `critical`
   - **Purpose:** Fires if either MongoDB, Queue Redis, or Cache Redis reports unhealthy status.

### Prometheus Monitoring Architecture Diagram

```mermaid
flowchart TD
    subgraph Microservices ["Instrumented Application Workloads"]
        API["core-api Pods<br/>:3000/metrics (prom-client)"]
        WRK["worker Pods<br/>:9464/metrics (BullMQ & CircuitBreaker)"]
        MLS["ml-service Pods<br/>:8000/metrics (FastAPI Prometheus)"]
    end

    subgraph PrometheusServer ["Prometheus Deployment (monitoring namespace)"]
        SCRAPE["Prometheus Scrape Engine<br/>Interval: 15s"]
        TSDB[("TSDB Storage<br/>7-Day Retention")]
        RULES["Alert Evaluation Rules<br/>Interval: 15s"]
        
        SCRAPE --> TSDB
        TSDB --> RULES
    end

    subgraph Alerts ["Prometheus Alert Rules"]
        A1["CareLensAPIDown<br/>(up == 0 for 1m) -> CRITICAL"]
        A2["CareLensHighServerErrors<br/>(5xx > 5% for 2m) -> WARNING"]
        A3["CareLensHighLatency<br/>(P95 > 1s for 5m) -> WARNING"]
        A4["CareLensDependencyUnavailable<br/>(ready == 0 for 2m) -> CRITICAL"]
        
        RULES --> A1
        RULES --> A2
        RULES --> A3
        RULES --> A4
    end

    subgraph Viz ["Visualization"]
        GRAF["Grafana Dashboard<br/>carelens-overview.json"]
    end

    API -.->|Poll HTTP| SCRAPE
    WRK -.->|Poll HTTP| SCRAPE
    MLS -.->|Poll HTTP| SCRAPE
    GRAF -->|PromQL| TSDB
```

![Figure 22.1: fig_22_1_prometheus_monitoring_alerts.png](docs/diagrams/fig_22_1_prometheus_monitoring_alerts.png)

**Figure 22.1: Prometheus Scraping and Multi-Severity Alerting Architecture.**  
*This diagram illustrates the metric collection pipeline scraping Core API, Worker, and ML pods, aggregating time-series data, and continuously evaluating alert thresholds.*

---

## 23. Grafana Dashboard Architecture

CareLens deploys **Grafana v11.5.0** in the `monitoring` namespace, configured with automated file-based provisioning to eliminate manual UI dashboard configuration.

### 23.1 Automated Datasource & Dashboard Provisioning
- **Datasource Provisioning (`infra/k8s/monitoring/grafana.yaml`):** Configures Prometheus as the default datasource:
  - Name: `Prometheus`
  - URL: `http://prometheus.monitoring.svc.cluster.local:9090`
  - Access: `proxy` (Grafana backend communicates over internal Kubernetes DNS)
  - Editable: `false` (immutable configuration)
- **Dashboard Provisioner:** Scans `/var/lib/grafana/dashboards` and automatically imports `CareLens Overview` (`uid: carelens-overview`).

### 23.2 Dashboard Panels and Operational Significance
The pre-provisioned CareLens Overview dashboard contains eight operational panels:

1. **API Requests per Second (Timeseries):**
   - Query: `sum(rate(carelens_http_requests_total[5m]))`
   - Value: Displays total incoming request volume, showing traffic surges or sudden drops.
2. **API Server Error Rate (5xx Ratio):**
   - Query: `sum(rate(carelens_http_requests_total{status_code=~"5.."}[5m])) / sum(rate(carelens_http_requests_total[5m]))`
   - Value: Visualizes application failure spikes. Colored with threshold warnings (>5%).
3. **P95 Request Latency (Timeseries):**
   - Query: `histogram_quantile(0.95, sum by (le) (rate(carelens_http_request_duration_seconds_bucket[5m])))`
   - Value: Identifies user-perceived responsiveness and detects backend database query degradation.
4. **Dependency Readiness Status (Stat Grid):**
   - Query: `carelens_dependency_ready` segmented by `dependency`
   - Value: Green/Red binary visual indicators for MongoDB, Queue Redis, and Cache Redis.
5. **Cache Hit vs. Miss Ratio (Timeseries):**
   - Query: `sum by (result) (rate(carelens_cache_operations_total[5m]))`
   - Value: Measures the efficiency of `ReportReadCache`. Demonstrates how distributed locks coalesce reads and protect MongoDB from traffic spikes.
6. **Rate Limit Throttling Activity (Bar Chart):**
   - Query: `sum(rate(carelens_rate_limit_exceeded_total[5m]))`
   - Value: Highlights IP addresses or users triggering rate limiting, alerting administrators to brute-force attempts or malfunctioning clients.
7. **Worker Queue Depth & Backlog (Timeseries):**
   - Query: `carelens_worker_queue_depth` segmented by `state` (`waiting`, `active`)
   - Value: Shows queue latency. If waiting jobs exceed 100, operators know to scale worker replicas.
8. **ML Service Fallback & Circuit Breaker State (Timeseries):**
   - Query: `rate(carelens_scoring_fallbacks_total[5m])` and `carelens_ml_breaker_state`
   - Value: Visualizes ML health. If the circuit breaker trips to open (value: 1), operators immediately see the fallback count rise while the basic clinical score preserves user experience.

### Grafana & Prometheus Integration Diagram

```mermaid
graph LR
    subgraph K8sMonitoring ["Namespace: monitoring"]
        P_POD["Pod: prometheus-0<br/>Port 9090"]
        P_SVC["Service: prometheus<br/>ClusterIP:9090"]
        G_POD["Pod: grafana-0<br/>Port 3000"]
        G_SVC["Service: grafana<br/>ClusterIP:3000"]
        
        P_POD --- P_SVC
        G_POD --- G_SVC
        G_POD -->|HTTP PromQL Queries| P_SVC
    end

    subgraph ConfigMaps ["Automated Provisioning ConfigMaps"]
        CM_DS["grafana-datasources<br/>url: http://prometheus...:9090"]
        CM_PR["grafana-dashboard-provider<br/>path: /var/lib/grafana/dashboards"]
        CM_DB["grafana-carelens-dashboard<br/>carelens-overview.json"]
        
        CM_DS -.->|Mount| G_POD
        CM_PR -.->|Mount| G_POD
        CM_DB -.->|Mount| G_POD
    end

    subgraph Operator ["Clinical Systems Operator"]
        BROWSER["Operator Workstation<br/>Browser"]
    end

    BROWSER -->|Port-Forward / Ingress| G_SVC
```

![Figure 23.1: fig_23_1_grafana_provisioning_queries.png](docs/diagrams/fig_23_1_grafana_provisioning_queries.png)

**Figure 23.1: Grafana Provisioning and Prometheus Query Integration Diagram.**  
*This diagram illustrates how Grafana automatically mounts ConfigMaps for datasources and dashboards upon container initialization, executing PromQL queries against Prometheus.*

---

## 24. Complete End-to-End Application Workflow

This section traces the full patient-to-doctor lifecycle, demonstrating how all components collaborate in a production clinical journey.

### Step-by-Step Execution Journey
1. **Patient Login:** Patient Riya opens `https://carelens.example.com`. The Vercel edge serves the React 19 SPA. Riya clicks **Sign In With Google**. The popup completes OIDC verification, and the Core API delivers her access token and sets the HttpOnly refresh session cookie.
2. **Submitting Assessment:** Riya completes the 8 FINDRISC metabolic questions. The frontend client submits POST `/api/v1/patient/questionnaires` with an `Idempotency-Key`.
3. **Ingestion & Enqueuing:** The Core API validates the schema, inserts the record into MongoDB `questionnaires`, enqueues a job into BullMQ Queue Redis, and returns `202 Accepted`.
4. **Worker Execution:** The BullMQ Worker dequeues the job. It calculates the normalized FINDRISC basic score (`0.2692`).
5. **ML Refinement:** The worker's `MlClient` calls the Python ML service over internal DNS (`ml-service:8000/predict`). The ML service computes a refined score of `0.2840` using Logistic Regression.
6. **Persistence & Invalidation:** The worker upserts the prediction record in MongoDB `predictions` (`scoreSource: 'ml_refined'`), invalidates any stale cache in Cache Redis, creates an in-app notification (`report_ready`), and logs an immutable audit event (`score_generated`).
7. **Patient Review:** Riya receives an immediate notification in her portal. She reviews her interactive report displaying **Slightly Elevated** risk.
8. **Granting Consent:** Riya searches for `Dr. Mehta` in her directory and clicks **Share Report (7 Days)**. The API creates a record in MongoDB `consents` (`revoked: false`, `expiresAt: Now + 7 days`). An in-app alert is dispatched to Dr. Mehta.
9. **Doctor Consultation Prep:** Dr. Mehta logs into the Doctor Workspace (`/doctor`). Riya Demo appears in his active shared worklist.
10. **Scoped Token Exchange:** Dr. Mehta clicks **Open Clinical Report**. The frontend executes POST `/api/v1/doctor/reports/{predictionId}/access`. The API verifies the active consent in MongoDB and issues a 300-second single-purpose scoped JWT token (`purpose: 'report:read'`).
11. **Cached Report Retrieval:** The frontend requests GET `/api/v1/doctor/reports/{predictionId}` presenting the scoped token. The API queries Cache Redis:
    - If cached, returns serialized JSON in <10ms.
    - If miss, acquires a Redis distributed lock, reads from MongoDB, populates Cache Redis with randomized TTL jitter, and releases the lock.
12. **Informed Encounter:** Dr. Mehta reviews the report, notes the lifestyle risk drivers, and begins the appointment focusing directly on preventative counseling.
13. **Outcome Confirmation:** Following the exam, Dr. Mehta submits clinical findings via POST `/api/v1/doctor/outcomes`, enriching longitudinal records.
14. **Revocation:** Two days later, Riya revokes consent. The API updates MongoDB `consents` (`revoked: true`). Subsequent access attempts are blocked immediately.

### Complete Application Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor P as Patient (Riya)
    participant FE as Frontend (React / Vercel)
    participant API as Core API (Express)
    participant QRD as Queue Redis (BullMQ)
    participant WRK as Worker Service
    participant MLS as Python ML Service
    participant MDB as MongoDB 7.0 Cluster
    participant CRD as Cache Redis
    actor D as Doctor (Dr. Mehta)

    %% Step 1: Questionnaire
    P->>FE: Fill Metabolic Questionnaire & Submit
    FE->>API: POST /api/v1/patient/questionnaires (Idempotency-Key)
    API->>MDB: Insert Questionnaire Document
    API->>QRD: Enqueue BullMQ Scoring Job
    API-->>FE: 202 Accepted { questionnaireId, status: 'pending' }

    %% Step 2: Background Worker Processing
    QRD->>WRK: Dequeue Scoring Job
    WRK->>MDB: Fetch Questionnaire Responses
    Note over WRK: calculateFindrisc() -> Score: 7/26 (0.2692)
    WRK->>MLS: POST /predict (Responses, BasicScore)
    MLS-->>WRK: 200 OK { score: 0.2840, modelVersion: 'carelens-logreg-v1' }
    WRK->>MDB: Upsert Prediction Document (scoreSource: 'ml_refined')
    WRK->>CRD: Invalidate Stale Cache Key
    WRK->>MDB: Create Notification (kind: 'report_ready')
    WRK->>MDB: Insert AuditLog (action: 'score_generated')

    %% Step 3: Patient Review & Sharing
    P->>FE: Open Patient Workspace
    FE->>API: GET /api/v1/patient/reports/{predictionId}
    API->>MDB: Read Prediction & Return Structured Report
    API-->>FE: 200 OK (Report with RiskBadge: Slightly Elevated)
    P->>FE: Select Dr. Mehta & Click 'Share Report (7 Days)'
    FE->>API: POST /api/v1/patient/consents { doctorId, predictionId, expiresInDays: 7 }
    API->>MDB: Insert Consent Document (revoked: false)
    API-->>FE: 201 Created (Consent Active)

    %% Step 4: Doctor Review
    D->>FE: Open Doctor Workspace (/doctor)
    FE->>API: GET /api/v1/doctor/shared-patients
    API->>MDB: Query Active Consents for DoctorId
    API-->>FE: 200 OK (Worklist containing Riya Demo)
    D->>FE: Click 'Open Clinical Report'
    FE->>API: POST /api/v1/doctor/reports/{predictionId}/access
    API->>MDB: Verify Active Consent Exists
    Note over API: Sign Scoped Report Token (300s JWT)
    API-->>FE: 200 OK { accessToken: <ScopedToken>, expiresIn: 300 }
    
    FE->>API: GET /api/v1/doctor/reports/{predictionId} (Bearer <ScopedToken>)
    API->>CRD: Check Cache Redis (cache:report:...)
    alt Cache Hit
        CRD-->>API: Return Cached Serialized Report (<10ms)
    else Cache Miss
        API->>CRD: Acquire Redis Lock (SET NX PX 4000)
        API->>MDB: Read Prediction Document
        API->>CRD: Write Report Cache (TTL: 300s + Jitter)
        API->>CRD: Release Redis Lock (Lua Script)
    end
    API-->>FE: 200 OK (Decrypted Clinical Report)
    Note over D: Doctor reviews risk drivers prior to exam

    %% Step 5: Clinical Outcome & Revocation
    D->>FE: Submit Confirmed Outcome Finding
    FE->>API: POST /api/v1/doctor/outcomes { actualOutcome }
    API->>MDB: Insert Outcome Document
    API-->>FE: 201 Created
    
    P->>FE: Click 'Revoke Consent'
    FE->>API: POST /api/v1/patient/consents/{consentId}/revoke
    API->>MDB: Update Consent (revoked: true, revokedAt: now)
    API-->>FE: 200 OK (Consent Revoked)
    
    Note over D,API: Subsequent Doctor access attempts return 409 Conflict!
```

![Figure 24.1: fig_24_1_end_to_end_sequence.png](docs/diagrams/fig_24_1_end_to_end_sequence.png)

**Figure 24.1: Complete End-to-End Application Sequence Diagram.**  
*This comprehensive sequence diagram illustrates the complete interaction between Patient, Frontend, Core API, BullMQ Queue, Worker, ML Service, MongoDB, Cache Redis, and Doctor.*

---


### Simplified High-Level Patient-to-Doctor Flowchart (Non-Technical)

```mermaid
flowchart TD
    P1["1. Patient logs in securely from home"] --> P2["2. Patient fills out simple health questionnaire"]
    P2 --> P3["3. CareLens calculates clinical risk score immediately"]
    P3 --> P4["4. Patient views easy-to-read health report and tips"]
    P4 --> P5["5. Patient chooses doctor and clicks 'Share Report'"]
    
    P5 --> D1["6. Doctor sees patient in appointment worklist"]
    D1 --> D2["7. Doctor reviews health report before consultation"]
    D2 --> D3["8. Doctor starts appointment already knowing patient background"]
    D3 --> D4["9. Consultation focuses on personal care, not paperwork!"]
    D4 --> P6["10. Patient can revoke doctor's access anytime with one click"]
```

![Figure 24.2: fig_24_2_simplified_patient_doctor.png](docs/diagrams/fig_24_2_simplified_patient_doctor.png)

**Figure 24.2: Simplified Patient-to-Doctor Experience Flowchart.**  
*This simplified flowchart explains the user journey in clear, accessible terms for healthcare professionals, patients, and non-technical stakeholders.*


## 25. Security Architecture

CareLens implements security controls across every layer of the Open Systems Interconnection (OSI) stack:

### 25.1 Network and Transport Security
- **Strict HTTPS / TLS Termination:** All public traffic is encrypted using TLS 1.3/1.2 via NGINX Ingress and Vercel edge networks. Plain HTTP traffic is automatically redirected with `301 Moved Permanently`.
- **Zero-Trust Network Tunnels (`cloudflared`):** Eliminates exposed public IP ports in Kubernetes by utilizing outbound-only secure tunnels to Cloudflare.
- **Internal Kubernetes Network Policies:** Network policies restrict pod-to-pod communication. The ML service and MongoDB accept traffic exclusively from authorized pods (`core-api` and `worker`), blocking lateral pod traversal.

### 25.2 HTTP Security Headers and Content Security Policy (CSP)
Defined in `vercel.ts` and Express middleware:
- `X-Content-Type-Options: nosniff` (Prevents MIME-type sniffing attacks)
- `X-Frame-Options: DENY` (Completely neutralizes clickjacking)
- `Referrer-Policy: no-referrer` (Prevents clinical URLs or tokens from leaking in referrer headers)
- `Permissions-Policy: camera=(), geolocation=(), microphone=()` (Hardware access lockdown)
- `Content-Security-Policy`:
  `default-src 'self'; base-uri 'self'; object-src 'none'; frame-ancestors 'none'; form-action 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'`
- Dynamic Nonce-based CSP for OAuth popups (`popupCompletionHtml`).

### 25.3 Application Authentication and Authorization Controls
- **Cryptographic Separation:** Segregation between in-memory access tokens (15m), HttpOnly refresh cookies with reuse detection, and single-purpose scoped doctor report tokens (300s).
- **Argon2id Key Hashing:** Stored credentials and token hashes use RFC 9106 memory-hard hashing.
- **OpenAPI Schema Validation:** Intercepts every payload with `express-openapi-validator`, blocking injection attacks before controllers execute.
- **Database-Enforced Immutability:** MongoDB custom roles prevent `UPDATE` or `DELETE` operations on audit logs.

### 25.4 Security Limitations and Roadmap
- **No Regulatory Compliance Claim:** While CareLens incorporates HIPAA-aligned privacy features (audit logs, encryption in transit, granular consent, non-root execution), the repository has not undergone formal HIPAA/GDPR regulatory certification.
- **No In-Database Column Encryption (Field-Level Encryption):** Clinical features in MongoDB are currently encrypted at rest via Azure Managed Disk encryption (BitLocker/AES-256), but application-level client-side field encryption (FLE) is not yet implemented.

---

## 26. Reliability, Resilience, and Error Handling

CareLens is architected to guarantee operational continuity during partial infrastructure failure.

### 26.1 Dependency Failure Matrix

| Component Outage | Immediate System Behavior | Failure Mitigation & Recovery | User Impact |
| :--- | :--- | :--- | :--- |
| **ML Service Outage** | Worker ML Client times out (3000ms). Circuit breaker trips to `open` after 3 failures. | Worker catches error and falls back to deterministic FINDRISC score (`scoreSource: 'basic_only'`). | **Zero Downtime.** Patient and doctor receive a clinically valid score immediately. |
| **Cache Redis Outage** | Core API Redis calls throw connection errors. | Catch blocks catch error and trigger `fail_open` mode. Reads fall through directly to MongoDB. | **Zero Downtime.** API response latency increases slightly due to direct DB reads. |
| **Queue Redis Outage** | Core API cannot enqueue BullMQ scoring jobs. `/readyz` probe fails. | Readiness probe drops pod from ingress rotation. API returns `503 Service Unavailable` on new submissions. | Existing reports remain readable. New submissions paused until Redis recovers. |
| **MongoDB Outage** | Core API and Worker database queries fail. `/readyz` fails. | Pods report unready. Kubernetes halts traffic routing. Reconnect loops retry indefinitely. | Application displays maintenance state until replica set restores quorum. |

### Error and Failure-Handling Flowchart

```mermaid
flowchart TD
    REQ["Incoming Assessment / Report Request"] --> PROC{"Which Subsystem?"}
    
    %% Cache Failure Path
    PROC -- Report Read --> CRD_CHK{"Cache Redis<br/>Available?"}
    CRD_CHK -- Yes --> CRD_HIT{"Cache Hit?"}
    CRD_HIT -- Yes --> SERVE_CACHE["Serve from Cache (<10ms)"]
    CRD_HIT -- No --> ACQ_LOCK["Acquire Redis Distributed Lock"] --> READ_DB["Read from MongoDB"]
    CRD_CHK -- No (Outage) --> FAIL_OPEN["FAIL OPEN!<br/>Log Metric: fail_open<br/>Bypass Lock & Read Direct from MongoDB"] --> SERVE_DB["Serve Report from Database"]
    
    %% ML Failure Path
    PROC -- Worker Scoring --> ML_CHK{"ML Service<br/>Available?"}
    ML_CHK -- Yes (Breaker Closed) --> ML_INF["Execute REST /predict"]
    ML_INF --> ML_OK{"Inference<br/>Success?"}
    ML_OK -- Yes --> ML_SCORE["scoreSource = 'ml_refined'"]
    
    ML_CHK -- No / Breaker Open --> FALLBACK["FALLBACK TRIGGERED!<br/>carelens_scoring_fallbacks_total++<br/>scoreSource = 'basic_only'"]
    ML_OK -- Timeout / 5xx --> RECORD_FAIL["Record Breaker Failure<br/>(3 fails -> Open Circuit)"] --> FALLBACK
    
    ML_SCORE --> SAVE["Persist to MongoDB & Notify Patient"]
    FALLBACK --> SAVE
```

![Figure 26.1: fig_26_1_error_handling_fault_tolerance.png](docs/diagrams/fig_26_1_error_handling_fault_tolerance.png)

**Figure 26.1: Comprehensive Error Handling and Fault-Tolerance Decision Flowchart.**  
*This flowchart illustrates how the platform gracefully degrades during Cache Redis or ML Service outages, preserving full clinical availability.*

---

## 27. Seeded Data and Initial System State

CareLens includes automated seeding scripts (`scripts/seed-local.mjs` and `infra/k8s/addons/demo-data/`) to initialize the system into a verifiable state for development, demonstration, and automated end-to-end integration testing.

### 27.1 Seeded User Personas
The seeding pipeline creates three synthetic user personas:
1. **Patient Persona (`Riya Demo`):**
   - Email: `mock-patient@example.test`
   - Role: `patient`
   - Purpose: Demonstrates the pre-consultation workflow, completing questionnaires, reviewing risk stratifications, and granting doctor consents.
2. **Doctor Persona (`Dr. Mehta Demo`):**
   - Email: `mock-doctor@example.test`
   - Role: `doctor`
   - Purpose: Demonstrates clinical worklist inspection, scoped token acquisition, decrypted report review, and outcome confirmation.
3. **Administrator Persona (`CareLens Admin Demo`):**
   - Email: `mock-admin@example.test`
   - Role: `admin`
   - Purpose: Demonstrates system health auditing, user role escalation, audit ledger inspection, and ML canary version management.

### 27.2 Seed Data Safety
All seeded records use synthetic `.test` domain names and fictional medical inputs. No real Protected Health Information (PHI) or production user data exists within the repository.

---

## 28. Deployment and Operational Lifecycle

Operating CareLens in a production or staging cloud environment requires executing a disciplined startup and operational lifecycle.

### 28.1 System Startup Sequence
1. **Network Infrastructure:** Establish Azure Virtual Network, Subnets, and Network Security Groups.
2. **Data Stores:** Start MongoDB StatefulSet (`rs0`) and Queue Redis StatefulSet (`queue-redis`). Verify persistent volume claim bindings.
3. **Database Migrations:** Execute the database migration job (`services/core-api/migrations/`) to establish `$jsonSchema` collection validators, custom database roles (`carelensApplication`), and audit immutability permissions.
4. **Cache Services:** Launch Cache Redis deployment (`cache-redis`).
5. **Machine Learning Service:** Launch ML Service deployment (`ml-service`), verifying model artifact initialization at `/health`.
6. **Background Worker:** Launch Worker deployment (`worker`), verifying connection to Queue Redis and MongoDB.
7. **Core API:** Launch Core API deployment (`core-api`), verifying `/healthz` and `/readyz`.
8. **Ingress & Edge:** Configure NGINX Ingress TLS secrets, bind Cloudflare Tunnel, and deploy the Vercel frontend bundle.

### 28.2 Safe Teardown and Restart
- **Safe Graceful Shutdown:** Pods handle `SIGTERM` signals with a 30-second grace period. The Core API stops accepting new HTTP connections, waits for in-flight requests to complete, flushes BullMQ connections, and disconnects Mongoose cleanly.
- **Preserving State:** To prevent catastrophic data loss, never execute `docker compose down -v` or delete Kubernetes PersistentVolumeClaims (`mongodb-data`, `queue-redis-data`). Application container updates must replace stateless binaries only, preserving persistent database volumes across deployments.

---

## 29. Repository Structure Reference

The CareLens repository is organized as a clean, modular monorepo cleanly separating frontend clients, backend microservices, infrastructure manifests, shared packages, and automated test harnesses.

| Directory / File Path | Subsystem | Purpose & Main Responsibilities | Key Technologies |
| :--- | :--- | :--- | :--- |
| `frontend/` | Frontend | React 19 single-page application source code. Contains route declarations, feature modules (patient, doctor, admin), accessible design system tokens, and `openapi-fetch` API client wrappers. | React 19, TypeScript, Vite 6, CSS Tokens |
| `frontend/src/app/` | Frontend | Core application routing (`router.tsx`), route guard boundaries (`ProtectedRoute.tsx`), and error boundary fallbacks (`RouteError.tsx`). | React Router v7 |
| `frontend/src/features/` | Frontend | Domain workspaces: `patient/` (questionnaires & reports), `doctor/` (shared worklists & outcomes), `admin/` (audit & system health). | React, TypeScript |
| `frontend/src/shared/` | Frontend | Shared client utilities: `api/client.ts` (type-safe fetch client with auto-refresh), `auth/session.ts` (in-memory token store), `runtime-config.ts`. | openapi-fetch, TypeScript |
| `frontend/src/design/` | Frontend | Accessible design system: `Button.tsx`, `Card.tsx`, `RiskBadge.tsx`, `tokens.css`, `motion.ts`. | Vanilla CSS, Tokens |
| `services/core-api/` | Backend | Main HTTP REST API service. Handles authentication, routing, MongoDB persistence, BullMQ enqueuing, Redis caching, and rate limiting. | Node.js 22, Express 5, Mongoose |
| `services/core-api/src/auth/` | Backend | Security & identity: Google OIDC provider, JWT token issuance (`jose`), refresh session rotation, scoped doctor tokens, and Argon2id hashing. | jose, Argon2id, OIDC |
| `services/core-api/src/cache/`| Backend | Caching architecture: `report-cache.ts` providing Redis stampede mitigation with distributed locking (`SET NX PX`) and epoch invalidation. | ioredis, Lua |
| `services/core-api/src/data/` | Backend | Data access layer: `models.ts` declaring Mongoose schemas, indexes, and BSON validators; `connect.ts` managing DB connections. | Mongoose, MongoDB 7 |
| `services/core-api/src/http/` | Backend | Express HTTP layer: `app.ts` (app builder & middleware), `routes/` (auth, patient, doctor, admin), `metrics.ts` (Prometheus), `rate-limit.ts`. | Express 5, OpenAPI Validator |
| `services/core-api/src/queue/`| Backend | Queue publishers: `scoring-queue.ts` wrapping BullMQ queue producers for asynchronous worker job dispatch. | BullMQ, Redis |
| `services/core-api/src/notifications/`| Backend | In-app notification dispatcher and SMTP email adapter (`email-adapter.ts`). | Nodemailer, TypeScript |
| `services/core-api/openapi/` | API Spec | Source-of-truth OpenAPI 3.1 contract (`openapi.yaml`) defining all 31 endpoints, schemas, parameters, and security definitions. | OpenAPI 3.1, YAML |
| `services/core-api/migrations/`| Database | Automated migration scripts provisioning `$jsonSchema` validators, custom roles, and database-level audit immutability permissions. | JavaScript, MongoDB |
| `services/worker/` | Worker | Asynchronous background processing worker. Consumes BullMQ jobs, computes FINDRISC scores, calls ML service, and upserts predictions. | Node.js 22, BullMQ, TypeScript |
| `services/worker/src/scoring/`| Worker | Clinical screening algorithms: `findrisc.ts` implementing the validated 8-factor Finnish Diabetes Risk Score algorithm. | TypeScript |
| `services/worker/src/ml/` | Worker | Machine learning integration: `client.ts` executing REST inference calls wrapped in `circuit-breaker.ts` (closed/open/half-open). | TypeScript |
| `services/ml-service/` | ML Service | Python machine learning microservice. FastAPI application serving Logistic Regression model inference and automated canary evaluation. | Python 3.12, FastAPI, Scikit-Learn |
| `services/ml-service/src/main/python/carelens_ml/`| ML Service | ML core modules: `app.py` (FastAPI endpoints), `models.py` (pipelines), `canary.py` (canary controller), `training.py` (model training). | Pandas, Scikit-Learn |
| `packages/shared/` | Shared | Shared cross-service TypeScript package: exports `writeLog` structured JSON logger and common role types. | TypeScript |
| `infra/docker/` | Docker | Container infrastructure: `node-service.Dockerfile` (multi-stage build for API and Worker), `docker-compose.yml`, MongoDB replica set init. | Docker, Compose |
| `infra/k8s/base/` | Kubernetes | Base Kustomize manifests: `workloads.yaml`, `ingress.yaml`, `configmap.yaml`, `namespace.yaml`, `network-policies.yaml`. | Kubernetes, Kustomize |
| `infra/k8s/overlays/` | Kubernetes | Environment-specific Kustomize overlays: `dev/`, `staging/` (with Azure demo patches and ACR images), `prod/`. | Kubernetes, Kustomize |
| `infra/k8s/monitoring/` | Monitoring | Prometheus deployment (`prometheus.yaml`), Grafana deployment (`grafana.yaml`), and alert rules (`alerts.yaml`). | Prometheus, Grafana |
| `infra/k8s/addons/` | Addons | Cluster extensions: `cloudflare-tunnel/` (zero-trust gateway) and `demo-data/` (synthetic data seed jobs). | cloudflared, K8s |
| `infra/monitoring/grafana/`| Monitoring | Grafana provisioning files: `datasources/prometheus.yml`, `dashboards/provider.yml`, `carelens-overview.json`. | Grafana JSON |
| `.github/workflows/` | CI/CD | GitHub Actions CI workflows: `ci.yml` (lint/test/build), `docker-build.yml` (container matrix), `kubernetes-check.yml` (kubeconform). | YAML, GitHub Actions |
| `docs/adr/` | Docs | 20 Architectural Decision Records documenting decisions (ADR-0001 through ADR-0020). | Markdown |
| `docs/runbooks/` | Ops | Operational runbooks: `observability.md` (metrics triage) and `rollback.md` (incident recovery). | Markdown |
| `scripts/` | Tooling | Operational scripts: `backup-restore-demo.ps1` (MongoDB drills), `seed-local.mjs` (synthetic personas), `smoke-local.mjs`. | PowerShell, Node.js |
| `tests/` | Testing | Automated test suites: `unit/` (auth, circuit-breaker, findrisc), `integration/` (Testcontainers), `api-e2e/`, `load/` (k6). | node:test, Testcontainers |
| `vercel.ts` | Deployment | Vercel deployment specification: build commands, edge security headers, and same-origin reverse-proxy rewrites to Azure API. | TypeScript, Vercel |

---

## 30. API Reference

### 30.1 Authentication & Authorization Endpoints
All authenticated endpoints require an `Authorization: Bearer <token>` header, where `<token>` is the short-lived JWT access token issued at login or refresh.

#### 1. Initiate Login
- **Endpoint:** `GET /api/v1/auth/login`
- **Query Parameters:**
  - `response_mode` (optional): `'popup' | 'json'` (default: `'json'`)
  - `mock_role` (optional): `'patient' | 'doctor' | 'admin'` (local/dev testing only)
- **Response:** `302 Redirect` to authorization URL with an encrypted `carelens_trans` state cookie.

#### 2. Auth Callback
- **Endpoint:** `GET /api/v1/auth/callback`
- **Query Parameters:** `code` (string), `state` (string)
- **Response (`200 OK`):**
  ```json
  {
    "accessToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
    "userId": "673abc1234567890abcdef12",
    "role": "patient"
  }
  ```
- **Set-Cookie:** `carelensRefresh=<hash>; HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth; Max-Age=604800`

#### 3. Refresh Access Token
- **Endpoint:** `POST /api/v1/auth/refresh`
- **Cookie Required:** `carelensRefresh`
- **Response (`200 OK`):** Returns fresh `accessToken`. Re-issues rotated `carelensRefresh` cookie.

#### 4. Logout
- **Endpoint:** `POST /api/v1/auth/logout`
- **Response (`204 No Content`):** Invalidates refresh token family in MongoDB and clears cookie.

### 30.2 Patient Operations

#### 5. Submit Health Questionnaire
- **Endpoint:** `POST /api/v1/patient/questionnaires`
- **Headers:** `Authorization: Bearer <accessToken>`, `Idempotency-Key: <UUID>`
- **Request Body (`FindriscResponses`):**
  ```json
  {
    "responses": {
      "ageYears": 42,
      "bmi": 26.8,
      "waistCm": 84,
      "sex": "female",
      "activity30MinDaily": false,
      "fruitVegetablesDaily": true,
      "antihypertensiveTreatment": false,
      "historyHighGlucose": false,
      "familyHistoryDiabetes": "second_degree"
    }
  }
  ```
- **Response (`202 Accepted`):**
  ```json
  {
    "questionnaireId": "673cde9876543210fedcba98",
    "status": "pending"
  }
  ```

#### 6. Retrieve Structured Report
- **Endpoint:** `GET /api/v1/patient/reports/{predictionId}`
- **Headers:** `Authorization: Bearer <accessToken>`
- **Response (`200 OK`):**
  ```json
  {
    "predictionId": "673f123456789abcdef01234",
    "basicScore": 0.2692,
    "mlScore": 0.2840,
    "scoreSource": "ml_refined",
    "riskBand": "slightly_elevated",
    "modelVersion": "carelens-logreg-v1",
    "factors": [
      "FINDRISC total 7/26 (slightly elevated)",
      "waist circumference exceeds recommended guideline (84 cm)",
      "physical activity below 30 minutes daily",
      "second-degree family history of diabetes"
    ],
    "explanation": "Your responses indicate slightly elevated risk. Increasing daily physical activity and maintaining high vegetable intake are strong protective factors.",
    "disclaimer": "This assessment is a preliminary risk screening tool based on the Finnish Diabetes Risk Score (FINDRISC). It is designed to assist your healthcare provider and does not constitute a definitive medical diagnosis or treatment plan."
  }
  ```

#### 7. Grant Doctor Sharing Consent
- **Endpoint:** `POST /api/v1/patient/consents`
- **Request Body:**
  ```json
  {
    "doctorId": "673doc1234567890abcdef34",
    "predictionId": "673f123456789abcdef01234",
    "expiresInDays": 7
  }
  ```
- **Response (`201 Created`):**
  ```json
  {
    "consentId": "673con567890abcdef123456",
    "patientId": "673pat1234567890abcdef12",
    "doctorId": "673doc1234567890abcdef34",
    "doctorName": "Dr. Mehta Demo",
    "predictionId": "673f123456789abcdef01234",
    "scope": "report:read",
    "expiresAt": "2026-11-28T02:00:00.000Z",
    "revoked": false,
    "revokedAt": null
  }
  ```

#### 8. Revoke Consent Immediately
- **Endpoint:** `POST /api/v1/patient/consents/{consentId}/revoke`
- **Response (`200 OK`):** Returns updated consent with `revoked: true` and `revokedAt: <timestamp>`.

### 30.3 Doctor Operations

#### 9. Query Shared Patient Worklist
- **Endpoint:** `GET /api/v1/doctor/shared-patients?limit=50`
- **Headers:** `Authorization: Bearer <accessToken>`
- **Response (`200 OK`):** Returns array of active patient sharing grants with patient names and prediction IDs.

#### 10. Issue Scoped Report Token
- **Endpoint:** `POST /api/v1/doctor/reports/{predictionId}/access`
- **Headers:** `Authorization: Bearer <accessToken>`
- **Response (`200 OK`):**
  ```json
  {
    "accessToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.scoped...",
    "expiresIn": 300,
    "purpose": "report:read"
  }
  ```

#### 11. Read Decrypted Report (Scoped Token)
- **Endpoint:** `GET /api/v1/doctor/reports/{predictionId}`
- **Headers:** `Authorization: Bearer <ScopedReportToken>`
- **Response (`200 OK`):** Returns clinical report details. If consent was revoked, returns `409 Conflict`.

#### 12. Record Clinical Finding
- **Endpoint:** `POST /api/v1/doctor/outcomes`
- **Request Body:**
  ```json
  {
    "predictionId": "673f123456789abcdef01234",
    "patientId": "673pat1234567890abcdef12",
    "actualOutcome": "pre_diabetes_screening_negative_lifestyle_counseling_provided"
  }
  ```
- **Response (`201 Created`):** `{ "outcomeId": "673out...", "confirmedAt": "2026-11-21T..." }`

---

## 31. Infrastructure Reference

### 31.1 Application Services (Kubernetes)

| Service Name | Namespace | Internal Cluster DNS | Port | Type | Deployment Kind | Replicas |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `core-api` | `carelens` | `core-api.carelens.svc.cluster.local` | `3000` | ClusterIP | Deployment | 2 |
| `worker` | `carelens` | `worker.carelens.svc.cluster.local` | `9464` | ClusterIP | Deployment | 1-2 |
| `ml-service` | `carelens` | `ml-service.carelens.svc.cluster.local` | `8000` | ClusterIP | Deployment | 1-2 |
| `frontend` | `carelens` | `frontend.carelens.svc.cluster.local` | `80` | ClusterIP | Deployment | 1 |
| `mongodb` | `carelens` | `mongodb.carelens.svc.cluster.local` | `27017`| ClusterIP | StatefulSet | 1 (rs0) |
| `queue-redis`| `carelens` | `queue-redis.carelens.svc.cluster.local`| `6379` | ClusterIP | StatefulSet | 1 (AOF) |
| `cache-redis`| `carelens` | `cache-redis.carelens.svc.cluster.local`| `6379` | ClusterIP | Deployment | 1 (RAM) |
| `prometheus` | `monitoring`| `prometheus.monitoring.svc.cluster.local`| `9090` | ClusterIP | Deployment | 1 |
| `grafana` | `monitoring`| `grafana.monitoring.svc.cluster.local` | `3000` | ClusterIP | Deployment | 1 |

### 31.2 Verified Network Endpoints

| Environment | Purpose | Target URL / Address | Access Method |
| :--- | :--- | :--- | :--- |
| **Edge / Global** | Patient & Doctor Frontend | `https://carelens.example.com` | Public HTTPS via Vercel Edge |
| **Edge / Global** | API Endpoint (Rewritten) | `https://carelens.example.com/api/*` | Vercel Same-Origin Edge Rewrite |
| **Edge / Global** | API Documentation | `https://carelens.example.com/docs` | Public Swagger UI |
| **Azure Ingress**| Direct Ingress Origin | `https://<azure-ingress-domain>/api/*`| Azure NGINX Ingress / Cloudflare Tunnel |
| **Cluster Pod** | Liveness Probe | `http://127.0.0.1:3000/healthz` | Kubernetes Kubelet Probe |
| **Cluster Pod** | Readiness Probe | `http://127.0.0.1:3000/readyz` | Kubernetes Kubelet Probe |
| **Cluster Pod** | Core API Metrics | `http://core-api:3000/metrics` | Internal Prometheus Scraper |
| **Cluster Pod** | Worker Metrics | `http://worker:9464/metrics` | Internal Prometheus Scraper |
| **Cluster Pod** | ML Service Metrics | `http://ml-service:8000/metrics` | Internal Prometheus Scraper |
| **Local Port-Fwd**| Grafana Dashboard Access | `http://localhost:3000` (`kubectl port-forward svc/grafana 3000:3000 -n monitoring`) | Operator Port-Forward |
| **Local Port-Fwd**| Prometheus TSDB Console | `http://localhost:9090` (`kubectl port-forward svc/prometheus 9090:9090 -n monitoring`) | Operator Port-Forward |

---

## 32. Technical Design Decisions and Rationale

The architecture of CareLens reflects pragmatic, evidence-based engineering trade-offs:

1. **Why TypeScript and Node.js for Backend?**
   - *Rationale:* Node.js 22 provides world-class asynchronous I/O event looping, perfect for high-concurrency API gateways coordinating network operations. TypeScript guarantees strict end-to-end type safety shared directly with the frontend through generated OpenAPI types.
2. **Why React 19 and Vite for Frontend?**
   - *Rationale:* React 19's virtual DOM and concurrent rendering provide responsive form interactions and real-time validation. Vite 6 eliminates slow bundler build times and compiles lean Rollup production chunks. Zero-runtime CSS tokens avoid JavaScript styling overhead.
3. **Why MongoDB 7.0 for the Database?**
   - *Rationale:* Medical screening questionnaires are inherently hierarchical and document-oriented. MongoDB provides native JSON document storage, dynamic schema evolution via `$jsonSchema` validators, fast compound indexing, and database-level role privilege isolation.
4. **Why Separate Queue Redis from Cache Redis? (ADR-0009)**
   - *Rationale:* Queue durability requires `noeviction` and disk persistence (AOF); cache optimization requires `allkeys-lru` and volatile memory. Combining both on a single Redis instance leads to catastrophic race conditions where high cache volume causes Redis to evict uncompleted background jobs. Separating them guarantees complete operational fault isolation.
5. **Why an In-Memory Access Token with HttpOnly Cookie Rotation? (ADR-0004)**
   - *Rationale:* Storing tokens in `localStorage` exposes them to XSS theft; storing access tokens in cookies exposes them to CSRF vulnerabilities. CareLens isolates access tokens strictly in JavaScript closures (in-memory) while keeping the refresh token in an encrypted, HttpOnly, SameSite=Strict cookie with family-based reuse detection.
6. **Why Scoped Doctor Tokens? (ADR-0005)**
   - *Rationale:* Prevents physician credential over-privilege. If a doctor's account is compromised, the attacker cannot dump patient records wholesale; report access requires individual cryptographic token exchanges bound to active, verifiable patient consents.
7. **Why Asynchronous Scoring with BullMQ? (ADR-0001)**
   - *Rationale:* Synchronously executing mathematical algorithms and network-bound ML inference inside the HTTP request loop increases API latency and creates thread contention. Enqueuing via BullMQ guarantees sub-50ms HTTP responses and ensures failed inferences can be retried automatically without failing the user experience.
8. **Why Circuit Breakers and Fallback Scoring?**
   - *Rationale:* Machine learning models are inherently more fragile than deterministic code. If the ML service runs out of memory or crashes, patients and doctors must not see a broken screen. The circuit breaker catches failures and falls back immediately to the clinically validated FINDRISC score.

---

## 33. Current Implementation Status

To maintain rigorous transparency, every architectural capability in CareLens is classified by its verified implementation status:

| Architectural Capability | Subsystem | Status | Verification Evidence in Repository |
| :--- | :--- | :--- | :--- |
| **FINDRISC Baseline Scoring** | Worker | **Implemented & Verified** | `services/worker/src/scoring/findrisc.ts` tested in `tests/unit/findrisc.test.ts`. Full points 0-26 logic. |
| **Asynchronous BullMQ Pipeline** | API & Worker | **Implemented & Verified** | `scoring-queue.ts` & `worker.ts` verified with real containers in `tests/integration/worker-pipeline.test.ts`. |
| **OIDC / Google OAuth PKCE** | Core API | **Implemented & Verified** | `auth-service.ts` & `oidc-provider.ts` verified in `tests/integration/auth-popup.test.ts` & `tests/unit/auth.test.ts`. |
| **Refresh Rotation & Reuse Detection**| Core API | **Implemented & Verified** | `refresh-sessions.ts` verified in `tests/integration/auth-sessions.test.ts`. Family-based revocation active. |
| **Scoped Doctor Tokens (300s)** | Core API | **Implemented & Verified** | `scoped-report-tokens.ts` & `scoped-report-middleware.ts` verified in `tests/api-e2e/patient-doctor-journey.test.ts`. |
| **Immediate Consent Revocation** | Core API | **Implemented & Verified** | `patient.ts` & `doctor.ts` re-evaluating MongoDB consent on read verified in `tests/api-e2e/patient-doctor-journey.test.ts`. |
| **Database Audit Immutability** | Database | **Implemented & Verified** | MongoDB custom role with `['find', 'insert']` privileges verified in `tests/integration/audit-immutability.test.ts`. |
| **Redis Stampede Cache Locking** | Core API | **Implemented & Verified** | `ReportReadCache` with `SET NX PX` and Lua script verified in `tests/integration/report-cache.test.ts`. |
| **ML Circuit Breaker & Fallback**| Worker | **Implemented & Verified** | `circuit-breaker.ts` & `client.ts` verified in `tests/unit/circuit-breaker.test.ts` & `tests/integration/ml-service.test.ts`. |
| **ML In-Process Canary Controller** | ML Service | **Implemented & Verified** | `canary.py` with 5-step ramp and rollback thresholds verified in `services/ml-service/tests/test_canary_controller.py`. |
| **Vercel Edge Rewrite Deployment** | Frontend | **Implemented & Verified** | `vercel.ts` declaring build command, security headers, and `/api/*` reverse-proxy rewrite rules. |
| **Multi-Stage Non-Root Docker** | Docker | **Implemented & Verified** | `infra/docker/node-service.Dockerfile` compiling TypeScript and running under `USER node` (UID 1000). |
| **Kubernetes Declarative Base** | K8s Base | **Implemented & Verified** | `infra/k8s/base/` validated via `kubeconform` in `.github/workflows/kubernetes-check.yml`. |
| **Prometheus Metrics & Alerts** | Monitoring | **Implemented & Verified** | `metrics.ts`, `observability.ts`, `prometheus.yaml`, and 4 alert rules in `infra/k8s/monitoring/alerts.yaml`. |
| **Grafana Dashboard Provisioning**| Monitoring | **Implemented & Verified** | `grafana.yaml` mounting `carelens-overview.json` with 8 operational panels. |
| **Azure AKS Staging Cluster State**| Cloud / AKS | **Configured & Deployed** | Confirmed via `carelens-kubernetes-backup.yaml` and `carelens-config-backup.yaml` in India South Central region. |
| **Cloudflare Zero-Trust Tunnel** | Addon / Ingress | **Configured & Verified** | Manifests in `infra/k8s/addons/cloudflare-tunnel/` validated by `kubeconform`. |
| **Automated CD ACR Image Push** | GitHub Actions | **Configured (Manual Trigger)**| CI tests Docker builds; automated continuous push on git tag is configured via manual release scripts (`scripts/`). |

---

## 34. Limitations and Future Improvements

While CareLens provides a robust, enterprise-grade architecture, several engineering enhancements remain on the future development roadmap:

1. **Client-Side Field-Level Encryption (FLE):** Currently, patient data is protected in transit (TLS 1.3) and at rest (Azure BitLocker/AES-256 disk encryption). Implementing MongoDB Client-Side Field-Level Encryption (CSFLE) with Azure Key Vault integration would cryptographically encrypt sensitive patient responses before they leave the Node.js memory space.
2. **Multi-Region Database High Availability:** MongoDB currently operates as a single-node replica set (`rs0`) in staging. Upgrading to a distributed 3-node replica set spanning multiple Azure Availability Zones will ensure zero downtime during underlying hardware failure.
3. **Automated CD Pipeline to AKS:** Currently, GitHub Actions tests Docker image compilation and validates manifests, while cluster deployments are managed via controlled operational scripts. Transitioning to GitOps using ArgoCD or Flux would provide fully declarative, automated cluster synchronization directly from Git commits.
4. **Bi-Directional EHR Integration (FHIR / HL7):** CareLens currently operates as an independent portal. Integrating HL7 FHIR (Fast Healthcare Interoperability Resources) APIs would allow CareLens to ingest patient demographics directly from hospital Electronic Health Record (EHR) systems like Epic or Cerner, and automatically push structured screening reports directly into clinical chart records.

---

## 35. Conclusion

CareLens demonstrates a complete, cohesive, modern software engineering realization of pre-consultation digital clinical workflows. By systematically identifying the operational bottleneck of outpatient medical consultations—repetitive, rushed administrative data collection—the platform creates tangible real-world value for both patients and healthcare providers.

From an architectural standpoint, CareLens adheres to the highest standards of cloud-native design:
- It eliminates monolithic dependencies by establishing clean boundaries between its React 19 frontend, Node.js 22 Core API, BullMQ asynchronous worker, and Python 3.12 ML service.
- It guarantees patient data sovereignty through cryptographic token scoping, database-enforced audit immutability, and instant consent revocation.
- It achieves high resilience through Redis distributed caching, multi-stage circuit breakers, and automatic fallback to validated clinical scoring.
- It ensures operational stability through automated Kubernetes orchestration on Azure AKS, native Prometheus metrics, multi-severity alerting, and file-provisioned Grafana dashboards.

CareLens proves that modern cloud infrastructure, thoughtful security boundaries, and objective clinical algorithms can unite to create a secure, accessible, and profoundly impactful healthcare platform—restoring dignity to the consultation room and returning the doctor's focus to where it matters most: **the human patient.**

---

## Completeness & Verification Audit Matrix

*(Generated in accordance with Overriding Instruction 9: Exhaustive Autonomous Project Discovery)*

| Discovered Subsystem | Primary Repository Source Files | Documented Architectural Details | Implementation Status | Verification Status |
| :--- | :--- | :--- | :--- | :--- |
| **Frontend Architecture** | `frontend/src/App.tsx`, `router.tsx`, `ProtectedRoute.tsx`, `features/`, `tokens.css` | React 19 SPA, Vite 6, route guards, design system tokens, accessible RiskBadge. | Implemented | Verified against source files & tests. |
| **API Client & Auth Store** | `frontend/src/shared/api/client.ts`, `auth/session.ts`, `AuthSessionProvider.tsx` | openapi-fetch interceptor, in-memory JWT storage, 401 transparent refresh replay. | Implemented | Verified against unit & integration tests. |
| **Backend Core Runtime** | `services/core-api/src/server.ts`, `http/app.ts`, `http/metrics.ts` | Express 5, correlation ID tracking, Prometheus middleware, OpenAPI validator. | Implemented | Verified against app initialization code. |
| **Identity & Tokens** | `services/core-api/src/auth/` (`access-tokens.ts`, `refresh-sessions.ts`, `scoped-report-tokens.ts`) | Google OIDC, PKCE, 15m in-memory JWT, HttpOnly refresh rotation, 300s scoped doctor token. | Implemented | Verified in `tests/unit/auth.test.ts` & e2e. |
| **Database Architecture** | `services/core-api/src/data/models.ts`, `migrations/` | 10 Mongoose schemas, compound indexes, strict $jsonSchema, custom role audit immutability. | Implemented | Verified in migration scripts & e2e tests. |
| **Redis Dual Architecture** | `cache/report-cache.ts`, `http/rate-limit.ts`, `queue/scoring-queue.ts` | Dedicated queue Redis (noeviction/AOF) vs cache Redis (allkeys-lru), SET NX PX lock. | Implemented | Verified in ADR-0009, ADR-0016, and cache tests. |
| **Worker Pipeline** | `services/worker/src/worker.ts`, `scoring/findrisc.ts` | BullMQ worker, 8-factor FINDRISC calculation (0..26 pts), dead-letter queues, cron rescore. | Implemented | Verified in `tests/integration/worker-pipeline.test.ts`. |
| **Machine Learning Service** | `services/ml-service/src/main/python/carelens_ml/` (`app.py`, `models.py`, `canary.py`) | FastAPI, Scikit-Learn Logistic Regression, UCI dataset, 5-step canary controller. | Implemented | Verified in Python unit & canary tests. |
| **Worker ML Resilience** | `services/worker/src/ml/client.ts`, `circuit-breaker.ts` | 3-state CircuitBreaker (closed/open/half-open), fallback to basic score on ML failure. | Implemented | Verified in `tests/unit/circuit-breaker.test.ts`. |
| **OpenAPI & Swagger** | `services/core-api/openapi/openapi.yaml`, `http/app.ts` | 31 verified routes, 13 schemas, Bearer & Scoped security schemes, /docs endpoint. | Implemented | Verified via YAML parsing & route inspection. |
| **Docker Multi-Stage** | `infra/docker/node-service.Dockerfile`, `ml-service/Dockerfile` | 3-stage Node build (dist + lean prod deps), UID 1000 non-root, model baking in ML. | Implemented | Verified in Dockerfiles and GitHub CI. |
| **Kubernetes Base & Overlays**| `infra/k8s/base/`, `overlays/staging/`, `addons/` | Deployments, StatefulSets, PVCs, Ingress rate limits, Cloudflare Tunnel, Kustomize. | Implemented | Verified via kubeconform validation workflow. |
| **Azure AKS Infrastructure** | `carelens-kubernetes-backup.yaml`, `carelens-config-backup.yaml` | AKS India South Central cluster state, Standard_D4s VMs, Azure Container Registry. | Deployed / Verified | Verified against live cluster backup export. |
| **GitHub Actions CI/CD** | `.github/workflows/ci.yml`, `docker-build.yml`, `kubernetes-check.yml` | Linting, unit tests, Vite build, 3-image Docker build test, kubeconform validation. | Implemented | Verified in workflow YAML definitions. |
| **Canary & Auto-Rollback** | `services/ml-service/src/main/python/carelens_ml/canary.py`, ADR-0008 | 5%->25%->50%->75%->100% ramp, automated rollback on >1% err, >500ms p95, or >0.25 drift. | Implemented | Verified in canary unit tests & ADR-0008. |
| **Prometheus Monitoring** | `infra/k8s/monitoring/prometheus.yaml`, `alerts.yaml` | prom-client exposition, 15s scrape interval, 4 alerts (APIDown, High5xx, HighLatency, DepDown).| Implemented | Verified in Prometheus manifests. |
| **Grafana Dashboards** | `infra/k8s/monitoring/grafana.yaml`, `carelens-overview.json` | Automated provider provisioning, 8 operational panels (RPS, 5xx, P95, queue, cache, breaker). | Implemented | Verified in Grafana dashboard JSON. |
| **Seeded Demo Data** | `scripts/seed-local.mjs`, `infra/k8s/addons/demo-data/` | Synthetic Riya Demo (patient), Dr. Mehta Demo (doctor), CareLens Admin personas. | Implemented | Verified in seed scripts. |
