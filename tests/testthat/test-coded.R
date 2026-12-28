test_that("RV38 PDF boxes allow a trailing delimiter without hiding another match", {
  size <- list(left=0,top=0,width=200,height=200)
  words <- data.frame(text=c("Range","+4.2%,","+8.3%],"),x=c(0,30,60),y=0,width=20,height=10)
  hits <- function(w,q) length(quote_boxes(w,q,size))
  expect_equal(hits(words,"Range +4.2%, +8.3%]"),3L)
  expect_equal(hits(words,"+8.3%]"),1L)
  expect_equal(hits(words,"Range +4.2%, +8.3"),0L)
  expect_equal(hits(words,"8.3%]"),0L)
  more <- words
  more$text[3] <- "+8.3%]"
  expect_equal(hits(rbind(words,more),"Range +4.2%, +8.3%]"),0L)
})

run_coded <- function(root,id) {
  d <- job_path(root,id)
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  stopifnot(job_status(d)$state=="complete")
  d
}

test_that("RV39 supplied statements retain separate IDs, notes and judgments after restore", {
  root <- private_dir(tempfile())
  d <- run_coded(root,citation_trial(root))
  job <- catalogue(d)
  expect_true(job$coded && job$exercise)
  expect_length(job$claims,2L)
  expect_length(job$findings,2L)
  expect_identical(job$papers[[3]]$decision,"unclear")
  a <- resolve_claim(d,"claim-1")
  b <- resolve_claim(d,"finding-1")
  expect_identical(a$page,2L)
  expect_identical(a$quote,b$quote)
  expect_match(a$statement,"unique visitors")
  expect_match(b$statement,"450 entries")
  expect_false(grepl("unique visitors",a$quote))
  expect_match(source_view(d,a,NULL)$text,"450 to 523")
  expect_identical(get_review(d,a$id)$status,"unreviewed")
  save_review(d,a,"incorrect","Entry count only",0L)
  expect_identical(get_review(d,b$id)$status,"unreviewed")
  save_review(d,b,"verified","Correct",0L)
  copy <- job_path(root,restore_project(backup_project(d),root,as_copy=TRUE))
  open_project(copy)
  expect_identical(get_review(copy,a$id)$context$record_id,"harbor-c1")
  expect_identical(get_review(copy,b$id)$context$statement,b$statement)
  expect_identical(get_review(copy,a$id)$notes,"Entry count only")
  expect_identical(get_review(copy,b$id)$status,"verified")
  bundle <- export_bundle(copy)
  rows <- lapply(readLines(file.path(bundle$folder,"evidence.jsonl")),jsonlite::fromJSON)
  expect_length(rows,4L)
  expect_identical(rows[[1]]$statement,a$statement)
  expect_identical(rows[[1]]$status,"incorrect")
  expect_null(rows[[1]]$notes)
  expect_identical(rows[[2]]$record_id,"harbor-f1")
  expect_identical(rows[[2]]$status,"verified")
  expect_true(all(vapply(rows,function(r) r$exercise && is.null(r$assessment),logical(1))))
  expect_match(manual_page(d,3L,1L)$text,"no attendance measurements")
  expect_error(manual_page(d,1L,1L),"unmatched")
  expect_error(manual_page(d,3L,2L),"Choose a page")
  writeLines("Replacement",file.path(d,"3.txt"))
  expect_error(manual_page(d,3L,1L),"source changed")
})

