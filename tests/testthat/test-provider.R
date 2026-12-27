test_that("RV109 a credential and approval last one session and one request", {
  d <- flow_fixture()
  v <- session12(d)
  other <- session12(d)
  expect_false(identical(v$credential,other$credential))
  preview <- provider_preview(d,v,request12(d))
  expect_false(grepl(v$credential,as_json(preview),fixed=TRUE))
  expect_error(provider_decide(d,other,preview$request,TRUE),"session")
  expect_identical(provider_decide(d,v,preview$request,FALSE)$state,"denied")
  expect_error(provider_decide(d,v,preview$request,TRUE),"Preview")
  p <- provider_preview(d,v,request12(d))
  provider_revoke(v)
  expect_error(provider_decide(d,v,p$request,TRUE),"Preview")
  expect_error(provider_preview(d,v,request12(d)),"revoked")
  provider_connect(d,v)
  p <- provider_preview(d,v,request12(d))
  v$ticket$until <- 0
  expect_error(provider_decide(d,v,p$request,TRUE),"expired")
  expect_null(v$credential)
  expect_equal(allowance_view(d)$requests,0)
})

test_that("RV110 the two adapters send only approved text and preserve the instruction boundary", {
  d <- flow_fixture()
  v <- session12(d)
  save_review(d,resolve_claim(d,"claim-1"),"verified","Hidden local verdict",0L)
  r <- request12(d)
  r$selected[[1L]]$to <- 22L
  r$destination <- "unavailable"
  r$model <- "unavailable"
  r$notes <- "Excluded"
  preview <- provider_preview(d,v,r)
  actual <- preview$selection$messages
  expect_equal(preview$selection$files,1L)
  expect_equal(actual[[1]]$role,"system")
  expect_equal(actual[[2]]$role,"user")
  expect_match(actual[[2]]$content,"Average weekend visits")
  expect_false(grepl("Saturday|Maple|Hidden|Excluded|unavailable",as_json(preview)))
  expect_equal(preview$price$model,"mock-model")
  expect_identical(provider_decide(d,v,preview$request,TRUE)$state,"complete")
  chat <- send12(d,v,request12(d,purpose="chat",keys="question"))
  expect_equal(chat$cost,3L)
  expect_equal(allowance_view(d)$spent,9L)
  expect_false(allowance_view(d)$live)
  expect_error(provider_preview(d,v,request12(d,keys="question")),"passage")
  expect_error(provider_preview(d,v,request12(d,keys=c("claim-1","claim-1"))),"selection")
  expect_error(provider_preview(d,v,request12(d,purpose="live")),"offline")
})

test_that("RV111 retry requires a fresh approval and the same cumulative ceiling", {
  d <- flow_fixture()
  v <- session12(d)
  result <- send12(d,v,request12(d,"failure",ceiling=9L))
  expect_identical(result$state,"failed")
  expect_equal(result$cost,1)
  p <- provider_preview(d,v,retry=TRUE)
  expect_identical(p$attempt,2L)
  expect_equal(p$spent,1L)
  expect_false(identical(p$request,result$request))
  expect_identical(provider_decide(d,v,p$request,TRUE)$state,"complete")
  expect_error(provider_decide(d,v,p$request,TRUE),"Preview")
  expect_error(provider_preview(d,v,retry=TRUE),"failure")
  ledger <- provider_ledger(d)
  expect_length(ledger$runs,1)
  expect_equal(ledger$budget$spent,7L)
  expect_identical(ledger$rows[[1L]]$scope,ledger$rows[[2L]]$scope)
  send12(d,v,request12(d,"failure",ceiling=8L))
  expect_error(provider_preview(d,v,retry=TRUE),"run's limit")
  expect_equal(allowance_view(d)$requests,3)
})

test_that("RV112 stale prices, caps, files, writing and rejected inputs never dispatch", {
  d <- flow_fixture()
  v <- session12(d)
  expect_error(send12(d,v,request12(d,"price")),"Price changed")
  expect_error(provider_preview(d,v,request12(d,ceiling=7L)),"run's limit")
  p <- provider_preview(d,v,request12(d))
  set_allowance(d,40L,1L)
  expect_error(provider_decide(d,v,p$request,TRUE),"changed")
  x <- request12(d)
  x$selected[[1L]]$to <- 10000L
  expect_error(provider_preview(d,v,x),"position")
  write <- function(text) writing_save(d,list(project=basename(d),action="edit",block="opening",
    revision=writing_read(d)$revision,from=0,to=0,before="",after=text))
  write("New text.")
  p <- provider_preview(d,v,request12(d,purpose="chat",keys="block-opening"))
  write("Later. ")
  expect_error(provider_decide(d,v,p$request,TRUE),"changed")
  p <- provider_preview(d,v,request12(d))
  file <- file.path(d,"1.pdf")
  mtime <- file.mtime(file)
  bytes <- readBin(file,"raw",n=file.size(file))
  bytes[1] <- as.raw(0L)
  writeBin(bytes,file)
  Sys.setFileTime(file,mtime)
  expect_error(provider_decide(d,v,p$request,TRUE),"changed")
  expect_length(provider_ledger(d)$rows,0)
  expect_equal(allowance_view(d)$remaining,40L)
})

