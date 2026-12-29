editor_save <- function(d,action,...,revision=writing_read(d)$revision) {
  writing_save(d,list(project=basename(d),action=action,revision=revision,block="opening",...))
}

cited_draft <- function(d,before="Weekend visits rose from 450 to 999.",
                        target="finding-1",prefix="",suffix="") {
  editor_save(d,"edit",from=0L,to=0L,before="",after=paste0(prefix,before,suffix))
  editor_save(d,"cite",from=nchar(prefix),to=nchar(prefix)+nchar(before),target=target)$detail$link
}

editor_offers <- function(d) {
  flags <- writing_checks(d,writing_read(d),offers=TRUE)$flags
  Filter(Negate(is.null),lapply(flags,function(f) f$offer))
}

test_that("RV160 the check offers one saved quotation and preserves the original until a decision", {
  d <- flow_fixture(TRUE)
  link <- cited_draft(d)
  initial <- writing_read(d)
  expect_identical(editor_offers(d),list(list(link=link$id)))
  expect_length(Filter(function(f) grepl("Check 999",f$message),
                       writing_checks(d,initial,offers=TRUE)$flags),1L)
  expect_false(grepl("offer",as_json(writing_checks(d,initial))))
  expect_identical(writing_read(d),initial)
  row <- editor_save(d,"editorial",link=link$id,after="Ignored text",author="human")
  r <- row$doc$pending[[1L]]
  expect_identical(row$doc$blocks,initial$doc$blocks)
  expect_identical(r$after,paste0("\u201c",link$quote,"\u201d"))
  expect_identical(r$evidence,list(link))
  expect_identical(r$author,"harnessr")
  expect_identical(r$basis,initial$revision)
  expect_identical(r$editorial$external_calls,0L)
  expect_identical(r$editorial$cost_usd,0L)
  checked <- "gr_accept_repairs" %in% getNamespaceExports("harnessr")
  expect_identical(r$editorial$method,if (checked) "gr_accept_repairs" else "gr_recheck")
  expect_identical(all(c("revision","proposal_id") %in% names(r$editorial)),checked)
  open_project(d)
  expect_identical(editor_offers(d)[[1]]$pending,r$id)
  expect_error(editor_save(d,"editorial",link=link$id),"pending quotation")
  expect_error(editor_save(d,"accept",proposal=r$id,revision=initial$revision),"Another window")
  rejected <- editor_save(d,"reject",proposal=r$id)
  expect_identical(rejected$doc,initial$doc)
  expect_identical(rejected$detail$proposal,r)
  expect_identical(rejected$actor,"human")
})

test_that("RV161 a selected quotation survives backup, renews one Unicode anchor and exports its history", {
  d <- flow_fixture(TRUE)
  save_review(d,resolve_claim(d,"claim-1"),"incorrect","My separate decision",0L)
  prefix <- "\U0001f4da A comparison. "
  link <- cited_draft(d,target="claim-1",prefix=prefix,suffix=" See the appendix.")
  row <- editor_save(d,"editorial",link=link$id)
  r <- row$doc$pending[[1]]
  copy <- job_path(dirname(d),restore_project(backup_project(d),dirname(d),as_copy=TRUE))
  saved <- editor_save(copy,"accept",proposal=r$id)
  b <- saved$doc$blocks[[1]]
  expect_identical(saved$actor,"human")
  expect_identical(b$text,paste0(prefix,r$after," See the appendix."))
  expect_length(b$links,1L)
  expect_identical(b$links[[1]]$id,link$id)
  expect_identical(b$links[[1]]$from,nchar(prefix)+1L)
  expect_identical(writing_span(b$text,b$links[[1]])$before,link$quote)
  expect_identical(b$links,saved$detail$renewed)
  expect_false(b$links[[1]]$recheck)
  expect_length(saved$doc$pending,0L)
  expect_identical(get_review(copy,"claim-1")$status,"incorrect")
  expect_identical(get_review(copy,"finding-1")$status,"unreviewed")
  bundle <- writing_export(copy,saved$revision)
  md <- readLines(file.path(bundle$folder,"manuscript.md"))
  expect_match(md[1],"Review status: 1 citation. 1 marked incorrect by a person.",fixed=TRUE)
  expect_match(md[3],paste0(r$after,"[^1] See"),fixed=TRUE)
  expect_match(tail(md,1),"Harbor.pdf, p. 2. Status: marked incorrect by a person",fixed=TRUE)
  history <- readLines(file.path(bundle$folder,"changes.jsonl"))
  expect_false(any(grepl("My separate decision|study 1",history)))
  expect_identical(jsonlite::fromJSON(tail(history,1),simplifyVector=FALSE)$detail$proposal,r)
  expect_identical(editor_save(copy,"restore",prior=row$revision)$doc,row$doc)
  expect_identical(writing_read(d),row)
})

