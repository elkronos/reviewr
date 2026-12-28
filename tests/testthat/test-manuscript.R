writing_fixture <- function() {
  root <- private_dir(tempfile())
  d <- job_path(root,citation_trial(root))
  open_project(d)
  child <- start_worker(d,expected="planned")
  child$wait(30000)
  stopifnot(job_status(d)$state=="complete")
  d
}

write_action <- function(d,action,...,block="opening",revision=writing_read(d)$revision) {
  writing_save(d,list(project=basename(d),action=action,revision=revision,block=block,...))
}

test_that("RV46 writing revisions preserve code points, anchors and project scope", {
  d <- writing_fixture()
  expect_identical(writing_read(d)$revision,0L)
  text <- "\U0001f4da Harbor recorded 523 entries."
  a <- write_action(d,"edit",from=0,to=0,before="",after=text)
  expect_identical(a$doc$blocks[[1]]$text,text)
  b <- write_action(d,"cite",from=2,to=8,target="finding-1")
  link <- b$doc$blocks[[1]]$links[[1]]
  expect_identical(link$anchor,"Harbor")
  expect_identical(link$record,"harbor-f1")
  expect_equal(link$page,2)
  expect_error(write_action(d,"edit",revision=1L,from=0,to=0,before="",after="bad"),"Another window")
  expect_error(write_action(d,"edit",from=1,to=7,before="Harbor",after="Maple"),"changed")
  expect_error(write_action(d,"cite",from=0,to=120,target="claim-2"),"position")
  expect_error(writing_save(d,list(project=short_id())),"completed")
  write_action(d,"edit",from=0,to=0,before="",after="Test ")
  c <- write_action(d,"cite",from=7,to=13,target="claim-1")
  expect_equal(c$doc$blocks[[1]]$links[[1]]$from,7L)
  expect_length(c$doc$blocks[[1]]$links,2)
  expect_false(c$doc$blocks[[1]]$links[[1]]$recheck)
  e <- write_action(d,"edit",from=7,to=13,before="Harbor",after="This branch")
  expect_true(e$doc$blocks[[1]]$links[[1]]$recheck)
  expect_equal(e$doc$blocks[[1]]$links[[1]]$to,18L)
  expect_identical(writing_read(d,1L)$doc,a$doc)
  open_project(d)
  expect_identical(catalogue(d)$manuscript$doc,e$doc)
})

test_that("RV47 independent changes rebase and overlapping suggestions need an explicit rework", {
  d <- writing_fixture()
  write_action(d,"edit",from=0,to=0,before="",after="One two three.")
  x <- list(from=0,to=3,before="One",after="First")
  y <- list(from=8,to=13,before="three",after="third")
  expect_error(write_action(d,"propose",changes=list(x,x),reason="Bad"),"ranges")
  p <- write_action(d,"propose",changes=list(x,y),reason="Ordering")
  expect_identical(p$doc$blocks[[1]]$text,"One two three.")
  expect_length(p$doc$pending,2L)
  expect_identical(p$doc$pending[[1]]$group,p$doc$pending[[2]]$group)
  a <- write_action(d,"accept",proposal=p$doc$pending[[1]]$id)
  expect_equal(a$doc$pending[[1]]$from,10)
  expect_false(a$doc$pending[[1]]$conflict)
  b <- write_action(d,"reject",proposal=p$doc$pending[[2]]$id)
  expect_identical(b$doc$blocks[[1]]$text,"First two three.")
  expect_length(b$doc$pending,0L)
  expect_identical(b$detail$proposal$reason,"Ordering")
  restored <- write_action(d,"restore",prior=a$revision)
  expect_length(restored$doc$pending,1L)
  q <- write_action(d,"edit",from=10,to=15,before="three",after="last")
  id <- q$doc$pending[[1L]]$id
  expect_true(q$doc$pending[[1L]]$conflict)
  expect_error(write_action(d,"accept",proposal=id),"overlaps")
  open_project(d)
  expect_equal(writing_read(d)$revision,q$revision)
  r <- write_action(d,"propose",replaces=id,changes=list(list(from=10,to=14,before="last",after="third")),reason="Reworked")
  expect_identical(r$detail$replaces$id,id)
  final <- write_action(d,"accept",proposal=r$doc$pending[[1]]$id)
  expect_identical(final$doc$blocks[[1]]$text,"First two third.")
  expect_identical(writing_read(d,b$revision)$action,"reject")
})