test_that("RV113 unknown costs persist through a linked run, restore and single settlement", {
  d <- flow_fixture()
  v <- session12(d,20L)
  child <- fork9(d)
  flow_finish(child)
  lost <- send12(d,v,request12(d,"timeout"))
  expect_null(lost$cost)
  expect_equal(allowance_view(child)$held,8L)
  expect_identical(allowance_view(child)$spent,0)
  expect_error(settle_cost(child,lost$request,0),"receipt")
  expect_error(reserve_cost(d,short_id(),"review",1L,1L),"blocked")
  expect_error(set_allowance(child,100,1L),"pending")
  open_project(d)
  fresh <- session12(child)
  expect_error(provider_preview(child,fresh,request12(child,purpose="chat")),"pending")
  restored <- job_path(dirname(d),restore_project(backup_project(child),dirname(d),TRUE))
  hold <- provider_screen(restored,provider_session())$hold
  expect_identical(hold$request,lost$request)
  expect_error(provider_reconcile(restored,hold$request,0),"receipt")
  provider_reconcile(restored,hold$request,hold$receipt)
  expect_equal(allowance_view(restored)$remaining,14L)
  expect_equal(allowance_view(d)$held,8L)
  provider_reconcile(child,lost$request,6L)
  expect_error(provider_reconcile(d,lost$request,6L),"already")
  expect_error(provider_receipt(d,lost$request,"complete",6L),"rejected")
  expect_equal(allowance_view(child)$remaining,14L)
  expect_equal(send12(child,fresh,request12(child,purpose="chat"))$cost,3L)
  expect_equal(allowance_view(d)$spent,9L)
})

test_that("RV114 redaction excludes private fields from the request, receipts and exports", {
  d <- flow_fixture()
  v <- session12(d)
  synthetic <- paste0("rv-test-",short_id())
  text <- paste("Private data",synthetic,"person@example.invalid","password=fixture-value")
  writing_save(d,list(project=basename(d),action="edit",block="opening",
    revision=0L,from=0,to=0,before="",after=text))
  save_review(d,resolve_claim(d,"claim-1"),"incorrect","Never send this",0L)
  p <- provider_preview(d,v,request12(d,purpose="chat",keys="block-opening"))
  expect_equal(p$selection$masked,1L)
  expect_match(p$selection$messages[[2]]$content,"redacted")
  expect_match(p$selection$messages[[2]]$content,"Private data")
  provider_decide(d,v,p$request,TRUE)
  out <- export_bundle(d)
  records <- paste(as_json(p),as_json(provider_screen(d,v)),as_json(provider_ledger(d)$rows),
    paste(unlist(lapply(file.path(out$folder,verify_bundle(out)),readLines)),collapse=" "))
  expect_false(grepl(synthetic,records,fixed=TRUE))
  expect_false(grepl(v$credential,records,fixed=TRUE))
  expect_false(grepl("fixture-value|person@example|Never send this",records))
  expect_false(grepl("Private data",as_json(provider_records(d))))
  expect_false(any(unname(local_env()) %in% c(synthetic,v$credential)))
  expect_identical(length(read_thread(d)),0L)
})

test_that("RV115 parallel approvals against the same allowance cannot both spend it", {
  d <- flow_fixture()
  set_allowance(d,8L,0L)
  root <- dirname(d)
  runner <- file.path(root,"approve.R")
  writeLines(c(
    'args <- commandArgs(TRUE); d <- args[1]; label <- args[2]; root <- dirname(d)',
    'f <- function(k) getFromNamespace(k,"reviewr")',
    'v <- f("provider_session")(); f("provider_connect")(d,v)',
    'r <- f("provider_choices")(d)[["claim-1"]]',
    'x <- list(purpose="review",scenario="success",ceiling=8L,',
    'selected=list(list(key=r$key,version=r$version,from=0L,to=10L)))',
    'p <- f("provider_preview")(d,v,x)',
    'writeLines("ready",file.path(root,label))',
    'for(i in seq_len(600L)) { if(file.exists(file.path(root,"go"))) break; Sys.sleep(.025) }',
    'stopifnot(file.exists(file.path(root,"go")))',
    'state <- tryCatch(f("provider_decide")(d,v,p$request,TRUE)$state,',
    'error=function(e) if(grepl("remaining project limit",conditionMessage(e))) "blocked" else "error")',
    'writeLines(state,file.path(root,paste0(label,".finished")))'),runner)
  ids <- c("one","two")
  children <- lapply(ids,function(id) processx::process$new(file.path(R.home("bin"),"Rscript"),
    c("--vanilla",runner,d,id),env=local_env()))
  on.exit(for (child in children) if (child$is_alive()) child$kill(),add=TRUE)
  ready <- file.path(root,ids)
  for (i in 1:400) { if (all(file.exists(ready))) break; Sys.sleep(.025) }
  expect_true(all(file.exists(ready)))
  file.create(file.path(root,"go"))
  for (child in children) {
    child$wait(15000)
    expect_equal(child$get_exit_status(),0L)
  }
  states <- vapply(file.path(root,paste0(ids,".finished")),readLines,"")
  expect_setequal(unname(states),c("complete","blocked"))
  expect_length(provider_records(d),1L)
  expect_equal(allowance_view(d)$spent,6L)
  expect_equal(allowance_view(d)$held,0)
})
