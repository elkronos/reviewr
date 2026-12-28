test_that("RV116 a changed file with updated plan metadata cannot borrow an earlier excerpt", {
  d <- flow_fixture()
  v <- session12(d)
  p <- provider_preview(d,v,request12(d))
  plan <- check_plan(d)
  path <- file.path(d,plan$papers[[1L]]$file)
  writeLines("An updated document.",path)
  plan$papers[[1L]]$hash <- file_hash(path)
  write_json(file.path(d,"plan.json"),plan)
  expect_error(provider_decide(d,v,p$request,TRUE),"changed")
  expect_error(provider_preview(d,v,request12(d)),"changed")
  expect_equal(allowance_view(d)$requests,0)
  expect_length(provider_records(d),0)
})

test_that("RV117 a lost attempt record cannot turn an unresolved call into a manual reservation", {
  d <- flow_fixture()
  v <- session12(d)
  lost <- send12(d,v,request12(d,"timeout"))
  sqlite(d,"DELETE FROM provider_attempts;")
  expect_error(provider_ledger(d),"receipt")
  expect_error(settle_cost(d,lost$request,0L),"receipt")
  expect_error(backup_project(d),"receipt")
  expect_error(open_project(d),"receipt")
  expect_error(send12(d,v),"receipt")
})

test_that("RV118 a plausible but different amount or decision cannot become a confirmed receipt", {
  d <- flow_fixture()
  v <- session12(d)
  send12(d,v)
  sqlite(d,"UPDATE reservations SET cost=1;")
  expect_error(provider_ledger(d),"receipt")
  expect_error(open_project(d),"receipt")
  sqlite(d,"UPDATE reservations SET cost=6; UPDATE provider_attempts SET state='failed';")
  expect_error(provider_ledger(d),"receipt")
  expect_error(backup_project(d),"receipt")
  expect_error(send12(d,v),"receipt")
})

test_that("RV119 access ending while rebuilding scope cancels before the local call", {
  d <- flow_fixture()
  v <- session12(d)
  p <- provider_preview(d,v,request12(d))
  scope <- provider_scope
  n <- calls <- 0L
  testthat::local_mocked_bindings(
    provider_scope=function(...) {
      n <<- n+1L
      value <- scope(...)
      if (n==2L) provider_revoke(v)
      value
    },
    provider_mock=function(...) {
      calls <<- calls+1L
      list(state="complete",cost=6L)
    },.package="reviewr")
  expect_error(provider_decide(d,v,p$request,TRUE),"changed|expired|revoked")
  expect_equal(calls,0L)
  expect_equal(allowance_view(d)$spent,0L)
  expect_equal(allowance_view(d)$held,0L)
  expect_identical(provider_records(d)[[1]]$state,"cancelled")
})

test_that("RV120 an unconfirmed reply holds the maximum without copying error text into the ledger", {
  d <- flow_fixture()
  v <- session12(d)
  calls <- 0L
  captured <- NULL
  testthat::local_mocked_bindings(provider_mock=function(messages,price,scenario) {
    calls <<- calls+1L
    captured <<- messages
    stop("Private reply text")
  },.package="reviewr")
  x <- request12(d)
  x$selected[[1]]$to <- 22L
  p <- provider_preview(d,v,x)
  e <- tryCatch(provider_decide(d,v,p$request,TRUE),error=conditionMessage)
  expect_match(e,"No confirmed receipt")
  expect_false(grepl("Private reply text",e))
  expect_identical(captured,p$selection$messages)
  expect_false(grepl("Saturday|Maple|Harbor|rv-test-",as_json(captured)))
  expect_error(provider_decide(d,v,p$request,TRUE),"Preview")
  open_project(d)
  expect_error(send12(d,session12(d)),"pending")
  expect_equal(calls,1L)
  hold <- provider_screen(d,provider_session())$hold
  expect_null(hold$receipt)
  expect_equal(hold$amount,8L)
  expect_error(provider_reconcile(d,hold$request,9L),"rejected")
  provider_reconcile(d,hold$request,3L)
  expect_equal(allowance_view(d)$spent,3L)
  expect_false(grepl("Private reply text|Average weekend visits",as_json(provider_records(d))))
})

