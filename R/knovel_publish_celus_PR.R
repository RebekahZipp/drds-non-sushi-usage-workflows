# knovel_publish_celus_PR.R
# Purpose: turn Knovel native PR_P1 reports into annual CSV files that CELUS accepts
#          through its COUNTER upload, and keep the validation evidence.
# Steward: DRDS. Platform: Knovel (PLT0100). Provider: Elsevier.
# Run:     source("knovel_publish_celus_PR.R") in RStudio. Upload the CSVs to CELUS by hand.
#
# Important:
#   - Report_ID is written as "PR" only because CELUS rejects "PR_P1" in this upload.
#     It is a local import alias. The source stays PR_P1, and a successful upload
#     does not establish COUNTER compliance.
#   - Knovel Monthly Usage and Monthly Activity reports are supplementary. Never relabel
#     their metrics as COUNTER metrics or mix them into these files.
#   - Missing months are never zero-filled. A month not yet delivered is "Not yet due".
#
# Input:   <DRDS_LIB>/UsageStats_CELUS/Knovel/Raw/**/*COUNTER_PR_P1*.xlsx (unchanged originals)
#          One official CELUS PR_P1 sample CSV (file name containing Knovel_sample_PR_P1)
#          in Script/, Scripts/ or Raw/.
# Output:  Outputs/CELUS/Knovel_OSU_PR_<year>_CELUS_upload.csv      upload files (UTF-8 BOM, CRLF, 16 rows)
#          Outputs/Validation/Knovel_PR_Source_Validation.csv       PASS/FAIL per file
#          Outputs/Validation/Knovel_PR_Source_Rows.csv             every month-metric value with its file
#          Outputs/Validation/Knovel_PR_Conflicts.csv               overlapping months with different values
#          Outputs/Validation/Knovel_PR_Coverage.csv                Present / Missing / Not yet due
#
# Requires KNOVEL_INSTITUTION_ID in ~/.Renviron (the Institution_ID printed in the PR_P1 header).
# It is checked against every report but never stored in this script or in GitHub.

# ---- Settings (review each run) ------------------------------------------------
COVERAGE_START <- "2025-01"   # first month published to CELUS
DELIVERY_DAY   <- 15          # Knovel delivers the prior month's report by mid-month
AS_OF          <- as.Date(Sys.getenv("USAGE_AS_OF", as.character(Sys.Date())))  # set USAGE_AS_OF only to rerun a past period
INSTITUTION    <- "Oklahoma State University"
FILTERS        <- "Data_Type=Book; Access_Type=Controlled; Access_Method=Regular"

# ---- Setup ---------------------------------------------------------------------
common <- Sys.getenv("USAGE_COMMON", file.path(Sys.getenv("DRDS_LIB"), "04_scripts", "usage_common.R"))
if (!file.exists(common)) stop("usage_common.R not found: ", common)
source(common)
required_packages(c("readxl", "readr", "dplyr", "tidyr", "lubridate", "tibble"))

INSTITUTION_ID <- Sys.getenv("KNOVEL_INSTITUTION_ID")
if (!nzchar(INSTITUTION_ID)) stop("Set KNOVEL_INSTITUTION_ID in ~/.Renviron (usethis::edit_r_environ()), then restart R.")

root <- project_root("KNOVEL_ROOT", "UsageStats_CELUS", "Knovel")
raw  <- file.path(root, "Raw")
out  <- file.path(root, "Outputs", "CELUS"); qa <- file.path(root, "Outputs", "Validation")
if (!dir.exists(raw)) stop("Raw folder not found: ", raw)
dir.create(out, showWarnings = FALSE, recursive = TRUE)

src <- list_sources(raw, "COUNTER_PR_P1.*\\.xlsx$")
if (!length(src$files)) stop("No native PR_P1 Excel files found in ", raw)
message("Native PR_P1 files: ", length(src$files))

keys    <- c("Report_Name", "Report_ID", "Release", "Institution_Name", "Institution_ID", "Metric_Types",
             "Report_Filters", "Report_Attributes", "Exceptions", "Reporting_Period", "Created", "Created_By")
cols9   <- c("Database", "Publisher", "Publisher_ID", "Platform", "Proprietary_ID", "Data_Type",
             "Access_Method", "Metric_Type", "Reporting_Period_Total")
metrics <- c("Searches_Platform", "Total_Item_Requests")
clean   <- function(x) { x[is.na(x)] <- ""; trimws(x) }

# ---- Official CELUS sample (found by content, not by spelling) ---------------------
folders <- Filter(dir.exists, file.path(root, c("Script", "Scripts", "Raw")))
candidates <- unique(unlist(lapply(folders, list.files, pattern = "\\.csv$", full.names = TRUE,
                                   ignore.case = TRUE, recursive = TRUE), use.names = FALSE))
