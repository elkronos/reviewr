repo_practice <- function(mixed=FALSE) {
  root <- private_dir(tempfile())
  id <- if (mixed) patch_table_example(root) else patch_example(root)
  job_path(patch_dir(root),id)
}

repo_run <- function(d) {
  patch_change(d,"check",patch_view(d)$revision)
  for (i in seq_len(160L)) {
    Sys.sleep(.1)
    view <- patch_view(d)
    if (view$status!="checking") return(view)
  }
  stop("Local check did not finish")
}

test_that("RV166 a failed or ambiguous report cannot certify passing values", {
  cases <- read_json(assets("fixtures","checks.json"))$cases
  row <- function(i,v) list(id=cases[[i]]$id,value=v)
  pass <- list(base=list(row(1,1),row(2,3)),candidate=list(row(1,2),row(2,3)))
  grade <- function(x) patch_compare(cases,x)$status
  expect_identical(grade(list(passes=list(pass,pass))),"passed")
  expect_identical(grade(list(passes=list(pass,pass),status="failed")),"incomplete")
  bad <- c(pass,list(candidate=list()))
  expect_identical(grade(list(passes=list(bad,bad))),"incomplete")
  bad <- pass
  bad$candidate[[1]]$value <- list(number="2",number="9")
  expect_identical(grade(list(passes=list(bad,bad))),"incomplete")
  expect_identical(grade(list(passes=list(pass,pass),passes=list())),"incomplete")
})

test_that("RV167 a late result or a removed failure receipt is never a current comparison", {
  d <- repo_practice()
  blocked <- repo_run(d)
  expect_identical(blocked$status,"blocked")
  path <- file.path(d,blocked$attempt$id,"result.json")
  unlink(path)
  stale <- patch_view(d)
  expect_identical(stale$status,"incomplete")
  expect_length(stale$attempt$verdict$rows,0L)
  expect_length(stale$history[[1]]$verdict$rows,0L)
  patch_change(d,"select",stale$revision,list(selected="h1"))
  started <- patch_change(d,"check",patch_view(d)$revision)
  path <- file.path(d,started$attempt$id,"result.json")
  for (i in 1:150) { if (file.exists(path)) break; Sys.sleep(.1) }
  stopifnot(file.exists(path),Sys.setFileTime(path,as.POSIXct(started$attempt$expires+2,origin="1970-01-01")))
  late <- patch_view(d)
  expect_identical(late$status,"incomplete")
  expect_length(late$attempt$verdict$rows,0L)
  expect_identical(repo_run(d)$status,"passed")
})

repo_done <- function(d) {
  for (i in seq_len(160L)) {
    Sys.sleep(.1)
    view <- patch_view(d)
    if (view$status!="checking") return(view)
  }
  stop("The isolated repair did not finish.")
}

