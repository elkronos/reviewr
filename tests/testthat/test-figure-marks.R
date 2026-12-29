marked <- function(text,x) substr(text,x$from+1L,x$to)
figures_in <- function(d) lapply(writing_checks(d,writing_read(d))$figures,function(x)
  x[c("text","state","from","to")])
states <- function(d) {
  rows <- figures_in(d)
  stats::setNames(vapply(rows,function(x) x$state,""),vapply(rows,function(x) x$text,""))
}

test_that("RV244 every figure keeps its place in the text it was read from", {
  # The emoji and the accent each take more than one byte or code unit.
  cases <- list(
    c("\U0001f4da fell by minus 0.41 points","minus 0.41","-0.41"),
    c("Cafe\u0301 visits fell \u22120.5%.","\u22120.5%","-0.5%"),
    c("by \u00ad0.41 points","\u00ad0.41","-0.41"),
    c("dose 5 mg kg\u207b\u00b9 daily","5 mg kg\u207b\u00b9","5mg/kg"),
    c("at 3 \u00b7 10\u207b\u00b3 M","3 \u00b7 10\u207b\u00b3 M","3x10^-3M"),
    c("a 7-day stay","7-day","7d"),
    c("near 20 \u2103 outside","20 \u2103","20\u00b0C"),
    c("with 1\u202f523 visits","1\u202f523","1523"),
    c("a .5 mL dose",".5 mL","0.5mL"))
  for (x in cases) {
    found <- number_spans(x[1])
    expect_length(found,1L)
    expect_identical(marked(x[1],found[[1]]),x[2],info=x[1])
    expect_identical(found[[1]]$value,x[3],info=x[1])
  }
  # Two copies of one figure keep two places. A range keeps both ends.
  twice <- number_spans("5% then 5%")
  expect_identical(vapply(twice,function(x) x$from,0L),c(0L,8L))
  expect_identical(vapply(number_spans("12\u201315 weeks"),function(x) x$value,""),c("12","15wk"))
  expect_identical(number_spans(""),list())
  expect_identical(number_spans("No figures here."),list())
  # Both readers must agree on every text, and places must not overlap.
  bits <- c("5","12","1 523","1\u202f523",".41","3.4e-5","10\u207b\u00b3","10^-3","\u00d7","x"," ","-",
    "\u2212","\u00ad","\u2013","minus ","+","%","mg","mL","\u00b5g","kg\u207b\u00b9","m s\u207b\u00b2"," per ","/",
    "days","\u00baC","\u2109","\u00b7","\n","$","\u00a3","<","(",",",".","caf\u00e9 ","\U0001f600","-day","\u00b2")
  seed <- if (exists(".Random.seed",globalenv())) get(".Random.seed",globalenv())
  on.exit(if (is.null(seed)) rm(".Random.seed",envir=globalenv()) else
    assign(".Random.seed",seed,globalenv()))
  set.seed(244)
  wrong <- 0L
  for (i in 1:1500) {
    text <- paste(sample(bits,sample(12L,1L),TRUE),collapse="")
    rows <- number_spans(text)
    from <- vapply(rows,function(x) x$from,0L)
    to <- vapply(rows,function(x) x$to,0L)
    ok <- identical(unique(vapply(rows,function(x) x$value,"")),writing_numbers(text)) &&
      all(from>=0L & to>from & to<=nchar(text)) && all(from[-1L]>=to[-length(to)])
    wrong <- wrong+!ok
  }
  expect_identical(wrong,0L)
})

test_that("RV245 a figure is marked where the draft gives it, with the reason", {
  d <- flow_fixture()
  text <- "\U0001f4da 999 then 523 and 999. Weekend visits rose to -523."
  compare_edit <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  compare_edit("edit",from=0L,to=0L,before="",after=text)
  # No citation yet. Nothing has been compared.
  expect_identical(unname(states(d)),rep("unlinked",4L))
  expect_null(writing_checks(d,writing_read(d))$figures[[1]]$link)
  row <- compare_edit("cite",from=nchar(text),to=nchar(text),target="claim-1")
  expect_identical(states(d),c("999"="absent","999"="absent","-523"="sign"))
  found <- writing_checks(d,writing_read(d))$figures
  for (x in found) {
    expect_identical(marked(text,x),x$text)
    expect_identical(x$block,"opening")
    expect_identical(x$link,row$detail$link$id)
  }
  # Every figure warning has a mark, and every mark has a warning.
  flags <- Filter(function(f) f$type %in% c("Number","Sign","Unit or sign"),
                  writing_checks(d,writing_read(d))$flags)
  expect_length(flags,length(unique(vapply(found,function(x) x$value,""))))
  # A changed source leaves nothing to compare with.
  src <- file.path(d,check_plan(d)$papers[[1]]$file)
  bytes <- readBin(src,"raw",n=file.size(src))
  writeBin(c(bytes,charToRaw(" ")),src)
  expect_identical(unique(unname(states(d))),"unavailable")
  writeBin(bytes,src)
  expect_identical(states(d),c("999"="absent","999"="absent","-523"="sign"))
})

