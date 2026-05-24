# TestCursor — SCRUM-7

Salesforce SFDX project for [SCRUM-7](https://achaithra.atlassian.net/browse/SCRUM-7): auto-create a Client Manager Resource Request when a Service Opportunity is inserted.

## Contents

- `docs/SCRUM-7-high-level-design.md` — high-level design
- Apex trigger, handler, service, and tests under `force-app/main/default/`
- `manifest/package.xml` — deploy manifest for SCRUM-7 metadata

## Deploy

```bash
sf project deploy start --manifest manifest/package.xml
```

Requires Certinia PSA (`pse__`) and Opportunity fields `pse__Is_Services_Opportunity__c`, `Project_Start_Date__c`, `Project_End_Date__c`.
