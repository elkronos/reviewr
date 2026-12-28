test_that("RV126 plan alternatives stay in discussion until the reader selects and accepts one", {
  d <- flow_fixture(TRUE)
  pin <- paragraph_context(d,"opening",0L)
  expect_length(pin$links,0L)
  expect_length(pin$choices,2L)
  draft <- context_turn(d,pin,"Draft from excerpts")
  thesis <- context_turn(d,pin,"Suggest a thesis")
  expect_match(draft$answer,"Choose")
  expect_match(thesis$answer,"Choose")
  a <- context_turn(d,pin,"Brainstorm directions: weekend hours")
  expect_length(a$options,3L)
  expect_match(a$options[[2]]$text,"weekend hours")
  b <- context_turn(d,pin,"Sketch an outline: weekend hours")
  expect_length(b$options,2L)
  expect_identical(writing_read(d),writing_origin(d))
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  expect_error(save("fromDiscussion",turn=b$id,choice=3),"position")
  expect_error(save("fromDiscussion",turn=b$id,choice=0),"Choose")
  queued <- save("fromDiscussion",turn=b$id,choice=2,changes=list(),after="Browser override")
  expect_identical(queued$doc$blocks[[1]]$text,"")
  proposal <- queued$doc$pending[[1]]
  expect_identical(proposal$after,b$options[[2]]$text)
  expect_identical(proposal$author,"local rules")
  expect_identical(proposal$turn,b$id)
  expect_identical(save("reject",proposal=proposal$id)$doc,writing_origin(d)$doc)
  expect_error(save("fromDiscussion",turn=a$id,choice=1),"original paragraph")
  expect_length(target_history(read_thread(d),pin),4)
})

test_that("RV127 draft inserts exact citations in one version and survives export, undo and reopen", {
  d <- flow_fixture(TRUE)
  save_review(d,resolve_claim(d,"finding-1"),"incorrect","Hidden remark",0L)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  x <- save("edit",from=0,to=0,before="",after="\U0001F4DA Results.")
  pin <- paragraph_context(d,"opening",x$revision)
  ids <- lapply(pin$choices,function(l) l$id)
  one <- context_turn(d,pin,"Suggest two theses",ids[1])
  expect_length(one$options,2)
  expect_false(grepl("Maple|320|Hidden remark",as_json(one)))
  both <- context_turn(d,pin,"Draft from excerpts",ids)
  expect_false(grepl("Hidden remark|unique visitors",as_json(both)))
  expect_identical(writing_read(d),x)
  save("fromDiscussion",turn=both$id,choice=1)
  open_project(d)
  pending <- writing_read(d)
  r <- pending$doc$pending[[1]]
  expect_identical(pending$doc$blocks,x$doc$blocks)
  expect_length(r$attach,2L)
  current <- save("accept",proposal=r$id)
  b <- current$doc$blocks[[1]]
  expect_length(b$links,2)
  expect_true(startsWith(b$text,"\U0001F4DA Results. The source"))
  for (l in b$links) {
    expect_identical(writing_span(b$text,l)$before,l$quote)
    expect_identical(l$anchor,resolve_claim(d,l$target)$quote)
    expect_identical(l$source_version,resolve_claim(d,l$target)$hash)
  }
  expect_identical(get_review(d,"finding-1")$status,"incorrect")
  export <- writing_export(d,current$revision)
  md <- paste(readLines(file.path(export$folder,"manuscript.md")),collapse="\n")
  expect_match(md,"Harbor.pdf, p. 2",fixed=TRUE)
  expect_match(md,"Maple.txt, p. 1",fixed=TRUE)
  expect_false(any(grepl("Hidden remark",readLines(file.path(export$folder,"changes.jsonl")))))
  expect_identical(save("restore",prior=pending$revision)$doc,pending$doc)
  back <- job_path(dirname(d),restore_project(backup_project(d),dirname(d),as_copy=TRUE))
  open_project(back)
  restored <- writing_save(back,list(project=basename(back),action="accept",revision=writing_read(back)$revision,proposal=r$id))
  expect_identical(restored$doc$blocks[[1]]$text,b$text)
  expect_length(restored$doc$blocks[[1]]$links,2L)
  expect_identical(writing_read(d)$doc,pending$doc)
})

