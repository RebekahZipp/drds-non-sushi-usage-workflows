# teachingbooks_consolidate.R
# Purpose: consolidate TeachingBooks monthly vendor reports into one validated monthly table
#          for CELUS non-COUNTER upload and DRDS usage reporting.
# Steward: DRDS. Platform: TeachingBooks (PLT0159).
# Run:     source("teachingbooks_consolidate.R") in RStudio. Nothing is uploaded automatically.
#
# Input:   <DRDS_LIB>/UsageStats_CELUS/Teaching Books/Raw/*.xlsx (original vendor reports, unchanged)
#          Each report: sheet "Monthly Statistics"; B1 "Totals for <Month> <Year>";
#          B2:E2 Investigations, Requests, Searches, Sessions; A3 institution; B3:E3 counts.
# Output:  Outputs/TeachingBooks_Monthly_Usage.csv        one row per month (upload source)
#          Outputs/Validation/TeachingBooks_Source_Validation.csv  PASS/FAIL per file
#          Outputs/Validation/TeachingBooks_Source_Rows.csv        every parsed value with its file
#          Outputs/Validation/TeachingBooks_Conflicts.csv          months reported with different values
#          Outputs/Validation/TeachingBooks_Coverage.csv           Present / Missing / Not yet due
# Stops before writing Monthly_Usage if any file fails or any month conflicts.

# ---- Settings (review each run) ------------------------------------------------
COVERAGE_START <- "2026-01"   # first month OSU expects TeachingBooks reports
DELIVERY_DAY   <- 15          # vendor normally delivers by this day of the next month (confirm)
AS_OF          <- as.Date(Sys.getenv("USAGE_AS_OF", as.character(Sys.Date())))  # set USAGE_AS_OF only to rerun a past period
INSTITUTION    <- "Oklahoma State University"

# ---- Setup ---------------------------------------------------------------------
common <- Sys.getenv("USAGE_COMMON", file.path(Sys.getenv("DRDS_LIB"), "04_scripts", "usage_common.R"))
if (!file.exists(common)) stop("usage_common.R not found: ", common)
source(common)
required_packages(c("readxl", "readr", "dplyr", "tibble"))

root <- project_root("TEACHINGBOOKS_ROOT", "UsageStats_CELUS", "Teaching Books")
raw  <- file.path(root, "Raw")
out  <- file.path(root, "Outputs"); qa <- file.path(out, "Validation")
if (!dir.exists(raw)) stop("Raw folder not found: ", raw)
dir.create(out, showWarnings = FALSE)

src <- list_sources(raw, "\\.xlsx?$")
if (!length(src$files)) stop("No TeachingBooks reports found in ", raw)
metrics <- c("Investigations", "Requests", "Searches", "Sessions")

# ---- Parse one vendor report ---------------------------------------------------
parse_file <- function(f) {
  x <- readxl::read_excel(f, sheet = "Monthly Statistics", range = "A1:J3", col_names = FALSE,
                          col_types = "text", .name_repair = "minimal")
  heading <- trimws(x[[2]][1])
  if (is.na(heading) || !grepl("^Totals for [A-Za-z]+ [0-9]{4}$", heading)) stop("Unexpected month heading")
  parts <- strsplit(sub("^Totals for ", "", heading), " ")[[1]]
  month <- match(tolower(parts[1]), tolower(month.name))
  if (is.na(month)) stop("Invalid month name")
  if (!identical(trimws(unlist(x[2, 2:5], use.names = FALSE)), metrics)) stop("Unexpected metric headers")
  if (!identical(trimws(x[[1]][3]), INSTITUTION)) stop("Unexpected institutional scope")
  vals <- parse_count(unlist(x[3, 2:5], use.names = FALSE))
  tibble::tibble(Month = sprintf("%s-%02d", parts[2], month),
                 Investigations = vals[1], Requests = vals[2], Searches = vals[3], Sessions = vals[4],
                 Source = basename(f))
}

parsed <- lapply(src$files, function(f) tryCatch(list(data = parse_file(f), error = ""),
                                                 error = function(e) list(data = NULL, error = conditionMessage(e))))
audit <- tibble::tibble(Source = basename(c(src$files, src$skipped)),
                        Status = c(ifelse(vapply(parsed, `[[`, "", "error") == "", "PASS", "FAIL"),
                                   rep("SKIPPED (identical copy)", length(src$skipped))),
                        Error  = c(vapply(parsed, `[[`, "", "error"), rep("", length(src$skipped))))
write_qa(audit, qa, "TeachingBooks_Source_Validation.csv")
print(audit, n = Inf)
if (any(audit$Status == "FAIL")) stop("Source validation failed; see Validation/TeachingBooks_Source_Validation.csv. Nothing published.")

rows <- dplyr::bind_rows(lapply(parsed, `[[`, "data"))
write_qa(rows, qa, "TeachingBooks_Source_Rows.csv")

# ---- Conflicts and coverage ----------------------------------------------------
u <- dplyr::distinct(dplyr::select(rows, -Source))
conflicts <- dplyr::semi_join(rows, dplyr::filter(dplyr::count(u, Month), n > 1), by = "Month")
write_qa(conflicts, qa, "TeachingBooks_Conflicts.csv")

due <- due_through(AS_OF, DELIVERY_DAY)
cov <- coverage_table(u$Month, COVERAGE_START, max(c(last_complete_month(AS_OF), u$Month)), due)
write_qa(cov, qa, "TeachingBooks_Coverage.csv")

if (nrow(conflicts)) { print(conflicts, n = Inf); stop("Conflicting values for the same month. Nothing published.") }

# ---- Publish -------------------------------------------------------------------
final <- dplyr::arrange(u, Month)
readr::write_csv(final, file.path(out, "TeachingBooks_Monthly_Usage.csv"), na = "")
print(final, n = Inf)
message("Months: ", nrow(final), " | Missing: ", paste(cov$Month[cov$Status == "Missing"], collapse = ", "),
        " | Not yet due: ", paste(cov$Month[cov$Status == "Not yet due"], collapse = ", "),
        "\nTotals: ", paste(metrics, colSums(final[metrics]), sep = " ", collapse = "; "),
        "\nReview before CELUS upload. Missing months stay blank, not zero.")