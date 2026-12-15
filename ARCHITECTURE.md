# Architecture Specification: oenexa-devops

> **Domain:** Platform  
> **Status:** APPROVED & ACTIVE  
> **Classification:** Enterprise Architecture Baseline  

## 1. Domain Purpose & Responsibilities
Enterprise GitOps repository holding all ArgoCD application manifests, Helm charts, CI/CD reusable workflows, and deployment orchestration

## 2. Architectural Boundaries & Invariants
- **Single Responsibility:** oenexa-devops manages exclusively its bounded context.
- **Data Sovereignty:** Exclusively owns its datastore (db_oenexa_devops). Zero cross-service database access.
- **Inter-service Communication:** Strictly via REST/gRPC synchronous APIs or CloudEvents asynchronous message bus.
- **Secret Management:** Dynamically fetched via Vault; zero static credentials.

## 3. Component Architecture & Data Flow
```mermaid
flowchart LR
    Client["Client / API Gateway"] -->|"REST / gRPC"| Service["oenexa-devops"]
    Service -->|"Read/Write"| DB[("Private Datastore")]
    Service -->|"CloudEvents"| Kafka["Kafka / NATS Event Bus"]
```
