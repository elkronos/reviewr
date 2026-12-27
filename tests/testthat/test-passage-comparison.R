compare_write <- function(d,action,...) {
  writing_save(d,list(project=basename(d),action=action,revision=writing_read(d)$revision,
                      block="opening",...))
}

compare_setup <- function(d,text="Harbor reported 523 and Maple reported 320.",cursor=FALSE) {
  prefix <- "\U0001f4da 999. "
  compare_write(d,"edit",from=0L,to=0L,before="",after=paste0(prefix,text))
  row <- compare_write(d,"cite",from=nchar(prefix),to=nchar(prefix)+if (cursor) 0L else nchar(text),
                       target="claim-1")
  list(revision=row$revision,block="opening",link=row$detail$link$id)
}

compare_result <- function(d) {
  result <- link11(d,target="claim-1",source=2L,quote="320 per week",
                   kind="result",field="Visits",value="999",unit="per week")
  library_commit(d,result)
  result$event$id
}

compare_open <- function(d,saved,index,page,token=saved$token) {
  comparison_page(d,list(token=token,index=index,page=page,source=3L,spans=list()),
                  saved,function(...) NULL)
}

test_that("RV193 figures split across a citation's passages retain their own provenance", {
  d <- flow_fixture()
  x <- compare_setup(d)
  id <- compare_result(d)
  save_review(d,resolve_claim(d,"claim-1"),"verified","Private note",0L)
  row <- writing_read(d)
  saved <- comparison_view(d,x)
  expect_identical(saved$text,"Harbor reported 523 and Maple reported 320.")
  expect_true(saved$view$split)
  p <- saved$view$passages
  expect_identical(p[[1]]$found,list("523"))
  expect_identical(p[[1]]$missing,list("320"))
  expect_identical(p[[2]]$found,list("320"))
  expect_identical(p[[2]]$missing,list("523"))
  expect_identical(p[[2]]$id,id)
  expect_identical(p[[2]]$quote,"320 per week")
  checks <- writing_checks(d,row,offers=TRUE)
  expect_identical(vapply(checks$flags,function(f) f$type,""),c("Split figures","Number"))
  expect_match(checks$flags[[2]]$message,"Check 999")
  expect_false(grepl("offer|Private note|Private explanation",as_json(checks)))
  bundle <- writing_export(d,row$revision)
  out <- read_json(file.path(bundle$folder,"checks.json"))
  expect_identical(out,checks)
  expect_null(out$links[[1]]$comparison$passages[[2]]$quote)
  expect_identical(writing_read(d),row)
  expect_identical(get_review(d,"claim-1")$notes,"Private note")
  expect_identical(get_review(d,"claim-1")$status,"verified")
})

test_that("RV194 page jumps follow the saved occurrence and expire when evidence changes", {
  d <- flow_fixture()
  x <- compare_setup(d)
  library_commit(d,link11(d,target="claim-1"))
  id <- compare_result(d)
  s <- comparison_view(d,x)
  p <- s$view$passages
  expect_identical(vapply(p,function(z) z$page,integer(1)),c(2L,1L,2L,1L))
  expect_identical(p[[2]]$id,p[[3]]$id)
  expect_identical(p[[3]]$pages,list(1L,2L))
  expect_identical(compare_open(d,s,1,2)$span$text,p[[1]]$quote)
  expect_null(compare_open(d,s,1,1)$span)
  expect_identical(compare_open(d,s,2,1)$span$text,"sample. 1/2")
  expect_identical(compare_open(d,s,2,2)$span$text,"HARBOR LIBRARY")
  expect_identical(compare_open(d,s,4,1)$span$text,"320 per week")
  expect_error(compare_open(d,s,1,2,"old"),"changed")
  expect_error(compare_open(d,s,5,1),"position")
  expect_error(compare_open(d,s,0,1),"available")
  expect_error(compare_open(d,s,1,0),"page")
  library_commit(d,preview11(d,"unlink",remove=id))
  expect_error(compare_open(d,s,4,1),"changed")
  expect_false(comparison_view(d,x)$view$split)
})

test_that("RV195 stale text, a cursor and an unavailable result never get a match", {
  d <- flow_fixture()
  x <- compare_setup(d,cursor=TRUE)
  compare_result(d)
  s <- comparison_view(d,x)
  expect_false(s$view$selected)
  expect_false(s$view$passages[[1L]]$checked)
  expect_null(s$view$passages[[2L]]$found)
  expect_error(comparison_view(d,modifyList(x,list(link="gone"))),"changed")
  compare_write(d,"edit",from=0,to=0,before="",after="Earlier. ")
  expect_error(comparison_view(d,x),"manuscript changed")
  expect_error(compare_open(d,s,1,2),"changed")
  x$revision <- writing_read(d)$revision
  s <- comparison_view(d,x)
  file <- file.path(d,"2.txt")
  stamp <- file.info(file)$mtime
  original <- readBin(file,"raw",n=file.size(file))
  writeBin(charToRaw(sub("320","321",rawToChar(original))),file)
  Sys.setFileTime(file,stamp)
  expect_error(compare_open(d,s,2,1),"changed")
  broken <- comparison_view(d,x)
  expect_false(broken$view$passages[[2L]]$current)
  expect_null(broken$view$passages[[2L]]$quote)
  expect_error(compare_open(d,broken,2,1),"available")
  writeBin(original,file)
  expect_true(comparison_view(d,x)$view$passages[[2L]]$current)
})

test_that("RV196 signs and directions are checked on each linked page separately", {
  l <- list(id="primary",quote="Values rose by 2 kg.",page=2L,recheck=TRUE)
  extra <- list(list(id="more",current=TRUE,kind="result",
                     spans=list(list(page=1L,text="Values fell by -2 kg."),
                                list(page=2L,text="Measurements were 2 mg."))))
  view <- passage_comparison('Values rose by -2 kg. "by -2 kg"',l,TRUE,extra)
  p <- view$passages
  types <- function(x) vapply(x$issues,function(f) f$type,"")
  expect_true(view$recheck)
  expect_false(view$split)
  expect_identical(types(p[[1]]),c("Quote","Sign"))
  expect_identical(types(p[[2]]),"Possible contradiction")
  expect_identical(types(p[[3]]),c("Quote","Sign"))
  expect_identical(p[[2]]$found,list("-2kg"))
  expect_false(passage_comparison("2 kg and 2 mg",l,FALSE,extra)$split)
  expect_identical(types(passage_comparison("2 kg",l,TRUE,extra)$passages[[3]]),"Unit or sign")
})