test_that("RV246 a figure from another citation or passage says so", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  first <- "Harbor counted 320 visits."
  text <- paste(first,"Maple counted 320.")
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=nchar(first),target="claim-1")
  expect_identical(states(d),c("320"="absent","320"="absent"))
  save("cite",from=nchar(first)+1L,to=nchar(text),target="claim-2")
  expect_identical(states(d),c("320"="elsewhere"))
  expect_identical(figures_in(d)[[1]]$from,15L)
  # A limit and a currency are marked at their own figure only.
  at <- function(text,source) vapply(figure_marks(text,figure_issues(text,source)),function(x)
    paste(marked(text,x),x$state,x$from),"")
  expect_identical(at("0.05 of cases, p > 0.05","0.05 of cases, p < 0.05"),"0.05 sign 19")
  expect_identical(at("It cost \u00a320 or $20.","It cost $20"),"20 unit 9")
  expect_identical(at("It cost 20 EUR.","It cost $20"),"20 unit 8")
  # A comma after a figure once took the next figure's currency.
  expect_identical(at("It cost \u00a320.","p < 0.05, $20"),"20 unit 9")
  expect_identical(at("It cost $1,200.","It cost $1,200"),character())
})

test_that("RV247 exports carry review status, and a clean copy needs the current list", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  text <- "Harbor counted 523 visits. Maple counted 999."
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=26L,target="claim-1")
  row <- save("cite",from=27L,to=nchar(text),target="claim-2")
  read <- function(out) readLines(file.path(out$folder,"manuscript.md"),encoding="UTF-8")
  out <- writing_export(d,row$revision)
  md <- read(out)
  expect_match(md[1],"2 citations. 2 not reviewed.",fixed=TRUE)
  expect_length(grep("Status: not reviewed$",md),2L)
  expect_true(out$manifest$status_labels)
  expect_identical(out$manifest$not_verified,2L)
  save_review(d,resolve_claim(d,"claim-1"),"verified","Private note",0L)
  save_review(d,resolve_claim(d,"claim-2"),"incorrect","",0L)
  md <- read(writing_export(d,row$revision))
  expect_match(md[1],"1 verified by a person, 1 marked incorrect by a person.",fixed=TRUE)
  expect_false(any(grepl("Private note",md)))
  # A clean copy is refused without the list, or with an old one.
  expect_error(writing_export(d,row$revision,FALSE),"Read the list")
  list_now <- function() review_open(row$doc,writing_checks(d,writing_read(d)))
  open <- list_now()
  expect_identical(vapply(open$citations,function(x) x$status,""),"marked incorrect by a person")
  expect_identical(vapply(open$figures,function(x) x$text,""),"999")
  save_review(d,resolve_claim(d,"claim-1"),"needs_investigation","",1L)
  expect_error(writing_export(d,row$revision,FALSE,open$key),"Read the list")
  out <- writing_export(d,row$revision,FALSE,list_now()$key)
  expect_false(any(grepl("Status:|Review status",read(out))))
  expect_false(out$manifest$status_labels)
  expect_identical(out$manifest$not_verified,2L)
  expect_length(verify_bundle(out),5L)
  # A changed source is never shown as verified.
  save_review(d,resolve_claim(d,"claim-1"),"verified","",2L)
  src <- file.path(d,check_plan(d)$papers[[1]]$file)
  bytes <- readBin(src,"raw",n=file.size(src))
  writeBin(c(bytes,charToRaw(" ")),src)
  checks <- writing_checks(d,writing_read(d))
  expect_identical(review_label(checks$links[[1]]),"needs investigation")
  expect_match(writing_markdown(row$doc,checks,TRUE),"(source changed). Status: needs investigation",fixed=TRUE)
  # A manuscript with no citation has no status to report.
  expect_null(review_line(list(links=list())))
})

