# Run from the checkout with a new folder and optionally a local coding file.
# Nothing in this script writes a reviewer's judgment.
options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)

coded_input <- function(root,file) {
  data <- read_json(normalizePath(file,mustWork=TRUE))
  rows <- data[["records"]]
  if (!length(rows) || length(rows)>source_limits()$files) stop("Check the number of papers.")
  paths <- vapply(rows,function(r) normalizePath(r[["file"]],mustWork=TRUE),"")
  files <- data.frame(name=vapply(rows,function(r) r[["label"]],""),
                      datapath=paths,hash=vapply(rows,function(r) r[["sha256"]],""))
  if (any(tolower(tools::file_ext(files$name))!=tolower(tools::file_ext(paths))))
    stop("Each label needs the original file extension.")
  files$coding <- lapply(rows,function(r) r[["coding"]])
  if (any(vapply(files$coding,is.null,logical(1)))) stop("Supply coding for every paper.")
  new_plan(root,data[["question"]],files)
}

trial <- function(args) {
  if (!length(args) || length(args)>2L || file.exists(args[1]))
    stop("Use a new folder and optionally a local JSON file.")
  root <- private_dir(args[1])
  id <- if (length(args)==1L) citation_trial(root) else coded_input(root,args[2])
  dir <- job_path(root,id)
  open_project(dir)
  elapsed <- function() unname(proc.time()[["elapsed"]])
  start <- elapsed()
  child <- start_worker(dir,expected="planned")
  child$wait(180000)
  if (child$is_alive()) { child$kill(); stop("Trial timed out.") }
  job <- catalogue(dir)
  if (job$state!="complete") stop("Trial ",job$state," ",job$message)
  runtime <- elapsed()-start
  cache <- page_cache()
  targets <- c(job$claims,job$findings)
  items <- lapply(targets,function(t) {
    item <- resolve_claim(dir,t$id)
    start <- elapsed()
    view <- source_view(dir,item,NULL,cache)
    first <- elapsed()-start
    start <- elapsed()
    second <- source_view(dir,item,NULL,cache)
    again <- elapsed()-start
    stopifnot(identical(view,second),view$page==t$page,t$available,
              t$verdict=="unreviewed",grepl(t$quote,view$text,fixed=TRUE))
    list(id=t$id,record=t$record,page=t$page,source_version=t$version,layout=t$layout,
         statement=t$statement,quote=t$quote,pdf=view$pdf,boxes=length(view$image$boxes),
         open_seconds=first,reopen_seconds=again,assessment=t$assessment)
  })
  bundle <- export_bundle(dir)
  verify_bundle(bundle)
  backup <- backup_project(dir)
  stopifnot(bundle$manifest$counts$history==0L,bundle$manifest$counts$evidence==length(items))
  expected <- sum(vapply(check_plan(dir)$papers,function(p) !is.null(p$coding),logical(1)))
  matched <- sum(vapply(job$claims,function(c) !is.null(c$record),logical(1)))
  report <- list(project=id,question=job$question,created=stamp(),provider="offline mock",
                 external_calls=0L,cost=0,workflow_seconds=runtime,papers=job$papers,
                 expected_pairs=expected,matched_pairs=matched,items=items,
                 backup=basename(backup),export=bundle$manifest$id)
  write_json(file.path(root,"trial-report.json"),report)
  cat("Project",id," matched",matched,"of",expected,"pairs in",runtime,"seconds\n")
  for (item in items) cat(item$id,item$layout,"page",item$page,"boxes",item$boxes,"\n")
  if (matched!=expected) stop("Inspect the manual list for unlocated excerpts.")
  if (any(vapply(items,function(i) i$pdf && !i$boxes,logical(1))))
    stop("A PDF requires manual inspection of the text highlight.")
}
trial(commandArgs(TRUE))
