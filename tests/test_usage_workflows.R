# test_usage_workflows.R
# Runs both workflows against synthetic vendor files in a temporary folder.
# No real usage data, paths or customer IDs. Run from the repository root:
#   Rscript tests/test_usage_workflows.R
suppressPackageStartupMessages({ library(openxlsx); library(readr) })

repo <- normalizePath(".", winslash = "/")
Sys.setenv(USAGE_COMMON = file.path(repo, "R", "usage_common.R"),
           KNOVEL_INSTITUTION_ID = "TEST-0001", DRDS_LIB = tempdir(), USAGE_AS_OF = "2026-12-03")
source(file.path(repo, "R", "usage_common.R"))
pass <- 0
check <- function(ok, what) { if (!isTRUE(ok)) stop("FAILED: ", what, call. = FALSE); pass <<- pass + 1; cat("ok -", what, "\n") }
run <- function(script) {   # run a workflow in a clean environment; return error message or ""
  env <- new.env()
  tryCatch({ suppressMessages(capture.output(sys.source(file.path(repo, "R", script), envir = env))); "" },
           error = function(e) conditionMessage(e))
}

# ---- unit rules -------------------------------------------------------------------
check(due_through("2026-12-03", 15) == "2026-10", "November not due on 3 December")
check(due_through("2026-12-16", 15) == "2026-11", "November due after the 15th")
check(identical(coverage_table(c("2026-02", "2026-03"), "2026-01", "2026-04", "2026-03")$Status,
                c("Missing", "Present", "Present", "Not yet due")), "coverage separates Missing from Not yet due")
check(inherits(try(parse_count(c("1", "")), silent = TRUE), "try-error"), "blank count is an error, not zero")

# ---- TeachingBooks fixtures -------------------------------------------------------
tb <- file.path(tempdir(), "tb"); unlink(tb, recursive = TRUE); dir.create(file.path(tb, "Raw"), recursive = TRUE)
tb_file <- function(name, month, year, vals, inst = "Oklahoma State University") {
  wb <- createWorkbook(); addWorksheet(wb, "Monthly Statistics")
  writeData(wb, 1, data.frame(a = c(NA, NA, inst), b = c(paste("Totals for", month, year), "Investigations", vals[1]),
                              c = c(NA, "Requests", vals[2]), d = c(NA, "Searches", vals[3]), e = c(NA, "Sessions", vals[4])), colNames = FALSE)
  saveWorkbook(wb, file.path(tb, "Raw", name), overwrite = TRUE)
}
tb_file("feb.xlsx", "February", 2026, c(100, 80, 60, 40))
tb_file("mar.xlsx", "March", 2026, c(200, 120, 90, 50))
invisible(file.copy(file.path(tb, "Raw", "mar.xlsx"), file.path(tb, "Raw", "mar copy.xlsx")))
Sys.setenv(TEACHINGBOOKS_ROOT = tb)
e <- run("teachingbooks_consolidate.R")
check(e == "", paste("TeachingBooks passes:", e))
mu <- read_csv(file.path(tb, "Outputs", "TeachingBooks_Monthly_Usage.csv"), show_col_types = FALSE)
check(nrow(mu) == 2 && sum(mu$Investigations) == 100 + 200, "identical copy is not double counted")
sv <- read_csv(file.path(tb, "Outputs", "Validation", "TeachingBooks_Source_Validation.csv"), show_col_types = FALSE)
check(any(grepl("SKIPPED", sv$Status)), "skipped copy is recorded in validation")
cv <- read_csv(file.path(tb, "Outputs", "Validation", "TeachingBooks_Coverage.csv"), show_col_types = FALSE)
check(cv$Status[cv$Month == "2026-01"] == "Missing", "January is Missing, not zero")
tb_file("mar_revised.xlsx", "March", 2026, c(200, 120, 91, 50))
check(grepl("Conflicting", run("teachingbooks_consolidate.R")), "conflicting March values stop publication")
unlink(file.path(tb, "Raw", "mar_revised.xlsx"))
tb_file("bad.xlsx", "April", 2026, c(1, 2, 3, 4), inst = "Another University")
check(grepl("validation failed", run("teachingbooks_consolidate.R")), "wrong institution fails validation")
unlink(file.path(tb, "Raw", "bad.xlsx"))

# ---- Knovel fixtures --------------------------------------------------------------
kn <- file.path(tempdir(), "kn"); unlink(kn, recursive = TRUE); dir.create(file.path(kn, "Raw"), recursive = TRUE); dir.create(file.path(kn, "Script"))
keys <- c("Report_Name", "Report_ID", "Release", "Institution_Name", "Institution_ID", "Metric_Types", "Report_Filters",
          "Report_Attributes", "Exceptions", "Reporting_Period", "Created", "Created_By")
cols9 <- c("Database", "Publisher", "Publisher_ID", "Platform", "Proprietary_ID", "Data_Type", "Access_Method", "Metric_Type", "Reporting_Period_Total")
sample <- matrix("", 16, 10)
sample[1:12, 1] <- keys; sample[1:12, 2] <- c("Platform Usage", "PR_P1", "5", "Sample", "x", "Searches_Platform; Total_Item_Requests", "", "", "", "", "", "")
sample[14, 1:9] <- cols9; sample[14, 10] <- "Jan-25"
sample[15, ] <- c("", "", "", "Knovel", "", "Book", "Regular", "Searches_Platform", "1", "1")
sample[16, ] <- c("", "", "", "Knovel", "", "Book", "Regular", "Total_Item_Requests", "1", "1")
write_csv(as.data.frame(sample), file.path(kn, "Script", "123_Knovel_sample_PR_P1.csv"), col_names = FALSE, na = "")

