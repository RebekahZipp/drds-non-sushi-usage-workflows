# usage_common.R
# Shared rules for DRDS Non-SUSHI usage workflows (TeachingBooks, Knovel).
# Sourced by each workflow script. Contains no paths, credentials or customer IDs.
#
# Rules applied everywhere:
#   - Missing is not zero. A month with no source report stays blank.
#   - A month is "Missing" only after its report is due; before that it is "Not yet due".
#   - Identical copies of a source file are skipped, not double counted.
#   - Conflicting values for the same month and metric stop publication.

required_packages <- function(pkgs) {
  missing <- setdiff(pkgs, rownames(installed.packages()))
  if (length(missing)) {
    stop("Install these packages first: ", paste(missing, collapse = ", "),
         "\n  install.packages(c(", paste0("'", missing, "'", collapse = ", "), "))", call. = FALSE)
  }
  invisible(lapply(pkgs, library, character.only = TRUE))
}

# Library root comes from DRDS_LIB (set once per computer in ~/.Renviron).
drds_lib <- function() {
  lib <- Sys.getenv("DRDS_LIB")
  if (!nzchar(lib)) stop("DRDS_LIB is not set. Run usethis::edit_r_environ(), add\n",
                         "  DRDS_LIB=C:/Users/<you>/<synced library folder>\n",
                         "then restart R.", call. = FALSE)
  if (!dir.exists(lib)) stop("DRDS_LIB folder not found: ", lib, call. = FALSE)
  normalizePath(lib, winslash = "/", mustWork = TRUE)
}

# A project folder may be overridden (for tests) with an environment variable.
project_root <- function(env_var, ...) {
  root <- Sys.getenv(env_var)
  if (!nzchar(root)) root <- file.path(drds_lib(), ...)
  if (!dir.exists(root)) stop("Project folder not found: ", root, call. = FALSE)
  normalizePath(root, winslash = "/", mustWork = TRUE)
}

# Source files: drop Office lock files and identical copies (same bytes, any name).
list_sources <- function(dir, pattern) {
  files <- list.files(dir, pattern = pattern, recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
  files <- sort(files[!startsWith(basename(files), "~$")])
  if (!length(files)) return(list(files = character(0), skipped = character(0)))
  hash <- unname(tools::md5sum(files))
  dup <- duplicated(hash)
  if (any(dup)) message("Identical copies skipped: ", paste(basename(files[dup]), collapse = "; "))
  list(files = files[!dup], skipped = files[dup])
}

# Whole, non-negative counts only. Blank or text is an error, never zero.
parse_count <- function(x) {
  z <- suppressWarnings(as.numeric(gsub(",", "", x, fixed = TRUE)))
  if (anyNA(z) || any(!is.finite(z) | z < 0 | z != floor(z))) stop("Invalid or missing count")
  z
}

# Last month whose report should have arrived on as_of.
# delivery_day = day of the following month by which the vendor normally delivers.
due_through <- function(as_of = Sys.Date(), delivery_day = 15) {
  as_of <- as.Date(as_of)
  lag <- if (as.integer(format(as_of, "%d")) <= delivery_day) 2 else 1
  first <- as.Date(format(as_of, "%Y-%m-01"))
  format(seq(first, by = "-1 month", length.out = lag + 1)[lag + 1], "%Y-%m")
}

# Last calendar month that has ended on as_of (its report may not be due yet).
last_complete_month <- function(as_of = Sys.Date()) format(as.Date(format(as.Date(as_of), "%Y-%m-01")) - 1, "%Y-%m")

month_seq <- function(from, to) {
  if (from > to) return(character(0))
  format(seq(as.Date(paste0(from, "-01")), as.Date(paste0(to, "-01")), by = "month"), "%Y-%m")
}

# Coverage table: Present, Missing (due, no report) or Not yet due.
coverage_table <- function(present, start, end_year_month, due) {
  months <- month_seq(start, end_year_month)
  status <- ifelse(months %in% present, "Present", ifelse(months <= due, "Missing", "Not yet due"))
  data.frame(Month = months, Status = status, stringsAsFactors = FALSE)
}

write_qa <- function(df, dir, name) {
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  readr::write_csv(df, file.path(dir, name), na = "")
}