test_that("RV248 citations that share a sentence are read together", {
  d <- flow_fixture()
  save <- function(action,...,block="opening") writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block=block,...))
  text <- "Harbor rose to 523 while Maple counted 320 per week."
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=nchar(text),target="claim-1")
  save("cite",from=0L,to=nchar(text),target="claim-2")
  expect_identical(figures_in(d),list())
  # A third citation must not mark a figure twice. The later text is far from
  # the start, so a lost offset would show.
  save("edit",from=nchar(text),to=nchar(text),before="",after=" Harbor also counted 320.")
  whole <- writing_read(d)$doc$blocks[[1]]$text
  x <- save("cite",from=nchar(text)+1L,to=nchar(whole),target="claim-1")
  save("cite",from=nchar(text)+1L,to=nchar(whole),target="finding-1")
  found <- writing_checks(d,writing_read(d))$figures
  expect_length(found,1L)
  expect_identical(found[[1]]$state,"elsewhere")
  expect_identical(found[[1]]$from,nchar(text)+21L)
  expect_identical(marked(whole,found[[1]]),"320")
  expect_identical(found[[1]]$link,x$detail$link$id)
  # An uncited heading is not compared.
  save("style",style="heading")
  expect_length(figures_in(d),1L)
  for (l in writing_read(d)$doc$blocks[[1]]$links) save("unlink",source="opening",link=l$id)
  expect_identical(figures_in(d),list())
  save("style",style="paragraph")
  expect_length(figures_in(d),3L)
})

test_that("RV249 figures from separate passages and opposite limits keep their own marks", {
  d <- flow_fixture()
  x <- link11(d,target="claim-1",source=2L,quote="320 per week",kind="result",field="Visits",
              value="999",unit="per week")
  library_commit(d,x)
  text <- "Counts. Harbor reported 523 and Maple reported 320."
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=8L,to=nchar(text),target="claim-1")
  expect_identical(states(d),c("523"="split","320"="split"))
  expect_identical(vapply(figures_in(d),function(x) x$from,0L),c(24L,47L))
  at <- function(text,source) vapply(figure_marks(text,figure_issues(text,source)),function(x) x$from,0L)
  text <- "Harbor differed (p < 0.05) but Maple did not (p > 0.05)."
  expect_identical(at(text,"Harbor differed (p < 0.05). Maple did not."),50L)
  expect_identical(at(text,"Maple did not differ (p > 0.05)."),21L)
  expect_identical(at(text,"One p < 0.05, one p > 0.05."),integer())
})

test_that("RV250 a remembered figure never outlives a change to its text", {
  text <- "Fell by minus 0.41 points."
  first <- list(writing_numbers(text),number_spans(text),writing_limits("p < 0.05"))
  expect_identical(list(writing_numbers(text),number_spans(text),writing_limits("p < 0.05")),first)
  expect_identical(writing_numbers("Fell by minus 0.42 points."),"-0.42")
  expect_identical(names(writing_limits("p > 0.05")),"above")
  # The three readers keep separate answers for one text.
  expect_identical(writing_numbers("p < 0.05"),"0.05")
  expect_identical(number_spans("p < 0.05")[[1]]$from,4L)
  for (i in 1:4100) writing_numbers(paste("n =",i))
  expect_lte(length(text_memory),4000L)
  expect_identical(writing_numbers(text),first[[1]])
})

test_that("RV251 a clean copy lists changed wording, quotations and contradictions", {
  d <- flow_fixture()
  save <- function(action,...,block="opening") writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block=block,...))
  open_now <- function() {row <- writing_read(d); review_open(row$doc,writing_checks(d,row))}
  # Nothing is cited, so nothing can be verified.
  save("edit",from=0L,to=0L,before="",after="Visits rose by 47% in 2024.")
  open <- open_now()
  expect_identical(open$cited,0L)
  expect_identical(open$uncited,list(paragraphs=1L,figures=2L))
  expect_length(open$figures,0L)
  text <- "Harbor counted 523 visits."
  save("edit",from=0L,to=27L,before="Visits rose by 47% in 2024.",after=text)
  row <- save("cite",from=0L,to=nchar(text),target="claim-1")
  save_review(d,resolve_claim(d,"claim-1"),"verified","",0L)
  clear <- open_now()
  expect_identical(lengths(clear[c("citations","figures","warnings")]),c(citations=0L,figures=0L,warnings=0L))
  # The verdict was about other wording.
  save("edit",from=0L,to=6L,before="Harbor",after="Maple")
  changed <- open_now()
  expect_identical(changed$citations[[1]]$status,"verified by a person (cited wording changed after citing)")
  expect_false(identical(changed$key,clear$key))
  row <- writing_read(d)
  expect_error(writing_export(d,row$revision,FALSE,clear$key),"Read the list")
  md <- readLines(file.path(writing_export(d,row$revision)$folder,"manuscript.md"),encoding="UTF-8")
  expect_match(md[1],"1 verified by a person (cited wording changed after citing).",fixed=TRUE)
  expect_match(md[length(md)],"cited wording changed after citing)$")
})