test_that("RV128 selection replacement preserves Unicode and blocks an overlapping edit", {
  d <- flow_fixture(TRUE)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  text <- "\U0001f4da Results here."
  save("edit",from=0,to=0,before="",after=text)
  pin <- paragraph_context(d,"opening",1L,list(from=2L,to=9L))
  expect_identical(pin$selection$before,"Results")
  ask <- function(links) context_turn(d,pin,"Replace selection with a quote",links)
  expect_match(ask(lapply(pin$choices,function(x)x$id))$answer,"exactly one")
  a <- ask(list(pin$choices[[1]]$id))
  q <- save("fromDiscussion",turn=a$id,choice=1)
  p <- q$doc$pending[[1]]
  expect_identical(p$before,"Results")
  save("edit",from=2,to=9,before="Results",after="Findings")
  expect_error(save("accept",proposal=p$id),"overlap")
  save("restore",prior=q$revision)
  save("edit",from=0,to=0,before="",after="New ")
  b <- save("accept",proposal=p$id)$doc$blocks[[1]]
  expect_identical(b$text,paste0("New \U0001f4da \u201c",pin$choices[[1]]$quote,"\u201d here."))
  expect_identical(b$links[[1]]$from,7L)
  expect_identical(writing_span(b$text,b$links[[1]])$before,pin$choices[[1]]$quote)
})

test_that("RV129 moving a citation cannot borrow the next source's figures or direction", {
  d <- flow_fixture(TRUE)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  s <- "Visits fell to 320."
  save("edit",from=0,to=0,before="",after=s)
  a <- save("cite",from=0,to=0,target="finding-1")
  save("cite",from=0,to=0,target="finding-2")
  row <- save("relocate",link=a$detail$link$id,source="opening",from=0,to=nchar(s))
  checks <- writing_checks(d,row)
  kinds <- vapply(checks$flags,function(x) x$type,"")
  expect_true("Citation Number" %in% kinds)
  expect_true("Citation Possible contradiction" %in% kinds)
  expect_false("Number" %in% kinds)
  expect_true(any(grepl("Harbor.pdf, p. 2",vapply(checks$flags,function(x) x$message,""),fixed=TRUE)))
  expect_match(checks$unchecked,"yourself")
  expect_identical(get_review(d,"finding-1")$status,"unreviewed")
})

test_that("RV216 altered quotations are checked in every mark the export recognises", {
  source <- "Staff doubled their Saturday hours."
  flagged <- function(text) "Quote" %in% vapply(passage_checks(text,source),function(x) x$type,"")
  marks <- list(c("\u201c","\u201d"),c("\"","\""),c("\u2018","\u2019"),c("'","'"),
                c("\u00ab","\u00bb"),c("\u201e","\u201c"),
                c("\u00bb","\u00ab"),c("\u2039","\u203a"),c("\u201a","\u2018"),c("\u300c","\u300d"))
  for (m in marks) {
    expect_true(flagged(paste0("They said ",m[1],"doubled its Saturday staff",m[2],".")),info=m[1])
    expect_false(flagged(paste0("They said ",m[1],"doubled their Saturday hours",m[2],".")),info=m[1])
  }
  # Apostrophes do not open or close a quotation.
  expect_false(flagged("The libraries\u2019 visits and the users\u2019 time didn't change."))
  expect_false(flagged("The libraries' visits and the users' time."))
  expect_false(flagged("'Tis said the users' time matters. Get 'em into the users' hours."))
  # An apostrophe inside a quotation does not end it.
  expect_true(flagged("\u2018Staff doubled the libraries\u2019 Sunday hours\u2019"))
  expect_false(flagged("Staff \u2018doubled\u2019 the users\u2019 hours and the libraries\u2019 visits"))
  # A Quotation block is quoted wording as a whole, marks inside it included.
  found <- function(text) quotation_found(text,c("Staff called it \u201cbusy\u201d and left early.","Visits fell."))
  expect_true(found("Staff called it 'busy' and left early."))
  expect_false(found("Staff called it \u201cbusy\u201d and stayed late."))
  expect_true(found("Visits fell. Staff called it \"busy\" and left early."))
  expect_true(found("\u201cVisits fell.\u201d (Harbor, p. 2)"))
  d <- flow_fixture(TRUE)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    block="opening",revision=writing_read(d)$revision,...))
  words <- resolve_claim(d,"finding-1")$quote
  quote_flags <- function(row) sum(vapply(writing_checks(d,row)$flags,function(x) x$type=="Quote",logical(1)))
  save("edit",from=0,to=0,before="",after=words)
  save("style",style="quotation")
  row <- save("cite",target="finding-1",from=0,to=nchar(words))
  expect_identical(quote_flags(row),0L)
  row <- save("edit",from=0,to=0,before="",after="Reportedly, ")
  expect_identical(quote_flags(row),1L)
})

test_that("RV226 concise wording never edits a quotation in any mark that is checked", {
  marks <- list(c("\u201c","\u201d"),c("\"","\""),c("\u2018","\u2019"),c("\u00ab","\u00bb"),c("\u00bb","\u00ab"),
                c("\u201e","\u201c"),c("\u201a","\u2018"),c("\u2039","\u203a"),c("\u203a","\u2039"),c("\u300c","\u300d"))
  for (m in marks) {
    text <- paste0("They wrote ",m[1],"we met in order to vote",m[2],".")
    expect_length(wording_edits(text),0L)
    expect_length(wording_edits(paste(text,"We met in order to vote.")),1L)
  }
})