test_that("RV121 retry scope and the approved price survive neither an edit nor clock rollback", {
  d <- flow_fixture()
  v <- session12(d)
  send12(d,v,request12(d,"failure"))
  v$retry$selection$selected <- request12(d,keys="claim-2")$selected
  expect_error(provider_preview(d,v,retry=TRUE),"scope")
  v$retry$selection$selected <- request12(d)$selected
  v$retry$selection$ceiling <- 100L
  expect_error(provider_preview(d,v,retry=TRUE),"scope")
  p <- provider_preview(d,v,request12(d))
  v$clock <- v$clock+120
  expect_error(provider_decide(d,v,p$request,TRUE),"expired")
  expect_null(v$credential)
  expect_equal(allowance_view(d)$requests,1L)
  expect_equal(allowance_view(d)$spent,1L)
})

test_that("RV122 common credential formats and process settings stay outside the mock boundary", {
  formats <- c("Authorization: Bearer","api_key =","DB_PASSWORD:","access_token=",
               "client-secret:","private_key=","PASSWORD =","X-Api-Key:")
  marker <- paste0("fixture",short_id())
  examples <- paste(formats,marker)
  clean <- vapply(examples,provider_clean,"",USE.NAMES=FALSE)
  expect_false(any(grepl(marker,clean,fixed=TRUE)))
  expect_identical(provider_clean("This value is ordinary."),"This value is ordinary.")
  old <- Sys.getenv("REVIEWR_TEST_TOKEN",unset=NA_character_)
  on.exit(if (is.na(old)) Sys.unsetenv("REVIEWR_TEST_TOKEN") else Sys.setenv(REVIEWR_TEST_TOKEN=old),
          add=TRUE)
  Sys.setenv(REVIEWR_TEST_TOKEN=marker)
  expect_identical(provider_clean(paste("sample",marker)),"[withheld]")
  child <- processx::run(file.path(R.home("bin"),"Rscript"),
    c("--vanilla","-e",'stopifnot(!nzchar(Sys.getenv("REVIEWR_TEST_TOKEN")))'),env=local_env())
  expect_equal(child$status,0L)
  expect_false("REVIEWR_TEST_TOKEN" %in% names(local_env()))
})

test_that("RV123 a project cannot substitute a symlink for the approved page text", {
  d <- flow_fixture()
  v <- session12(d)
  p <- provider_preview(d,v,request12(d))
  page <- file.path(d,"pages-1.json")
  other <- tempfile()
  stopifnot(file.copy(page,other))
  unlink(page)
  expect_true(file.symlink(other,page))
  expect_error(provider_decide(d,v,p$request,TRUE),"changed|unavailable")
  expect_equal(allowance_view(d)$requests,0L)
})

test_that("RV124 removing one approved passage cancels a two-paper request and preserves both originals", {
  d <- flow_fixture()
  v <- session12(d)
  hit <- link11(d)
  library_commit(d,hit)
  x <- request12(d,keys=c("claim-2",hit$event$id))
  p <- provider_preview(d,v,x)
  expect_equal(p$selection$files,2L)
  expect_length(p$selection$labels,2L)
  data <- p$selection$messages[[2]]$content
  expect_match(data,"320 per week")
  expect_match(data,"sample. 1/2 HARBOR LIBRARY",fixed=TRUE)
  expect_false(grepl("Private explanation|Harbor.pdf|Maple.txt",data))
  library_commit(d,preview11(d,"unlink",remove=hit$event$id))
  expect_error(provider_decide(d,v,p$request,TRUE),"offline option|changed")
  expect_identical(allowance_view(d)$requests,0L)
  expect_true(all(vapply(check_plan(d)$papers,function(p) original_unchanged(d,p),logical(1))))
})

test_that("RV125 a stale confirmation cannot follow a manual reservation or a different project", {
  d <- flow_fixture()
  v <- session12(d)
  second <- fork9(d)
  flow_finish(second)
  p <- provider_preview(d,v,request12(d))
  id <- short_id()
  reserve_cost(second,id,"review",2L,1L)
  settle_cost(d,id,0L)
  expect_error(provider_decide(d,v,p$request,TRUE),"changed")
  expect_equal(allowance_view(second)$spent,0L)
  p <- provider_preview(d,v,request12(d))
  expect_error(provider_decide(second,v,p$request,TRUE),"revoked")
  expect_null(v$credential)
  expect_length(provider_records(d),0L)
  expect_identical(allowance_view(d)$requests,1L)
})

