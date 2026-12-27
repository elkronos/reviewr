# Match actual installed-package results to the reviewed case list. A missing
# case must fail even if another case adds the same number of assertions.
args <- commandArgs(trailingOnly=TRUE)
stopifnot(length(args)==3L)
read_cases <- function(lines) {
  if (!length(lines)) stop("No case results.")
  if (any(!grepl("^RV[0-9]+ test-[A-Za-z0-9._-]+[.]R [1-9][0-9]*$",trimws(lines))))
    stop("Malformed case record.")
  x <- read.table(text=lines,col.names=c("id","file","passed"),stringsAsFactors=FALSE)
  if (anyDuplicated(x$id) || anyNA(x) || any(!grepl("^RV[0-9]+$",x$id)) ||
      !is.numeric(x$passed) || any(x$passed<1 | !is.finite(x$passed) | x$passed!=floor(x$passed)))
    stop("Invalid or duplicate case result.")
  x
}
required <- read_cases(readLines(args[1]))
log <- readLines(args[2])
lines <- grep("^REVIEWR_CASE ",log,value=TRUE)
actual <- read_cases(sub("^REVIEWR_CASE ","",lines))
missing <- setdiff(required$id,actual$id)
added <- setdiff(actual$id,required$id)
if (length(missing)) stop("Missing required cases ",paste(missing,collapse=", "))
if (length(added)) stop("Register new cases ",paste(added,collapse=", "))
actual <- actual[match(required$id,actual$id),]
changed <- actual$file!=required$file | actual$passed<required$passed
if (any(changed)) stop("Check location or lost assertions for ",paste(required$id[changed],collapse=", "))
summary <- grep("^\\[ FAIL ",trimws(log),value=TRUE)
expected <- sprintf("[ FAIL 0 | WARN 0 | SKIP 0 | PASS %d ]",sum(actual$passed))
if (!identical(summary,expected)) stop("Incomplete or inconsistent test summary.")
write.csv(actual,args[3],row.names=FALSE)
cat("PASS ",nrow(actual),"required cases accounted for individually\n")
