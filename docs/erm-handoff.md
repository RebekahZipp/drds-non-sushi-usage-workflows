# ERM handoff

SharePoint holds originals, validation artifacts and import evidence; GitHub holds methods, tests and documentation; RStudio executes; CELUS consolidates; Power BI consumes governed measurements.

Proposed workbook handoff (not an automated integration):

| Object | Evidence |
|---|---|
| Stage_Fact_ERMWorkflowEvent | Run ID, platform, report type, release, period, status, next action |
| Stage_Fact_OperationalEvidence | Source reference, hash, validation results, import batch, script commit |
| Usage_Coverage_Baseline | Before/after month coverage and totals by scope |
| Issues | Conflicts, missing reports, unexpected import changes |
| Change_Log | Approved revisions, previous and new values, reason |

Keep vendor-defined metrics and COUNTER metrics distinct. Preserve institution, reporting scope, release and source provenance. A changed number and a changed measurement are distinct events. Use current governed identifiers and actual workbook schemas before implementing automated publication.
