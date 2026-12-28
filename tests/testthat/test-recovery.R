example_job <- function(manual=FALSE) {
  root <- private_dir(tempfile())
  id <- new_plan(root,"How did weekend visits change?",example_files())
  path <- job_path(root,id)
  open_project(path)
  child <- start_worker(path,manual=manual,expected="planned")
  child$wait(25000)
  stopifnot(child$get_exit_status()==0L)
  path
}

test_that("RV13 a backup preserves reviews, open drafts, links, conversation and attempts", {
  d <- example_job()
  c1 <- resolve_claim(d,"claim-1")
  save_review(d,c1,"incorrect","Original note",0L,1)
  save_review(d,c1,"verified","Rechecked",1L)
  write_draft(d,c1,short_id(),list(id=c1$id,revision=2L,status="verified",notes="Unfinished"))
  ask_step(d,3L,"check")
  path <- backup_project(d)
  expect_equal(verify_snapshot(path)$revisions,2)
  root <- tempfile()
  id <- restore_project(path,root)
  clean <- job_path(root,id)
  expect_identical(basename(d),id)
  expect_identical(get_review(d,c1$id),get_review(clean,c1$id))
  expect_identical(read_thread(d),read_thread(clean))
  expect_identical(attempt_history(d),attempt_history(clean))
  expect_identical(draft_list(d,c1),draft_list(clean,c1))
  expect_error(restore_project(path,root),"already exists")
  second <- restore_project(path,root,TRUE)
  copy <- job_path(root,second)
  expect_false(identical(second,id))
  expect_identical(get_review(copy,c1$id)$project,second)
  expect_identical(read_thread(copy)[[1]]$project,second)
  expect_identical(draft_list(copy,c1)[[1]]$notes,"Unfinished")
  expect_equal(get_review(copy,c1$id)$context$result_page,1)
  expect_equal(verify_database(copy,second),2)
  expect_true(catalogue(copy)$restored)
  save_review(copy,c1,"incorrect","Changed copy",2)
  expect_identical(get_review(d,c1$id)$notes,"Rechecked")
  expect_identical(get_review(clean,c1$id)$notes,"Rechecked")
  writeLines("corrupt",file.path(path,id,c1$file))
  other <- tempfile()
  expect_error(restore_project(path,other),"incomplete or changed")
  expect_false(dir.exists(other))
})

test_that("RV14 a process termination can be reconciled without replay or stale submissions", {
  d <- example_job(TRUE)
  first <- job_status(d)
  expect_identical(first$state,"paused")
  file <- file.path(d,"stage-2.json")
  before <- file.info(file)$mtime
  expect_error(start_worker(d,expected="planned"),"earlier attempt")
  worker <- start_worker(d,expected=first$attempt)
  worker$kill()
  worker$wait(10000)
  open_project(d)
  dead <- job_status(d)
  expect_identical(dead$state,"interrupted")
  expect_identical(dead$first,3L)
  expect_length(attempt_history(d),2)
  open_project(d)
  expect_equal(job_status(d),dead)
  expect_error(stop_worker(d,first$attempt),"earlier attempt")
  proc <- start_worker(d,expected=dead$attempt)
  expect_error(start_worker(d,expected=dead$attempt),"already running|earlier attempt")
  proc$wait(20000)
  expect_identical(job_status(d)$state,"paused")
  expect_equal(job_status(d)$step,3)
  expect_identical(file.info(file)$mtime,before)
  expect_length(attempt_history(d),3)
  writeLines("[]",file.path(d,"pages-1.json"))
  expect_error(start_worker(d),"changed")
  expect_length(attempt_history(d),3)
})

test_that("RV15 incomplete dispatch, invalid input and terminal receipt recovery are explicit", {
  d <- example_job(TRUE)
  paused <- job_status(d)
  stale <- paused
  stale$state <- "running"
  stale$pid <- Sys.getpid()
  stale$born <- 1
  write_json(file.path(d,"status.json"),stale)
  open_project(d)
  expect_identical(job_status(d),paused)
  id <- short_id()
  private_dir(file.path(d,id))
  record_job(d,list(attempt=id,state="dispatching",first=3L,step=3L,started=stamp()))
  open_project(d)
  expect_identical(job_status(d)$state,"interrupted")
  expect_length(attempt_history(d),2)
  plan <- read_json(file.path(d,"plan.json"))
  plan$question <- "A different task"
  write_json(file.path(d,"plan.json"),plan)
  expect_error(start_worker(d),"question")
  plan$schema <- 999L
  write_json(file.path(d,"plan.json"),plan)
  expect_error(open_project(d),"unsupported")
})

