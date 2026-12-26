# Match actual installed-package results to the reviewed case list. A missing
# case must fail even if another case adds the same number of assertions.
args <- commandArgs(trailingOnly=TRUE)
stopifnot(length(args)==3L)
read_cases <- function(lines) {
  if (!length(lines)) stop("No case results.")
  x <- read.table(text=lines,col.names=c("id","file","passed"),stringsAsFactors=FALSE)
  if (anyDuplicated(x$id) || anyNA(x) || any(!grepl("^RV[0-9]+$",x$id)) ||
      !is.numeric(x$passed) || any(x$passed<1 | !is.finite(x$passed) | x$passed!=floor(x$passed)))
    stop("Invalid or duplicate case result.")
  x
}
required <- read_cases(readLines(args[1]))
lines <- grep("^REVIEWR_CASE ",readLines(args[2]),value=TRUE)
actual <- read_cases(sub("^REVIEWR_CASE ","",lines))
write.csv(actual,args[3],row.names=FALSE)
missing <- setdiff(required$id,actual$id)
added <- setdiff(actual$id,required$id)
if (length(missing)) stop("Missing required cases ",paste(missing,collapse=", "))
if (length(added)) stop("Register new cases ",paste(added,collapse=", "))
actual <- actual[match(required$id,actual$id),]
changed <- actual$file!=required$file | actual$passed<required$passed
if (any(changed)) stop("Check location or lost assertions for ",paste(required$id[changed],collapse=", "))
cat("PASS ",nrow(actual),"required cases accounted for individually\n")
