# DRDS Non-SUSHI Usage Data Workflows

Reproducible R workflows for collecting, cleaning, validating and consolidating manually acquired electronic resource usage data from providers, vendors and publishers.

Non-SUSHI describes collection; COUNTER describes the measurement standard. Preserve native COUNTER and proprietary metrics separately.

| Workflow | Source | Output | Status |
|---|---|---|---|
| Reaxys | Proprietary department CSV | Legacy Overview workbook and QA | Historical reconciliation passed; CELUS testing pending |
| TeachingBooks | Proprietary monthly Excel | Monthly usage CSV | Existing workflow; template publication separate |
| Knovel | Native R5 PR_P1 | Annual PR import-alias CSV | Existing workflow; reconcile CELUS |
| Knovel supplementary | Vendor usage and activity | Separate measures | Pending repository adapter |
| Alexander Street | R5 DR/PR/IR and historical R4 | Historical recovery | In development |
| Mergent Intellect, Ulrichsweb, PressReader | Vendor reports | To be determined | Pending |

## Setup

Clone into a separate local RStudio project, not the SharePoint data directory. Copy R/usage_common.R to the synced library's 04_scripts folder or configure USAGE_COMMON in your local .Renviron. Use .Renviron.example as a guide; never commit real IDs or credentials. Restart R.

```r
install.packages(c("readxl","readr","dplyr","tidyr","lubridate","tibble","openxlsx"))
```

Keep source reports in UsageStats_CELUS/<provider>/Raw/ and outputs in Outputs/. Open the appropriate script in RStudio, review settings, then Source. Knovel requires an official CELUS PR_P1 template in Script/ and its institution ID set locally.

## Monthly workflow

Collect original report → preserve CELUS baseline → run and validate → review → upload manually → reconcile all affected coverage → document.

Missing is not zero. Duplicate copies are skipped; conflicting measurements stop publication. Preserve source report type, release, scope and provenance. Knovel PR is a local CELUS import alias, not proof of compliance. Do not upload stale outputs from failed runs.

See [Operations](docs/operations.md) and [ERM handoff](docs/erm-handoff.md).

## Reaxys

See [workflow and validation](docs/reaxys_workflow.md), [metric crosswalk](docs/reaxys_metric_crosswalk.csv), and [R adapter](R/reaxys_normalize.R). No production reports or identifiers are included.

## Tests

Run from repository root:

```sh
Rscript tests/test_usage_workflows.R
Rscript tests/test_reaxys_workflow.R
```

Tests generate synthetic fixtures locally; no production data or credentials. Test execution is not yet verified for this repository.

## References

- [DRDS Non-SUSHI procedures](https://info.library.okstate.edu/c.php?g=1461419&p=11767407)
- [Succession and Continuity Notes](https://info.library.okstate.edu/c.php?g=1461419&p=10868678)
- [COUNTER Reporting Guide](https://info.library.okstate.edu/COUNTER)
- [OSU Carpentries](https://info.library.okstate.edu/carpentry)
- [Happy Git and GitHub for the useR](https://happygitwithr.com/)
- [The Turing Way](https://book.the-turing-way.org/)

Code only. Original reports, outputs, screenshots, workbooks, customer IDs and credentials remain in governed local/SharePoint storage. See GitHub Issues for outstanding development. No automatic CELUS upload.
