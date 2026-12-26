# A local comparison uses the supplied statements and page locators. They
# remain separate from the literal page text and the reviewer's judgments.
coded_record <- function(id,text,quote) {
  field <- function(x,limit) {
    if (!is.character(x) || length(x)!=1L || is.na(x) || !nzchar(trimws(x)) ||
        nchar(x)>limit) stop("Missing or oversized coded evidence field.")
    trimws(x)
  }
  list(id=field(id,200L),text=field(text,4000L),quote=field(quote,3000L))
}

coded_pair <- function(paper,page,claim,finding,assessment,exercise=FALSE) {
  if (!is.character(paper) || length(paper)!=1L || is.na(paper) || !nzchar(trimws(paper)) ||
      !is.numeric(page) || length(page)!=1L || !is.finite(page) || page<1 || page!=floor(page) ||
      page>source_limits()$pages || !is.character(assessment) || length(assessment)!=1L ||
      is.na(assessment) || !nzchar(trimws(assessment)) || nchar(assessment)>3000L)
    stop("Check the paper ID, page and assessment.")
  clean <- function(x) coded_record(x[["id"]],x[["text"]],x[["quote"]])
  a <- clean(claim)
  b <- clean(finding)
  if (identical(a$id,b$id)) stop("Use distinct claim and finding IDs.")
  list(paper=paper,page=as.integer(page),claim=a,finding=b,assessment=assessment,
       exercise=isTRUE(exercise))
}

citation_trial <- function(root) {
  files <- example_files()
  harbor <- "Average weekend visits rose from 450 to 523 after the library extended its Saturday hours."
  maple <- "Weekend visits at Maple Library remained at 320 per week after hours were extended."
  records <- list(
    Harbor.pdf=coded_pair("Harbor",2L,
      coded_record("harbor-c1","Harbor attracted 73 more unique visitors per weekend after extending its hours.",harbor),
      coded_record("harbor-f1","Harbor recorded 450 entries per weekend before the change and 523 afterward.",harbor),
      paste("The count increased by 73 entries per weekend over the two eight-week periods.",
            "One person could enter repeatedly. Page 2 says unique visitors were never tracked.",
            "The count is accurate. The proposed conclusion about distinct people is unsupported."),TRUE),
    Maple.txt=coded_pair("Maple",1L,
      coded_record("maple-c1","Maple recorded no change in its weekly weekend visit count after hours were extended.",maple),
      coded_record("maple-f1","Maple reported 320 weekend visits per week in both six-week windows.",maple),
      paste("Both six-week windows had 320 weekend visits per week.",
            "Arrivals shifted later. A stable count does not establish that behavior stayed the same."),TRUE))
  files$coding <- unname(records[files$name])
  new_plan(root,"What changed at Harbor and Maple after the libraries extended their weekend hours?",files)
}

manual_page <- function(dir,index,page) {
  if (job_status(dir)$state!="complete") stop("Finish the review first.")
  paper <- source_paper(dir,index)
  screen <- checked_output(dir,3L,"stage-3.json")[[index]]
  if (!identical(screen$index,paper$index) || !identical(screen$hash,paper$hash) ||
      identical(screen$decision,"include")) stop("Select an unmatched paper.")
  if (!original_unchanged(dir,paper)) stop("This source changed. Restore the original before reading.")
  pages <- checked_output(dir,2L,paste0("pages-",index,".json"))
  if (!is.numeric(page) || length(page)!=1L || !page %in% seq_along(pages))
    stop("Choose a page in this paper.")
  pdf <- endsWith(paper$file,".pdf")
  view <- if (pdf) tryCatch(pdf_page(file.path(dir,paper$file),page,NULL),error=function(e) NULL)
  list(project=basename(dir),index=index,page=page,count=length(pages),name=paper$name,
       reason=screen$reason,text=pages[[page]],image=view,pdf=pdf)
}

# A file digest alone cannot distinguish two different statements about
# the same page. Bind saved judgments to the supplied record and wording.
check_coded_decision <- function(row,paper) {
  code <- paper[["coding"]]
  context <- row[["context"]]
  if (is.null(code) && is.null(context[["record_id"]])) return(invisible(TRUE))
  record <- code[[row$kind]]
  fold <- function(x) chartr("\u2019","'",trimws(gsub("[[:space:]]+"," ",x)))
  if (is.null(record) || !identical(context[["record_id"]],record$id) ||
      !identical(context[["paper_id"]],code$paper) ||
      !identical(context[["statement"]],record$text) ||
      !identical(context[["page"]],code$page) ||
      !identical(fold(context[["quote"]]),fold(record$quote)))
    stop("A saved review describes different coded evidence. Restore the correct database.")
  invisible(TRUE)
}

check_coded_source <- function(row,paper) {
  if (!identical(row[["coding"]],paper[["coding"]]))
    stop("The coded statement changed. Restore the matching project.")
}
