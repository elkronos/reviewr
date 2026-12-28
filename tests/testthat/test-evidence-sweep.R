test_that("RV154 conflicting result pages cannot silently replace the local decision snapshot", {
  d <- flow_fixture()
  item <- resolve_claim(d,"claim-1")
  db <- file.path(d,"reviews.sqlite3")
  file <- file.path(d,"reviews.jsonl")
  empty <- tempfile()
  stopifnot(file.copy(db,empty))
  save_review(d,item,"verified","See table",0L,1L)
  publish_reviews(d)
  saved <- readLines(file)
  expect_identical(read_json(file)$context$result_page,1L)

  # Independent copies can have the same revision, note and verdict.
  stopifnot(file.copy(empty,db,overwrite=TRUE))
  save_review(d,item,"verified","See table",0L,NULL)
  expect_error(export_bundle(d),"history")
  expect_error(backup_project(d),"history")
  expect_error(open_project(d),"history")
  expect_error(publish_reviews(d),"history")
  expect_identical(readLines(file),saved)
})

test_that("RV155 new support can request a recheck but cannot rewrite the saved links", {
  d <- flow_fixture()
  item <- resolve_claim(d,"claim-2")
  hit <- link11(d)
  library_commit(d,hit)
  save_review(d,item,"verified","Compared",0L)
  publish_reviews(d)
  expect_true(library_commit(d,preview11(d,"unlink",remove=hit$event$id)))
  file <- file.path(d,"reviews.jsonl")
  row <- read_json(file)
  expect_identical(row$status,"needs_investigation")
  expect_identical(row$saved_status,"verified")
  expect_identical(row$context$links,list(hit$event$id))
  sqlite(d,"UPDATE history SET body=json_remove(body,'$.context.links');")
  expect_error(publish_reviews(d),"history")
  expect_identical(read_json(file),row)
})

test_that("RV156 a missing batch correction blocks incomplete citations and copies", {
  d <- flow_fixture()
  library_commit(d,preview11(d,"edit",indices=1:2,fields=list(year="2025")))
  backup <- backup_project(d)
  sqlite(d,"DELETE FROM reference_history WHERE source=1;")
  expect_error(reference_view(d,1L),"reference")
  expect_error(library_view(d),"reference")
  expect_error(catalogue(d),"reference")
  expect_error(proposal9(d),"reference")
  expect_error(export_bundle(d),"reference")
  expect_error(backup_project(d),"reference")
  expect_error(open_project(d),"reference")
  restored <- job_path(dirname(d),restore_project(backup,dirname(d),as_copy=TRUE))
  expect_identical(reference_view(restored,1L)$fields$year,"2025")
  expect_identical(reference_view(restored,2L)$fields$year,"2025")
})