read_template <- function(f) tryCatch({
  x <- suppressWarnings(readr::read_csv(f, col_names = FALSE, col_types = readr::cols(.default = "c"),
                                        trim_ws = TRUE, show_col_types = FALSE, na = character(), skip_empty_rows = FALSE))
  ok <- nrow(x) >= 16 && ncol(x) >= 10 && identical(as.character(unlist(x[1:12, 1])), keys) &&
        identical(as.character(unlist(x[14, 1:9])), cols9) && identical(x[[2]][2], "PR_P1") &&
        identical(x[[2]][3], "5") && setequal(x[[8]][15:16], metrics)
  if (ok) x else NULL
}, error = function(e) NULL)
valid <- lapply(candidates, read_template)
idx <- which(!vapply(valid, is.null, logical(1)))
if (!length(idx)) stop("No valid CELUS PR_P1 sample. CSV files inspected: ", paste(basename(candidates), collapse = "; "))
named <- idx[grepl("Knovel_sample_PR_P1", basename(candidates[idx]), ignore.case = TRUE)]
if (length(named)) idx <- named
if (length(idx) > 1 && length(unique(unname(tools::md5sum(candidates[idx])))) == 1) idx <- idx[1]
if (length(idx) > 1) stop("More than one valid sample: ", paste(candidates[idx], collapse = "; "))
template <- valid[[idx]]
message("CELUS sample: ", candidates[idx])

# ---- Parse one native PR_P1 report -------------------------------------------------
parse_month <- function(v) {
  d <- if (grepl("^[0-9]+(\\.0+)?$", v)) as.Date(as.numeric(v), origin = "1899-12-30") else
    suppressWarnings(as.Date(lubridate::parse_date_time(v, orders = c("ymd HMS", "ymd", "my", "bY", "by", "mdy"), locale = "C")))
  if (is.na(d)) stop("Unrecognized month header: ", v)
  format(d, "%Y-%m")
}
parse_file <- function(f) {
  x <- readxl::read_excel(f, col_names = FALSE, col_types = "text", .name_repair = "minimal",
                          range = readxl::cell_limits(c(1, 1), c(NA, NA)))  # keep leading and blank rows
  if (nrow(x) < 16 || !identical(clean(x[[1]][1:12]), keys)) stop("Unexpected header layout")
  m <- setNames(clean(x[[2]][1:12]), keys)
  if (m["Report_ID"] != "PR_P1" || m["Release"] != "5" || m["Created_By"] != "Knovel") stop("Not a Knovel PR_P1 Release 5 report")
  if (m["Institution_Name"] != INSTITUTION || m["Institution_ID"] != INSTITUTION_ID) stop("Unexpected institution")
  if (m["Report_Filters"] != FILTERS || m["Exceptions"] != "") stop("Unexpected filters or report exceptions")
  if (!identical(clean(unlist(x[14, 1:3], use.names = FALSE)), c("Platform", "Metric_Type", "Reporting_Period_Total"))) stop("Unexpected column headers")
  heads <- clean(unlist(x[14, 4:ncol(x)], use.names = FALSE)); heads <- heads[heads != ""]
  months <- vapply(heads, parse_month, "", USE.NAMES = FALSE)
  period <- regmatches(m["Reporting_Period"], gregexpr("[0-9]{4}-[0-9]{2}-[0-9]{2}", m["Reporting_Period"]))[[1]]
  if (length(period) != 2) stop("Invalid Reporting_Period")
  if (!identical(months, month_seq(substr(period[1], 1, 7), substr(period[2], 1, 7)))) stop("Month columns differ from Reporting_Period")
  r <- which(clean(x[[2]]) %in% metrics & seq_len(nrow(x)) > 14)
  if (length(r) != 2 || any(clean(x[[1]][r]) != "Knovel")) stop("Unexpected metric rows")
  if (any(clean(x[[1]][seq_len(nrow(x)) > 14 & !seq_len(nrow(x)) %in% r]) != "")) stop("Unexpected extra data rows")
  obs <- dplyr::bind_rows(lapply(r, function(i) {
    v <- parse_count(unlist(x[i, 3 + seq_along(months)], use.names = FALSE))
    if (sum(v) != parse_count(x[[3]][i])) stop("Monthly values do not sum to Reporting_Period_Total")
    tibble::tibble(Month = months, Metric = clean(x[[2]][i]), Value = v, Source = basename(f), Created = unname(m["Created"]))
  }))
  list(meta = m, obs = obs)
}

parsed <- lapply(src$files, function(f) tryCatch(list(result = parse_file(f), error = ""),
                                                 error = function(e) list(result = NULL, error = conditionMessage(e))))
err <- vapply(parsed, `[[`, "", "error")
audit <- tibble::tibble(Source = basename(c(src$files, src$skipped)),
                        Status = c(ifelse(err == "", "PASS", "FAIL"), rep("SKIPPED (identical copy)", length(src$skipped))),
                        Error  = c(err, rep("", length(src$skipped))))
write_qa(audit, qa, "Knovel_PR_Source_Validation.csv")
print(audit, n = Inf)
if (any(audit$Status == "FAIL")) stop("Source validation failed; see Validation/Knovel_PR_Source_Validation.csv. Nothing published.")

