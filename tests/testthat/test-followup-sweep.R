test_that("RV136 a lost verdict cannot silently restore an earlier decision or replace the snapshot", {
  d <- flow_fixture(TRUE)
  a <- resolve_claim(d,"claim-1")
  b <- resolve_claim(d,"finding-1")
  save_review(d,a,"verified","First look",0L)
  save_review(d,b,"verified","Count checked independently",0L)
  save_review(d,a,"incorrect","Entries and people differ",1L)
  publish_reviews(d)
  previous <- readLines(file.path(d,"reviews.jsonl"))
  good <- backup_project(d)
  sqlite(d,"DELETE FROM history WHERE target='claim-1' AND revision=2;")
  expect_error(get_review(d,a$id),"history")
  expect_error(history_for(d,a$id),"history")
  expect_error(catalogue(d),"history")
  expect_error(library_view(d),"history")
  expect_error(export_bundle(d),"history")
  expect_error(backup_project(d),"history")
  expect_error(publish_reviews(d),"history")
  expect_error(open_project(d),"history")
  expect_identical(readLines(file.path(d,"reviews.jsonl")),previous)
  expect_error(save_review(d,a,"verified","Retry",1L),"history")
  copy <- job_path(dirname(d),restore_project(good,dirname(d),TRUE))
  expect_identical(get_review(copy,a$id)$status,"incorrect")
  expect_identical(get_review(copy,b$id)$status,"verified")
  expect_identical(restore_decision(copy,a,2L,1L)$revision,3L)
  expect_identical(verify_database(copy,basename(copy)),4L)
})

test_that("RV137 missing intermediate revisions prevent writing and misleading exports", {
  d <- flow_fixture(TRUE)
  save <- function(i) writing_save(d,list(project=basename(d),action="edit",block="opening",
                                          revision=i,from=i,to=i,before="",after="A"))
  for (i in 0:2) save(i)
  sqlite(d,"DELETE FROM writing WHERE revision=2;")
  expect_error(writing_read(d),"manuscript")
  expect_error(writing_read(d,1L),"manuscript")
  expect_error(save(3L),"manuscript")
  expect_error(open_project(d),"manuscript")
  expect_identical(trimws(sqlite(d,"SELECT revision FROM writing_head;")),"3")
})

