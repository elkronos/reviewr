# A citation can have several passages, and one passage can span pages.
# Keep page text local to the comparison. The export refers to saved link IDs.
passage_comparison <- function(text,link,valid,extra,details=FALSE)
  remember("comparison",compare_passages,text,link,valid,extra,details)

compare_passages <- function(text,link,valid,extra,details) {
  selected <- nzchar(trimws(text))
  numbers <- writing_numbers(text)
  one <- function(id,kind,page,current,quote) {
    checked <- selected && current
    out <- list(id=id,kind=kind,page=page,current=current,checked=checked)
    if (current && details) out$quote <- quote
    if (checked) {
      present <- writing_numbers(quote)
      out$found <- as.list(intersect(numbers,present))
      out$missing <- as.list(setdiff(numbers,present))
      out$issues <- passage_checks(text,quote)
    }
    out
  }
  rows <- list(one(link$id,"original",link$page,valid,link$quote))
  for (l in extra) {
    rows <- c(rows,lapply(l$spans,function(s)
      one(l$id,l$kind,s$page,valid && l$current,s$text)))
  }
  checked <- Filter(function(p) p$checked,rows)
  split <- length(numbers)>1L && length(checked)>1L &&
    all(vapply(checked,function(p) length(p$missing)>0L,logical(1))) &&
    all(numbers %in% unlist(lapply(checked,function(p) p$found),use.names=FALSE))
  list(selected=selected,recheck=isTRUE(link$recheck),split=split,passages=rows)
}

# Resolve the saved range and library links again on opening. A second window
# may have changed the evidence since Check & export was last opened.
comparison_view <- function(dir,x) {
  version <- library_version(dir)
  row <- writing_read(dir)
  if (row$revision!=writing_int(x$revision)) stop("The manuscript changed. Reload it before comparing.")
  blocks <- row$doc$blocks
  i <- writing_index(blocks,x$block)
  b <- blocks[[i]]
  link <- b$links[[writing_index(b$links,x$link)]]
  item <- resolve_claim(dir,link$target)
  valid <- original_unchanged(dir,item) && identical(item$hash,link$source_version) &&
    identical(item$page,link$page) && identical(item$quote,link$quote) && identical(item$record,link$record)
  if (valid) writing_source(dir,link)
  links <- library_state(library_events(dir))$links
  extra <- library_checked_links(dir,Filter(function(l) identical(l$target,link$target),links))
  text <- writing_span(b$text,link)$before
  view <- passage_comparison(text,link,valid,extra,TRUE)
  # Reading one citation should not hash every unrelated paper in the review.
  refs <- latest_references(dir)
  papers <- check_plan(dir)$papers
  names(extra) <- vapply(extra,function(l) l$id,"")
  view$passages <- lapply(view$passages,function(p) {
    original <- p$kind=="original"
    l <- if (!original) extra[[p$id]]
    index <- if (original) item$index else l$source
    ref <- refs[[as.character(index)]]
    p$file <- papers[[index]]$name
    p$label <- if (is.null(ref)) p$file else citation_label(ref$fields,p$file)
    p$pages <- if (original) list(link$page) else lapply(l$spans,function(s) s$page)
    p
  })
  if (!identical(version,library_version(dir))) stop("The evidence changed. Compare again.")
  list(project=basename(dir),version=version,token=short_id(),position=i,revision=row$revision,
       link=link,text=text,view=view)
}

# The browser can choose a row and a page, never the paper or the offsets.
comparison_page <- function(dir,x,saved,render_page) {
  check <- function() {
    if (is.null(saved) || !identical(saved$project,basename(dir)) ||
        !identical(saved$token,x$token) || !identical(saved$version,library_version(dir)))
      stop("The comparison changed. Close it and compare again.")
  }
  check()
  rows <- saved$view$passages
  i <- writing_int(x$index,length(rows))
  if (!i || !rows[[i]]$current) stop("Choose an available passage.")
  p <- rows[[i]]
  item <- writing_source(dir,saved$link)
  if (p$kind=="original") {
    text <- checked_pages(dir,item)[[item$page]]
    # Overlapping repeats also make an automatic highlight ambiguous.
    first <- regexpr(item$quote,text,fixed=TRUE)[1L]
    repeated <- grepl(item$quote,substring(text,first+1L),fixed=TRUE)
    spans <- if (!repeated) list(list(page=item$page,from=first-1L,
      to=first-1L+nchar(item$quote),text=item$quote))
    source <- item$index
  } else {
    links <- library_state(library_events(dir))$links
    l <- links[[writing_index(links,p$id)]]
    if (!identical(l$target,item$id) || !library_checked_links(dir,list(l))[[1L]]$current)
      stop("The passage changed. Restore the original and compare again.")
    source <- l$source
    spans <- l$spans
  }
  page <- library_page(dir,list(source=source,page=x$page,spans=spans),render_page)
  page$ambiguous <- p$kind=="original" && page$page==item$page && repeated
  check()
  page
}