test_that("RV16 first open backs up the earlier project before migrating", {
  d <- example_job()
  claim <- resolve_claim(d,"claim-1")
  save_review(d,claim,"verified","Do not lose",0)
  plan <- read_json(file.path(d,"plan.json"))
  plan$schema <- 1L
  write_json(file.path(d,"plan.json"),plan)
  unlink(list.files(d,pattern="^(receipt-|recipe[.])",full.names=TRUE))
  open_project(d)
  expect_equal(read_json(file.path(d,"plan.json"))$schema,2)
  expect_length(list_backups(dirname(d)),1)
  open_project(d)
  expect_length(list_backups(dirname(d)),1)
  path <- file.path(dirname(d),"Backups",list_backups(dirname(d))[[1]]$id)
  expect_equal(read_json(file.path(path,basename(d),"plan.json"))$schema,1)
  root <- tempfile()
  restored <- job_path(root,restore_project(path,root))
  expect_equal(get_review(restored,claim$id)$notes,"Do not lose")
  expect_equal(verify_steps(restored,check_plan(restored)),5)
})

test_that("RV17 reader archive preserves full cross-kind history without a second writer", {
  root <- private_dir(tempfile())
  source <- private_dir(tempfile())
  sqlite(source,"CREATE TABLE metadata(project TEXT,store_id TEXT);
    INSERT INTO metadata VALUES('demo','original');
    CREATE TABLE history (kind TEXT,item_id TEXT,revision INTEGER,record TEXT,
      PRIMARY KEY(kind,item_id,revision)) WITHOUT ROWID;")
  for (kind in c("finding","claim")) for (i in 1:2) {
    row <- list(project="demo",kind=kind,item_id="same",revision=i,
      notes=paste0("Line 1\nO'Brien ",i),status=c("incorrect","verified")[i],
      context=list(text="Finding",quote_page=2L,result_page=1L),
      source_version="earlier",reason="human")
    sqlite(source,paste0("INSERT INTO history VALUES(",sql_text(kind),",'same',",i,",",
                         sql_text(as_json(row)),");"))
  }
  path <- file.path(source,"reviews.sqlite3")
  before <- file_hash(path)
  id <- import_reader(root,path)
  expect_equal(before,file_hash(path))
  expect_identical(import_reader(root,path),id)
  expect_length(list_archives(root),1)
  expect_equal(list_archives(root)[[1]]$items,2)
  rows <- archive_rows(root,id)
  expect_length(rows,4)
  expect_setequal(vapply(rows,function(x) x$status,""),c("incorrect","verified"))
  expect_identical(rows[[1]]$notes,"Line 1\nO'Brien 2")
  expect_equal(rows[[1]]$result,1)
  expect_equal(rows[[1]]$page,2)
  expect_length(recent_plans(root),0)
  sqlite(source,"UPDATE metadata SET project='other';")
  expect_error(import_reader(root,path),"mismatched")
  expect_length(list_archives(root),1)
  expect_length(archive_rows(root,id),4)
})

test_that("RV18 imported coding results reveal only declared fields and preserve unknowns", {
  sample <- read_json(assets("fixtures","coding.json"))
  expect_length(sample$rounds,2)
  expect_false(sample$applied)
  sample$run_id <- "local"
  sample$rounds[[1]]$detail <- sample$final_text <- sample$patch <- "private text"
  sample$rounds[[2]]$fails <- NULL
  p <- tempfile()
  write_json(p,sample)
  summary <- coding_summary(p)
  expect_false(grepl("private text",as_json(summary)))
  expect_false(summary$example)
  expect_null(summary$rounds[[2]]$fails)
  expect_null(summary$calls)
  expect_identical(summary$rounds[[1]]$verdict,"failed")
  expect_identical(summary$rounds[[2]]$verdict,"passed")
  write_json(p,list(unrelated="data"))
  expect_error(coding_summary(p),"result.json")
})

# Run with a small limit on file size. Like a full disk, a write past it can
# fail only when the file closes.
limited_disk <- function(d,code,blocks) {
  script <- tempfile(fileext=".R")
  writeLines(c("space <- new.env(parent=asNamespace('reviewr'))","space$d <- commandArgs(TRUE)[1]",
    "space$tell <- function(x) cat(tryCatch({force(x);'saved'},error=conditionMessage),'\\n')",
    paste0("suppressWarnings(evalq({",code,"},space))")),script)
  processx::run("/bin/sh",c("-c",paste0("trap '' XFSZ; ulimit -f ",blocks,"; exec \"$0\" \"$@\""),
    file.path(R.home("bin"),"Rscript"),"--vanilla",script,d),
    env=c("current",R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep)),error_on_status=FALSE)
}

test_that("RV222 an earlier reader file that can lack its newest rows is recognized", {
  source <- private_dir(tempfile())
  path <- file.path(source,"reviews.sqlite3")
  sqlite(source,"CREATE TABLE metadata(project TEXT,store_id TEXT);")
  expect_false(reader_logged(path))
  sqlite(source,"PRAGMA journal_mode=WAL; INSERT INTO metadata VALUES('demo','original');")
  expect_true(reader_logged(path))
  sqlite(source,"PRAGMA journal_mode=DELETE;")
  expect_false(reader_logged(path))
  # An upload that is too short to be a database is refused, not misread.
  writeLines("x",path)
  expect_false(reader_logged(path))
  expect_error(import_reader(source,path))
})

