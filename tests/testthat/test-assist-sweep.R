assist_save <- function(d,action,...) {
  writing_save(d,list(project=basename(d),action=action,revision=writing_read(d)$revision,
                      block="opening",...))
}

test_that("RV130 checking a draft or asking about an outline cannot propose an insertion", {
  pin <- list(text="The number fell to 523.",style="paragraph",
              links=list(list(id="a",target="finding-1",page=2L,quote="Visits rose to 523.")))
  for (question in c("Check this draft","Check evidence in this outline","Can you verify this thesis?",
                     "Does this draft contradict the source?")) {
    result <- paragraph_reply(pin,question)
    expect_null(result$options)
    expect_match(result$answer,"Possible contradiction")
  }
  expect_null(paragraph_reply(pin,"Do not draft from the evidence")$options)
  expect_null(paragraph_reply(pin,"How do I draft?")$options)
  expect_length(paragraph_reply(pin,"Please draft a paragraph")$options,1)
  expect_length(paragraph_reply(pin,"Suggest two theses")$options,2)
})

test_that("RV131 the editor rejects displaced input files and stale draft choices", {
  d <- flow_fixture(TRUE)
  pin <- paragraph_context(d,"opening",0L)
  ask <- function() context_turn(d,pin,"Draft from excerpts",list(pin$choices[[1]]$id))
  offer <- ask()
  queued <- assist_save(d,"fromDiscussion",turn=offer$id,choice=1)
  id <- queued$doc$pending[[1]]$id
  path <- file.path(d,"pages-1.json")
  saved <- tempfile()
  stopifnot(file.rename(path,saved),file.symlink(saved,path))
  expect_error(assist_save(d,"accept",proposal=id),"changed|unavailable")
  expect_identical(writing_read(d),queued)
  unlink(path)
  stopifnot(file.rename(saved,path))
  if (!identical(writing_read(d),queued)) assist_save(d,"restore",prior=queued$revision)
  moved <- file.path(d,"1.pdf")
  bytes <- readBin(moved,"raw",n=file.size(moved))
  time <- file.info(moved)$mtime
  writeBin(rev(bytes),moved)
  Sys.setFileTime(moved,time)
  expect_error(assist_save(d,"accept",proposal=id),"changed|unavailable")
  expect_identical(writing_read(d)$doc,queued$doc)
  writeBin(bytes,moved)
  accepted <- assist_save(d,"accept",proposal=id)
  expect_identical(accepted$doc$blocks[[1L]]$links[[1L]]$anchor,pin$choices[[1L]]$quote)
  expect_error(ask(),"paragraph changed")
})

test_that("RV132 stale saved options and altered queued content cannot become manuscript text", {
  d <- flow_fixture(TRUE)
  pin <- paragraph_context(d,"opening",0L)
  turn <- context_turn(d,pin,"Draft from excerpts",list(pin$choices[[2]]$id))
  bad <- turn
  bad$options[[1]]$text <- "Unauthorized override"
  replace <- function(t) sqlite(d,paste0("UPDATE conversation SET body=",sql_text(as_json(t)),";"))
  replace(bad)
  expect_error(assist_save(d,"fromDiscussion",turn=turn$id,choice=1),"changed")
  expect_identical(writing_read(d)$revision,0L)
  replace(turn)
  queued <- assist_save(d,"fromDiscussion",turn=turn$id,choice=1,attach=list(),after="Override")
  p <- queued$doc$pending[[1L]]
  expect_identical(p$after,turn$options[[1L]]$text)
  accept <- list(action="accept",proposal=p$id)
  tamper <- function(name,value) {
    x <- queued
    x$doc$pending[[1L]][[name]] <- value
    writing_change(d,x,accept)
  }
  expect_error(tamper("after","Override"),"changed")
  expect_error(tamper("attach",list()),"changed")
  expect_error(tamper("choice",NULL),"changed")
  expect_error(tamper("turn",short_id()),"unavailable|changed")
  expect_identical(writing_read(d),queued)
  expect_length(assist_save(d,"reject",proposal=p$id)$doc$pending,0)
})

test_that("RV133 check a selected range against its own excerpt and flag modified anchors", {
  d <- flow_fixture(TRUE)
  text <- "Visits fell to 320. The comparison reports 320."
  assist_save(d,"edit",from=0,to=0,before="",after=text)
  first <- assist_save(d,"cite",from=0,to=19,target="finding-1")
  row <- assist_save(d,"cite",from=20,to=nchar(text),target="finding-2")
  pin <- paragraph_context(d,"opening",row$revision,list(from=0,to=19))
  answer <- context_turn(d,pin,"Check the evidence",lapply(pin$links,function(l) l$id))
  expect_match(answer$answer,"finding-1.*320")
  expect_match(answer$answer,"Possible contradiction")
  changed <- assist_save(d,"edit",from=0,to=6,before="Visits",after="Customers")
  pin <- paragraph_context(d,"opening",changed$revision)
  check <- context_turn(d,pin,"Check evidence",list(first$detail$link$id))
  expect_match(check$answer,"[Aa]nchor|[Rr]echeck")
  expect_identical(writing_read(d),changed)
  expect_identical(get_review(d,"finding-1")$status,"unreviewed")
})

test_that("RV134 distinguishing units and directions preserves the exact measured quantities", {
  flags <- function(text,quote) vapply(passage_checks(text,quote),function(x)x$type,"")
  expect_true("Sign" %in% flags("Change of \u2212 5 kg.","Change of 5 kg."))
  expect_true("Unit or sign" %in% flags("Dose 50 mL.","Dose 50 mg."))
  expect_true("Unit or sign" %in% flags("Time was 4 hours.","Time was 4 days."))
  expect_true("Unit or sign" %in% flags("Area was 4 m\u00b2.","Length was 4 m."))
  expect_true("Unit or sign" %in% flags("Change was 5 percentage points.","Change was 5 percent."))
  expect_true("Quote" %in% flags("They said \u201cStable\u201d.","They said stable."))
  expect_true("Possible contradiction" %in% flags("The count rose.","The count fell."))
  expect_false("Possible contradiction" %in% flags("The count did not fall.","The count rose."))
  expect_false("Possible contradiction" %in% flags("It rose then fell.","The count rose."))
  expect_length(flags("The count rose to 523.","The count rose to 523."),0L)
})

test_that("RV135 selection bounds, quotes and explicit questions limit wording suggestions", {
  d <- flow_fixture(TRUE)
  text <- "\U0001F4DA In order to compare, count on a daily basis. They said \"prior to that\"."
  v <- assist_save(d,"edit",from=0,to=0,before="",after=text)
  pin <- function(words) {
    at <- regexpr(words,text,fixed=TRUE)[1L]-1L
    paragraph_context(d,"opening",v$revision,list(from=at,to=at+nchar(words)))
  }
  focus <- pin("count on a daily basis")
  expect_null(paragraph_reply(focus,"Do not suggest wording")$edits)
  expect_null(paragraph_reply(focus,"Check the evidence for this suggested claim")$edits)
  expect_null(paragraph_reply(pin("prior to that"),"Suggest concise wording")$edits)
  expect_null(paragraph_reply(pin("a daily basis"),"Suggest concise wording")$edits)
  turn <- context_turn(d,focus,"Suggest concise wording")
  expect_length(turn$edits,1L)
  q <- assist_save(d,"fromDiscussion",turn=turn$id)
  expect_length(q$doc$pending,1L)
  a <- assist_save(d,"accept",proposal=q$doc$pending[[1L]]$id)
  expect_identical(a$doc$blocks[[1L]]$text,sub("on a daily basis","daily",text))
})
