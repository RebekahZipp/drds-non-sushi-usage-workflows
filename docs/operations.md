# Operational controls

1. Collect untouched vendor originals. Keep corrected reports alongside originals. Record institution, platform, report ID, release, period and retrieval date.
2. Before uploading, export surviving CELUS data and capture coverage by platform, report, release and month. Keep these outside GitHub.
3. Run the provider adapter. Inspect source validation, conflicts and coverage. Missing means overdue; Not yet due means within delivery window; Present means a source exists, not that import succeeded. Explicit zero is distinct from missing.
4. Verify current run output, period totals and scope. Do not combine report families additively or convert proprietary measures into COUNTER by renaming. For revisions, document steward decision and preserve superseded source.
5. Upload manually only after reviewing overlap and replacement behavior. Pause if any unexpected changes occur.
6. Reconcile imported totals and coverage, including months outside the import. Record import batch and exceptions. Do not delete remaining data to force a match.
7. Record evidence in ERM_NO-SUSHI_non-COUNTER and the DRDS ERM Integrated Workbook.

Alexander Street historical recovery is on hold pending scope-aware reconstruction and baseline preservation. No assumption of vendor data loss or verified restoration.
