# The database owns accepted text and pending suggestions. Every transaction
# appends one immutable version. Offsets count Unicode code points from zero.
writing_block <- function(id=short_id(), text="") {
  list(id=id,style="paragraph",text=text,links=list())
}

writing_origin <- function(dir) {
  list(project=basename(dir),revision=0L,action="start",actor="human",
       doc=list(blocks=list(writing_block("opening")),pending=list()))
}

# Check every exported revision, including intermediate drafts that are
# invisible when reading the latest manuscript.
writing_record_sql <- function(dir) {
  paste0("CASE WHEN json_extract(body,'$.revision') IS revision",
    " AND json_extract(body,'$.project') IS ",sql_text(basename(dir)),
    " AND json_array_length(body,'$.doc.blocks')>0 THEN body ELSE 'incomplete' END")
}

writing_read <- function(dir,revision=NULL) {
  if (identical(revision,0L)) return(writing_origin(dir))
  where <- if (is.null(revision)) "" else paste0(" WHERE revision=",writing_int(revision))
  row <- sqlite(dir,paste0("SELECT CASE WHEN (SELECT revision FROM writing_head WHERE id=1)
    IS (SELECT COALESCE(MAX(revision),0) FROM writing)
    AND (SELECT count(*) FROM writing)=(SELECT COALESCE(MAX(revision),0) FROM writing)
    THEN COALESCE((SELECT ",writing_record_sql(dir)," FROM writing",where,
      " ORDER BY revision DESC LIMIT 1),'')
    ELSE 'incomplete' END;"),TRUE)
  if (trimws(row)=="incomplete") stop("Incomplete manuscript history. Restore a verified backup.")
  if (!nzchar(trimws(row))) {
    if (!is.null(revision)) stop("That writing revision is unavailable.")
    return(writing_origin(dir))
  }
  jsonlite::fromJSON(row,simplifyVector=FALSE)
}

writing_int <- function(x,limit=.Machine$integer.max) {
  if (!is.numeric(x) || length(x)!=1L || !is.finite(x) || x<0L ||
      x!=floor(x) || x>limit) stop("Invalid writing revision or position.")
  as.integer(x)
}

writing_text <- function(x) {
  if (!is.character(x) || length(x)!=1L || is.na(x) || !validUTF8(x))
    stop("Use plain UTF-8 text.")
  gsub("\r\n?","\n",x)
}

writing_index <- function(rows,id) {
  i <- which(vapply(rows,function(r) identical(r$id,id),logical(1)))
  if (length(i)!=1L) stop("That item changed. Reopen the manuscript.")
  i
}

writing_span <- function(text,x) {
  a <- writing_int(x[["from"]],nchar(text))
  b <- writing_int(x[["to"]],nchar(text))
  if (b<a) stop("Invalid writing range.")
  list(from=a,to=b,before=substr(text,a+1L,b))
}

# Rebase independent ranges. An edit inside a citation keeps the link but
# requires a fresh check. A conflicting proposal never applies automatically.
writing_shift <- function(r,a,b,size,link=FALSE) {
  delta <- size-(b-a)
  if (r$from>=b && !(r$from==r$to && r$from==a && a==b)) {
    r$from <- r$from+delta
    r$to <- r$to+delta
  } else if (r$to>a || (a==b && r$from==a && r$to==a)) {
    r$from <- min(r$from,a)
    r$to <- max(a+size,r$to+delta)
    if (link) r$recheck <- TRUE else r$conflict <- TRUE
  }
  r
}

# Does this position fall inside one word, number or signed value? Scripts
# written without spaces have no such boundary to read.
writing_joined <- function(text,at) {
  if (at<=0L || at>=nchar(text)) return(FALSE)
  left <- substr(text,max(1L,at-1L),at)
  right <- substr(text,at+1L,at+5L)
  has <- function(x,pattern) grepl(paste0("(*UCP)",pattern),x,perl=TRUE)
  unspaced <- "[\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Thai}\\p{Lao}\\p{Khmer}\\p{Myanmar}]"
  if (has(right,"^\\p{M}")) return(TRUE)
  if (has(left,"[\\p{L}\\p{M}\\p{N}_]$") && has(right,"^[\\p{L}\\p{N}_]"))
    return(!has(left,paste0(unspaced,"\\p{M}*$")) && !has(right,paste0("^",unspaced)))
  mark <- "[.,\u00b7\u22c5]"
  # A fixed space inside a figure separates its thousands.
  gap <- "[\u00a0\u2009\u202f]"
  if ((has(left,"[0-9]$") && has(right,paste0("^",gap,"[0-9]{3}(?![0-9])"))) ||
      (has(left,paste0("[0-9]",gap,"$")) && has(right,"^[0-9]{3}(?![0-9])"))) return(TRUE)
  (has(left,"[0-9]$") && has(right,paste0("^(?:",mark,"[0-9]|%)"))) ||
    (has(left,paste0(mark,"$")) && has(left,paste0("^(?:[0-9]|",mark,"$|\\s)")) && has(right,"^[0-9]")) ||
    (has(left,"^(?:[^\\p{L}\\p{N}%)]?)[-+\u2212\u2010-\u2013\u00ad]$") && has(right,"^[.]?[0-9]"))
}

# A new character against either edge can change the cited word or figure
# without entering its range, so ask for a check. A new word joins the next one
# until its space is typed, and an autosave can fall in between. Remove that
# request once the wording stands alone again and is unchanged.
writing_edges <- function(r,old,before,after,link=FALSE,typed=function(r) TRUE) {
  point <- r$from==r$to
  was <- c(!point && writing_joined(before,old$from),writing_joined(before,old$to))
  now <- c(!point && writing_joined(after,r$from),writing_joined(after,r$to))
  flag <- if (link) "recheck" else "conflict"
  words <- if (link) r$anchor else r$before
  # A range that grew over a joined word can hold the original words again.
  if (link && !point && !is.null(words)) {
    end <- r$from+nchar(words)
    if (end<=r$to && identical(substr(after,r$from+1L,end),words) && !writing_joined(after,end) &&
        writing_joined(before,old$from+nchar(words))) {
      r$to <- end
      was[2L] <- TRUE
      now[2L] <- FALSE
    }
  }
  if (any(now & !was)) r[[flag]] <- TRUE
  else if (!point && any(was) && !any(now) && is.null(r$editorial) &&
           !isTRUE(r$author %in% c("local rules","harnessr")) &&
           identical(writing_span(after,r)$before,words) && typed(r)) r[[flag]] <- FALSE
  # Keep the footnote after the whole word.
  if (link && now[2L] && !was[2L]) {
    while (writing_joined(after,r$to)) r$to <- r$to+1L
    if (point) r$from <- r$to
  }
  r
}

# Did typing alone set this suggestion's conflict? Citing, moving a citation or
# changing the style also sets it, and later typing must not remove that.
writing_typed <- function(dir,revision,id) {
  for (n in seq.int(revision,max(1L,revision-50L))) {
    row <- writing_read(dir,n)
    found <- Filter(function(r) identical(r$id,id),row$doc$pending)
    if (length(found)!=1L) return(FALSE)
    if (!isTRUE(found[[1L]]$conflict)) return(TRUE)
    if (row$action!="edit") return(FALSE)
  }
  FALSE
}

writing_replace <- function(doc,i,a,b,value,typed=function(r) TRUE) {
  block <- doc$blocks[[i]]
  before <- block$text
  block$text <- after <- paste0(substr(before,1L,a),value,substring(before,b+1L))
  size <- nchar(value)
  block$links <- lapply(block$links,function(r) {
    # A citation at the cursor belongs to the words already before it.
    stays <- a==b && r$from==a && r$to==a && nzchar(trimws(substr(before,1L,a)))
    moved <- if (stays) r else writing_shift(r,a,b,size,link=TRUE)
    writing_edges(moved,r,before,after,link=TRUE)
  })
  doc$pending <- lapply(doc$pending,function(r) {
    if (r$block!=block$id) return(r)
    if (!is.null(r$editorial)) r$conflict <- TRUE
    writing_edges(writing_shift(r,a,b,size),r,before,after,typed=typed)
  })
  doc$blocks[[i]] <- block
  doc
}

writing_link <- function(dir,key,span,id=short_id()) {
  item <- resolve_claim(dir,key)
  paper <- checked_source(dir,item$index)
  if (!identical(paper$hash,item$hash) || !identical(paper$file,item$file))
    stop("The cited source changed. Check the original source.")
  checked_pages(dir,item)
  list(id=id,target=key,from=span$from,to=span$to,anchor=span$before,
       source_version=item$hash,record=item$record,page=item$page,quote=item$quote,
       recheck=FALSE)
}

writing_change <- function(dir,old,x) {
  action <- x[["action"]]
  doc <- old$doc
  local <- identical(action,"fromDiscussion")
  actor <- if (local) "local rules" else "human"
  if (local) x <- discussion_proposal(dir,old,x[["turn"]],x[["choice"]])
  focus <- x[["block"]]
  detail <- list()
  if (action=="recover") {
    copies <- x[["copies"]]
    if (!length(copies)) stop("There are no edits to recover.")
    extra <- lapply(copies,function(z) writing_block(text=writing_text(z)))
    doc$blocks <- c(doc$blocks,unname(extra))
    focus <- extra[[1L]]$id
    detail$count <- length(extra)
  } else if (action=="restore") {
    prior <- writing_int(x[["prior"]])
    if (prior>=old$revision) stop("Choose an earlier version.")
    doc <- writing_read(dir,prior)$doc
    detail$prior <- prior
    focus <- doc$blocks[[1L]]$id
  } else if (action %in% c("accept","reject")) {
    j <- writing_index(doc$pending,x[["proposal"]])
    r <- doc$pending[[j]]
    doc$pending <- doc$pending[-j]
    focus <- r$block
    detail$proposal <- r
    if (action=="accept") {
      i <- writing_index(doc$blocks,focus)
      block <- doc$blocks[[i]]
      if (isTRUE(r$conflict) || !identical(writing_span(block$text,r)$before,r$before))
        stop("The text overlaps this suggestion. Rework it against the current text.")
      for (link in r$evidence) writing_source(dir,link)
      if (!is.null(r$editorial) || identical(r$author,"harnessr")) {
        editorial_accept(dir,block,r,old$revision)
      } else if (any(c("choice","attach","turn") %in% names(r))) {
        if (!all(c("choice","attach","turn") %in% names(r)) || !identical(r$author,"local rules"))
          stop("This suggestion changed. Ask again.")
        # Rebuild the stored option on its original version. The live
        # insertion point may have moved along with independent edits.
        turn <- Filter(function(t) identical(t$id,r$turn),read_thread(dir))
        if (length(turn)!=1L || !identical(turn[[1]]$project,basename(dir)))
          stop("The original suggestion is unavailable. Ask again.")
        turn <- turn[[1]]
        expected <- writing_option(turn$context,turn,r$choice)
        if (!identical(r$basis,turn$context$revision) || !identical(expected$block,focus) ||
            !identical(expected$evidence,r$evidence) || !identical(expected$attach,r$attach) ||
            !identical(expected$changes[[1]]$after,r$after) ||
            !identical(expected$changes[[1]]$before,r$before) || identical(block$style,"quotation"))
          stop("This suggestion changed. Ask again.")
      }
      doc <- writing_replace(doc,i,r$from,r$to,r$after,function(r) writing_typed(dir,old$revision,r$id))
      for (attach in r$attach) {
        evidence <- r$evidence[[writing_index(r$evidence,attach$id)]]
        span <- writing_span(doc$blocks[[i]]$text,list(from=r$from+attach$from,to=r$from+attach$to))
        if (!identical(span$before,evidence$quote)) stop("The proposed citation changed. Ask again.")
        # Replacing an entire cited range from its own source renews that
        # link. Preserve distinct citations and any partially covered ranges.
        at <- which(vapply(block$links,function(l) identical(l$id,evidence$id) &&
          identical(l$target,evidence$target) && identical(l$from,r$from) &&
          identical(l$to,r$to) && r$to>r$from,logical(1)))
        if (length(at)==1L) {
          linked <- writing_link(dir,evidence$target,span,evidence$id)
          doc$blocks[[i]]$links[[at]] <- linked
          detail$renewed <- append(detail$renewed,list(linked))
        } else {
          linked <- writing_link(dir,evidence$target,span)
          doc$blocks[[i]]$links <- append(doc$blocks[[i]]$links,list(linked))
          detail$added <- append(detail$added,list(linked))
        }
      }
    }
  } else {
    i <- writing_index(doc$blocks,focus)
    block <- doc$blocks[[i]]
    if (action=="add") {
      new <- writing_block(text=if (is.null(x[["text"]])) "" else writing_text(x[["text"]]))
      doc$blocks <- append(doc$blocks,list(new),after=i)
      focus <- new$id
    } else if (action=="delete") {
      if (length(doc$blocks)==1L) stop("Keep at least one paragraph.")
      if (any(vapply(doc$pending,function(r) r$block==focus,logical(1))))
        stop("Review this paragraph's suggestions before deleting it.")
      doc$blocks <- doc$blocks[-i]
      focus <- doc$blocks[[max(1L,i-1L)]]$id
      detail$removed <- block$id
    } else if (action=="move") {
      j <- writing_int(x[["position"]],length(doc$blocks))
      if (j<1L) stop("Choose a paragraph position.")
      doc$blocks <- append(doc$blocks[-i],list(block),after=j-1L)
      detail$position <- j
    } else if (action=="style") {
      style <- writing_text(x[["style"]])
      if (!style %in% c("paragraph","heading","subheading","quotation")) stop("Unknown style.")
      doc$blocks[[i]]$style <- style
      if (style!=block$style) doc$pending <- lapply(doc$pending,function(r) {
        if (r$block==focus && r$author %in% c("local rules","harnessr")) r$conflict <- TRUE
        r
      })
    } else if (action=="edit") {
      span <- writing_span(block$text,x)
      value <- writing_text(x[["after"]])
      if (!identical(span$before,x[["before"]])) stop("This text has changed.")
      doc <- writing_replace(doc,i,span$from,span$to,value,function(r) writing_typed(dir,old$revision,r$id))
      detail <- c(span,list(after=value))
    } else if (action %in% c("cite","relocate","unlink")) {
      if (action!="cite") {
        src <- writing_index(doc$blocks,x[["source"]])
        links <- doc$blocks[[src]]$links
        at <- writing_index(links,x[["link"]])
        link <- links[[at]]
        doc$blocks[[src]]$links <- links[-at]
      }
      if (action!="unlink") {
        span <- writing_span(block$text,x)
        if (action=="relocate") writing_source(dir,link)
        link <- if (action=="cite") writing_link(dir,x[["target"]],span) else
          writing_link(dir,link$target,span,link$id)
        doc$blocks[[i]]$links <- append(doc$blocks[[i]]$links,list(link))
      }
      affected <- c(focus,x[["source"]])
      doc$pending <- lapply(doc$pending,function(r) {
        if (r$block %in% affected) r$conflict <- TRUE
        r
      })
      detail$link <- link
    } else if (action=="editorial") {
      id <- x[["link"]]
      if (length(editorial_pending(doc,id))) stop("Review the pending quotation first.")
      change <- editorial_change(dir,block,id)
      actor <- change$author
      detail$group <- short_id()
      item <- c(change,list(id=short_id(),group=detail$group,basis=old$revision,conflict=FALSE))
      doc$pending <- append(doc$pending,list(item))
    } else if (action=="propose" || local) {
      if (local) {
        detail$turn <- x$turn
        detail$choice <- x$choice
      }
      changes <- x[["changes"]]
      if (!is.list(changes) || !length(changes)) stop("Make a change to suggest.")
      reason <- writing_text(x[["reason"]])
      if (!is.null(x[["replaces"]])) {
        j <- writing_index(doc$pending,x[["replaces"]])
        detail$replaces <- doc$pending[[j]]
        if (detail$replaces$block!=focus) stop("Rework the original paragraph.")
        doc$pending <- doc$pending[-j]
      }
      group <- short_id()
      last <- -1L
      for (change in changes) {
        span <- writing_span(block$text,change)
        value <- writing_text(change[["after"]])
        if (span$from<=last || !identical(span$before,change[["before"]]) ||
            identical(span$before,value)) stop("Check the proposed text and ranges.")
        last <- span$to
        item <- c(span,list(id=short_id(),group=group,block=focus,after=value,
          reason=reason,basis=old$revision,author=if (local) "local rules" else "human",
          conflict=FALSE,evidence=if (local) x$evidence else block$links))
        if (local && !is.null(x$choice)) {
          item$turn <- x$turn
          item$choice <- x$choice
          item$attach <- x$attach
        }
        doc$pending <- append(doc$pending,list(item))
      }
      detail$group <- group
    } else stop("Unknown manuscript action.")
  }
  if (identical(doc,old$doc)) stop("No change to save.")
  list(project=basename(dir),revision=old$revision+1L,action=action,block=focus,
       actor=actor,created=stamp(),detail=detail,doc=doc)
}

writing_save <- function(dir,x) project_lock(dir,{
  if (!identical(x[["project"]],basename(dir)) || job_status(dir)$state!="complete")
    stop("Open a completed review before writing.")
  old <- writing_read(dir)
  if (writing_int(x[["revision"]])!=old$revision)
    stop("Another window changed this manuscript. Compare the latest version.")
  next_row <- writing_change(dir,old,x)
  inserted <- sqlite(dir,paste0("BEGIN IMMEDIATE; INSERT INTO writing SELECT ",
    next_row$revision,",",sql_text(as_json(next_row)),
    " WHERE (SELECT COALESCE(MAX(revision),0) FROM writing)=",old$revision,
    " AND (SELECT count(*) FROM writing)=",old$revision,
    "; SELECT changes(); UPDATE writing_head SET revision=",next_row$revision,
    " WHERE id=1 AND changes()=1; COMMIT;"))
  if (trimws(inserted)!="1") stop("Another window changed this manuscript.")
  next_row
})
