test_that("RV42 partial words, changed signs and truncated measurements cannot become citations", {
  env <- new.env()
  sys.source(assets("worker","coding.R"),envir=env)
  locate <- env$locate_quote
  expect_null(locate("The change was -14.9% overall.","14.9% overall"))
  expect_null(locate("The change was \u2212 14.9% overall.","14.9% overall"))
  expect_null(locate("The change was +14.9% overall.","14.9% overall"))
  expect_null(locate("The change was 114.9% overall.","14.9% overall"))
  expect_null(locate("The change was 14.9% overall.","The change was 14"))
  expect_null(locate("The change was 14.9% overall.","The change was 14.9"))
  expect_null(locate("The change was 14.9 % overall.","The change was 14.9"))
  expect_null(locate("They saw 1\u202f234 cases.","234 cases"))
  expect_null(locate("The rate was 4\u00b72%.","The rate was 4"))
  expect_null(locate("The rent was 2000kg.","The rent was 2000"))
  expect_null(locate("Unverified results.","verified results"))
  expect_null(locate("abc abc abc","abc abc"))
  expect_identical(locate("The change was -14.9% overall.","-14.9% overall"),"-14.9% overall")
  expect_identical(locate("It was 14.9. Then it rose.","It was 14.9"),"It was 14.9")
  expect_identical(locate("Report (14.9% overall).","14.9% overall"),"14.9% overall")
})

test_that("RV43 saved context must still describe the exact coded record in this project", {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  a <- resolve_claim(d,"claim-1")
  save_review(d,a,"incorrect","Entries",0L)
  plan <- check_plan(d)
  changed <- plan
  changed$papers[[1]]$coding$claim$text <- "The count was stable."
  expect_error(verify_database(d,basename(d),plan=changed),"coded")
  expect_error(verify_steps(d,changed,legacy=FALSE),"workflow")
  row <- get_review(d,a$id)
  other <- row
  other$context$record_id <- "another-c1"
  expect_error(check_decisions(d,list(other)),"coded")
  other <- row
  other$context$quote <- "There was no change."
  expect_error(check_decisions(d,list(other)),"coded")
  other <- row
  other$context$page <- 1L
  expect_error(check_decisions(d,list(other)),"coded")
  old <- file_hash(file.path(d,"reviews.jsonl"))
  sqlite(d,"UPDATE history SET body=json_set(body,'$.context.statement','A different claim.');")
  expect_error(verify_database(d,basename(d)),"coded")
  expect_error(open_project(d),"coded")
  expect_error(get_review(d,a$id),"coded")
  expect_error(export_bundle(d),"coded")
  expect_error(backup_project(d),"coded")
  expect_identical(file_hash(file.path(d,"reviews.jsonl")),old)
})

test_that("RV44 a previous pair cannot supply a checkpoint for a revised coded statement", {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  plan <- check_plan(d)
  plan$papers[[1]]$coding$finding$text <- "Fewer people entered."
  recipe <- read_json(file.path(d,"recipe.json"))
  recipe$papers <- plan$papers
  write_json(file.path(d,"plan.json"),plan)
  write_json(file.path(d,"recipe.json"),recipe)
  expect_error(open_project(d),"coded")
  expect_error(export_bundle(d),"coded")
  expect_error(backup_project(d),"coded")
  expect_error(resolve_claim(d,"finding-1"),"coded")
})

test_that("RV45 reading order can repair a missing passage but cannot erase an ambiguity", {
  env <- new.env()
  sys.source(assets("worker","coding.R"),envir=env)
  env$dir <- assets("examples")
  env$limits <- source_limits()
  q <- "Average weekend visits rose from 450 to 523"
  pair <- coded_pair("practice",2L,coded_record("c","Claim",q),
                     coded_record("f","Finding",q),"Check.")
  paper <- list(file="Harbor.pdf",coding=pair)
  original <- list("First page.","Text interrupted by another column.")
  repaired <- env$coded_page(paper,original)
  expect_identical(repaired$matched$layout,"reading_order")
  expect_identical(repaired$matched$quote,q)
  expect_identical(repaired$pages[[1L]],original[[1L]])
  twice <- list(original[[1L]],paste(q,q))
  ambiguous <- env$coded_page(paper,twice)
  expect_null(ambiguous$matched)
  expect_identical(ambiguous$pages,twice)
  paper$coding$page <- 1L
  expect_null(env$coded_page(paper,original)$matched)
})