# Same report saved under two names with different bytes: allowed only if values agree (checked below).
meta <- dplyr::bind_rows(lapply(parsed, function(p) as.list(p$result$meta[c("Created", "Reporting_Period")])))
meta$Source <- basename(src$files)
same <- dplyr::filter(dplyr::add_count(meta, Created, Reporting_Period), n > 1)
if (nrow(same)) message("Same report saved more than once (archive the extra copy): ", paste(same$Source, collapse = "; "))

obs <- dplyr::bind_rows(lapply(parsed, function(p) p$result$obs))
write_qa(obs, qa, "Knovel_PR_Source_Rows.csv")
u <- dplyr::distinct(dplyr::select(obs, Month, Metric, Value))
conflicts <- dplyr::semi_join(obs, dplyr::filter(dplyr::count(u, Month, Metric), n > 1), by = c("Month", "Metric"))
write_qa(conflicts, qa, "Knovel_PR_Conflicts.csv")

due <- due_through(AS_OF, DELIVERY_DAY)
cov <- coverage_table(unique(u$Month), COVERAGE_START, max(c(last_complete_month(AS_OF), u$Month)), due)
write_qa(cov, qa, "Knovel_PR_Coverage.csv")
if (nrow(conflicts)) { print(conflicts, n = Inf); stop("Overlapping months disagree. Nothing published.") }

# ---- Publish one file per calendar year --------------------------------------------
u <- dplyr::filter(u, Month >= COVERAGE_START)
for (y in sort(unique(substr(u$Month, 1, 4)))) {
  z <- dplyr::filter(u, substr(Month, 1, 4) == y)
  months <- sort(unique(z$Month))
  if (!identical(months, month_seq(min(months), max(months))))
    stop(y, ": a month inside the year is missing; CELUS needs continuous columns. Obtain the report first.")
  wide <- tidyr::pivot_wider(z, names_from = Month, values_from = Value)
  wide <- wide[match(metrics, wide$Metric), c("Metric", months)]
  if (anyNA(wide)) stop(y, ": a metric value is missing")

  # Header values come from the most recently created source report covering this year.
  used <- which(vapply(parsed, function(p) any(p$result$obs$Month %in% months), logical(1)))
  m <- parsed[[used[which.max(rank(vapply(parsed[used], function(p) unname(p$result$meta["Created"]), ""), ties.method = "first"))]]]$result$meta
  end <- seq(as.Date(paste0(max(months), "-01")), by = "month", length.out = 2)[2] - 1
  m["Reporting_Period"] <- paste0("Begin_Date=", min(months), "-01; End_Date=", end)

  n <- 9 + length(months)
  a <- matrix("", 16, n)
  a[, 1:9] <- as.matrix(template[1:16, 1:9]); a[is.na(a)] <- ""
  a[1:12, 2] <- m[keys]
  a[2, 2] <- "PR"                                   # local CELUS import alias; source remains PR_P1
  a[14, 10:n] <- paste0(month.abb[as.integer(substr(months, 6, 7))], "-", substr(months, 3, 4))
  for (i in 1:2) {
    v <- as.numeric(unlist(wide[i, months], use.names = FALSE))
    a[14 + i, 1:8] <- clean(as.character(unlist(template[14 + match(metrics[i], template[[8]][15:16]), 1:8], use.names = FALSE)))
    a[14 + i, 9:n] <- c(sum(v), v)
  }

  target <- file.path(out, paste0("Knovel_OSU_PR_", y, "_CELUS_upload.csv"))
  temp <- tempfile(fileext = ".csv", tmpdir = out)
  readr::write_excel_csv(as.data.frame(a, stringsAsFactors = FALSE), temp, col_names = FALSE, na = "", quote = "needed", eol = "\r\n")
  # Byte checks: UTF-8 BOM, 16 CRLF lines, and an exact round trip of every cell.
  bytes <- readBin(temp, "raw", n = file.info(temp)$size)
  lf <- which(bytes == as.raw(10))
  back <- readr::read_csv(temp, col_names = FALSE, col_types = readr::cols(.default = "c"), na = character(),
                          show_col_types = FALSE, skip_empty_rows = FALSE)
  ok <- identical(bytes[1:3], as.raw(c(239, 187, 191))) && length(lf) == 16 && all(bytes[lf - 1L] == as.raw(13)) &&
        identical(matrix(clean(as.vector(as.matrix(back))), nrow = 16), unname(a))
  if (!ok) { unlink(temp); stop(y, ": written file failed byte checks; nothing published") }
  if (!file.copy(temp, target, overwrite = TRUE)) stop("Unable to write ", target)
  unlink(temp)
  message("Published ", basename(target), " | months: ", length(months),
          " | Searches_Platform: ", sum(unlist(wide[1, months])), " | Total_Item_Requests: ", sum(unlist(wide[2, months])))
}
message("Missing: ", paste(cov$Month[cov$Status == "Missing"], collapse = ", "),
        " | Not yet due: ", paste(cov$Month[cov$Status == "Not yet due"], collapse = ", "),
        "\nUpload to CELUS, then reconcile CELUS values against these files.")