test_that("RV252 open warnings appear once and frequent ones are counted", {
  flag <- function(position,type,message) list(block="b",position=position,type=type,message=message)
  against <- "The text suggests a decrease but an excerpt suggests an increase."
  flags <- list(flag(1L,"Citation Possible contradiction",paste("Harbor, p. 2.",against)),
    flag(1L,"Possible contradiction",against),flag(2L,"Possible contradiction",against),
    flag(2L,"Quote","This quotation differs from the linked excerpts."),
    flag(3L,"Source","A linked passage or result has changed. Recheck its source."),
    flag(3L,"Source","A cited source or excerpt is unavailable or changed."),
    flag(3L,"Review","Harbor unreviewed"),flag(3L,"Number","Check 9 against the cited wording."),
    flag(4L,"Citation Causality","Harbor. Check."),flag(4L,"Causality","Check."),
    flag(5L,"Citation","No linked evidence."))
  open <- review_open(list(blocks=list(list(id="b"))),list(flags=flags,links=list(),figures=list()))
  expect_identical(vapply(open$warnings,function(x) paste(x$position,x$type),""),
    c("1 Possible contradiction","2 Possible contradiction","2 Quote","3 Source"))
  expect_match(open$warnings[[1]]$message,"^Harbor, p. 2")
  expect_identical(open$causal,1L)
  expect_identical(open$uncited$paragraphs,1L)
  expect_identical(review_label(list(current=FALSE,verdict="verified")),"needs investigation")
  expect_identical(review_label(list(current=TRUE,verdict="verified",pending=TRUE)),
                   "verified by a person (unsaved change)")
})

test_that("RV253 a changed source never makes a figure look unsupported", {
  d <- flow_fixture()
  x <- link11(d,target="claim-1",source=2L,quote="320 per week",kind="result",field="Visits",
              value="999",unit="per week")
  library_commit(d,x)
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  text <- "Harbor had 523 and 320 per week. Maple had 320 per week, not 888. Harbor had 777."
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=32L,target="claim-1")
  row <- save("cite",from=33L,to=65L,target="claim-2")
  maple <- row$detail$link$id
  save("cite",from=66L,to=nchar(text),target="finding-1")
  before <- c("523"="split","320"="split","888"="absent","777"="absent")
  expect_identical(states(d),before)
  src <- file.path(d,check_plan(d)$papers[[2]]$file)
  bytes <- readBin(src,"raw",n=file.size(src))
  writeBin(c(bytes,charToRaw(" ")),src)
  found <- writing_checks(d,writing_read(d))$figures
  # Claim 1 still supports 523. Its added passage and all of claim 2 are lost.
  # Every source of the last sentence is readable, so its reason stays.
  expect_identical(states(d),c("320"="unavailable","320"="unavailable","888"="unavailable","777"="absent"))
  expect_identical(found[[2]]$link,maple)
  writeBin(bytes,src)
  expect_identical(states(d),before)
})

test_that("RV254 a citation that ends inside a figure adds no mark", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  text <- "Visits were 320 per week."
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=14L,target="claim-2")
  expect_identical(figures_in(d),list())
})