test_that("RV157 batch corrections agree with the library through undo and independent edits", {
  d <- flow_fixture()
  library_commit(d,preview11(d,"edit",indices=1:2,fields=list(year="2024")))
  undo11(d)
  v <- reference_view(d,1L)
  expect_identical(v$revision,2L)
  expect_identical(v$fields$year,"")
  v$fields$year <- "2026"
  commit_reference(d,preview_reference(d,1L,v$revision,v$fields,"Later correction"))
  open_project(d)
  expect_identical(reference_view(d,1L)$fields$year,"2026")
  expect_identical(export_bundle(d)$manifest$counts$reference_history,5L)
  sqlite(d,"UPDATE reference_history SET body=json_set(body,'$.fields.year','2014')
            WHERE source=1 AND revision=1;")
  expect_error(verify_database(d,basename(d)),"reference")
  expect_error(library_view(d),"reference")
  expect_error(export_bundle(d),"reference")
})

test_that("RV158 the library reports page errors in the source reader", {
  d <- flow_fixture()
  page <- function(n) library_page(d,list(source=1L,page=n),function(...) NULL)
  for (n in list(NULL,0,1.5,3,"2")) expect_error(page(n),"page")
  expect_identical(page(2)$page,2L)
})

test_that("RV159 losing either side of a metadata batch is not a legacy upgrade", {
  d <- flow_fixture()
  library_commit(d,preview11(d,"edit",indices=1:2,fields=list(year="2024")))
  copy <- job_path(dirname(d),restore_project(backup_project(d),dirname(d),as_copy=TRUE))
  sqlite(d,"DROP TABLE reference_history;")
  expect_error(open_project(d),"reference")
  expect_error(backup_project(d),"reference")
  expect_false("reference_history" %in% review_tables(d))
  sqlite(copy,"DROP TABLE library_history; DROP TABLE library_head;")
  expect_error(open_project(copy),"reference")
  expect_error(export_bundle(copy),"reference")
  expect_false("library_history" %in% review_tables(copy))
})

test_that("RV221 a sentence joined across two PDF columns is never offered as a quotation", {
  draw <- function(left,right,rows=FALSE) {
    file <- tempfile(fileext=".pdf")
    grDevices::pdf(file,width=8.5,height=11)
    graphics::par(mar=rep(0,4))
    graphics::plot.new()
    graphics::plot.window(c(0,1),c(0,1))
    # Some programs write a page line by line across both columns.
    if (rows) for (i in seq_along(left)) graphics::text(c(.05,.55),.9-.02*i,c(left[i],right[i]),adj=0,cex=.8)
    else graphics::text(.05,.9-.02*seq_along(left),left,adj=0,cex=.8)
    if (length(right) && !rows) graphics::text(.55,.9-.02*seq_along(right),right,adj=0,cex=.8)
    grDevices::dev.off()
    file
  }
  left <- c("Weekend visits to the treatment library","rose from 450 to 523 after hours were","extended.")
  right <- c("The control library reported that weekend","visits fell from 610 to 320 over the same","months.")
  files <- c(draw(left,right),draw(c(left,right),NULL),
             draw(c(left,"","Weekend visits grew."),c(right,"","")),draw(left,right,TRUE))
  # With a narrow gap, word positions run across both columns as well.
  narrow <- tempfile(fileext=".pdf")
  grDevices::pdf(narrow,width=8.5,height=11)
  graphics::par(mar=rep(0,4),family="Courier")
  graphics::plot.new()
  graphics::plot.window(c(0,612),c(0,792),xaxs="i",yaxs="i")
  halves <- list(c("Weekend visits to the treatment","library rose from 450 to 523 in","the months after hours extended"),
    c("the control library had reported","that visits fell from 610 to 32","over the same months this year."))
  for (k in 1:2) graphics::text(50+(k-1)*(graphics::strwidth(halves[[1]][1],cex=.9)+8),700-13*(1:3),
                                halves[[k]],adj=0,cex=.9)
  grDevices::dev.off()
  files <- c(files,narrow)
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"How did weekend visits change?",
    data.frame(name=c("two.pdf","one.pdf","both.pdf","rows.pdf","narrow.pdf"),datapath=files)))
  open_project(d)
  flow_finish(d)
  papers <- catalogue(d)$papers
  expect_length(papers,5L)
  expect_identical(papers[[1]]$decision,"unclear")
  expect_match(papers[[1]]$reason,"columns")
  # Never a joined sentence, whichever of the two outcomes applies here.
  joined <- "treatment library The control|were visits fell|treatment the control"
  expect_false(any(grepl(joined,vapply(catalogue(d)$claims,function(x) x$quote,""))))
  expect_identical(papers[[5]]$decision,"unclear")
  quotes <- vapply(catalogue(d)$claims,function(x) x$quote,"")
  # One column still matches across its line breaks.
  expect_identical(quotes[[1]],"Weekend visits to the treatment library rose from 450 to 523 after hours were extended.")
  # A sentence that is printed whole is offered instead of a joined one.
  expect_true("Weekend visits grew." %in% quotes)
})

test_that("RV228 a sentence from a right-to-left PDF can still be quoted", {
  # A fictional one-column page in Hebrew.
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"\u05d1\u05d9\u05e7\u05d5\u05e8\u05d9\u05dd 450",
    data.frame(name="right-to-left.pdf",datapath=test_path("right-to-left.pdf"))))
  open_project(d)
  flow_finish(d)
  expect_identical(catalogue(d)$papers[[1]]$decision,"include")
  expect_match(catalogue(d)$claims[[1]]$quote,"450",fixed=TRUE)
})

test_that("RV229 a combining accent does not make an English sentence right-to-left", {
  root <- private_dir(tempfile())
  d <- job_path(root,new_plan(root,"Weekend visits branch mean",
    data.frame(name="combining-accent.pdf",datapath=test_path("combining-accent.pdf"))))
  open_project(d)
  flow_finish(d)
  expect_identical(catalogue(d)$papers[[1]]$decision,"include")
  expect_match(catalogue(d)$claims[[1]]$quote,"x\u0304 of 450",fixed=TRUE)
})

test_that("RV233 printing ligatures and hidden characters do not send a readable paper to manual review", {
  root <- private_dir(tempfile())
  lines <- c("\ufeffWeekend visits rose from 450 to 523 in the \ufb01rst branch.",
    "The \ufb02agship recorded 610 week\u00adend visits before the change.",
    "Weekend visits fell\u200b by 12 percent in the o\ufb03ce branch.")
  files <- vapply(lines,function(x) {
    file <- tempfile(fileext=".txt")
    write_bytes(file,charToRaw(enc2utf8(x)))
    file
  },"",USE.NAMES=FALSE)
  d <- job_path(root,new_plan(root,"How did weekend visits change?",
    data.frame(name=c("one.txt","two.txt","three.txt"),datapath=files)))
  open_project(d)
  flow_finish(d)
  claims <- catalogue(d)$claims
  expect_length(claims,3L)
  # The saved words stay identical to the page.
  expect_identical(vapply(claims,function(x) x$quote,""),lines)
  for (c in checked_draft(d)$claims) expect_silent(checked_pages(d,c))
  expect_equal(save_review(d,resolve_claim(d,"claim-1"),"verified","",0L)$revision,1L)
  expect_true(file.exists(backup_project(d)))
})