test_that("RV231 keys from common services are masked and ordinary research text is not", {
  marker <- short_id()
  long <- paste0(marker,short_id())
  keys <- c(paste0("AKIA",toupper(substr(long,1,16))),paste0("AIza",substr(long,1,35)),
    paste0("xoxb-",marker),paste0("glpat-",marker),paste0("hf_",long),paste0("sk_live_",marker),
    paste0("rk_live_",marker),paste0("eyJ",marker,".eyJ",marker,".",marker),
    paste0("pwd=",marker),paste0("pass: ",marker,"1a"),paste0("passphrase: ",marker),
    paste0("tokens: [\"",marker,"1a\"]"),paste0("My password is ",marker,"1"),
    paste0("postgres://admin:",marker,"@db.invalid/x"),
    paste0("-----BEGIN PRIVATE KEY-----\nAAAA\n",marker,"\n-----END PRIVATE KEY-----"),
    paste0("-----BEGIN RSA PRIVATE KEY-----\nAAAA\n",marker),
    paste0("jdbc:sqlserver://db.invalid:1433;user=sa;password=a@",marker,";encrypt=true"),
    paste0("redis://cache.invalid:6379?password=a@",marker),paste0("passwords: a1@",marker))
  clean <- vapply(paste("Before",keys),provider_clean,"",USE.NAMES=FALSE)
  expect_false(any(grepl(substr(marker,1,16),clean,ignore.case=TRUE)))
  expect_true(all(startsWith(clean,"Before")))
  # Text after a key block stays.
  expect_match(provider_clean(paste0(keys[15],"\nAfter.")),"After.",fixed=TRUE)
  plain <- c("Tokens: 1,200,000 per corpus.","Second pass: two reviewers screened 40 titles.",
    "Pass: p<0.0001 for all arms.","Secrets: a review of 12 archives.","Passwords: a survey.",
    "The token was removed in 1999.","The password is required at login.",
    "See https://doi.org/10.1000/xyz123 for details.","Ratio 3:4 at https://example.org:8080/a")
  expect_identical(vapply(plain,provider_clean,"",USE.NAMES=FALSE),plain)
})

test_that("RV239 a request that vanishes with its receipt cannot free its held amount", {
  d <- flow_fixture()
  v <- session12(d)
  send12(d,v,request12(d,"timeout"))
  held <- allowance_view(d)$pending[[1]]$request
  child <- fork9(d)
  backup <- backup_project(child)
  lose <- function(dir) sqlite(dir,paste0("DELETE FROM provider_attempts WHERE request='",held,
    "'; DELETE FROM provider_receipts WHERE request='",held,"';"))
  # A copy of a linked review carries the count with the balance.
  copy <- job_path(dirname(d),restore_project(backup,dirname(d),as_copy=TRUE))
  expect_silent(open_project(copy))
  expect_equal(allowance_view(copy)$requests,1L)
  lose(copy)
  expect_error(allowance_view(copy),"missing from the spending record")
  lose(d)
  expect_error(settle_cost(d,held,0L),"missing from the spending record")
  expect_error(allowance_view(child),"missing from the spending record")
  expect_error(backup_project(child),"missing from the spending record")
  expect_error(provider_ledger(d),"missing from the spending record")
  sqlite(d,"DELETE FROM reservations;")
  expect_error(open_project(d),"missing from the spending record")
  # A project from the previous build gets its count when it is opened.
  old <- flow_fixture()
  set_allowance(old,100,0L)
  reserve_cost(old,short_id(),"chat",10L,1L)
  sqlite(old,paste0(paste0("DROP TRIGGER count_",c("reference_history",ledger_tables),";",collapse=""),
                    "DROP TABLE row_counts;"))
  expect_equal(allowance_view(old)$held,10)
  expect_silent(open_project(old))
  settle_cost(old,allowance_view(old)$pending[[1]]$request,4L)
  sqlite(old,"DELETE FROM reservations;")
  expect_error(allowance_view(old),"missing from the spending record")
})
