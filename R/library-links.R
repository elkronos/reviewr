# Locations use the Gather text, one-based page numbers and zero-based
# Unicode character ranges with an exclusive end, as in the manuscript.
library_string <- function(x,limit,required=FALSE) {
  value <- trimws(writing_text(x))
  if ((required && !nzchar(value)) || nchar(value)>limit)
    stop("Check the required fields and their lengths.")
  value
}

library_pages <- function(dir,p) {
  if (!original_unchanged(dir,p)) stop("Restore this original before reading its text.")
  checked_output(dir,2L,paste0("pages-",p$index,".json"))
}

library_matches <- function(pages,quote) {
  needle <- trimws(gsub("[[:space:]]+"," ",library_string(quote,4000L,TRUE)))
  sizes <- vapply(pages,nchar,integer(1))
  if (!any(sizes>0)) stop("No readable text. Inspect the original for image-only pages.")
  text <- paste(unlist(pages),collapse=" ")
  ends <- cumsum(sizes+1L)-1L
  starts <- ends-sizes
  # Look ahead so that two overlapping occurrences remain distinct.
  literal <- gsub("\\E","\\E\\\\E\\Q",needle,fixed=TRUE)
  positions <- gregexpr(paste0("(?=\\Q",literal,"\\E)"),text,perl=TRUE)[[1L]]
  if (positions[1L]<0L) stop("No match. Copy the wording from the page text, including page numbers.")
  if (length(positions)>60L) stop("More than 60 matches. Include more of the surrounding wording.")
  lapply(positions-1L,function(first) {
    last <- first+nchar(needle)
    spans <- lapply(which(ends>first & starts<last),function(i) {
      left <- max(0L,first-starts[i])
      right <- min(sizes[i],last-starts[i])
      list(page=i,from=left,to=right,text=substr(pages[[i]],left+1L,right))
    })
    list(quote=needle,spans=spans,context=substr(text,max(1L,first-47L),last+48L))
  })
}

library_match <- function(dir,x) {
  paper <- source_paper(dir,x[["source"]])
  found <- library_matches(library_pages(dir,paper),x[["quote"]])
  i <- writing_int(x[["occurrence"]],length(found))
  if (!i) stop("Choose a matching passage.")
  list(paper=paper,match=found[[i]])
}

library_link <- function(dir,x,id) {
  item <- resolve_claim(dir,x[["target"]])
  if (!original_unchanged(dir,item)) stop("Restore the statement's original source first.")
  checked_pages(dir,item)
  hit <- library_match(dir,x)
  kind <- library_string(x[["kind"]],20L)
  if (!kind %in% c("passage","result")) stop("Choose a passage or result.")
  field <- library_string(x[["field"]],150L,kind=="result")
  value <- library_string(x[["value"]],500L,kind=="result")
  unit <- library_string(x[["unit"]],80L)
  if (nzchar(field)!=nzchar(value) || (nzchar(unit) && !nzchar(value)))
    stop("Provide both a field name and a value for an extraction.")
  list(id=id,target=item$id,target_version=item$hash,record=item$record,
       source=hit$paper$index,source_version=hit$paper$hash,kind=kind,
       quote=hit$match$quote,spans=hit$match$spans,field=field,value=value,unit=unit)
}

library_page <- function(dir,x,render_page) {
  p <- source_paper(dir,x[["source"]])
  pages <- library_pages(dir,p)
  page <- writing_int(x[["page"]],length(pages))
  if (!page) stop("Choose a page in the source.")
  text <- pages[[page]]
  s <- NULL
  if (!is.null(x[["spans"]])) {
    chosen <- Filter(function(z) z$page==page,x[["spans"]])
    if (length(chosen)) {
      s <- chosen[[1L]]
      if (!identical(substr(text,s$from+1L,s$to),s$text)) stop("This passage changed. Recheck it.")
    }
  }
  p$id <- paste0("library-",digest::digest(s,algo="sha256"))
  p$page <- page
  p$quote <- s$text
  list(source=p$index,page=page,total=length(pages),span=s,text=text,
       image=if (endsWith(p$file,".pdf")) render_page(dir,p,page))
}

library_ids <- function(links,target) {
  ids <- vapply(Filter(function(l) l$target==target,links),function(l) l$id,"")
  if (length(ids)) as.list(sort(unname(ids),method="radix"))
}

library_checked_links <- function(dir,links,plan=check_plan(dir)) {
  if (!length(links)) return(list())
  pages <- new.env(parent=emptyenv())
  lapply(links,function(link) {
    key <- as.character(link$source)
    if (is.null(pages[[key]]))
      pages[[key]] <- tryCatch(library_pages(dir,plan$papers[[link$source]]),
                               error=function(e) list())
    text <- pages[[key]]
    link$current <- length(text)>0L && all(vapply(link$spans,function(s) {
      s$page %in% seq_along(text) &&
        identical(s$text,substr(text[[s$page]],s$from+1L,s$to))
    },logical(1)))
    link
  })
}

library_recheck <- function(links,id,row) {
  any(vapply(links,function(l) l$target==id && !isTRUE(l$current),logical(1))) ||
    (!is.null(row$revision) && row$revision>0L &&
       !identical(row$context$links,library_ids(links,id)))
}

# A different document can never take over another edition's citations.
# Preserve displaced bytes outside the numbered, immutable project inputs.
library_relink <- function(dir,index,path) project_lock(dir,{
  p <- source_paper(dir,index)
  dest <- file.path(dir,p$file)
  if (!identical(job_status(dir)$state,"complete") || original_unchanged(dir,p))
    stop("Choose a missing or changed source.")
  if (dir.exists(dest) || isTRUE(nzchar(Sys.readlink(dest),keepNA=TRUE)))
    stop("Restore into a regular project file.")
  tmp <- tempfile(".restore-",dir)
  on.exit(unlink(tmp),add=TRUE)
  if (!file.copy(path,tmp) || !identical(file_hash(tmp),p$hash))
    stop("This file differs from the original. Use the original bytes or start another review.")
  if (file.exists(dest)) {
    folder <- private_dir(file.path(dir,"Displaced"))
    displaced <- file.path(folder,paste0(short_id(),"-",p$file))
    if (!file.copy(dest,displaced) || !identical(file_hash(displaced),file_hash(dest)))
      stop("Could not preserve the changed file.")
  }
  if (!file.rename(tmp,dest)) stop("Could not restore the original.")
  publish_reviews(dir)
})
