settings_fixture <- function() {
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"What did weekend visits show?",example_files()))
  open_project(d)
  d
}

test_that("RV56 a delayed view never attests to a newer plan and a frozen plan stays unchanged", {
  d <- settings_fixture()
  old <- check_plan(d)
  before <- workflow_info(d,old)
  fresh <- settings_commit(d,settings_preview(d,before$version,list(screen="pause")),"form")
  delayed <- workflow_info(d,old)
  expect_identical(delayed$version,before$version)
  expect_false(identical(delayed$version,fresh$version))
  expect_error(settings_preview(d,delayed$version,list(pause=TRUE)),"plan changed")
  other <- settings_fixture()
  verify_steps(other,check_plan(other),legacy=TRUE)
  original <- file_hash(file.path(other,"plan.json"))
  expect_error(start_worker(other,manual=TRUE))
  expect_identical(file_hash(file.path(other,"plan.json")),original)
  expect_identical(tryCatch(verify_steps(other,check_plan(other)),error=function(e) NULL),1L)
})

test_that("RV57 the worker refuses a plan changed between dispatch and startup", {
  d <- settings_fixture()
  version <- workflow_info(d)$version
  plan <- check_plan(d)
  verify_steps(d,plan,legacy=TRUE)
  token <- short_id()
  private_dir(file.path(d,token))
  record_job(d,list(attempt=token,state="running",first=2L,step=2L,started=stamp(),version=version))
  plan$manual <- TRUE
  write_json(file.path(d,"plan.json"),plan)
  processx::run(file.path(R.home("bin"),"Rscript"),
    c("--vanilla",assets("worker","run.R"),d,token),env=local_env(),timeout=30000)
  status <- read_json(file.path(d,"status.json"))
  expect_identical(status$state,"failed")
  expect_match(paste0("",status$message),"plan changed")
  expect_false(file.exists(file.path(d,"stage-2.json")))
})

test_that("RV58 saved settings history describes the actual changes and the right project", {
  d <- settings_fixture()
  turn <- context_turn(d,step_context(d,3),"Require 3 matching words")
  settings_commit(d,turn$proposal,"conversation")
  original <- check_plan(d)
  wrong <- original
  wrong$settings_history[[1]]$diff[[1]]$after <- "17"
  expect_error(check_plan(d,wrong),"history")
  missing <- original
  missing$settings_history[[1]]$diff <- NULL
  expect_error(check_plan(d,missing),"history")
  expect_error(workflow_patch(workflow_defaults(),list(5),TRUE),"locked")
  copy <- job_path(dirname(d),restore_project(backup_project(d),dirname(d),as_copy=TRUE))
  open_project(copy)
  saved <- read_thread(copy)[[1]]
  expect_identical(saved$project,basename(copy))
  expect_identical(saved$proposal$project,basename(copy))
  expect_identical(read_thread(d)[[1]]$proposal$project,basename(d))
  expect_error(settings_commit(copy,turn$proposal,"conversation"),"changed|again")
})

test_that("RV59 local rules leave quotations intact and never merge figures across excerpts", {
  text <- paste0("In order to compare, cite \"in order to\" and \u201cprior to\u201d, ",
                 "then count on a daily basis.")
  edits <- wording_edits(text)
  expect_identical(vapply(edits,function(e) e$after,""),c("To","daily"))
  expect_length(wording_edits("They wrote \"in order to check"),0)
  expect_length(wording_edits("\u2018Prior to that\u2019"),0)
  expect_length(wording_edits("It isn't checked on a daily basis."),1)
  pin <- list(style="quotation",text="In order to compare",links=list())
  expect_null(paragraph_reply(pin,"Suggest concise wording")$edits)
  pin <- list(style="paragraph",text="A total of 1523 visits.",
              links=list(list(quote="Only 1"),list(quote="523 entries.")))
  expect_match(paragraph_reply(pin,"Check figures")$answer,"absent.*1523")
  for (q in c("Use 2","require 7","set minimum matching words to 4 and continue"))
    expect_null(setting_request(3,q))
  expect_identical(setting_request(3,"Please use 3 matching words."),list(minimum=3))
  expect_identical(setting_request(3,"Set minimum matching words to 3"),list(minimum=3))
})

test_that("RV60 a fully coded review permits pauses and never applies a word threshold", {
  root <- private_dir(tempfile())
  trial <- check_plan(job_path(root,citation_trial(root)))
  files <- example_files()
  files$coding <- lapply(trial$papers,function(p) p[["coding"]])
  files <- files[!vapply(files$coding,is.null,logical(1)),]
  d <- job_path(root,new_plan(root,trial$question,files))
  open_project(d)
  screen <- step_context(d,3)
  expect_false(screen$uncoded)
  expect_error(settings_preview(d,screen$version,list(minimum=2)),"Coded")
  expect_error(context_turn(d,screen,"Require 2 matching words"),"Coded")
  expect_identical(workflow_info(d)$revision,0L)
  turn <- context_turn(d,screen,"Pause after this step")
  expect_identical(turn$proposal$changes,list(screen="pause"))
  saved <- settings_commit(d,turn$proposal,"conversation")
  expect_true(saved$effective$screen)
  expect_identical(saved$values$minimum,1L)
  expect_identical(job_status(d)$state,"planned")
  context_turn(d,step_context(d,2),"How does this step work?")
  rows <- read_thread(d)
  expect_length(target_history(rows,screen),1L)
  expect_identical(target_history(rows,screen)[[1]]$id,turn$id)
  expect_identical(names(thread_summary(rows)[[1]]),c("label","question","answer"))
})