test_that("RV48 moves and copied projects retain evidence and clean exports exclude private notes", {
  d <- writing_fixture()
  save_review(d,resolve_claim(d,"finding-1"),"verified","Private note",0L)
  write_action(d,"edit",from=0,to=0,before="",after="Attendance")
  write_action(d,"style",style="heading")
  a <- write_action(d,"cite",target="finding-1",from=0,to=10)
  link <- a$doc$blocks[[1]]$links[[1]]
  k <- write_action(d,"add",text="Visits fell by -523%.")$block
  write_action(d,"relocate",block=k,source="opening",link=link$id,from=0,to=6)
  moved <- write_action(d,"move",block=k,position=1)
  expect_identical(moved$doc$blocks[[1]]$id,k)
  expect_length(moved$doc$blocks[[2]]$links,0)
  expect_identical(moved$doc$blocks[[1]]$links[[1]]$id,link$id)
  write_action(d,"propose",block=k,changes=list(list(from=7,to=11,before="fell",after="rose")),reason="Check data")
  copy <- job_path(dirname(d),restore_project(backup_project(d),dirname(d),as_copy=TRUE))
  open_project(copy)
  current <- writing_read(copy)
  expect_identical(current$project,basename(copy))
  expect_identical(current$doc,writing_read(d)$doc)
  expect_identical(writing_read(copy,1L)$project,basename(copy))
  expect_error(write_action(copy,"delete",block=k),"suggestions")
  expect_error(writing_export(copy,1),"Another window")
  out <- writing_export(copy,current$revision)
  expect_length(verify_bundle(out),5)
  md <- readLines(file.path(out$folder,"manuscript.md"))
  expect_match(paste(md,collapse=" "),"Visits\\[\\^1\\] fell")
  expect_true("# Attendance" %in% md)
  expect_true(any(grepl("Harbor.pdf, p. 2",md,fixed=TRUE)))
  expect_false(any(grepl("rose",md)))
  history <- readLines(file.path(out$folder,"changes.jsonl"))
  expect_length(history,current$revision)
  expect_false(any(grepl("Private note",history)))
  expect_identical(read_json(file.path(out$folder,"checks.json"))$flags[[1]]$type,"Sign")
  write_action(copy,"unlink",source=k,link=link$id)
  expect_length(writing_read(copy)$doc$blocks[[1]]$links,0)
  expect_length(writing_read(d)$doc$blocks[[1]]$links,1)
  writeLines("Changed",file.path(out$folder,"manuscript.md"))
  expect_error(verify_bundle(out),"changed")
})

test_that("RV212 a citation at the cursor stays with the words before it", {
  d <- writing_fixture()
  write_action(d,"edit",from=0,to=0,before="",after="Visits rose.")
  write_action(d,"cite",target="finding-1",from=12,to=12)
  a <- write_action(d,"edit",from=12,to=12,before="",after=" Our budget fell.")
  link <- a$doc$blocks[[1]]$links[[1]]
  expect_equal(c(link$from,link$to),c(12,12))
  expect_false(link$recheck)
  expect_match(writing_markdown(a$doc,writing_checks(d,a)),"Visits rose.[^1] Our budget fell.",fixed=TRUE)
  # Accepting an insertion at the same point follows the same rule.
  p <- write_action(d,"propose",changes=list(list(from=12,to=12,before="",after=" Hours grew.")),reason="Add")
  b <- write_action(d,"accept",proposal=p$doc$pending[[1]]$id)
  expect_equal(b$doc$blocks[[1]]$links[[1]]$to,12)
  # Finishing the word before the citation moves it to the end of that word.
  k <- write_action(d,"add",text="Visits rose")$block
  write_action(d,"cite",block=k,target="finding-1",from=11,to=11)
  e <- write_action(d,"edit",block=k,from=11,to=11,before="",after="s fast")
  link <- e$doc$blocks[[2]]$links[[1]]
  expect_equal(c(link$from,link$to),c(12,12))
  expect_true(link$recheck)
})

