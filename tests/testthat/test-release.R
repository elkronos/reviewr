test_that("RV176 an incompatible plan stays inspectable and cannot dispatch a worker", {
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"Weekend visits?",example_files()))
  open_project(d)
  plan <- check_plan(d)
  plan$engine <- "999.0.0"
  write_json(file.path(d,"plan.json"),plan)
  before <- list.files(d)
  expect_match(catalogue(d)$runBlock,"harnessr")
  expect_error(start_worker(d,expected="planned"),"harnessr")
  expect_identical(list.files(d),before)
  expect_identical(job_status(d)$state,"planned")
  expect_identical(check_plan(d),plan)
  plan$schema <- "2"
  write_json(file.path(d,"plan.json"),plan)
  expect_error(check_plan(d),"unsupported")
})

test_that("RV177 backup identity and state are checked before publishing a restore", {
  d <- flow_fixture()
  backup <- backup_project(d)
  meta <- verify_snapshot(backup)
  root <- private_dir(tempfile())
  path <- file.path(backup,"manifest.json")
  for (field in c("state","question","project","format")) {
    bad <- meta
    bad[[field]] <- NULL
    bad[[paste0(field,"_old")]] <- meta[[field]]
    write_json(path,bad)
    expect_error(restore_project(backup,root),"[Bb]ackup")
    expect_false(file.exists(file.path(root,basename(d))))
    if (dir.exists(file.path(root,basename(d)))) root <- private_dir(tempfile())
  }
  write_json(path,meta)
  expect_identical(verify_snapshot(backup),meta)
})

legacy_review <- function() {
  d <- flow_fixture()
  claim <- resolve_claim(d,"claim-1")
  save_review(d,claim,"incorrect","Keep both revisions",0L,1L)
  save_review(d,claim,"verified","Second review",1L,1L)
  write_draft(d,claim,short_id(),list(id=claim$id,revision=2L,status="verified",notes="Unfinished"))
  writing_save(d,list(project=basename(d),action="edit",block="opening",
    from=0L,to=0L,before="",after="Saved text",revision=0L))
  plan <- check_plan(d)
  plan$schema <- 1L
  write_json(file.path(d,"plan.json"),plan)
  unlink(list.files(d,pattern="^(receipt-|recipe[.])",full.names=TRUE))
  d
}

test_that("RV178 an original-format rollback preserves every file and never overwrites", {
  d <- legacy_review()
  open_project(d)
  backup <- file.path(dirname(d),"Backups",check_plan(d)$rollback)
  meta <- verify_snapshot(backup)
  root <- private_dir(tempfile())
  id <- restore_project(backup,root,original=TRUE)
  restored <- job_path(root,id)
  expect_identical(id,basename(d))
  expect_identical(check_plan(restored)$schema,1L)
  expect_identical(part_hashes(restored,snapshot_paths(restored)),meta$hashes)
  expect_identical(writing_read(restored),writing_read(d))
  expect_identical(history_for(restored,"claim-1"),history_for(d,"claim-1"))
  # Schema 1 lacks modern page receipts. Look up the draft with the same
  # project and source identity, without upgrading the restored folder.
  expect_identical(draft_list(restored,resolve_claim(d,"claim-1"))[[1]]$notes,"Unfinished")
  expect_error(restore_project(backup,root,original=TRUE),"already exists")
  expect_error(restore_project(backup,tempfile(),TRUE,TRUE),"original")
  expect_identical(verify_snapshot(backup),meta)
  open_project(restored)
  expect_identical(check_plan(restored)$schema,2L)
  expect_identical(draft_list(restored,resolve_claim(restored,"claim-1"))[[1]]$notes,"Unfinished")
  expect_identical(verify_snapshot(backup),meta)
})

test_that("RV179 an interrupted migration reuses its original verified backup", {
  d <- legacy_review()
  original <- snapshot_locked(d,"upgrade")
  marker <- file.path(d,"upgrade-pending.json")
  write_json(marker,list(backup=basename(original)))
  verify_steps(d,check_plan(d),legacy=TRUE)
  open_project(d)
  expect_identical(check_plan(d)$rollback,basename(original))
  expect_length(list_backups(dirname(d)),1L)
  expect_false(file.exists(marker))
  expect_identical(check_plan(d)$schema,2L)
  expect_identical(get_review(d,"claim-1")$revision,2L)
  expect_identical(writing_read(d)$revision,1L)
  expect_identical(verify_snapshot(original)$revisions,2L)
  open_project(d)
  expect_length(list_backups(dirname(d)),1L)
})

