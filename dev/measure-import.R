# Offline stress sample. Run from the checkout. No user papers are read.
options(reviewr.assets=normalizePath("inst"))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
elapsed <- function() unname(proc.time()[["elapsed"]])
measure <- function() {
  root <- private_dir(tempfile())
  on.exit(unlink(root,recursive=TRUE))
  question <- "How did weekend visits change?"
  long <- file.path(root,"Report.pdf")
  grDevices::pdf(long,compress=FALSE)
  for (p in seq_len(180)) {
    graphics::plot.new()
    if (p==1) graphics::rasterImage(matrix("#F0F0F0",1900,1900),0,0,1,1)
    graphics::text(.5,.5,if (p==179) "Weekend visits reached 512." else paste("Footnote",p))
  }
  grDevices::dev.off()
  big <- file.path(root,"Large.txt")
  writeLines(c("Weekend visits reached 422.",strrep("x",11*1024^2)),big)
  stopifnot(all(file.size(c(long,big))>10*1024^2))
  count <- source_limits()$files
  paths <- file.path(root,paste0("Study-",seq_len(count),".txt"))
  for (i in seq_len(count)) writeLines(paste("Weekend visits reached",700+i,"visitors."),paths[i])
  paths[c(2,10)] <- c(big,long)
  cat("Files",count," PDF bytes",file.size(long)," TXT bytes",file.size(big),"\n")
  state <- intake_state(root)
  start <- elapsed()
  for (path in paths) {
    state <- intake_update(root,state$revision,"add",question,
      data.frame(name=basename(path),datapath=path))
  }
  id <- intake_update(root,state$revision,"plan",question)
  d <- job_path(root,id)
  open_project(d)
  cat("Stage and open seconds",elapsed()-start,"\n")
  start <- elapsed()
  child <- start_worker(d,expected="planned")
  handle <- ps::ps_handle(child$get_pid())
  peak <- 0
  while (child$is_alive() && elapsed()-start<180) {
    peak <- max(peak,tryCatch(ps::ps_memory_info(handle)[["rss"]],error=function(e) 0))
    child$wait(50)
  }
  if (child$is_alive()) {child$kill();stop("Worker timed out.")}
  status <- job_status(d)
  if (status$state!="complete") stop("Worker status ",status$state," ",status$message)
  cat("Workflow seconds",elapsed()-start," sampled peak worker RSS MiB",round(peak/1024^2,1),"\n")
  start <- elapsed()
  open_project(d)
  stopifnot(length(catalogue(d)$claims)==count)
  cat("Reopen and list seconds",elapsed()-start,"\n")
  start <- elapsed()
  map <- map_reading(d)
  stopifnot(length(map$nodes[[3L]]$papers)==count, map$nodes[[3L]]$metrics$calls==count,
            map$nodes[[4L]]$metrics$calls==count, map$nodes[[5L]]$state=="Complete")
  cat("Inspect saved attempts seconds",elapsed()-start,"\n")
  claim <- resolve_claim(d,"claim-10")
  cache <- page_cache()
  stopifnot(claim$page==179L)
  for (page in c(179,180,179)) {
    start <- elapsed()
    view <- source_view(d,claim,page,cache)
    stopifnot(!is.null(view$image),view$page==page)
    cat("Page",page,"seconds",elapsed()-start,"\n")
  }
  save_review(d,claim,"verified","Keep page",0L,180)
  save_review(d,resolve_claim(d,paste0("finding-",count)),"incorrect","Last finding",0L)
  start <- elapsed()
  copy <- job_path(root,restore_project(backup_project(d),root,as_copy=TRUE))
  open_project(copy)
  stopifnot(get_review(copy,claim$id)$context$result_page==180,
            get_review(copy,paste0("finding-",count))$notes=="Last finding",
            export_bundle(copy)$manifest$counts$evidence==count*2L)
  cat("Backup, restore, reopen and export seconds",elapsed()-start,"\n")
  cat("Project MiB",round(sum(file.size(list.files(d,all.files=TRUE,recursive=TRUE,full.names=TRUE)))/1024^2,1),"\n")
  # Pass only this synthetic project to the disposable browser server.
  args <- commandArgs(trailingOnly=TRUE)
  if (length(args)) {
    stopifnot(length(args)==1L, dir.create(args,mode="0700"),
              file.copy(d, args, recursive=TRUE))
  }
  cat("PASS  large mixed review\n")
}
measure()
