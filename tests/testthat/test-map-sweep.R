test_that("RV87 gaps and repeated stage boundaries never manufacture a duration or attribution", {
  d <- private_dir(tempfile())
  id <- short_id()
  watch <- private_dir(job_path(d,id))
  file <- file.path(watch,"progress.jsonl")
  event <- function(n,label,type) as_json(list(seq=n,label=label,event=type,
    time=sprintf("2026-10-10T12:00:%02d.000Z",n),calls=n,source="excerpt-1.txt"))
  writeLines(c(event(1,"Screen","start"),event(2,"screen.decide","start"),
    event(5,"extract.chunk","end"),event(6,"Screen","end")),file)
  broken <- map_events(d,id,1)
  expect_true(broken$partial)
  expect_false(any(vapply(broken$steps[[3]],function(e) e$label=="extract.chunk",logical(1))))
  expect_null(map_metrics(broken$steps[[3]],"Screen")$calls)
  writeLines(c(event(1,"Screen","start"),event(2,"Screen","end"),
    event(3,"Screen","start"),event(4,"Screen","end")),file)
  repeated <- map_events(d,id,1)
  expect_true(repeated$partial)
  expect_length(repeated$steps[[3]],4)
  expect_null(map_metrics(repeated$steps[[3]],"Screen")$ms)
  expect_null(map_metrics(repeated$steps[[3]],"Screen")$calls)
  expect_null(map_time("2026-13-51T99:99:00Z"))
})

test_that("RV88 missing or changed side files do not appear as healthy outputs", {
  d <- flow_fixture()
  unlink(file.path(d,"pages-1.json"))
  map <- map_reading(d)
  expect_identical(map$nodes[[2]]$state,"Check records")
  expect_null(map$nodes[[2]]$metric)
  expect_false(map$editable)
  expect_true(length(map$nodes[[4]]$warnings)>0L)
  file <- file.path(d,"excerpt-1.txt")
  modified <- readBin(file,"raw",n=file.size(file))
  modified[1] <- as.raw(45)
  writeBin(modified,file)
  expect_identical(map_reading(d)$nodes[[3]]$state,"Check records")
  file <- file.path(d,"2.txt")
  at <- file.mtime(file)
  x <- readBin(file,"raw",n=file.size(file))
  x[1] <- as.raw(45)
  writeBin(x,file)
  Sys.setFileTime(file,at)
  expect_identical(map_reading(d)$nodes[[1]]$state,"Check records")
})

test_that("RV89 old attempts cannot borrow later output or a changed workflow definition", {
  d <- flow_fixture()
  job <- job_status(d)
  shadow <- job
  shadow$attempt <- short_id()
  shadow$state <- "paused"
  shadow$step <- 2L
  path <- private_dir(job_path(d,shadow$attempt))
  write_json(file.path(path,"attempt.json"),shadow)
  view <- map_reading(d,shadow$attempt)
  expect_null(view$nodes[[3]]$metric)
  expect_false(view$nodes[[5]]$ready)
  expect_true(length(view$nodes[[3]]$warnings)>0L)
  expect_false(view$editable)
  plan <- check_plan(d)
  plan$question <- "This question was never asked."
  write_json(file.path(d,"plan.json"),plan)
  expect_error(map_reading(d),"definition|version")
})

test_that("RV90 an unreadable attempt does not hide other runs or spill raw diagnostics", {
  d <- flow_fixture()
  old <- short_id()
  folder <- private_dir(job_path(d,old))
  writeLines("{PRIVATE",file.path(folder,"attempt.json"))
  expect_identical(map_reading(d)$nodes[[5]]$state,"Complete")
  expect_error(map_reading(d,old),"unavailable")
  expect_false(grepl("PRIVATE",as_json(map_reading(d))))
  record <- list(state="PRIVATE",attempt=old,first=2L,step=2L)
  write_json(file.path(folder,"attempt.json"),record)
  expect_error(map_reading(d,old),"unavailable")
  expect_false(grepl("PRIVATE",as_json(map_reading(d))))
})

test_that("RV91 check results link only to selected changes in that attempt", {
  root <- private_dir(tempfile())
  id <- patch_example(root)
  d <- job_path(patch_dir(root),id)
  patch_change(d,"select",patch_view(d)$revision,list(selected="h1"))
  v <- patch_view(d)
  patch_change(d,"check",v$revision)
  for (i in 1:150) {
    Sys.sleep(.1)
    view <- patch_view(d)
    if (view$status!="checking") break
  }
  m <- map_patch(d,view$revision)$nodes[[1]]
  expect_identical(m$state,"passed")
  expect_identical(m$records[[1]]$hunks,list("h1"))
  expect_length(m$records[[2]]$hunks,0L)
  expect_true(is.list(m$records[[2]]$hunks))
  path <- file.path(d,view$attempt$id,"result.json")
  writeLines("{}",path)
  bad <- map_patch(d,view$revision)$nodes[[1]]
  expect_identical(bad$state,"Unconfirmed")
  expect_length(bad$records,0L)
})

test_that("RV92 legacy records and disabled settings never substitute new values for unknowns", {
  d <- flow_fixture()
  old <- job_status(d)
  old$pipeline <- NULL
  old$receipts <- NULL
  old$version <- NULL
  record_job(d,old)
  unlink(file.path(d,old$attempt,"progress.jsonl"))
  map <- map_reading(d)
  expect_identical(map$nodes[[3]]$metric,"2 of 3 matched")
  expect_null(map$nodes[[3]]$metrics$ms)
  expect_null(map$nodes[[3]]$fingerprint)
  expect_true(length(map$nodes[[2]]$warnings)>0L)
  expect_error(map_offer(d,map,2L,list(continue=TRUE)),"setting")
  expect_error(map_offer(d,map,3L,list(minimum=2L,minimum=3L)),"locked")
  expect_error(map_offer(d,map,3L,list(minimum=Inf)),"whole")
  expect_identical(map_offer(d,map,3L,list(minimum=2L))$view$rows[[1]]$action,"Run again")
})

test_that("RV93 a step links only to a unique confirmed producing attempt", {
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"How did weekend visits change?",example_files()))
  open_project(d)
  first <- start_worker(d,TRUE)
  first$wait(25000)
  prior <- job_status(d)
  next_run <- start_worker(d)
  next_run$wait(25000)
  map <- map_reading(d)
  expect_identical(map$nodes[[2]]$producer,prior$attempt)
  expect_null(map$nodes[[3]]$producer)
  expect_equal(map_reading(d,map$nodes[[2]]$producer)$nodes[[2]]$metrics$calls,0)
  copy <- prior
  copy$attempt <- short_id()
  path <- private_dir(job_path(d,copy$attempt))
  write_json(file.path(path,"attempt.json"),copy)
  expect_null(map_reading(d)$nodes[[2]]$producer)
  copy$receipts[[1]] <- "different"
  write_json(file.path(path,"attempt.json"),copy)
  expect_identical(map_reading(d)$nodes[[2]]$producer,prior$attempt)
})
