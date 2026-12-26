library(testthat)
library(reviewr)
results <- as.data.frame(test_check("reviewr"))
ids <- sub(" .*","",results$test)
if (!length(ids) || anyDuplicated(ids) || any(!grepl("^RV[0-9]+$",ids)) ||
    any(results$passed < 1 | results$failed > 0 | results$error | results$warning > 0 | results$skipped))
  stop("Incomplete case results. Check case IDs, assertions and skipped tests.")
for (i in order(ids))
  cat("REVIEWR_CASE",ids[i],results$file[i],results$passed[i],"\n")