test_that("RV180 a changed backup blocks a pending migration without replacing the original", {
  d <- legacy_review()
  original <- snapshot_locked(d,"upgrade")
  write_json(file.path(d,"upgrade-pending.json"),list(backup=basename(original)))
  writeLines("damaged",file.path(original,basename(d),"1.pdf"))
  expect_error(open_project(d),"[Bb]ackup")
  expect_identical(check_plan(d)$schema,1L)
  expect_length(list_backups(dirname(d)),1L)
  expect_false(file.exists(file.path(d,"recipe.json")))
  expect_identical(get_review(d,"claim-1")$notes,"Second review")
})

test_that("RV181 changed work during an interrupted upgrade blocks automatic retry", {
  d <- legacy_review()
  original <- snapshot_locked(d,"upgrade")
  marker <- file.path(d,"upgrade-pending.json")
  write_json(marker,list(backup=basename(original)))
  sqlite(d,"DELETE FROM drafts;")
  expect_error(open_project(d),"changed during")
  expect_identical(check_plan(d)$schema,1L)
  expect_true(file.exists(marker))
  expect_identical(verify_snapshot(original)$revisions,2L)
  expect_length(list_backups(dirname(d)),1L)
})

test_that("RV182 one server owns a projects folder and releases it even after an error", {
  root <- private_dir(tempfile())
  other <- private_dir(tempfile())
  project_lock(root,{
    expect_error(project_lock(root,stop("second writer"),server=TRUE),"projects folder")
    expect_identical(project_lock(other,42L,server=TRUE),42L)
    expect_identical(project_lock(root,"independent change"),"independent change")
  },server=TRUE)
  expect_error(project_lock(root,stop("interrupted server"),server=TRUE),"interrupted server")
  expect_true(project_lock(root,TRUE,server=TRUE))
})

test_that("RV207 a busy or exited SQLite shell cannot acknowledge a workspace lock", {
  attempt <- function(server=TRUE, output="ready", error="silent", live=TRUE, reply="ready") {
    lock <- list(
      write_input=function(text) {
        lines <- strsplit(text, "\n", fixed=TRUE)[[1]]
        if (!identical(lines, c(if (server) ".timeout 200" else ".timeout 3000",
                                "BEGIN IMMEDIATE;", ".print ready"))) stop("Unsafe lock sequence")
      },
      poll_io=function(timeout) c(output=output, error=error),
      read_output_lines=function() reply,
      is_alive=function() live
    )
    acquire_project_lock(lock, server)
  }
  expect_true(attempt())
  expect_true(attempt(server=FALSE))
  expect_false(attempt(error="ready"))
  expect_false(attempt(server=FALSE, error="ready"))
  expect_false(attempt(live=FALSE))
  expect_false(attempt(output="timeout"))
  expect_false(attempt(reply=c("ready", "ready")))

  root <- private_dir(tempfile())
  entered <- FALSE
  project_lock(root, {
    expect_error(project_lock(root, entered <- TRUE, server=TRUE), "projects folder")
    expect_false(entered)
  }, server=TRUE)
  expect_true(project_lock(root, TRUE, server=TRUE))
})

test_that("RV183 clearing staged papers with brackets in the root respects other imports", {
  base <- private_dir(tempfile())
  root <- private_dir(file.path(base,"trial[1]"))
  neighbor <- private_dir(file.path(base,"trial1"))
  paper <- example_files()[1,,drop=FALSE]
  state <- intake_update(root,"empty","add","First?",paper)
  other <- intake_update(neighbor,"empty","add","Second?",paper)
  path <- intake_path(intake_dir(root),state$items[[1]])
  keep <- intake_path(intake_dir(neighbor),other$items[[1]])
  cleared <- intake_update(root,state$revision,"clear")
  expect_identical(cleared,empty_intake())
  expect_false(file.exists(path))
  expect_false(file.exists(file.path(intake_dir(root),"pending.json")))
  expect_identical(intake_state(neighbor),other)
  expect_identical(file_hash(keep),other$items[[1]]$hash)
})

test_that("RV184 an upgrade removes only the literal pending marker", {
  base <- private_dir(tempfile())
  d <- legacy_review()
  target <- private_dir(file.path(base,"copy[2]"))
  project <- job_path(target,basename(d))
  stopifnot(file.rename(d,project))
  other <- private_dir(file.path(base,"copy2",basename(d)))
  marker <- file.path(other,"upgrade-pending.json")
  writeLines("retain",marker)
  open_project(project)
  expect_identical(check_plan(project)$schema,2L)
  expect_false(file.exists(file.path(project,"upgrade-pending.json")))
  expect_true(file.exists(marker))
  expect_identical(get_review(project,"claim-1")$notes,"Second review")
})