test_that("RV168 restore a regressed file in an isolated repair and rerun the whole original plan", {
  d <- repo_practice(TRUE)
  initial <- patch_read(d)
  expect_false(initial$pin$dirty)
  v <- repo_run(d)
  expect_identical(v$status,"blocked")
  expect_identical(vapply(v$attempt$verdict$rows,function(r) r$outcome,""),
                   c("fixed","passed","new failure"))
  node <- map_patch(d,v$revision)$nodes[[1]]
  expect_identical(node$records[[1]]$name,"rate(450, 2)")
  expect_identical(node$records[[3]]$name,"weekend / unit")
  expect_identical(node$records[[3]]$hunks,list("h1"))
  request <- read_json(file.path(d,v$attempt$id,"request.json"))
  expect_false(grepl("expected|label|reason",as_json(request$inputs)))
  s <- patch_change(d,"repair",v$revision,list(reason="Keep the original weekend unit"))
  expect_identical(patch_view(d)$repair$omit$files,list("data/units.csv"))
  expect_error(patch_repair(d,v$revision,"omit"),"Reopen")
  id <- patch_repair(d,s$revision,"omit")
  expect_error(patch_repair(d,s$revision,"omit"),"already exists")
  child <- job_path(dirname(d),id)
  repair <- repo_done(child)
  expect_identical(patch_view(d)$repair$child,id)
  expect_identical(repair$status,"passed")
  expect_identical(repair$parent$id,basename(d))
  expect_identical(repair$parent$attempt,v$attempt$id)
  expect_identical(repair$parent$hash,v$candidate$hash)
  expect_identical(repair$contract,v$contract)
  expect_identical(repair$base,v$base)
  expect_identical(vapply(repair$attempt$verdict$rows,function(r) r$outcome,""),
                   c("fixed","passed","passed"))
  expect_false(grepl("data/units.csv",repair$candidate$patch,fixed=TRUE))
  expect_false(grepl("Keep the original weekend unit",as_json(repair)))
  expect_null(repair$decision)
  expect_error(patch_download(child,repair$revision,tempfile()),"Approve")
  confirm <- function(x) list(attempt=x$attempt$id,hash=x$candidate$hash,confirmed=TRUE)
  expect_error(patch_change(child,"approve",repair$revision,confirm(v)),"explicitly")
  decision <- patch_change(child,"approve",repair$revision,confirm(repair))
  file <- tempfile()
  patch_download(child,decision$revision,file)
  expect_identical(file_hash(file),repair$candidate$hash)
  expect_identical(patch_read(d)$state,s)
  expect_identical(patch_read(d)$pin,initial$pin)
})

test_that("RV169 a replacement diff starts at the original base and cannot replace its test plan", {
  d <- repo_practice()
  start <- patch_view(d)
  s <- patch_change(d,"repair",start$revision,list(reason="Adjust f only"))
  replace <- function(patch) patch_repair(d,s$revision,"replace",patch)
  expect_error(patch_repair(d,s$revision,"omit"),"No independent")
  expect_error(replace(start$candidate$patch),"change the selected tree")
  original <- read_json(assets("fixtures","coding.json"))$patch
  expect_error(replace(gsub("R/a.R","R/c.R",original,fixed=TRUE)),"original files")
  expect_error(replace(gsub("R/a.R","tests/file.R",original,fixed=TRUE)),"ordinary")
  expect_error(replace(sub("x + 0","x + 3",original,fixed=TRUE)),"contents")
  expect_false(file.exists(job_path(dirname(d),s$decision$child)))
  id <- replace(original)
  v <- repo_done(job_path(dirname(d),id))
  expect_identical(v$status,"passed")
  expect_identical(v$parent$mode,"replace")
  expect_identical(v$cases,start$cases)
  expect_length(v$history,1L)
  expect_identical(v$attempt$verdict$rows[[2]]$outcome,"passed")
  expect_identical(patch_view(d)$status,"repair")
})

test_that("RV170 CSV contracts preserve textual codes and reject missing rows or untested cells", {
  cases <- read_json(assets("fixtures","rates.json"))$cases
  file <- "data/units.csv"
  text <- "id,unit\nweekend,01\nannual,0\n"
  check <- function(x,items=cases) patch_table_cases(file,text,x,items)
  expect_silent(check(sub("01","02",text)))
  expect_error(check(sub("annual,0","annual,9",text)),"independent case")
  expect_error(check(sub("annual","weekend",text)),"unique id")
  expect_error(check(sub("annual","other",text)),"row IDs")
  expect_error(check(sub("annual,0","annual,",text)),"CSV")
  expect_error(check(sub("annual,0",'annual,"0"',text)),"CSV")
  bad <- cases
  bad[[3]]$column <- "missing"
  expect_error(check(text,bad),"unknown row")
  case <- cases[[3]]
  case$base <- "pass"
  case$expected <- "01"
  grade <- function(x) {
    side <- function(v) list(list(id=case$id,value=v))
    run <- list(base=side(list(text="01")),candidate=side(x))
    patch_compare(list(case),list(passes=list(run,run)))$status
  }
  expect_identical(grade(list(text="01")),"passed")
  expect_identical(grade(list(text="1")),"blocked")
  expect_identical(grade(list(number="1")),"incomplete")
  expect_identical(grade("01"),"incomplete")
  expect_identical(grade(list(text="01",other=TRUE)),"incomplete")
})

