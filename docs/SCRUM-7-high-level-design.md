# High-Level Design: SCRUM-7 — Auto-Create Client Manager Resource Request for Service Opportunities

| Field | Value |
|-------|-------|
| **Jira** | [SCRUM-7](https://achaithra.atlassian.net/browse/SCRUM-7) |
| **Title** | Auto create resource request record for Service Opportunities |
| **Type** | Story |
| **Status** | To Do |
| **Platform** | Salesforce SFDX (`Cursor`, API v66.0) + Certinia PSA (`pse__`) |
| **Author** | — |
| **Last updated** | 2026-05-22 |

---

## JIRA US Number

**SCRUM-7**

---

## Title

Auto create resource request record for Service Opportunities.

---

## Scope

### In scope

- On **insert** of an Opportunity where **`pse__Is_Services_Opportunity__c = true`**, automatically create one **Resource Request** (`pse__Resource_Request__c`) linked to that Opportunity.
- Set **Resource Role** = `Client Manager`.
- Set **Requested Hours** (`pse__SOW_Hours__c`) = **60**.
- Set **Start Date** and **End Date** on the Resource Request from **`Project_Start_Date__c`** and **`Project_End_Date__c`** on the Opportunity.
- Enforce **at most one** Resource Request per Opportunity with role **Client Manager** (automation and manual attempts).
- Implement using **Apex** (trigger + service class) per project standards (`globalrules.md`).

### Out of scope

- Resource Requests for roles other than Client Manager.
- Auto-creation when an existing Opportunity is **updated** to become a Service Opportunity (Jira AC says “created”).
- Staffing, assignment, rate cards, project creation from Opportunity, or changes to Certinia managed package definitions.
- Record-Triggered Flow as the primary orchestrator (Apex owns the path to avoid duplicate automation).

### Source requirement (SCRUM-7 acceptance criteria)

1. Whenever a Service Opportunity is created, automatically create a Resource Request record.
2. The resource role must be Client Manager.
3. Requested Hours = 60 hours.
4. There should be only 1 Resource Request with Client Manager role.

### Confirmed design decisions

| Topic | Decision |
|-------|----------|
| **Service Opportunity** | `Opportunity.pse__Is_Services_Opportunity__c = true` |
| **RR Start / End dates** | `pse__Start_Date__c` = `Project_Start_Date__c`; `pse__End_Date__c` = `Project_End_Date__c` |
| **Implementation** | Apex trigger + `Core_PSA_ResourceRequest_Service` |

---

## Overall Flow Diagram

```mermaid
flowchart TB
    subgraph Trigger["Opportunity After Insert"]
        O[New Opportunity]
        SVC{pse__Is_Services_Opportunity__c = true?}
    end

    subgraph Validate["Core_PSA_ResourceRequest_Service"]
        DATES{Project Start & End populated?}
        RANGE{End >= Start?}
        Q[Query existing Client Manager RR for Opp Ids]
        DUP{Already exists?}
    end

    subgraph Create["DML"]
        RR[Insert pse__Resource_Request__c]
        ERR[addError on Opportunity if validation fails]
    end

    O --> SVC
    SVC -->|No| End1[No action]
    SVC -->|Yes| DATES
    DATES -->|No| ERR
    DATES -->|Yes| RANGE
    RANGE -->|No| ERR
    RANGE -->|Yes| Q --> DUP
    DUP -->|Yes| End2[Skip insert]
    DUP -->|No| RR
    RR --> End3[RR on Opportunity related list]
```

---

## Solution

### 1. Architecture overview

Use a thin **trigger** and a **`_Service`** class for all business logic, following `globalrules.md`:

| Component | Type | Responsibility |
|-----------|------|----------------|
| `Core_PSA_OpportunityTrigger` | Apex trigger | `after insert` on Opportunity; delegate to handler |
| `Core_PSA_OpportunityTriggerHandler` | Apex class | Filter records; invoke service (no business logic) |
| `Core_PSA_ResourceRequest_Service` | Apex class (`with sharing`) | Eligibility, validation, duplicate check, build RR, DML |
| `Core_PSA_ResourceRequest_ServiceTest` | Apex test | 100% coverage; bulk 200+ records |

No Record-Triggered Flow is required for SCRUM-7.

### 2. Eligibility

Process only Opportunities in the **insert** trigger context where:

```
pse__Is_Services_Opportunity__c == true
```

### 3. Pre-insert validation (Opportunity)

Before creating a Resource Request, the service validates each eligible Opportunity:

| # | Rule | On failure |
|---|------|------------|
| 1 | `Project_Start_Date__c` is not null | `addError` on Opportunity |
| 2 | `Project_End_Date__c` is not null | `addError` on Opportunity |
| 3 | `Project_End_Date__c >= Project_Start_Date__c` | `addError` on Opportunity |

**Rationale:** Certinia validation rules require `pse__Start_Date__c` and `pse__End_Date__c` on Resource Request. Failing fast on the Opportunity gives the user a clear fix at creation time.

**Suggested error message:**

> Project Start Date and Project End Date are required and End Date must be on or after Start Date to create the Client Manager Resource Request.

### 4. Uniqueness (AC #4)

Before insert, run one bulk SOQL for all eligible Opportunity Ids:

```sql
SELECT pse__Opportunity__c
FROM pse__Resource_Request__c
WHERE pse__Opportunity__c IN :opportunityIds
  AND pse__Resource_Role__c = 'Client Manager'
```

Store `pse__Opportunity__c` values in a `Set<Id>`. Skip insert for Opportunities already in the set.

**Optional hardening (future):** Custom validation rule or duplicate rule on `(pse__Opportunity__c, pse__Resource_Role__c)` to block manual duplicate Client Manager rows.

### 5. Resource Request field mapping

| Business field | API field | Value |
|----------------|-----------|--------|
| Opportunity | `pse__Opportunity__c` | Opportunity `Id` |
| Resource Role | `pse__Resource_Role__c` | `Client Manager` |
| Requested Hours | `pse__SOW_Hours__c` | `60` |
| Start Date | `pse__Start_Date__c` | `Project_Start_Date__c` |
| End Date | `pse__End_Date__c` | `Project_End_Date__c` |
| Status | `pse__Status__c` | `Draft` (package default) |

### 6. Service method structure (single responsibility, ≤ 25 lines per method)

| Method | Purpose |
|--------|---------|
| `createClientManagerRequests(List<Opportunity> newOpps)` | Public entry from handler |
| `filterServiceOpportunities(List<Opportunity> opps)` | Returns eligible list |
| `validateProjectDates(List<Opportunity> opps)` | Adds errors; returns valid subset |
| `getOppsWithExistingClientManagerRr(Set<Id> oppIds)` | Bulk duplicate query |
| `buildResourceRequests(List<Opportunity> opps, Set<Id> oppsWithRr)` | Builds insert list |
| `insertResourceRequests(List<pse__Resource_Request__c> rrs, Map<Id, Opportunity> oppById)` | DML with try/catch |

### 7. Trigger and handler (conceptual)

**Trigger** — `Core_PSA_OpportunityTrigger` on Opportunity (`after insert` only):

```apex
trigger Core_PSA_OpportunityTrigger on Opportunity (after insert) {
    Core_PSA_OpportunityTriggerHandler.afterInsert(Trigger.new);
}
```

**Handler** — `Core_PSA_OpportunityTriggerHandler`:

```apex
public with sharing class Core_PSA_OpportunityTriggerHandler {
    public static void afterInsert(List<Opportunity> newList) {
        Core_PSA_ResourceRequest_Service.createClientManagerRequests(newList);
    }
}
```

### 8. DML and error handling

- Wrap `insert` in **try/catch** for `DmlException`.
- On row-level failure, use `addError` on the related Opportunity where possible.
- Do not partially retry in the same transaction beyond standard bulk behavior.
- Methods must be **bulkified** (200+ Opportunities per transaction).

### 9. Governor limits and scale

| Concern | Mitigation |
|---------|------------|
| SOQL | One duplicate-check query per transaction |
| DML | Single `insert` list for all new RRs |
| CPU | Minimal logic; no queries in loops |
| Heap | Build lists in memory; no per-record SOQL |

### 10. Deployment artifacts (proposed)

| Artifact | Path |
|----------|------|
| Trigger | `force-app/main/default/triggers/Core_PSA_OpportunityTrigger.trigger` |
| Handler | `force-app/main/default/classes/Core_PSA_OpportunityTriggerHandler.cls` |
| Service | `force-app/main/default/classes/Core_PSA_ResourceRequest_Service.cls` |
| Test | `force-app/main/default/classes/Core_PSA_ResourceRequest_ServiceTest.cls` |
| Meta | `.cls-meta.xml`, `.trigger-meta.xml` |

Extend `TestDataFactory` with helpers for Service Opportunities (PSA flag + project dates) and Resource Requests.

---

## Data Model Changes

### Existing fields used (no new fields required for MVP)

**Opportunity**

| API Name | Type | Purpose |
|----------|------|---------|
| `pse__Is_Services_Opportunity__c` | Checkbox | Identifies Service Opportunity |
| `Project_Start_Date__c` | Date | Maps to RR Start Date |
| `Project_End_Date__c` | Date | Maps to RR End Date |

**pse__Resource_Request__c** (Certinia PSA)

| API Name | Type | Purpose |
|----------|------|---------|
| `pse__Opportunity__c` | Lookup(Opportunity) | Parent link |
| `pse__Resource_Role__c` | Picklist | Value `Client Manager` (exists in metadata) |
| `pse__SOW_Hours__c` | Number | Label *Requested Hours*; set to `60` |
| `pse__Start_Date__c` | Date | Required by package validation |
| `pse__End_Date__c` | Date | Required by package validation |
| `pse__Status__c` | Picklist | Default `Draft` |

### Package validation rules (must satisfy on insert)

| Rule | Requirement |
|------|-------------|
| `pse__Project_Or_Opp_Required` | Opportunity or Project set — satisfied via `pse__Opportunity__c` |
| `pse__start_date_required` | Start Date required |
| `pse__end_date_required` | End Date required |
| `pse__hours_required` | `pse__SOW_Hours__c` not null and ≥ 0 |

### Optional future field

| Object | Field | Type | Purpose |
|--------|-------|------|---------|
| Opportunity | `Client_Manager_RR_Created__c` | Checkbox | Fast idempotency flag (not required if SOQL guard is used) |

---

## Security Design

| Topic | Approach |
|-------|----------|
| **Apex sharing** | `with sharing` on service and handler classes |
| **CRUD** | Running user must have **Create** on `pse__Resource_Request__c` and **Read** on Opportunity fields used |
| **FLS** | Profiles/permission sets grant access to `pse__Is_Services_Opportunity__c`, `Project_Start_Date__c`, `Project_End_Date__c`, and RR fields |
| **Sharing** | Resource Request visibility follows Opportunity and PSA sharing rules |
| **Run-as** | No `without sharing` unless a documented integration-user exception is approved |
| **Audit** | Standard RR history; optional custom log for failed auto-create (future) |

---

## Integration Design

| System | Integration |
|--------|-------------|
| **Certinia PSA (managed)** | Target object `pse__Resource_Request__c`; honor package validation and picklists |
| **Opportunity** | Source of Service flag and project dates; lookup from RR to Opp |
| **Related lists** | Resource Requests on Opportunity layout |
| **PSA UI actions** | Coexists with *Add Resource Requests From Template*; duplicate guard prevents second Client Manager RR |
| **External systems** | None |

---

## Testing strategy

| Layer | Test cases |
|-------|------------|
| **Positive** | Service Opp with project dates → 1 RR, Client Manager, 60 hours, dates match Opp |
| **Negative — not service** | `pse__Is_Services_Opportunity__c = false` → no RR |
| **Negative — dates** | Missing start or end → error on Opp, no RR |
| **Negative — range** | End before Start → error, no RR |
| **Uniqueness** | Pre-existing Client Manager RR → no second RR |
| **Bulk** | 200 Service Opps in one insert → 200 RRs, one duplicate SOQL |
| **DML failure** | Simulated validation failure handled without unhandled exception |

Use `TestDataFactory` extensions for repeatable Opportunity and RR test data.

---

## Implementation phases

| Phase | Deliverable | Size |
|-------|-------------|------|
| **1** | `Core_PSA_ResourceRequest_Service` + unit tests | M |
| **2** | Trigger + handler + integration tests | S |
| **3** | Permission sets / FLS verification | S |
| **4** | UAT with PSA resourcing team | S |

---

## Risks and mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Project dates blank on create | RR insert fails | Validate on Opportunity before DML |
| Manual duplicate Client Manager RR | AC #4 violated | Bulk SOQL guard; optional validation rule later |
| User lacks RR create permission | Silent or partial failure | Permission set for sales/PSA profiles; clear `addError` |
| Bulk data load of Opps | Governor limits | Single-query duplicate check; bulkified service |

---

## Open questions

1. Should **Status** remain `Draft` or be set to `Ready to Staff` on create?
2. Should automation run on **after update** when `pse__Is_Services_Opportunity__c` is set later?
3. Are **Region / Group / Practice** required on RR for Draft records in this org?

---

## Acceptance criteria (traceability)

- [ ] Given a new Opportunity with `pse__Is_Services_Opportunity__c = true` and valid project dates, a Resource Request is created automatically.
- [ ] `pse__Resource_Role__c` = **Client Manager**.
- [ ] `pse__SOW_Hours__c` = **60**.
- [ ] `pse__Start_Date__c` and `pse__End_Date__c` match **Project Start Date** and **Project End Date** on the Opportunity.
- [ ] Given an Opportunity that already has a Client Manager Resource Request, **no second** Client Manager RR is created.
- [ ] Solution is implemented in **Apex**, deployable from SFDX, with **100%** test coverage on service classes.

---

## References

- Jira: [SCRUM-7 — Auto create resource request record for Service Opportunities](https://achaithra.atlassian.net/browse/SCRUM-7)
- Template: `High Level Design Template/HLD template.txt`
- Related: [SCRUM-6 high-level design](SCRUM-6-high-level-design.md)
- Standards: `.cursor/rules/globalrules.md`
- Metadata: `force-app/main/default/objects/Opportunity/`, `force-app/main/default/objects/pse__Resource_Request__c/`
