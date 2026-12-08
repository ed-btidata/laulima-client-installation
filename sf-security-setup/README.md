# Laulima AI — Least-Privilege Salesforce Security Package (`sf-security-setup`)

This Salesforce DX (API `62.0`) package deploys the exact least-privilege Permission Sets required by Laulima AI's **4-Secret Isolation Model**, eliminating manual click-through setup in Salesforce.

## Security Guarantees
- **Zero `ViewAllData` / Zero `ModifyAllData`**: None of the 4 Permission Sets grant bulk access to customer business records (`Account`, `Contact`, `Opportunity`, `Lead`).
- **Zero Debug Logs**: No Debug Log / `ApexLog` / `TraceFlag` / `DebugLevel` permissions or queries exist anywhere in Laulima AI.
- **Strict Role Separation**: Assign each Permission Set to its own dedicated Integration User with the **`Minimum Access - API Only Integrations`** profile (Salesforce Integration User License).

| Permission Set | Target Org | Dedicated Integration User | Purpose |
|---|---|---|---|
| `Laulima_Prod_ReadOnly` | Production | Integration User A (`env-{slug}-sf-prod-ro-jwt`) | Read-only Setup/Metadata, `SetupAuditTrail`, `/limits`, aggregate license counts (`ApiEnabled`, `ViewSetup`, `ViewRoles`). |
| `Laulima_Prod_Support_Intake` | Production *(optional)* | Integration User B (`env-{slug}-sf-prod-support-jwt`) | Scoped Read/Edit on `Case` (`viewAllRecords=false`, `modifyAllRecords=false`). Governed by Private OWD + Criteria-Based Sharing Rule on your chosen Support Record Type(s). |
| `Laulima_Prod_Release_Deploy` | Production *(optional)* | Integration User C (`env-{slug}-sf-prod-release-jwt`) | Isolated Production metadata deployment via `ci/sf-prod-release.sh` ONLY after Admin approval + SHA-256 checksum (`ModifyMetadata`, `AuthorApex`, `ManageFlow`). Never accessible to AI agents or web runtime. |
| `Laulima_Sandbox_DevOps` | Sandboxes ONLY | Sandbox Integration User (`env-{slug}-sf-jwt`) | Non-production Dev/QA/UAT Sandbox deployments and Apex test runs for AI Build & QA Agents. |

## Quick Deploy (2 Minutes)

```bash
# 1. Authenticate Salesforce CLI to your Production org (and/or Sandbox)
sf org login web --alias acme-prod --instance-url https://acme.my.salesforce.com
sf org login web --alias acme-dev  --instance-url https://acme--dev.sandbox.my.salesforce.com

# 2. Deploy Read-Only baseline to Production (add --include-support / --include-release if needed)
./sf-security-setup/scripts/deploy-security-package.sh \
  --target-org acme-prod \
  --mode prod

# 3. Deploy Sandbox DevOps Permission Set to your Dev/QA Sandbox
./sf-security-setup/scripts/deploy-security-package.sh \
  --target-org acme-dev \
  --mode sandbox

# 4. Assign each Permission Set to its dedicated Integration User
sf org assign permset --target-org acme-prod --name Laulima_Prod_ReadOnly --on-behalf-of laulima-prod-ro@acme.com
sf org assign permset --target-org acme-dev  --name Laulima_Sandbox_DevOps --on-behalf-of laulima-sbx@acme.com.dev
```
