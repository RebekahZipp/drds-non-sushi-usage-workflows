# Reaxys proprietary usage normalization

Reconstructed December 11, 2026, from November 24 reference workbooks. This adapter accepts the observed department-by-metric-by-year CSV layout and emits monthly legacy Overview columns. It is not a COUNTER report.

## Run locally

Install openxlsx and readxl. From the repository root, source R/reaxys_normalize.R and call normalize_reaxys(input_dir, output_dir) with local governed directories. Use a fresh output directory each run. Keep original CSVs and optional Reaxys_CELUS_OSU_YYYY.xlsx reference files together in the input directory. The default years are 2025 and 2026; override years as needed. Do not place production inputs or outputs in this repository.

Identical CSV copies are selected once by MD5. Different snapshots, duplicate keys, unknown metrics and invalid counts stop execution. Blank values propagate as missing; months with no mapped values are omitted from Overview but retained in coverage. The two additional export metrics are separate. Reference reconciliation runs only if the reference workbook exists; absence is not a pass. A failed run may leave partial outputs; do not publish them.

## Validation milestone

Native R 4.3.2 on Windows, readxl 1.4.5 and openxlsx 4.2.8: December 11, 2026. All 425 historical comparisons matched (225 for 2025, 200 for 2026); zero discrepancies. This verifies reproduction of reference values, not vendor measurement equivalence or parser acceptance.

## Limitations and release gate

Department aggregation reproduces historical output but distinct users/stations may overlap across departments. Confirm scope and aliases with vendor; do not infer deduplicated institutional users. Search subcategories and export event/record measures are not additive indiscriminately. The two new export metrics are not added to component metrics. The adapter expects the observed input labels, not every possible vendor schema. User/IP sheets are header-only; identifiers and annual unique counts are intentionally blank. Check Excel workbook integrity and CELUS ingestion before release. No automatic upload.

Consult Elsevier Reaxys Usage Statistics Guide, pp. 4–5, 10–12, 16 and 19, for measurement definitions. Vendor guide and actual reports are not redistributed here.

Synthetic regression tests: Rscript tests/test_reaxys_workflow.R. Newly authored tests have not yet been executed.
