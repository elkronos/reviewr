# Run only with dev/smoke.mjs in its private temporary directory. No sampling
# endpoint is exposed to the app. The test requests each sample between bursts.
options(reviewr.assets=normalizePath("inst"))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
root <- Sys.getenv("QA_DIR")
stopifnot(nzchar(root),dir.exists(dirname(root)))
sample_memory <- function() {
  request <- file.path(dirname(root),"measure")
  if (file.exists(request)) {
    unlink(request)
    heap <- gc(full=TRUE)
    result <- list(heapMiB=sum(heap[,2]),rssBytes=ps::ps_memory_info()[["rss"]])
    write_json(file.path(dirname(root),"memory.json"),result)
  }
  later::later(sample_memory,0.1)
}
sample_memory()
run_reviewr(root,as.integer(Sys.getenv("QA_PORT")),FALSE)