test_that("RV218 a write that runs out of space never replaces or claims a saved file", {
  d <- example_job()
  before <- file_hash(file.path(d,"plan.json"))
  notes <- length(read_thread(d))
  out <- limited_disk(d,"tell(write_json(file.path(d,'plan.json'),check_plan(d)));
    tell(sqlite(d,'SELECT 1;'));tell(sqlite(d,'SELECT 1;',TRUE));tell(ask_step(d,3L,'check'))",0)
  lines <- trimws(strsplit(out$stdout,"\n",fixed=TRUE)[[1]])
  expect_length(lines,4L)
  expect_true(all(grepl("free disk space",lines)))
  expect_identical(file_hash(file.path(d,"plan.json")),before)
  expect_length(list.files(d,pattern="^[.]pending|^[.]query",all.files=TRUE),0L)
  expect_length(read_thread(d),notes)
  # The worker stops at the first step that does not fit and resumes later.
  # A block is 512 bytes in some shells and 1024 in others. The paper exceeds 40 of either.
  root <- private_dir(tempfile())
  file <- tempfile(fileext=".txt")
  writeLines(c("Weekend visits rose from 450 to 523.",rep("The rota did not change that month.",1400L)),file)
  d <- job_path(root,new_plan(root,"How did weekend visits change?",data.frame(name="Long.txt",datapath=file)))
  open_project(d)
  limited_disk(d,"w<-start_worker(d);w$wait(25000)",40)
  state <- job_status(d)
  expect_identical(state$state,"failed")
  expect_match(state$message,"free disk space")
  expect_false(file.exists(file.path(d,"pages-1.json")))
  expect_identical(flow_finish(d)$state,"complete")
  expect_length(catalogue(d)$claims,1L)
})

test_that("RV219 a start interrupted before its worker leaves the review ready to start", {
  begin <- function(d,record) {
    id <- short_id()
    private_dir(file.path(d,id))
    if (record) write_json(file.path(d,id,"attempt.json"),list(state="dispatching",attempt=id,step=2L,first=2L))
    file.path(d,id)
  }
  for (record in c(FALSE,TRUE)) {
    root <- private_dir(tempfile())
    d <- job_path(root,new_plan(root,"How did weekend visits change?",example_files()))
    open_project(d)
    begin(d,record)
    expect_identical(job_status(d)$state,"planned")
    open_project(d)
    copy <- job_path(root,restore_project(backup_project(d),root,TRUE))
    expect_identical(flow_finish(d)$state,"complete")
    open_project(copy)
    expect_identical(flow_finish(copy)$state,"complete")
  }
  # Linked revisions begin with a planned record.
  child <- fork9(flow_fixture())
  begin(child,TRUE)
  expect_identical(job_status(child)$state,"planned")
  expect_identical(flow_finish(child)$state,"complete")
  # A lost record after work began still needs a backup.
  unlink(file.path(d,"status.json"))
  expect_error(job_status(d),"missing")
  root <- private_dir(tempfile())
  e <- job_path(root,new_plan(root,"How did weekend visits change?",example_files()))
  replace_text(file.path(begin(e,TRUE),"worker.log"),"Started")
  expect_error(job_status(e),"missing")
})

test_that("RV237 projects from two early builds open when their unfinished tables are empty", {
  tables <- function(d,drop) sqlite(d,paste0(paste0("DROP TRIGGER IF EXISTS count_",c("reference_history","reservations",
    "provider_attempts","provider_receipts"),";",collapse=""),"DROP TABLE IF EXISTS row_counts;",drop))
  d <- flow_fixture()
  tables(d,"DROP TABLE library_head;")
  backup <- backup_project(d)
  expect_silent(open_project(d))
  expect_true("library_head" %in% review_tables(d))
  expect_silent(library_commit(d,preview11(d,"edit",indices=1L,fields=list(year="2020"))))
  copy <- job_path(dirname(d),restore_project(backup,dirname(d),as_copy=TRUE))
  expect_length(library_events(copy),0L)
  # A library that has changes must keep its head.
  tables(d,"DROP TABLE library_head;")
  expect_error(open_project(d),"Incomplete source library")
  sqlite(d,"DELETE FROM library_history;")
  expect_error(open_project(d))
  d <- flow_fixture()
  tables(d,"DROP TABLE provider_receipts;")
  backup <- backup_project(d)
  expect_silent(open_project(d))
  expect_true(send12(d,session12(d))$state=="complete")
  expect_silent(open_project(job_path(dirname(d),restore_project(backup,dirname(d),as_copy=TRUE))))
  tables(d,"DROP TABLE provider_receipts;")
  expect_error(open_project(d),"Incomplete provider")
})