test_that("RV217 the local server answers only its own page", {
  ask <- function(...) local_request(list(...))
  for (host in c("127.0.0.1:8776","localhost:8776","127.0.0.1")) {
    expect_true(ask(HTTP_HOST=host))
    expect_true(ask(HTTP_HOST=host,HTTP_ORIGIN=paste0("http://",host)))
  }
  for (origin in c("http://127.0.0.1:9000","http://localhost:8776","https://127.0.0.1:8776","null","http://example.invalid",""))
    expect_false(ask(HTTP_HOST="127.0.0.1:8776",HTTP_ORIGIN=origin),info=origin)
  for (host in c("example.invalid","example.invalid:8776","127.0.0.1.example.invalid:8776","127.0.0.1:8776@example.invalid",""))
    expect_false(ask(HTTP_HOST=host,HTTP_ORIGIN=paste0("http://",host)),info=host)
  # Exercise a running server with real sockets.
  root <- private_dir(tempfile())
  port <- httpuv::randomPort(20000L,40000L,host="127.0.0.1")
  own <- paste0("127.0.0.1:",port)
  server <- processx::process$new(file.path(R.home("bin"),"Rscript"),c("--vanilla","-e",
    "x<-commandArgs(TRUE);reviewr::run_reviewr(x[1],as.integer(x[2]),FALSE)",root,port),
    stdout=NULL,stderr=NULL,env=c("current",R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep)))
  on.exit(server$kill())
  # Send a request and, for a socket, the page's first message. Return the reply.
  talk <- function(host,origin=NULL,socket=FALSE) {
    con <- suppressWarnings(socketConnection("127.0.0.1",port,open="r+b",blocking=FALSE,timeout=5))
    on.exit(close(con))
    writeLines(c(paste0("GET ",if (socket) "/websocket/" else "/"," HTTP/1.1"),paste0("Host: ",host),
      if (!is.null(origin)) paste0("Origin: ",origin),
      if (socket) c("Upgrade: websocket","Connection: Upgrade","Sec-WebSocket-Version: 13",
        "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==") else "Connection: close",""),con,sep="\r\n")
    got <- raw()
    sent <- !socket
    stop_at <- Sys.time()+if (socket) 3 else 5
    while (Sys.time()<stop_at) {
      got <- c(got,readBin(con,"raw",65536L))
      text <- rawToChar(got[got!=0])
      if (!sent && grepl("\r\n\r\n",text,fixed=TRUE,useBytes=TRUE)) {
        body <- charToRaw('{"method":"init","data":{".clientdata_url_search":""}}')
        writeBin(c(as.raw(c(129L,128L+length(body),0L,0L,0L,0L)),body),con)
        sent <- TRUE
      }
      if (!socket && grepl("^HTTP/1[.]1 [0-9]+",text,useBytes=TRUE)) break
      if (socket && grepl('"recent"',text,fixed=TRUE,useBytes=TRUE)) break
      Sys.sleep(.02)
    }
    text
  }
  for (i in 1:200) {
    ready <- tryCatch(grepl("^HTTP/1[.]1 200",talk(own),useBytes=TRUE),error=function(e) FALSE)
    if (ready || !server$is_alive()) break
    Sys.sleep(.1)
  }
  expect_true(ready)
  expect_match(talk(paste0("example.invalid:",port)),"^HTTP/1[.]1 403",useBytes=TRUE)
  expect_true(grepl('"recent"',talk(own,paste0("http://",own),TRUE),fixed=TRUE,useBytes=TRUE))
  expect_false(grepl('"recent"',talk(own,"http://127.0.0.1:9000",TRUE),fixed=TRUE,useBytes=TRUE))
  expect_false(grepl('"recent"',talk(own,"null",TRUE),fixed=TRUE,useBytes=TRUE))
  host <- paste0("example.invalid:",port)
  expect_false(grepl('"recent"',talk(host,paste0("http://",host),TRUE),fixed=TRUE,useBytes=TRUE))
})

test_that("RV225 the app is served as its own page and never inside another page's frame", {
  app <- reviewr_app(private_dir(tempfile()))
  status <- function(...) app$httpHandler(list2env(list(REQUEST_METHOD="GET",PATH_INFO="/",
    QUERY_STRING="",HTTP_HOST="127.0.0.1:8790",...)))$status
  for (place in c("iframe","frame","embed","object","IFRAME"))
    expect_identical(as.integer(status(HTTP_SEC_FETCH_DEST=place)),403L,info=place)
  expect_equal(status(HTTP_SEC_FETCH_DEST="document"),200)
  expect_equal(status(),200)
})
