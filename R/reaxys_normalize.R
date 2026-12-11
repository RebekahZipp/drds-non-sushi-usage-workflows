# Reconstructed 2026-12-11; not the original November code.
# install.packages(c('openxlsx','readxl'))
# Rscript reaxys_normalize.R INPUT_DIR OUTPUT_DIR
normalize_reaxys <- function(input_dir, output_dir, years=c(2025L,2026L)) {
  stopifnot(requireNamespace('openxlsx',quietly=TRUE), requireNamespace('readxl',quietly=TRUE))
  files <- list.files(input_dir, '^ReaxysUsage.*\\.csv$', full.names=TRUE)
  if (!length(files)) stop('No Reaxys exports found')
  hashes <- unname(tools::md5sum(files))
  if (length(unique(hashes)) != 1L) stop('Different exports: reconcile overlapping snapshots before processing')
  f <- files[1]; lines <- readLines(f,warn=FALSE,encoding='UTF-8')
  h <- grep('^"?Department Id"?,',lines)
  stopifnot(length(h)==1L)
  x <- read.csv(f,skip=h-1L,check.names=FALSE,colClasses='character',na.strings=c('','NA'),fileEncoding='UTF-8-BOM')
  src <- c('Users:Sum','Users:Named','Users:Anonymous','Search Sessions','Search Stations','All Searches','Reaction Searches','R-Batch searches','Total published plans','Total predicted plans','Bioactivity Searches','B-Batch searches','Substance Searches','S-Batch searches','Citation Searches','C-Batch searches','History R/B/S/C Searches','Link-in Searches','Alert Searches','R-Exports','R-Exported','S-Exports','S-Exported','C-Exports','C-Exported')
  dst <- c('Total Users','Total Named Users','Total Anonymous Users','Search Sessions','Search Stations','All Searches','Searches Reactions','R-Batch Searches','SynthesisPlan (published)','SynthesisPlan (predicted)','Bioactivity Searches','B-Batch Searches','Searches Substances','S-Batch Searches','Searches Citations','C-Batch Searches','History R/B/S/C Searches','Link-in Searches','Alert Searches','R-Exports','R-Exported','S-Exports','S-Exported','C-Exports','C-Exported')
  stopifnot(all(c('Department Id','Metric Type','Year',month.abb) %in% names(x)))
  if(anyDuplicated(x[c('Department Id','Metric Type','Year')])) stop('Duplicate department/metric/year')
  if(any(!x[['Metric Type']] %in% c(src,'Total Exported','Total Exports'))) stop('Unknown metric')
  for(m in month.abb) {
    v <- suppressWarnings(as.numeric(x[[m]])); if(any(!is.na(x[[m]]) & (is.na(v)|!is.finite(v)|v<0|v!=floor(v)))) stop('Invalid count: ',m)
    x[[m]] <- v
  }
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
  write.csv(data.frame(file=basename(files),md5=hashes,selected=seq_along(files)==1),file.path(output_dir,'source_manifest.csv'),row.names=FALSE)
  write.csv(data.frame(vendor=src,legacy=dst),file.path(output_dir,'metric_crosswalk.csv'),row.names=FALSE)
  for(y in years) {
    z <- x[x$Year==as.character(y),,drop=FALSE]; if(!nrow(z)) stop('No rows for year ',y)
    out <- data.frame(Year=y,Month=1:12)
    for(i in seq_along(src)) out[[dst[i]]] <- vapply(month.abb,function(m){v<-z[z[['Metric Type']]==src[i],m]; if(!length(v)||anyNA(v)) NA_real_ else sum(v)},numeric(1))
    coverage <- data.frame(Year=y,Month=1:12,reported_metrics=rowSums(!is.na(out[dst])))
    write.csv(coverage,file.path(output_dir,paste0('coverage_',y,'.csv')),row.names=FALSE)
    out <- out[coverage$reported_metrics>0,,drop=FALSE]
    # New metrics retained separately; never added to component metrics.
    extra <- data.frame(Year=y,Month=1:12)
    for(k in c('Total Exports','Total Exported')) extra[[k]] <- vapply(month.abb,function(m){v<-z[z[['Metric Type']]==k,m];if(!length(v)||anyNA(v)) NA_real_ else sum(v)},numeric(1))
    write.csv(extra,file.path(output_dir,paste0('new_metrics_',y,'.csv')),row.names=FALSE)
    ref <- file.path(input_dir,paste0('Reaxys_CELUS_OSU_',y,'.xlsx'))
    if(file.exists(ref)) {
      old <- as.data.frame(readxl::read_excel(ref,sheet=paste(y,'Overview'),skip=7,.name_repair='minimal'))
      stopifnot(identical(names(old),names(out)))
      keys <- merge(old,out,by=c('Year','Month'),all=TRUE,suffixes=c('.reference','.new'))
      qa <- do.call(rbind,lapply(dst,function(k){a<-keys[[paste0(k,'.reference')]];b<-keys[[paste0(k,'.new')]];data.frame(Year=keys$Year,Month=keys$Month,Metric=k,reference=a,reconstructed=b,match=(is.na(a)&is.na(b))|(!is.na(a)&!is.na(b)&a==b))}))
      write.csv(qa,file.path(output_dir,paste0('reconciliation_',y,'.csv')),row.names=FALSE)
      if(!all(qa$match)) stop('Reference mismatch: inspect reconciliation for ',y)
    }
    wb <- openxlsx::createWorkbook(); sh <- paste(y,'Overview'); openxlsx::addWorksheet(wb,sh)
    # No invented customer IDs or annual unique-user counts.
    meta <- cbind(c('Company Name','SSID','ELSID','Product','Total unique named users (January to current month)','Total anonymous users (January to current month)'),c(NA,NA,NA,'Reaxys',NA,NA))
    openxlsx::writeData(wb,sh,meta,colNames=FALSE)
    openxlsx::writeData(wb,sh,out,startRow=8)
    for(k in c('User','IP')) {s<-paste0(y,'_per ',k);openxlsx::addWorksheet(wb,s);openxlsx::writeData(wb,s,matrix(c('Year','Month',k,dst[-(1:3)]),nrow=1),colNames=FALSE)}
    openxlsx::saveWorkbook(wb,file.path(output_dir,paste0('Reaxys_CELUS_reconstructed_',y,'.xlsx')),overwrite=FALSE)
  }
  invisible(TRUE)
}
if(sys.nframe()==0L){a<-commandArgs(trailingOnly=TRUE);if(length(a)!=2L)stop('Usage: Rscript reaxys_normalize.R INPUT_DIR OUTPUT_DIR');normalize_reaxys(a[1],a[2])}