test_that("RV40 a pair needs both original quotes on the specified page", {
  root <- private_dir(tempfile())
  files <- example_files()[2,,drop=FALSE]
  claim <- coded_record("c","A comparison was made.","The comparison used two six-week windows.")
  finding <- coded_record("f","People arrived later.","The authors recorded a shift toward later arrivals.")
  run <- function(page,other=finding) {
    files$coding <- list(coded_pair("study",page,claim,other,"Read in context."))
    run_coded(root,new_plan(root,"How did weekend visits change?",files))
  }
  d <- run(1L)
  expect_identical(resolve_claim(d,"claim-1")$quote,claim$quote)
  expect_identical(resolve_claim(d,"finding-1")$quote,finding$quote)
  expect_identical(catalogue(d)$findings[[1]]$statement,finding$text)
  bundle <- export_bundle(d)
  expect_identical(jsonlite::fromJSON(readLines(file.path(bundle$folder,"evidence.jsonl"))[2])$quote,finding$quote)
  wrong <- run(2L)
  expect_length(catalogue(wrong)$claims,0L)
  expect_match(manual_page(wrong,1L,1L)$text,"weekend visits",ignore.case=TRUE)
  finding$quote <- "Visits grew 14%."
  absent <- run(1L,finding)
  expect_length(catalogue(absent)$findings,0L)
  expect_match(catalogue(absent)$papers[[1L]]$reason,"both coded passages")
  expect_error(coded_pair("study",1.5,claim,finding,"Check."),"paper ID")
  expect_error(coded_pair("study",1L,claim,claim,"Check."),"distinct")
  expect_error(coded_record(" ","a","b"),"field")
})

test_that("RV41 only unambiguous wording survives typography normalization", {
  env <- new.env()
  sys.source(assets("worker","coding.R"),envir=env)
  page <- "The group\u2019s rate fell 4.2% overall."
  expect_identical(env$locate_quote(page,"group's rate  fell 4.2%"),"group\u2019s rate fell 4.2%")
  expect_null(env$locate_quote(page,"group's rate fell 4.3%"))
  expect_null(env$locate_quote(page,"rate fell -4.2%"))
  expect_null(env$locate_quote(paste(page,page),"rate fell 4.2%"))
})

test_that("RV235 one short coded passage goes to manual review without stopping the others", {
  root <- private_dir(tempfile())
  short <- tempfile(fileext=".txt")
  writeLines("Rate was 12%. The branch counted every weekend visit by hand.",short)
  files <- data.frame(name=c(example_files()$name[2],"short.txt"),datapath=c(example_files()$datapath[2],short))
  claim <- coded_record("c","A comparison was made.","The comparison used two six-week windows.")
  finding <- coded_record("f","People arrived later.","The authors recorded a shift toward later arrivals.")
  brief <- coded_record("b","The rate was 12%.","Rate was 12%.")
  files$coding <- list(coded_pair("study",1L,claim,finding,"Read in context."),
                       coded_pair("other",1L,brief,coded_record("r","The same rate.","Rate was 12%."),"Read in context."))
  d <- run_coded(root,new_plan(root,"How did weekend visits change?",files))
  papers <- catalogue(d)$papers
  expect_identical(vapply(papers,function(x) x$decision,""),c("include","unclear"))
  expect_match(papers[[2]]$reason,"too short")
  expect_identical(resolve_claim(d,"claim-1")$quote,claim$quote)
})

test_that("RV242 a coded figure cannot leave its minus sign behind", {
  env <- new.env()
  sys.source(assets("worker","coding.R"),envir=env)
  short <- "0.41 points in the treated group"
  for (sign in c("\u00ad","\u00ad ","\u2010","\u2010 ","\u2011 ","\u2212 ","minus ","Minus ")) {
    page <- paste0("The mean change was ",sign,short,".")
    expect_null(env$locate_quote(page,short),info=sign)
    whole <- paste0("change was ",sign,short)
    expect_false(is.null(env$locate_quote(page,whole)),info=sign)
  }
  expect_null(env$locate_quote("It fell by \u00ad$0.41 a visit.","$0.41 a visit"))
  expect_null(env$locate_quote("It fell by minus .41 points.",".41 points"))
  # A supplied quotation can hold the hyphen that the page shows.
  expect_identical(env$locate_quote("It changed by \u00ad0.41 points.","changed by -0.41 points"),
                   "changed by \u00ad0.41 points")
  expect_identical(env$locate_quote("The mean was 5 plus or minus 0.41 points.","0.41 points"),"0.41 points")
  expect_identical(env$locate_quote("Take 5 minus 3 visits.","3 visits"),"3 visits")
  expect_identical(env$locate_quote("The change was 0.41 points.","0.41 points"),"0.41 points")
})
