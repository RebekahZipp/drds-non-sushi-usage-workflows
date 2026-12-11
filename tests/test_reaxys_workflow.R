# Synthetic data only; no real identifiers or counts.
source("R/reaxys_normalize.R")
run_tests <- function() {
  root <- tempfile("reaxys-test-"); dir.create(root)
  on.exit(unlink(root,recursive=TRUE),add=TRUE)
  map <- read.csv("docs/reaxys_metric_crosswalk.csv",check.names=FALSE)
  metrics <- c(map$vendor,"Total Exports","Total Exported")
  x <- data.frame("Department Id"=rep(c("DEMO_A","DEMO_B"),each=length(metrics)),
                  "Metric Type"=rep(metrics,2),Year=2099,check.names=FALSE)
  for(m in month.abb) x[[m]] <- NA_real_
  x$Jan <- 1; x$Feb <- 0
  x$Mar <- 2; x$Mar[1] <- NA_real_
  f <- file.path(root,"ReaxysUsage synthetic.csv")
  write.csv(x,f,row.names=FALSE,na="")
  stopifnot(file.copy(f,file.path(root,"ReaxysUsage duplicate.csv")))
  out <- file.path(root,"out")
  normalize_reaxys(root,out,years=2099L)
  cov <- read.csv(file.path(out,"coverage_2099.csv"))
  stopifnot(identical(as.integer(cov$reported_metrics),c(25L,25L,24L,rep(0L,9))))
  manifest <- read.csv(file.path(out,"source_manifest.csv"))
  stopifnot(nrow(manifest)==2,sum(manifest$selected)==1)
  extra <- read.csv(file.path(out,"new_metrics_2099.csv"))
  stopifnot(extra[1,2+1]==2,extra[2,2+1]==0,is.na(extra[4,2+1]))
  wb <- file.path(out,"Reaxys_CELUS_reconstructed_2099.xlsx")
  actual <- readxl::read_excel(wb,sheet="2099 Overview",skip=7)
  stopifnot(nrow(actual)==3,actual[["Total Users"]][1]==2,
            actual[["Total Users"]][2]==0,is.na(actual[["Total Users"]][3]))
  # Use synthetic reference to exercise the reconciliation path.
  stopifnot(file.copy(wb,file.path(root,"Reaxys_CELUS_OSU_2099.xlsx")))
  out2 <- file.path(root,"out2")
  normalize_reaxys(root,out2,years=2099L)
  qa <- read.csv(file.path(out2,"reconciliation_2099.csv"))
  stopifnot(nrow(qa)==75,all(qa$match))
  # Conflicting exports must stop.
  x$Jan[1] <- 9; write.csv(x,f,row.names=FALSE,na="")
  stopifnot(inherits(try(normalize_reaxys(root,file.path(root,"conflict"),2099L),silent=TRUE),"try-error"))
  message("Synthetic Reaxys tests passed")
}
run_tests()