kn_file <- function(name, start, n, searches, requests, created, inst_id = "TEST-0001") {
  months <- seq(as.Date(start), by = "month", length.out = n)
  end <- seq(months[n], by = "month", length.out = 2)[2] - 1
  meta <- c("Platform Usage", "PR_P1", "5", "Oklahoma State University", inst_id, "Searches_Platform; Total_Item_Requests",
            "Data_Type=Book; Access_Type=Controlled; Access_Method=Regular", " ", "", paste0("Begin_Date=", months[1], "; End_Date=", end), created, "Knovel")
  wb <- createWorkbook(); addWorksheet(wb, "Sheet0")
  writeData(wb, 1, data.frame(keys, meta), colNames = FALSE)
  writeData(wb, 1, t(c("Platform", "Metric_Type", "Reporting_Period_Total")), startRow = 14, colNames = FALSE)
  for (j in seq_len(n)) writeData(wb, 1, months[j], startRow = 14, startCol = 3 + j)
  writeData(wb, 1, t(c("Knovel", "Searches_Platform", sum(searches))), startRow = 15, colNames = FALSE)
  writeData(wb, 1, t(searches), startRow = 15, startCol = 4, colNames = FALSE)
  writeData(wb, 1, t(c("Knovel", "Total_Item_Requests", sum(requests))), startRow = 16, colNames = FALSE)
  writeData(wb, 1, t(requests), startRow = 16, startCol = 4, colNames = FALSE)
  saveWorkbook(wb, file.path(kn, "Raw", name), overwrite = TRUE)
}
kn_file("2026-01-COUNTER_PR_P1_Platform_Usage-T.xlsx", "2025-01-01", 12, rep(10, 12), rep(100, 12), "2026-01-02T00:00:00Z")
kn_file("2026-11-COUNTER_PR_P1_Platform_Usage-T.xlsx", "2026-01-01", 10, 1:10, 11:20, "2026-11-01T21:49:50Z")
invisible(file.copy(file.path(kn, "Raw", "2026-11-COUNTER_PR_P1_Platform_Usage-T.xlsx"), file.path(kn, "Raw", "2026-11-COUNTER_PR_P1_Platform_Usage-T .xlsx")))
Sys.setenv(KNOVEL_ROOT = kn)
e <- run("knovel_publish_celus_PR.R")
check(e == "", paste("Knovel passes:", e))
f26 <- file.path(kn, "Outputs", "CELUS", "Knovel_OSU_PR_2026_CELUS_upload.csv")
b <- readBin(f26, "raw", file.info(f26)$size)
check(identical(b[1:3], as.raw(c(239, 187, 191))) && sum(b == as.raw(10)) == 16, "upload file has BOM and 16 CRLF lines")
x <- read_csv(f26, col_names = FALSE, col_types = cols(.default = "c"), na = character(), show_col_types = FALSE)
check(x[[2]][2] == "PR" && x[[9]][15] == "55" && x[[9]][16] == "155" && ncol(x) == 19, "2026 file: PR alias, totals 55/155, 10 months")
x25 <- read_csv(file.path(kn, "Outputs", "CELUS", "Knovel_OSU_PR_2025_CELUS_upload.csv"), col_names = FALSE, col_types = cols(.default = "c"), na = character(), show_col_types = FALSE)
check(x25[[9]][15] == "120" && x25[[9]][16] == "1200" && x25[[2]][10] == "Begin_Date=2025-01-01; End_Date=2025-12-31", "2025 file: totals and reporting period")
cv <- read_csv(file.path(kn, "Outputs", "Validation", "Knovel_PR_Coverage.csv"), show_col_types = FALSE)
check(cv$Status[cv$Month == "2026-11"] == "Not yet due", "November is Not yet due on 3 December")
sv <- read_csv(file.path(kn, "Outputs", "Validation", "Knovel_PR_Source_Validation.csv"), show_col_types = FALSE)
check(sum(sv$Status == "PASS") == 2 && sum(grepl("SKIPPED", sv$Status)) == 1, "spaced duplicate is skipped")
kn_file("2026-12-COUNTER_PR_P1_Platform_Usage-T.xlsx", "2026-03-01", 1, 99, 13, "2026-12-01T00:00:00Z")
check(grepl("disagree", run("knovel_publish_celus_PR.R")), "revised March value stops publication")
unlink(file.path(kn, "Raw", "2026-12-COUNTER_PR_P1_Platform_Usage-T.xlsx"))
kn_file("other-COUNTER_PR_P1_Platform_Usage-T.xlsx", "2026-01-01", 1, 1, 11, "2026-02-01T00:00:00Z", inst_id = "OTHER")
check(grepl("validation failed", run("knovel_publish_celus_PR.R")), "wrong Institution_ID fails validation")

cat("\nAll", pass, "checks passed.\n")