test_that("RV162 an ambiguous sentence, link, marker or number requires manual review", {
  d <- flow_fixture()
  l <- cited_draft(d,target="claim-1")
  b <- writing_read(d)$doc$blocks[[1]]
  possible <- function(text=b$text,q=l$quote,start=0L) {
    b$text <- text
    l$from <- start
    l$to <- nchar(text)
    l$anchor <- substring(text,start+1L)
    l$quote <- q
    editorial_possible(b,l,list())
  }
  expect_true(possible())
  expect_false(possible("Visits [study 1] rose to 999."))
  expect_false(possible("Visits rose. The total was 999."))
  expect_false(possible("Visits rose to 999.\nMore."))
  expect_false(possible("The total was 999.",start=4L))
  expect_false(possible(q="Some text without figures."))
  expect_false(possible(q="Two sentences. Total 523."))
  expect_false(possible(q="See [study 1] for 523 visits."))
  expect_false(possible(q="Hours changed to \"523\"."))
  broad <- editor_save(d,"cite",from=0,to=3,target="finding-2")
  expect_length(editor_offers(d),0L)
  expect_error(editor_save(d,"editorial",link=l$id),"one passage")
  editor_save(d,"unlink",source=b$id,link=broad$detail$link$id)
  editor_save(d,"edit",from=0,to=1,before="W",after="w")
  expect_length(editor_offers(d),0L)
  expect_error(editor_save(d,"editorial",link=l$id),"one passage")
  editor_save(d,"restore",prior=1L)
  good <- editor_save(d,"edit",from=0,to=nchar(b$text),before=b$text,after=l$quote)
  exact <- editor_save(d,"cite",from=0,to=nchar(good$doc$blocks[[1]]$text),target="claim-1")
  expect_error(editor_save(d,"editorial",link=exact$detail$link$id),"one passage")
})

test_that("RV163 stale paragraphs, sources and added evidence block a saved quotation", {
  d <- flow_fixture()
  l <- cited_draft(d,target="claim-1")
  row <- editor_save(d,"editorial",link=l$id)
  p <- row$doc$pending[[1]]$id
  accept <- function() editor_save(d,"accept",proposal=p)
  changed <- editor_save(d,"edit",from=0,to=0,before="",after="Another sentence. ")
  expect_true(changed$doc$pending[[1]]$conflict)
  expect_error(accept(),"overlap")
  editor_save(d,"restore",prior=row$revision)
  editor_save(d,"style",style="heading")
  expect_error(accept(),"overlap")
  editor_save(d,"restore",prior=row$revision)
  editor_save(d,"unlink",source="opening",link=l$id)
  expect_error(accept(),"overlap")
  current <- editor_save(d,"restore",prior=row$revision)
  file <- file.path(d,"1.pdf")
  bytes <- readBin(file,"raw",n=file.size(file))
  stamp <- file.info(file)$mtime
  writeBin(rev(bytes),file)
  Sys.setFileTime(file,stamp)
  expect_error(accept(),"changed|unavailable")
  writeBin(bytes,file)
  expect_true(library_commit(d,link11(d,target="claim-1",source=2L,quote="320 per week")))
  expect_length(editor_offers(d),0L)
  expect_error(accept(),"one passage")
  expect_identical(writing_read(d),current)
  expect_length(editor_save(d,"reject",proposal=p)$doc$pending,0L)
})

test_that("RV164 rechecking a suggestion rejects changed checks, wording, range and origin", {
  d <- flow_fixture(TRUE)
  l <- cited_draft(d)
  row <- editor_save(d,"editorial",link=l$id)
  p <- row$doc$pending[[1]]
  decide <- function(q) {
    row$doc$pending[[1]] <- q
    writing_change(d,row,list(action="accept",proposal=p$id))
  }
  bad <- p
  bad$after <- "The library had 523 new visitors."
  expect_error(decide(bad),"suggestion")
  bad <- p
  bad$editorial$method <- "unavailable"
  expect_error(decide(bad),"suggestion")
  bad <- p
  bad$attach[[1]]$from <- 0L
  expect_error(decide(bad),"suggestion")
  bad <- p
  bad$basis <- 1L
  expect_error(decide(bad),"paragraph")
  bad <- p
  bad$basis <- row$revision
  expect_error(decide(bad),"suggestion")
  bad <- p
  bad$evidence[[1]]$record <- "other-statement"
  expect_error(decide(bad),"evidence")
  expect_identical(writing_read(d),row)
})

test_that("RV165 rebuild the stored quotation and check other pending edits before replacing text", {
  d <- flow_fixture()
  link <- cited_draft(d)
  edits <- editor_save(d,"propose",changes=list(list(from=0L,to=7L,before="Weekend",after="Weekday")),
                       reason="Test an overlap.")
  row <- editor_save(d,"editorial",link=link$id)
  id <- row$doc$pending[[2]]$id
  # Comparing with the queued row alone cannot detect a damaged original.
  set <- function(body) sqlite(d,paste0("UPDATE writing SET body=",sql_text(as_json(body)),
                                       " WHERE revision=",row$revision,";"))
  bad <- row
  bad$doc$pending[[2]]$editorial$version <- "unknown"
  set(bad)
  expect_error(editor_save(d,"accept",proposal=id),"checks changed")
  expect_identical(writing_read(d),bad)
  set(row)
  editor_save(d,"add",text="A separate paragraph.")
  accepted <- editor_save(d,"accept",proposal=id)
  expect_identical(accepted$doc$blocks[[2L]]$text,"A separate paragraph.")
  expect_true(accepted$doc$pending[[1L]]$conflict)
  expect_error(editor_save(d,"accept",proposal=edits$doc$pending[[1L]]$id),"overlap")
  expect_identical(writing_read(d),accepted)
})