test_that("RV213 joining text to a cited or suggested figure asks for a check", {
  at <- function(text,from,to,a,b,value) {
    r <- list(from=from,to=to)
    words <- substr(text,from+1L,to)
    doc <- list(blocks=list(list(id="x",text=text,links=list(c(r,recheck=FALSE,anchor=words)))),
                pending=list(c(r,block="x",conflict=FALSE,before=words)))
    z <- writing_replace(doc,1L,a,b,value)
    link <- z$blocks[[1]]$links[[1]]
    list(substr(z$blocks[[1]]$text,link$from+1L,link$to),link$recheck,z$pending[[1]]$conflict)
  }
  text <- "saw 523 now"
  changed <- function(x,...) expect_identical(at(...),list(x,TRUE,TRUE),info=x)
  same <- function(x,...) expect_identical(at(...),list(x,FALSE,FALSE),info=x)
  changed("5230",text,4,7,7,7,"0")
  changed("523",text,4,7,4,4,"1")
  changed("523",text,4,7,4,4,"1\u202f")
  changed("523.5",text,4,7,7,7,".5")
  changed("523,000",text,4,7,7,7,",000")
  changed("523%",text,4,7,7,7,"%")
  changed("523",text,4,7,4,4,"\u2212")
  changed("523now",text,4,7,7,8,"")
  changed("12.5","saw 12.",4,6,7,7,"5")
  changed("significant","a significant b",2,13,2,2,"in")
  changed("cafe\u0301","a cafe b",2,6,6,6,"\u0301")
  # A word typed before the figure can be saved before its space.
  words <- "523"
  doc <- list(blocks=list(list(id="x",text=text,links=list(list(from=4,to=7,recheck=FALSE,anchor=words)))),
              pending=list(list(from=4,to=7,block="x",conflict=FALSE,before=words)))
  half <- writing_replace(doc,1L,4L,4L,"abo")
  expect_true(half$pending[[1]]$conflict)
  whole <- writing_replace(half,1L,7L,7L,"ut ")
  link <- whole$blocks[[1]]$links[[1]]
  expect_identical(substr(whole$blocks[[1]]$text,link$from+1L,link$to),"523")
  expect_false(link$recheck)
  expect_false(whole$pending[[1]]$conflict)
  # So can the space after it.
  half <- writing_replace(doc,1L,7L,8L,"")
  expect_true(half$blocks[[1]]$links[[1]]$recheck)
  whole <- writing_replace(half,1L,7L,7L," ")
  link <- whole$blocks[[1]]$links[[1]]
  expect_equal(c(link$from,link$to),c(4,7))
  expect_false(link$recheck)
  expect_false(whole$pending[[1]]$conflict)
  # A mistyped character can be taken back.
  back <- writing_replace(writing_replace(doc,1L,7L,7L,"0"),1L,7L,8L,"")
  link <- back$blocks[[1]]$links[[1]]
  expect_equal(c(link$from,link$to),c(4,7))
  expect_false(link$recheck)
  # A changed figure keeps its request.
  half <- writing_replace(doc,1L,4L,4L,"abo")
  other <- writing_replace(writing_replace(half,1L,8L,9L,"9"),1L,7L,7L,"ut ")
  expect_true(other$blocks[[1]]$links[[1]]$recheck)
  expect_true(other$pending[[1]]$conflict)
  same("523",text,4,7,7,7,". Next")
  same("523",text,4,7,7,7," more")
  same("523",text,4,7,4,4,"about ")
  same("523",text,4,7,7,7,", then")
  same("12","saw 12",4,6,4,4,"10-")
  same("\u6570\u636e","x \u6570\u636e",2,4,4,4,"\u5f88")
  d <- writing_fixture()
  write_action(d,"edit",from=0,to=0,before="",after=text)
  p <- write_action(d,"propose",changes=list(list(from=4,to=7,before="523",after="450")),reason="Check")
  write_action(d,"edit",from=7,to=7,before="",after="0")
  expect_error(write_action(d,"accept",proposal=p$doc$pending[[1]]$id),"overlaps")
  expect_identical(writing_read(d)$doc$blocks[[1]]$text,"saw 5230 now")
  # Typing removes only the conflict that typing made.
  write_action(d,"edit",from=7,to=8,before="0",after="")
  expect_false(isTRUE(writing_read(d)$doc$pending[[1]]$conflict))
  write_action(d,"cite",target="finding-1",from=0,to=3)
  write_action(d,"edit",from=4,to=4,before="",after="abo")
  write_action(d,"edit",from=7,to=7,before="",after="ut ")
  expect_error(write_action(d,"accept",proposal=p$doc$pending[[1]]$id),"overlaps")
  # Accepting a neighbor that completes the word does not remove it either.
  d <- writing_fixture()
  write_action(d,"edit",from=0,to=0,before="",after="saw 523 now and Harbor grew")
  p <- write_action(d,"propose",changes=list(list(from=4,to=7,before="523",after="450")),reason="x")
  write_action(d,"cite",from=16,to=22,target="finding-1")
  write_action(d,"edit",from=4,to=4,before="",after="abo")
  q <- write_action(d,"propose",changes=list(list(from=4,to=7,before="abo",after="about ")),reason="y")
  q <- write_action(d,"accept",proposal=q$doc$pending[[2]]$id)
  expect_true(q$doc$pending[[1]]$conflict)
  expect_error(write_action(d,"accept",proposal=p$doc$pending[[1]]$id),"overlaps")
})