test_that("RV234 a sentence too short to verify gives way to a longer one or says why", {
  root <- private_dir(tempfile())
  write <- function(x) {
    file <- tempfile(fileext=".txt")
    writeLines(x,file)
    file
  }
  d <- job_path(root,new_plan(root,"How did weekend visits change?",data.frame(name=c("both.txt","short.txt"),
    datapath=c(write("Weekend visits: 12. The weekend count rose at the main branch."),write("Weekend visits: 12.")))))
  open_project(d)
  flow_finish(d)
  papers <- catalogue(d)$papers
  expect_identical(catalogue(d)$claims[[1]]$quote,"The weekend count rose at the main branch.")
  expect_identical(papers[[2]]$decision,"unclear")
  expect_match(papers[[2]]$reason,"too short")
})

# A one-page PDF whose font maps its drawn hyphen to a soft hyphen, as some
# journal fonts do.
soft_hyphen_pdf <- function(line) {
  map <- paste("/CIDInit /ProcSet findresource begin 12 dict begin begincmap",
    "/CMapName /Soft def /CMapType 2 def 1 begincodespacerange <00> <FF> endcodespacerange",
    "2 beginbfrange <20> <2C> <0020> <2E> <7E> <002E> endbfrange",
    "1 beginbfchar <2D> <00AD> endbfchar endcmap end end",sep="\n")
  page <- paste0("BT /F1 11 Tf 40 700 Td (",line,") Tj ET")
  stream <- function(x) paste0("<< /Length ",nchar(x)," >>\nstream\n",x,"\nendstream")
  objects <- c("<< /Type /Catalog /Pages 2 0 R >>","<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    paste("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R",
          "/Resources << /Font << /F1 5 0 R >> >> >>"),stream(page),
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /ToUnicode 6 0 R >>",stream(map))
  body <- "%PDF-1.4\n"
  at <- integer()
  for (i in seq_along(objects)) {
    at <- c(at,nchar(body))
    body <- paste0(body,i," 0 obj\n",objects[i],"\nendobj\n")
  }
  file <- tempfile(fileext=".pdf")
  writeBin(charToRaw(paste0(body,"xref\n0 7\n0000000000 65535 f \n",
    paste(sprintf("%010d 00000 n \n",at),collapse=""),
    "trailer\n<< /Size 7 /Root 1 0 R >>\nstartxref\n",nchar(body),"\n%%EOF\n")),file)
  file
}

test_that("RV241 a minus stored as a soft hyphen keeps its sign from page to claim", {
  root <- private_dir(tempfile())
  line <- "Weekend visits changed by -0.41 points over a 12-15 week period."
  pdf <- soft_hyphen_pdf(line)
  # Fail here if a PDF reader ever stops returning the character under test.
  expect_match(pdftools::pdf_text(pdf),"\u00ad0.41",fixed=TRUE)
  text <- c("Weekend visits changed by \u00ad0.41 points in the week\u00adend trial.",
            "Weekend visits changed by \u00ad 0.41 points in that branch.",
            "Weekend visits changed by \u00ad\n0.41 points in this branch.")
  files <- vapply(text,function(x) {
    file <- tempfile(fileext=".txt")
    write_bytes(file,charToRaw(enc2utf8(x)))
    file
  },"",USE.NAMES=FALSE)
  d <- job_path(root,new_plan(root,"How did weekend visits change?",
    data.frame(name=c("soft.pdf","one.txt","two.txt","three.txt"),datapath=c(pdf,files))))
  open_project(d)
  flow_finish(d)
  quotes <- vapply(catalogue(d)$claims,function(x) x$quote,"")
  # The minus must be visible. Soft hyphens inside words stay as they were.
  expect_identical(quotes,c(line,"Weekend visits changed by -0.41 points in the week\u00adend trial.",
    "Weekend visits changed by - 0.41 points in that branch.",
    "Weekend visits changed by - 0.41 points in this branch."))
  expect_match(readLines(file.path(d,"excerpt-1.txt")),"by -0.41 points over a 12-15 week",fixed=TRUE)
  for (c in checked_draft(d)$claims) expect_silent(checked_pages(d,c))
  words <- pdftools::pdf_data(pdf)[[1L]]
  size <- list(left=0,top=0,width=612,height=792)
  expect_length(quote_boxes(words,line,size),length(strsplit(line," ")[[1L]]))
})