test_that("RV138 live decision reads check target identity and avoid mixing notes after damage", {
  d <- flow_fixture()
  a <- resolve_claim(d,"claim-1")
  b <- resolve_claim(d,"finding-1")
  save_review(d,a,"incorrect","Claim only",0L)
  save_review(d,b,"verified","Finding only",0L)
  publish_reviews(d)
  old <- readLines(file.path(d,"reviews.jsonl"))
  sqlite(d,"UPDATE history SET body=(SELECT body FROM history WHERE target='finding-1')
            WHERE target='claim-1';")
  expect_error(get_review(d,a$id),"history|project")
  expect_error(history_for(d,a$id),"history|project")
  expect_error(publish_reviews(d),"history|project")
  expect_error(catalogue(d),"history|project")
  expect_error(library_view(d),"history|project")
  expect_identical(readLines(file.path(d,"reviews.jsonl")),old)
})

test_that("RV139 decimals below one and compound units retain their sign and scale", {
  flags <- function(x,y) vapply(passage_checks(x,y),function(z) z$type,"")
  expect_identical(writing_numbers("A change of \u2212 .5 mg."),"-0.5mg")
  expect_identical(writing_numbers("p < .05, r = +.34"),c("0.05","+0.34"))
  expect_identical(writing_numbers("Between .12 and .15."),c("0.12","0.15"))
  expect_identical(writing_numbers("Dose 5 mg/kg. Speed 7 m/s."),c("5mg/kg","7m/s"))
  expect_true("Sign" %in% flags("Change = -.5%.","Change = .5%."))
  expect_true("Number" %in% flags("p = .05","n = 05"))
  expect_true("Unit or sign" %in% flags("Dose 5 mg/kg.","Dose 5 mg/mL."))
  expect_length(flags("Change of .5 kg.","Change of 0.5 kg."),0L)
  expect_identical(writing_numbers("Reported 1.5 kg and 5.25e-2 mg."),c("1.5kg","5.25e-2mg"))
  expect_identical(writing_numbers("See p. 5 and pp. 8-9."),c("5","8","9"))
})

test_that("RV140 replacing a cited selection keeps one stable citation and exports a whole quote", {
  d <- flow_fixture(TRUE)
  change <- function(action,...) writing_save(d,list(project=basename(d),block="opening",
    revision=writing_read(d)$revision,action=action,...))
  words <- "Weekend entries increased."
  change("edit",from=0,to=0,before="",after=words)
  row <- change("cite",from=0,to=nchar(words),target="finding-1")
  id <- row$detail$link$id
  pin <- paragraph_context(d,"opening",row$revision,list(from=0,to=nchar(words)))
  turn <- context_turn(d,pin,"Replace selection with a quote",list(id))
  q <- change("fromDiscussion",turn=turn$id,choice=1)
  change("edit",from=0,to=0,before="",after="Result: ")
  a <- change("accept",proposal=q$doc$pending[[1]]$id)
  b <- a$doc$blocks[[1L]]
  expect_length(b$links,1L)
  expect_identical(b$links[[1L]]$id,id)
  expect_false(b$links[[1L]]$recheck)
  expect_identical(writing_span(b$text,b$links[[1L]])$before,pin$links[[1L]]$quote)
  checks <- writing_checks(d,a)
  md <- writing_markdown(a$doc,checks)
  expect_true(startsWith(md,paste0(b$text,"[^1]")))
  expect_false(grepl("[^2]",md,fixed=TRUE))
  expect_identical(change("restore",prior=row$revision)$doc,row$doc)
})

test_that("RV141 an anchored figure may use its own current result but never a different item's result", {
  d <- flow_fixture()
  change <- function(action,...) writing_save(d,list(project=basename(d),block="opening",
    revision=writing_read(d)$revision,action=action,...))
  text <- "The value is 320."
  change("edit",from=0,to=0,before="",after=text)
  v <- change("cite",from=0,to=nchar(text),target="claim-1")
  flag <- function() any(vapply(writing_checks(d,v)$flags,function(f) f$type=="Citation Number",logical(1)))
  expect_true(flag())
  extra <- function(target) link11(d,target=target,source=2L,quote="320 per week",kind="result",
                                   field="Visits",value="320",unit="per week")
  library_commit(d,extra("finding-1"))
  expect_true(flag())
  current <- extra("claim-1")
  library_commit(d,current)
  expect_false(flag())
  library_commit(d,preview11(d,"unlink",remove=current$event$id))
  expect_true(flag())
})

test_that("RV142 pre-counter databases upgrade once and incomplete histories cannot be reseeded", {
  d <- flow_fixture()
  x <- resolve_claim(d,"claim-2")
  save_review(d,x,"verified","Before the upgrade",0L)
  sqlite(d,"DROP TRIGGER IF EXISTS count_decision; DROP TABLE IF EXISTS decision_head;")
  expect_identical(verify_database(d,basename(d)),1L)
  open_project(d)
  open_project(d)
  expect_identical(get_review(d,x$id)$notes,"Before the upgrade")
  backup <- file.path(d,"before-decisions.sqlite3")
  expect_true(file.exists(backup) && identical(verify_database(d,basename(d),backup),1L))
  save_review(d,x,"incorrect","Check the units",1L)
  expect_identical(verify_database(d,basename(d)),2L)
  sqlite(d,"DROP TABLE IF EXISTS decision_head;")
  expect_error(open_project(d),"history")
  sqlite(d,"DROP TRIGGER IF EXISTS count_decision; DELETE FROM history WHERE revision=1;")
  expect_error(open_project(d),"history")
})

test_that("RV143 an older JSONL export cannot replace a more recent decision", {
  d <- flow_fixture()
  a <- resolve_claim(d,"claim-1")
  save_review(d,a,"verified","First read",0L)
  publish_reviews(d)
  # Pause one publisher after it reads the records. Complete a second
  # save and publication before letting the first publisher finish.
  slow <- publish_reviews
  scope <- new.env(parent=environment(slow))
  environment(slow) <- scope
  done <- FALSE
  scope$original_unchanged <- function(dir,doc) {
    if (!done) {
      done <<- TRUE
      save_review(d,a,"incorrect","New decision",1L)
      publish_reviews(d)
    }
    original_unchanged(dir,doc)
  }
  expect_error(slow(d),"changed")
  expect_true(done)
  snapshot <- review_rows(paste(readLines(file.path(d,"reviews.jsonl")),collapse="\n"))
  expect_identical(snapshot[[1]]$revision,2L)
  expect_identical(snapshot[[1]]$notes,"New decision")
  expect_identical(snapshot[[1]]$status,get_review(d,a$id)$status)
})

test_that("RV144 an older database cannot hide lost revisions during an upgrade", {
  d <- flow_fixture()
  a <- resolve_claim(d,"finding-2")
  save_review(d,a,"incorrect","Changed judgment",0L)
  publish_reviews(d)
  prior <- readLines(file.path(d,"reviews.jsonl"))
  sqlite(d,"DROP TRIGGER IF EXISTS count_decision; DROP TABLE IF EXISTS decision_head;
            DELETE FROM history;")
  expect_error(open_project(d),"history")
  expect_identical(readLines(file.path(d,"reviews.jsonl")),prior)
  expect_false("decision_head" %in% review_tables(d))
})

test_that("RV145 a manuscript export rejects an unrelated or misnumbered intermediate version", {
  d <- flow_fixture(TRUE)
  for (i in 0:2) writing_save(d,list(project=basename(d),action="edit",block="opening",
                                    revision=i,from=i,to=i,before="",after="A"))
  sqlite(d,"UPDATE writing SET body=json_set(body,'$.revision',1) WHERE revision=2;")
  expect_error(writing_read(d,2L),"manuscript")
  expect_error(writing_export(d,3L),"manuscript")
  sqlite(d,"UPDATE writing SET body=json_set(body,'$.revision',2,'$.project','other') WHERE revision=2;")
  expect_error(writing_read(d,2L),"another review|manuscript")
  expect_error(writing_export(d,3L),"manuscript")
  expect_length(list.files(file.path(dirname(d),"Manuscripts")),0L)
  sqlite(d,paste0("UPDATE writing SET body=json_set(body,'$.project',",sql_text(basename(d)),
                  ") WHERE revision=2;"))
  out <- writing_export(d,3L)
  expect_length(readLines(file.path(out$folder,"changes.jsonl")),3L)
})

test_that("RV146 reopening an earlier valid database preserves the newer decision snapshot", {
  d <- flow_fixture()
  a <- resolve_claim(d,"claim-1")
  save_review(d,a,"verified","First read",0L)
  publish_reviews(d)
  db <- file.path(d,"reviews.sqlite3")
  old <- tempfile()
  stopifnot(file.copy(db,old))
  save_review(d,a,"incorrect","Conflicting result",1L)
  publish_reviews(d)
  snapshot <- file.path(d,"reviews.jsonl")
  prior <- readLines(snapshot)
  stopifnot(file.copy(old,db,overwrite=TRUE))
  expect_error(open_project(d),"history")
  expect_identical(readLines(snapshot),prior)
  expect_error(publish_reviews(d),"history")
  expect_identical(readLines(snapshot),prior)
  # The same revision on an independent copy can carry a different verdict.
  save_review(d,a,"verified","Repeated first read",1L)
  expect_error(open_project(d),"history")
  expect_identical(readLines(snapshot),prior)
})