test_that("RV255 one sentence can quote two sources", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  quote <- function(id) sub("^(.{12,}?)\\s.*$","\\1",gsub("\\s+"," ",resolve_claim(d,id)$quote),perl=TRUE)
  one <- quote("claim-1")
  two <- quote("claim-2")
  expect_false(identical(one,two))
  listed <- function() {
    row <- writing_read(d)
    checks <- writing_checks(d,row)
    c(all=sum(vapply(checks$flags,function(f) f$type=="Citation Quote",logical(1))),
      open=sum(vapply(review_open(row$doc,checks)$warnings,function(w) w$type=="Quote",logical(1))))
  }
  text <- paste0("One said \u201c",one,"\u201d and one said \u201c",two,"\u201d.")
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=nchar(text),target="claim-1")
  save("cite",from=0L,to=nchar(text),target="claim-2")
  # The complete checks keep both warnings. The short list has neither.
  expect_identical(listed(),c(all=2L,open=0L))
  # The right words under the wrong citation still count.
  more <- paste0(" Later, \u201c",two,"\u201d.")
  save("edit",from=nchar(text),to=nchar(text),before="",after=more)
  save("cite",from=nchar(text)+1L,to=nchar(paste0(text,more)),target="claim-1")
  expect_identical(listed(),c(all=3L,open=1L))
})

test_that("RV256 one citation that supports a figure is enough", {
  span <- function(text,part,pages,link,split=FALSE) {
    from <- regexpr(part,text,fixed=TRUE)[1L]-1L
    list(link=link,from=from,to=from+nchar(part),text=part,split=split,pages=pages,quotes=pages)
  }
  read <- function(text,cited,lost=list()) vapply(paragraph_figures(text,
    unlist(lapply(cited,function(l) l$pages)),cited,lost),function(x) paste(x$from,x$state,x$link),"")
  # The first source names no direction. The second one is about Maple.
  text <- "Harbor did not differ (p > 0.05). Maple differed (p < 0.05)."
  harbor <- span(text,"Harbor did not differ (p > 0.05).","Harbor was not significant at the 0.05 level.","a")
  maple <- span(text,"Maple differed (p < 0.05).","Maple p < 0.05","b")
  expect_identical(read(text,list(harbor,maple)),character())
  # A range can stop before a unit.
  text <- "The dose was 5 mg daily. We ran 5 sites."
  dose <- span(text,"The dose was 5","The dose was 5 mg daily","a")
  sites <- span(text,"We ran 5 sites.","ran 5 sites","b")
  expect_identical(read(text,list(dose,sites)),character())
  # The other source must not hide the one that contradicts the direction.
  text <- "Harbor visits did not differ (p > 0.05)."
  both <- function(a,b) read(text,list(span(text,text,a,"a"),span(text,text,b,"b")))
  expect_identical(both("Significance was set at 0.05.","Harbor visits differed (p < 0.05)."),"34 sign b")
  expect_identical(both("Not significant (p > 0.05).","Harbor visits differed (p < 0.05)."),character())
  text <- "Entry cost $20 each."
  expect_identical(both("20 programmes","\u00a320 per visit"),"12 unit b")
  # A range that holds only the digits still holds the figure.
  text <- "The dose was 5 mg daily. Maple."
  dose <- span(text,"The dose was 5","The dose was 7 mg","a")
  expect_identical(read(text,list(dose,span(text,"Maple.","Maple had 5 mg","b"))),"13 elsewhere a")
  expect_identical(read(text,list(span(text,text,"Nothing","a")),list(list(link="z",from=0L,to=14L))),"13 unavailable z")
  # A divided reading points to its own citation.
  text <- "Visits were 523 and 320."
  expect_identical(read(text,list(span(text,text,"Nothing","a"),span(text,text,c("523","320"),"b",TRUE))),
                   c("12 split b","20 split b"))
  # The second of three citations has the figure.
  text <- "Visits were 320."
  all <- function(pages,link) span(text,text,pages,link)
  expect_identical(read(text,list(all("Nothing","a"),all("Visits were 320","b"),all("None","c"))),character())
  far <- "Visits were 320. Maple."
  expect_identical(read(far,list(span(far,"Visits were 320.","Nothing","a"),span(far,"Maple.","Maple had 320","b"))),
                   "12 elsewhere a")
  # A changed source at the cursor or elsewhere in the paragraph may hold it.
  end <- nchar(text)
  expect_length(read(text,list(all("Nothing","a"))),1L)
  expect_identical(read(text,list(all("Nothing","a")),list(list(link="z",from=end,to=end))),"12 unavailable z")
  text <- "Loose 777. Harbor counted 523."
  known <- span(text,"counted 523.","counted 523","a")
  expect_identical(read(text,list(known),list(list(link="z",from=11L,to=17L))),"6 unavailable z")
})