test_that("RV171 positional functions keep arity, exact inputs and declared scope", {
  manifest <- read_json(assets("fixtures","rates.json"))
  expect_silent(patch_contract(manifest))
  change <- function(args) {
    manifest$cases[[1]]$input <- args
    patch_contract(manifest)
  }
  expect_error(change(list(1,1+1e-15)),"precision")
  expect_error(change(list(x=1,y=2)),"positional")
  expect_error(change(list(1,list(2))),"positional")
  expect_error(change(as.list(1:9)),"positional")
  expect_error(change(list()),"positional")
  expect_silent(change(list("NA",FALSE)))
  d <- repo_practice(TRUE)
  p <- patch_read(d)$pin
  p$id <- short_id()
  p$manifest$cases[[1]]$input <- 450L
  p$contract <- patch_hash(as_json(p$manifest))
  id <- patch_register_pin(dirname(dirname(d)),p)
  wrong <- repo_run(job_path(dirname(d),id))
  expect_identical(wrong$status,"incomplete")
  expect_match(wrong$attempt$verdict$message,"matching arguments")
})

test_that("RV172 a saved result opens only its registered proposal and never imports a verdict", {
  root <- private_dir(tempfile())
  d <- job_path(patch_dir(root),patch_example(root))
  x <- patch_read(d)
  home <- private_dir(tempfile())
  path <- file.path(home,"result.json")
  meta <- file.path(home,"run.json")
  diff <- file.path(home,"patch.diff")
  patch <- x$state$candidate$patch
  run <- list(run_id="fixture",base_commit=x$pin$base)
  result <- c(run,list(applied=FALSE,status="passed",rounds=list(list(round=1,step=1,verdict="passed",
         detail="Private explanation")),final_text="Private suggestion",patch_lines=length(strsplit(patch,"\n")[[1]])))
  write_json(path,result)
  expect_error(patch_saved_run(path),"alongside")
  write_json(meta,run)
  writeBin(charToRaw(patch),diff)
  entry <- patch_saved_run(path)
  expect_identical(entry$patch,patch)
  expect_false(grepl("Private",as_json(entry)))
  expect_identical(entry$run$result,file_hash(path))
  expect_length(patch_run_matches(root,path),0L)
  p <- x$pin
  p$id <- short_id()
  p$run <- entry$run
  id <- patch_register_pin(root,p)
  expect_identical(patch_run_matches(root,path)[[1L]]$id,id)
  expect_identical(patch_view(job_path(patch_dir(root),id))$status,"ready")
  bad <- result
  bad$applied <- TRUE
  write_json(path,bad)
  expect_length(patch_run_matches(root,path),0L)
  expect_error(patch_saved_run(path),"unapplied")
  write_json(path,result)
  change <- run
  change$base_commit <- strrep("a",40)
  write_json(meta,change)
  expect_error(patch_saved_run(path),"matching records")
  write_json(meta,run)
  writeBin(charToRaw(paste0(patch,"\n")),diff)
  expect_error(patch_saved_run(path),"matching records")
})

test_that("RV173 a recorded stop survives an interrupted save even when a result is present", {
  d <- repo_practice()
  patch_change(d,"select",patch_view(d)$revision,list(selected="h1"))
  started <- patch_change(d,"check",patch_view(d)$revision)
  path <- file.path(d,started$attempt$id)
  for (i in 1:150) { if (file.exists(file.path(path,"result.json"))) break; Sys.sleep(.1) }
  stopifnot(file.exists(file.path(path,"result.json")))
  # Replay an interruption between writing cancel and saving review.json.
  replace_text(file.path(path,"cancel"),"stop")
  stopped <- patch_view(d)
  expect_identical(stopped$status,"incomplete")
  expect_match(stopped$attempt$verdict$message,"stopped")
  expect_length(stopped$attempt$verdict$rows,0L)
  retried <- repo_run(d)
  expect_identical(retried$status,"passed")
  expect_length(retried$history,2L)
  expect_false(identical(retried$attempt$id,started$attempt$id))
})