test_that("RV214 exported Markdown shows the characters in the manuscript", {
  refs <- list(links=list(list(id="a",label="a_b *c*.pdf",page=2L,current=TRUE,support=list())))
  md <- function(text,style="paragraph",from=0L,to=0L,cite=FALSE) {
    links <- if (cite) list(list(id="a",from=from,to=to))
    lines <- writing_markdown(list(blocks=list(list(text=text,style=style,links=links))),refs)
    sub("\n\n[^1]: a_b \\*c\\*.pdf, p. 2","",lines,fixed=TRUE)
  }
  expect_identical(md("3*4*5 mg"),"3\\*4\\*5 mg")
  expect_identical(md("p<alpha and b>c, 5 < 6"),"p\\<alpha and b>c, 5 < 6")
  expect_identical(md("2019. That year"),"2019\\. That year")
  expect_identical(md("# is the count"),"\\# is the count")
  expect_identical(md("[^1]: Smith 2020"),"\\[^1]: Smith 2020")
  expect_identical(md("a [b](c) and AT&amp;T"),"a [b\\](c) and AT\\&amp;T")
  expect_identical(md("a_b _c_"),"a_b \\_c\\_")
  expect_identical(md("x\n---"),"x\n\\---")
  expect_identical(md("    four"),"four")
  expect_identical(md("Cohort #\nTwo #","heading"),"# Cohort \\# Two \\#")
  expect_identical(md("a\n> b","quotation"),"> a\n> \\> b")
  # A list marker does not hide the mark that follows it.
  expect_identical(md("- > 65 years"),"- \\> 65 years")
  expect_identical(md("1. # of visits"),"1. \\# of visits")
  expect_identical(md("- [1]: Smith"),"- \\[1]: Smith")
  # Readers renumber a list, so keep a marker only where the numbers survive.
  expect_identical(md("1. Visits\n2. Hours"),"1. Visits\n2. Hours")
  expect_identical(md("12. Visits\n15. Hours"),"12\\. Visits\n15\\. Hours")
  blocks <- function(...) sub("\n\n\\[\\^1\\].*","",writing_markdown(list(blocks=lapply(c(...),function(x)
    list(text=x,style="paragraph"))),refs))
  expect_identical(blocks("3. X","7. Y"),"3. X\n\n7\\. Y")
  expect_identical(blocks("1. X","2. Y"),"1. X\n\n2. Y")
  # An address works as typed. Marks around it are still text.
  expect_identical(md("*See http://www.x.example/~smith/_a_*b?c*"),"\\*See http://www.x.example/~smith/_a_*b?c*")
  for (x in c("http://localhost/~a_b","HTTP://x.example/~a","https://x.example/data_")) expect_identical(md(x),x)
  # Ordinary prose is unchanged and footnotes keep their exact place.
  plain <- "Visits rose 5-7% (n = 12), i.e. \u201cmore\u201d."
  expect_identical(md(plain),plain)
  expect_identical(md("2*3*4 rose: yes",to=5L,cite=TRUE),"2\\*3\\*4[^1] rose: yes")
  expect_identical(md("Seen: x",to=4L,cite=TRUE),"Seen[^1]\\: x")
  expect_identical(md("Seen*",to=4L,cite=TRUE),"Seen[^1]\\*")
})