test_that("RV257 a quotation from a changed source is not called different", {
  text <- "One said \u201calpha beta\u201d and one said \u201cgamma delta\u201d."
  end <- nchar(text)
  cite <- function(link,quotes,from=0L,to=end) list(link=link,from=from,to=to,
    text=substr(text,from+1L,to),quotes=quotes)
  one <- cite("a","alpha beta")
  two <- cite("b","gamma delta")
  expect_identical(quotation_note(one,list(one,two),list(),end),"shared")
  expect_identical(quotation_note(one,list(one,cite("b","gamma delta",end,end)),list(),end),"shared")
  expect_identical(quotation_note(one,list(one),list(two),end),"unread")
  expect_identical(quotation_note(one,list(one),list(cite("b","",end,end)),end),"unread")
  expect_null(quotation_note(one,list(one),list(),end))
  expect_null(quotation_note(one,list(one),list(cite("b","",0L,8L)),end))
  flags <- list(list(block="b",position=1L,type="Citation Quote",note="unread",
    message="Harbor, p. 1. A quotation differs from the linked excerpts."))
  expect_identical(open_warnings(flags,"Quote")[[1]]$message,
    "Harbor, p. 1. A quotation cannot be compared because a cited source changed.")
})

test_that("RV258 a figure check that fails is reported", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  save("edit",from=0L,to=0L,before="",after="Harbor had 999.")
  row <- save("cite",from=0L,to=15L,target="claim-1")
  ask <- function(revision=row$revision) figures_reply(dirname(d),basename(d),revision)
  expect_identical(ask()$figures[[1]]$state,"absent")
  expect_null(ask(row$revision-1L))
  file <- file.path(d,"recipe.json")
  expect_true(file.exists(file))
  writeLines("{}",file)
  expect_identical(ask(),list(failed=TRUE))
})

test_that("RV259 a changed source gives one line for its quotations", {
  d <- flow_fixture()
  save <- function(action,...,block="opening") writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block=block,...))
  words <- function(id) sub("^(.{12,}?)\\s.*$","\\1",gsub("\\s+"," ",resolve_claim(d,id)$quote),perl=TRUE)
  text <- paste0("One said \u201c",words("claim-1"),"\u201d and one said \u201c",words("claim-2"),"\u201d.")
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=nchar(text),target="claim-1")
  save("cite",from=0L,to=nchar(text),target="claim-2")
  listed <- function() {
    row <- writing_read(d)
    rows <- Filter(function(w) w$type=="Quote",review_open(row$doc,writing_checks(d,row))$warnings)
    vapply(rows,function(w) w$message,"")
  }
  expect_length(listed(),0L)
  src <- file.path(d,check_plan(d)$papers[[2]]$file)
  bytes <- readBin(src,"raw",n=file.size(src))
  writeBin(c(bytes,charToRaw(" ")),src)
  expect_length(listed(),1L)
  expect_match(listed(),"cannot be compared because a cited source changed.",fixed=TRUE)
  # A quotation block can also come from the changed source.
  save("style",style="quotation")
  expect_length(grep("differs",listed()),0L)
  expect_length(grep("^This quotation cannot be compared",listed()),if (quotation_found(text,"none")) 0L else 1L)
  save("edit",from=0L,to=nchar(text),before=text,after="Words that no source has.")
  expect_match(paste(listed(),collapse=" "),"This quotation cannot be compared",fixed=TRUE)
})

test_that("RV260 a quotation under its own changed citation is not called different", {
  d <- flow_fixture()
  save <- function(action,...) writing_save(d,list(project=basename(d),action=action,
    revision=writing_read(d)$revision,block="opening",...))
  words <- function(id) sub("^(.{12,}?)\\s.*$","\\1",gsub("\\s+"," ",resolve_claim(d,id)$quote),perl=TRUE)
  one <- paste0("One said \u201c",words("claim-1"),"\u201d.")
  text <- paste0(one," One said \u201c",words("claim-2"),"\u201d.")
  save("edit",from=0L,to=0L,before="",after=text)
  save("cite",from=0L,to=nchar(one),target="claim-1")
  save("cite",from=nchar(one)+1L,to=nchar(text),target="claim-2")
  src <- file.path(d,check_plan(d)$papers[[2]]$file)
  bytes <- readBin(src,"raw",n=file.size(src))
  writeBin(c(bytes,charToRaw(" ")),src)
  row <- writing_read(d)
  rows <- Filter(function(w) w$type=="Quote",review_open(row$doc,writing_checks(d,row))$warnings)
  expect_identical(vapply(rows,function(w) w$message,""),
                   "A quotation cannot be compared because a cited source changed.")
})
