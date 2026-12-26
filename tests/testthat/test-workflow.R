flow_fixture <- function(coded=FALSE) {
  root <- private_dir(tempfile())
  id <- if (coded) citation_trial(root) else new_plan(root,"How did weekend visits change?",example_files())
  dir <- job_path(root,id)
  open_project(dir)
  flow_finish(dir)
  dir
}

flow_finish <- function(d) {
  w <- start_worker(d)
  w$wait(25000)
  state <- job_status(d)
  stopifnot(state$state=="complete",w$get_exit_status()==0L)
  state
}

proposal9 <- function(d,indices=seq_along(p$papers),question=p$question,
                      values=workflow_values(p),restart="Auto") {
  p <- check_plan(d)
  edit <- list(indices=indices,question=question,values=values,restart=restart)
  flow_preview(d,workflow_version(p),edit)
}

fork9 <- function(d,x=proposal9(d)) {
  id <- flow_save(d,x)
  child <- job_path(dirname(d),id)
  open_project(child)
  child
}

test_that("RV70 only matching dependencies are reused and a new run waits for a person", {
  d <- flow_fixture()
  x <- proposal9(d)
  expect_equal(x$link$first,5)
  expect_equal(proposal9(d,restart="Extract")$link$first,4)
  expect_equal(proposal9(d,restart="Gather")$link$first,2)
  expect_equal(proposal9(d,question="Did the hours change?")$link$first,3)
  expect_equal(proposal9(d,values=workflow_defaults(TRUE))$link$first,5)
  expect_error(proposal9(d,indices=c(3,1)),"original order")
  expect_error(proposal9(d,indices=2:3,restart="Extract"),"Gather")
  expect_error(proposal9(d,restart="Shell"),"supported restart")
  values <- workflow_defaults()
  values$minimum <- 999L
  child <- fork9(d,proposal9(d,values=values))
  expect_identical(job_status(child)$state,"planned")
  expect_false(workflow_info(child)$editable)
  expect_length(attempt_history(child),0L)
  expect_identical(stage_data(d,2),stage_data(child,2))
  expect_null(stage_data(child,3))
  expect_equal(flow_finish(child)$first,3)
  expect_length(catalogue(child)$claims,0)
  expect_length(catalogue(d)$claims,2)
  expect_length(flow_overview(d)$others,1)
  expect_equal(flow_compare(child,basename(d))$rows[[1]]$change,"Changed")
  expect_equal(flow_finish(fork9(child))$first,5)
})

test_that("RV71 coded papers keep corrected references through reindexing without private decisions", {
  d <- flow_fixture(TRUE)
  paper <- check_plan(d)$papers
  i <- which(vapply(paper,function(x) !is.null(x$coding),logical(1)))[2]
  a <- resolve_claim(d,paste0("claim-",i))
  save_review(d,a,"incorrect","PRIVATE NOTE",0L)
  old <- proposal9(d,indices=i)
  fields <- reference_view(d,i)$fields
  fields$year <- "2020"
  commit_reference(d,preview_reference(d,i,0,fields,"PRIVATE REASON"))
  expect_error(fork9(d,old),"changed")
  child <- fork9(d,proposal9(d,indices=i))
  expect_equal(flow_finish(child)$first,2)
  expect_identical(resolve_claim(child,"claim-1")$record,a$record)
  expect_equal(reference_view(child,1)$fields$year,"2020")
  expect_false(grepl("PRIVATE",as_json(reference_view(child,1))))
  expect_identical(catalogue(child)$claims[[1]]$verdict,"unreviewed")
  expect_equal(catalogue(d)$claims[[2]]$verdict,"incorrect")
  expect_equal(flow_compare(child,basename(d))$rows[[i]]$change,"Same")
  expect_error(proposal9(child,values=utils::modifyList(workflow_defaults(),list(minimum=3))),"Coded")
})

test_that("RV72 step comparisons stay pinned to the selected pair and both versions", {
  d <- flow_fixture()
  ask_step(d,2L,"check")
  save_review(d,resolve_claim(d,"claim-1"),"verified","PRIVATE",0L)
  first <- fork9(d)
  flow_finish(first)
  second <- fork9(d)
  flow_finish(second)
  view <- flow_compare(d,basename(first))
  expect_length(view$thread,1)
  ask <- list(step="Screen",version=view$after$version,peerVersion=view$before$version)
  flow_compare(d,basename(first),ask)
  open_project(first)
  other <- flow_compare(first,basename(d))
  expect_length(other$thread,2)
  expect_false(grepl("PRIVATE",as_json(other)))
  expect_match(other$thread[[2]]$answer,"reused")
  expect_length(flow_compare(second,basename(d))$thread,1)
  expect_error(flow_compare(d,basename(second),ask),"Reopen")
  expect_error(flow_compare(d,basename(d)),"another run")
  id <- new_plan(dirname(d),"Different review",example_files())
  expect_error(flow_compare(d,id),"another run")
})

test_that("RV73 simulated reservations stay shared through revisions and survive standalone restore", {
  d <- flow_fixture()
  set_allowance(d,200,0)
  child <- fork9(d)
  id <- short_id()
  expect_equal(reserve_cost(child,id,"review",80,1)$held,80)
  expect_equal(allowance_view(d)$remaining,120)
  expect_error(reserve_cost(d,short_id(),"chat",1,1),"blocked")
  expect_equal(settle_cost(d,id,60)$spent,60)
  flow_finish(child)
  grandchild <- fork9(child)
  expect_equal(allowance_view(grandchild)$remaining,140)
  reserve_cost(grandchild,short_id(),"chat",50,1)
  backup <- backup_project(grandchild)
  root <- dirname(d)
  copy <- job_path(root,restore_project(backup,root,TRUE))
  expect_identical(allowance_view(copy),allowance_view(d))
  expect_length(flow_overview(copy)$others,0)
  expect_equal(flow_finish(copy)$first,5)
  expect_error(flow_compare(child,basename(copy)),"another run")
})

test_that("RV74 templates and legacy worker records cannot introduce new operations", {
  d <- flow_fixture()
  p <- check_plan(d)
  root <- dirname(d)
  template <- flow_save_template(d,workflow_version(p),"Research")
  expect_identical(flow_template(root,template$id),template)
  expect_named(template,c("id","name","graph","values","created"))
  expect_error(flow_save_template(d,"stale","name"),"Reopen")
  expect_error(flow_save_template(d,workflow_version(p),"  "),"short name")
  template$graph$screen$inputs$pages <- "draft.draft"
  write_json(file.path(root,"Workflow templates",paste0(template$id,".json")),template)
  expect_error(flow_template(root,template$id),"incompatible")
  expect_error(proposal9(d,values=c(workflow_defaults(),list(model="other"))),"reviewed")
  job <- job_status(d)
  job$pipeline$runtime$worker[[1]] <- "unknown"
  record_job(d,job)
  expect_equal(proposal9(d)$link$first,2)
  job$pipeline <- NULL
  record_job(d,job)
  expect_equal(proposal9(d)$link$first,2)
  expect_error(proposal9(d,restart="Draft"),"Gather")
})
