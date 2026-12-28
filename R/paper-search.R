# Search one checked paper at a time. Only the current page of results and
# restart positions survive a request. A hit belongs to a specific occurrence.
paper_search_start <- function(dir,query,source=0L) {
  plan <- check_plan(dir)
  source <- writing_int(source,length(plan$papers))
  text <- trimws(gsub("(*UCP)\\s+"," ",writing_text(query),perl=TRUE))
  if (!nzchar(text) || nchar(text)>4000L) stop("Enter a word or phrase up to 4,000 characters.")
  list(project=plan$id,plan=file_hash(file.path(dir,"plan.json")),
       receipt=file_hash(file.path(dir,"receipt-2.json")),token=short_id(),
       query=text,indices=if (source) source else seq_along(plan$papers),
       start=list(i=1L,page=1L,offset=0L),previous=list(),hits=list(),warnings=list(),
       finished=FALSE)
}

paper_search_check <- function(dir,state,token) {
  if (is.null(state) || !identical(token,state$token) || !identical(basename(dir),state$project) ||
      !identical(state$plan,file_hash(file.path(dir,"plan.json"))) ||
      !identical(state$receipt,file_hash(file.path(dir,"receipt-2.json"))))
    stop("These results have changed. Search again.")
}

# PCRE literal matching keeps the original character offsets when letter
# case differs. Look ahead for overlapping matches, including at chunk edges.
paper_search_hits <- function(pages,query,page,offset,limit) {
  words <- spaced_words(query)
  width <- nchar(query)
  longest <- sum(nchar(words))+15L*(length(words)-1L)
  pattern <- paste0("(*UCP)(?i)",spaced_pattern(words))
  hits <- list()
  for (p in seq.int(page,length(pages))) {
    text <- pages[[p]]
    size <- nchar(text)
    if (p!=page) offset <- 0L
    while (offset+width<=size) {
      end <- min(offset+65536L,size)
      chunk <- substr(text,offset+1L,min(end+longest-1L,size))
      positions <- gregexpr(pattern,chunk,perl=TRUE)[[1L]]
      for (k in which(positions>0L & positions<=end-offset)) {
        first <- offset+positions[k]-1L
        last <- first+attr(positions,"capture.length")[[k,1L]]
        before <- substr(text,max(1L,first-55L),first)
        after <- substr(text,last+1L,last+76L)
        if (first>56L) before <- paste0("\u2026",sub("^[^ ]* ","",before))
        if (last+76L<size) after <- paste0(sub(" [^ ]*$","",after),"\u2026")
        hits[[length(hits)+1L]] <- list(
          span=list(page=p,from=first,to=last,text=substr(text,first+1L,last)),
          before=before,after=after)
        if (length(hits)==limit) return(hits)
      }
      offset <- end
    }
  }
  hits
}

paper_search_step <- function(dir,state,token,move="scan") {
  paper_search_check(dir,state,token)
  plan <- check_plan(dir)
  count <- length(state$indices)
  if (identical(move,"next") && isTRUE(state$more)) {
    state$previous <- c(state$previous,list(state$start))
    state$start <- state$cursor
  } else if (identical(move,"previous") && length(state$previous) && state$finished) {
    n <- length(state$previous)
    state$start <- state$previous[[n]]
    state$previous[[n]] <- NULL
  } else if (!identical(move,"scan") || state$finished) stop("Search again for more results.")
  if (!identical(move,"scan") || is.null(state$cursor)) {
    state$cursor <- state$start
    state$hits <- list()
    state$finished <- state$more <- FALSE
    state$warnings <- Filter(function(w) w$i<state$start$i,state$warnings)
  }
  began <- proc.time()[["elapsed"]]
  # Yield to the browser between groups of documents. One further match
  # proves that Next really has a destination. Resume at that exact offset.
  for (i in seq.int(state$cursor$i,min(count,state$cursor$i+7L))) {
    paper <- plan$papers[[state$indices[i]]]
    pages <- tryCatch(library_pages(dir,paper),error=function(e) NULL)
    empty <- if (length(pages)) sum(!nzchar(unlist(pages,use.names=FALSE))) else 0L
    if (!length(pages) || empty>0L) {
      problem <- if (!length(pages)) "Source or extracted text unavailable" else
        paste(empty,if (empty==1L) "page without text" else "pages without text")
      state$warnings[[length(state$warnings)+1L]] <- list(i=i,file=paper$name,problem=problem)
    }
    if (length(pages)) {
      hits <- paper_search_hits(pages,state$query,state$cursor$page,state$cursor$offset,
                                21L-length(state$hits))
      for (hit in hits) {
        if (length(state$hits)==20L) {
          state$cursor <- list(i=i,page=hit$span$page,offset=hit$span$from)
          state$more <- state$finished <- TRUE
          break
        }
        hit$file <- paper$name
        hit$source <- paper$index
        state$hits[[length(state$hits)+1L]] <- hit
      }
    }
    if (state$more) break
    state$cursor <- list(i=i+1L,page=1L,offset=0L)
    state$finished <- i==count
    if (proc.time()[["elapsed"]]-began>=0.1) break
  }
  paper_search_check(dir,state,token)
  state$token <- short_id()
  state
}

paper_search_results <- function(state) {
  list(project=state$project,token=state$token,finished=state$finished,
       scanned=state$cursor$i-1L,total=length(state$indices),more=state$more,
       first=20L*length(state$previous)+1L,
       hits=if (state$finished) lapply(state$hits,function(h)
         list(file=h$file,page=h$span$page,before=h$before,match=h$span$text,after=h$after)),
       warnings=if (state$finished) state$warnings)
}

paper_search_page <- function(dir,state,x,render_page) {
  paper_search_check(dir,state,x$token)
  i <- writing_int(x$index,length(state$hits))
  if (!state$finished || !i) stop("Choose a current match.")
  hit <- state$hits[[i]]
  page <- library_page(dir,list(source=hit$source,page=x$page,spans=list(hit$span)),render_page)
  paper_search_check(dir,state,x$token)
  # Plain-text reports sometimes contain millions of characters on one page.
  # Keep the first view small and offer the complete page on request.
  if (nchar(page$text)>32000L && !isTRUE(x$full)) {
    a <- if (is.null(page$span)) 0L else max(0L,page$span$from-5000L)
    page$text <- substr(page$text,a+1L,a+16000L)
    if (!is.null(page$span)) {
      page$span$from <- page$span$from-a
      page$span$to <- page$span$to-a
    }
    page$excerpt <- TRUE
  }
  page
}
