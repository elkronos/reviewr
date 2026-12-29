# Some PDF fonts store a printed minus or hyphen as a soft hyphen. Beside a
# figure, read it as the page shows it. Keep this rule aligned with
# inst/worker/coding.R, which applies it when a review reads its papers.
soft_signs <- function(x) {
  figure <- "(?:\\p{Sc}\\s?)?[.,]?\\p{Nd}"
  gsub(paste0("\u00ad(?=",figure,")|(?<![\\p{L}\\p{M}])\u00ad(?=\\s*",figure,")|",
              "(?<=\\p{Nd})\u00ad(?=\\p{L})"),"-",enc2utf8(x),perl=TRUE)
}

# The checks run after each save and read the same paragraphs and passages
# again. Reuse a result that depends only on its arguments. A source is still
# verified each time. Start over when full.
text_memory <- new.env(parent=emptyenv())
remember <- function(kind,read,...) {
  key <- paste(kind,digest::digest(list(...),algo="xxhash64"))
  if (is.null(text_memory[[key]])) {
    value <- read(...)
    if (length(text_memory)>=4000L) rm(list=ls(text_memory,all.names=TRUE),envir=text_memory)
    text_memory[[key]] <- list(value)
  }
  text_memory[[key]][[1L]]
}

# Local checks are prompts for inspection, never a support verdict.
writing_numbers <- function(text) remember("numbers",read_numbers,text)

read_numbers <- function(text) {
  value <- number_text(text)
  unique(number_values(regmatches(value,gregexpr(number_pattern(),value,perl=TRUE))[[1L]]))
}

# Keep this unit list aligned with the browser's tracked-change tokenizer.
number_unit <- function() {
  paste0("(?:percentage\\s+points?|percent|hours?|minutes?|seconds?|days?|weeks?|months?|years?|",
    "thousand|million|billion|trillion|\u00b0\\s?[CF]|mm\\s?Hg|mcg|IU|k?U|fold|miles?|acres?|hectares?|degrees\\s(?:C|F|Celsius|Fahrenheit)|",
    "(?:kilo|centi|milli|micro|nano)?(?:grams?|lit(?:re|er)s?|met(?:re|er)s?|moles?)|[kMGT]B|ppm|ppb|",
    "[kmn\u03bcp]?mol|[kmcn\u03bc]?m|[km\u03bcnp]?g|[md\u03bcn]?[Ll]|[m\u03bcnpf]?M|[m\u03bcn]?s|",
    "[kMG]?Hz|[khM]?Pa|[kM]?J|kcal|[kM]?W|[mk]?V|m?Sv|m?Gy|hrs?|min|h|d|wk|yrs?)(?:\u00b2|\u00b3)?\\b")
}

number_pattern <- function() {
  unit <- number_unit()
  number <- "(?:(?:[0-9]{1,3}(?:[\u2009\u202f\u00a0 ][0-9]{3}(?![0-9]))+|[0-9]+)(?:[.,][0-9]+)*|\\.[0-9]+)"
  power <- "(?:\\s*[x\u00d7*]\\s*10\\^[+-]?[0-9]+|\\^[+-]?[0-9]+)"
  paste0("(*UCP)(?:[+-]\\s*)?",number,"(?:[eE][+-]?[0-9]+|",power,")?",
    "(?:\\s*(?:%|",unit,")(?:\\s*(?:/|per\\b)\\s*",unit,")*)?")
}

swap_text <- function(pattern,replace,x) {
  if (!is.function(replace)) return(gsub(pattern,replace,x,perl=TRUE))
  at <- gregexpr(pattern,x,perl=TRUE)
  regmatches(x,at) <- lapply(regmatches(x,at),function(hit) if (length(hit)) replace(hit) else hit)
  x
}

# Every change of length goes through `swap`, so that number_spans() can follow
# each figure back to the characters it came from.
number_text <- function(text,swap=swap_text) {
  text <- soft_signs(text)
  # A middle dot before a power of ten multiplies. Elsewhere it is a point.
  value <- swap("(?<=[0-9])\\s*[\u00b7\u22c5]\\s*(?=10[\\^\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079])",
                "x",text)
  value <- swap("\u00ba(?=\\s?[CF]\\b)","\u00b0",value)
  value <- swap("\u2109","\u00b0F",swap("\u2103","\u00b0C",value))
  value <- chartr("\u2212\u00b7\u22c5\u00b5","-..\u03bc",value)
  value <- swap("\\b[Mm]inus\\s+(?=\\.?[0-9])","-",value)
  # Papers also set a minus as a dash. Directly after a digit, unit or word it
  # is a range, and with a space on each side it separates.
  value <- swap("(?<![\\p{L}\\p{N}%\u00b0)])(?<![0-9%]\\s)[\u2010-\u2013](?=\\.?[0-9])","-",value)
  # Read a superscript as a power only on ten. Elsewhere it can mark a footnote.
  value <- writing_powers(value,swap)
  # Keep a separated sign with its number. Do not turn a range into a minus.
  value <- swap("(?<=[0-9%])-(?=[0-9])"," ",value)
  unit <- number_unit()
  value <- swap(paste0("(*UCP)\\s*\\.?\\s*(",unit,")[\u207b-]\u00b9"),"/\\1",value)
  value <- swap(paste0("(*UCP)\\s*\\.?\\s*(",unit,")[\u207b-]([\u00b2\u00b3])"),"/\\1\\2",value)
  swap(paste0("(*UCP)(?<=[0-9])[-\u2010\u2011](?=",unit,")"),"",value)
}

# One figure has one form, whatever its spacing or the name of its unit.
number_values <- function(hits) {
  hits <- gsub("(*UCP)(?<=[^\\s])\\s*per\\s+","/",hits,perl=TRUE)
  hits <- chartr("*\u00d7","xx",gsub("(*UCP)\\s+","",hits,perl=TRUE))
  # Full and short names are the same unit.
  prefix <- c(kilo="k",centi="c",milli="m",micro="\u03bc",nano="n")
  words <- c("g"="grams?","L"="lit(?:re|er)s?","m"="met(?:re|er)s?","mol"="moles?")
  for (short in names(words)) {
    for (p in names(prefix)) hits <- gsub(paste0("(?<![\\p{L}])",p,words[[short]],"(?![\\p{L}])"),
                                          paste0(prefix[[p]],short),hits,perl=TRUE)
    hits <- gsub(paste0("(?<![\\p{L}])",words[[short]],"(?![\\p{L}])"),short,hits,perl=TRUE)
  }
  hits <- gsub("(?<![\\p{L}])mcg","\u03bcg",hits,perl=TRUE)
  hits <- gsub("degrees(C|F)[a-z]*","\u00b0\\1",hits,perl=TRUE)
  periods <- c("s"="seconds?","min"="minutes?","h"="hours?|hrs?","d"="days?","wk"="weeks?",
               "month"="months","yr"="years?|yrs")
  for (short in names(periods)) hits <- gsub(paste0("(?<=[^\\p{L}])(?:",periods[[short]],")(?![\\p{L}])"),
                                             short,hits,perl=TRUE)
  sub("^[+-]?\\K\\.","0.",hits,perl=TRUE)
}

# Give each figure and its place in the text, counted from zero. Repeat every
# change that number_text() makes and carry the original places along.
number_spans <- function(text) remember("spans",read_spans,text)

read_spans <- function(text) {
  text <- enc2utf8(text)
  from <- seq_len(nchar(text))-1L
  to <- from+1L
  swap <- function(pattern,replace,x) {
    at <- gregexpr(pattern,x,perl=TRUE)[[1L]]
    if (at[1L]<0L) return(x)
    size <- attr(at,"match.length")
    first <- attr(at,"capture.start")
    many <- attr(at,"capture.length")
    pieces <- starts <- ends <- list()
    done <- 0L
    keep <- function(a,b) if (b>=a) {
      pieces[[length(pieces)+1L]] <<- substr(x,a,b)
      starts[[length(starts)+1L]] <<- from[a:b]
      ends[[length(ends)+1L]] <<- to[a:b]
    }
    for (i in seq_along(at)) {
      a <- at[i]
      b <- a+size[i]-1L
      keep(done+1L,a-1L)
      value <- if (is.function(replace)) replace(substr(x,a,b)) else replace
      for (k in seq_len(if (is.null(first)) 0L else ncol(first))) value <- gsub(paste0("\\",k),
        substr(x,first[i,k],first[i,k]+many[i,k]-1L),value,fixed=TRUE)
      if (nzchar(value)) {
        pieces[[length(pieces)+1L]] <- value
        starts[[length(starts)+1L]] <- rep(min(from[a:b]),nchar(value))
        ends[[length(ends)+1L]] <- rep(max(to[a:b]),nchar(value))
      }
      done <- b
    }
    keep(done+1L,nchar(x))
    from <<- unlist(starts)
    to <<- unlist(ends)
    paste(unlist(pieces),collapse="")
  }
  value <- number_text(text,swap)
  at <- gregexpr(number_pattern(),value,perl=TRUE)
  hits <- number_values(regmatches(value,at)[[1L]])
  if (!length(hits)) return(list())
  a <- at[[1L]]
  b <- a+attr(a,"match.length")-1L
  lapply(seq_along(hits),function(i) list(value=hits[[i]],from=min(from[a[i]:b[i]]),to=max(to[a[i]:b[i]])))
}

writing_powers <- function(text,swap=swap_text) {
  raised <- "\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079"
  pattern <- paste0("(?<![0-9.,])10\\K[\u207a\u207b]?[",raised,"]+")
  plain <- function(x) paste0("^",chartr("\u207b\u207a\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079",
                                         "-+0123456789",x))
  swap(pattern,plain,text)
}

# The same amount in another currency is another figure. A source that names
# no currency says nothing about it.
writing_currency <- function(text) {
  text <- gsub("\\bUSD\\b","$",gsub("\\bEUR\\b","\u20ac",gsub("\\bGBP\\b","\u00a3",text)))
  # The comma in "0.05, $20" separates two figures.
  figure <- "[0-9](?:[0-9.,]*[0-9])?"
  hits <- regmatches(text,gregexpr(paste0("[$\u00a3\u20ac\u00a5]\\s*",figure,"|",figure,"\\s*[$\u00a3\u20ac\u00a5]"),text,perl=TRUE))[[1L]]
  value <- gsub("[^0-9.,]","",hits)
  names(value) <- gsub("[0-9.,\\s]","",hits,perl=TRUE)
  value
}

# "p < 0.05" and "p > 0.05" share a figure but say opposite things.
writing_limits <- function(text) remember("limits",read_limits,text)

read_limits <- function(text) {
  text <- chartr("\u2a7d\u2a7e","\u2264\u2265",soft_signs(text))
  at <- gregexpr("[<>\u2264\u2265]=?\\s*(?=[-+\u2212\u2010-\u2013.0-9])",text,perl=TRUE)[[1L]]
  if (at[1L]<0L) return(character())
  first <- at+attr(at,"match.length")
  value <- vapply(substring(text,first,first+60L),function(x) writing_numbers(x)[1L],"",USE.NAMES=FALSE)
  names(value) <- ifelse(substring(text,at,at) %in% c("<","\u2264"),"below","above")
  value[!is.na(value)]
}

# Separate excerpts cannot form one thousands group or supply each other's unit.
excerpt_numbers <- function(quotes) {
  unique(unlist(lapply(quotes,writing_numbers),use.names=FALSE))
}

writing_checks <- function(dir,row,offers=FALSE) {
  job <- catalogue(dir)
  items <- c(job$claims,job$findings)
  support <- library_checked_links(dir,library_state(library_events(dir))$links)
  if (length(support)) labels <- reference_list(dir)
  names(items) <- vapply(items,function(x) x$id,"")
  flags <- list()
  refs <- list()
  figures <- list()
  for (i in seq_along(row$doc$blocks)) {
    b <- row$doc$blocks[[i]]
    marked <- cited <- lost <- list()
    flag <- function(type,message,offer=NULL) {
      f <- list(block=b$id,position=i,type=type,message=message)
      if (!is.null(offer)) f$offer <- offer
      flags[[length(flags)+1L]] <<- f
    }
    if (b$style %in% c("heading","subheading") && !length(b$links)) next
    if (!length(b$links) && nzchar(trimws(b$text))) flag("Citation","No linked evidence.")
    quotes <- passages <- character()
    covered <- character()
    for (link in b$links) {
      item <- items[[link$target]]
      valid <- isTRUE(item$available) && identical(item$version,link$source_version) &&
        identical(item$page,link$page) && identical(item$quote,link$quote) &&
        identical(item$record,link$record)
      extra <- Filter(function(l) identical(l$target,link$target),support)
      if (valid) {
        writing_source(dir,link)
        linked_quotes <- linked_pages <- item$quote
        for (l in extra) {
          if (l$current) {
            linked_quotes <- c(linked_quotes,l$quote)
            linked_pages <- c(linked_pages,vapply(l$spans,function(s) s$text,""))
          } else flag("Source","A linked passage or result has changed. Recheck its source.")
        }
        quotes <- c(quotes,linked_quotes)
        passages <- c(passages,linked_pages)
        if (item$verdict!="verified" || item$pending)
          flag("Review",paste(item$label,gsub("_"," ",item$verdict),if (item$pending) "with draft" else ""))
      } else flag("Source","A cited source or excerpt is unavailable or changed.")
      span <- writing_span(b$text,link)
      comparison <- passage_comparison(span$before,link,valid,extra)
      if (comparison$split)
        flag("Split figures",paste0(item$label,". The numbers appear in separate passages. Compare their context."))
      if (valid) cited[[length(cited)+1L]] <- list(link=link$id,from=span$from,to=span$to,
        text=span$before,split=comparison$split,pages=linked_pages,quotes=linked_quotes)
      if (valid && link$to>link$from) {
        available <- offers
        first <- length(flags)
        for (issue in passage_checks(span$before,linked_quotes,linked_pages)) {
          offer <- NULL
          if (offers && identical(span$before,b$text)) covered <- c(covered,issue$message)
          if (available && issue$type=="Number" && editorial_possible(b,link,extra)) {
            offer <- list(link=link$id)
            queued <- editorial_pending(row$doc,link$id)
            if (length(queued)) offer$pending <- queued[[1L]]$id
            available <- FALSE
          }
          flag(paste("Citation",issue$type),paste0(item$label,", p. ",link$page,". ",issue$message),offer)
        }
        cited[[length(cited)]]$flags <- first+seq_len(length(flags)-first)
      }
      if (!valid || !all(vapply(extra,function(l) isTRUE(l$current),logical(1))))
        lost[[length(lost)+1L]] <- list(link=link$id,from=span$from,to=span$to)
      if (isTRUE(link$recheck)) flag("Anchor","The cited wording changed. Check its location.")
      refs[[link$id]] <- list(id=link$id,target=link$target,block=b$id,
        label=if (is.null(item)) link$target else item$label,page=link$page,
        source_version=link$source_version,current=valid,verdict=item$verdict,pending=isTRUE(item$pending),comparison=comparison)
      if (length(extra)) refs[[link$id]]$support <- lapply(extra,function(l)
        list(id=l$id,label=labels[[l$source]]$label,source_version=l$source_version,
             current=l$current,pages=lapply(l$spans,function(s) s$page)))
    }
    for (l in cited) {
      note <- if (length(l$flags)) quotation_note(l,cited,lost,nchar(b$text))
      for (k in l$flags) if (flags[[k]]$type=="Citation Quote") flags[[k]]$note <- note
    }
    if (length(quotes)) {
      marked <- paragraph_figures(b$text,passages,cited,lost)
    } else {
      state <- if (length(b$links)) "unavailable" else "unlinked"
      marked <- lapply(number_spans(b$text),function(x) c(x,list(state=state)))
    }
    for (x in marked[order(vapply(marked,function(x) x$from,0L))]) {
      x <- c(list(block=b$id,text=substr(b$text,x$from+1L,x$to)),x)
      # Leave the field out when there is no citation to open.
      if (is.null(x$link)) x$link <- figure_link(x,b$links)
      figures[[length(figures)+1L]] <- x
    }
    if (!length(quotes)) next
    # A quotation block often has no marks of its own.
    if (b$style=="quotation" && !quotation_found(b$text,quotes)) {
      flag("Quote","This quotation differs from the linked excerpts.")
      if (length(lost)) flags[[length(flags)]]$note <- "unread"
    }
    # A citation covering the whole paragraph already showed this warning.
    # Keep the complete set of checks for the machine-readable export.
    for (issue in passage_checks(b$text,quotes,passages)) {
      if (issue$message %in% covered) next
      flag(issue$type,issue$message)
      if (issue$type=="Quote" && length(lost)) flags[[length(flags)]]$note <- "unread"
    }
  }
  list(flags=flags,links=unname(refs),figures=figures,unchecked="Possible contradictions use direction words. Check meaning, causality and scientific validity yourself.")
}

# A warning names a value. Find each place where the text gives it.
figure_marks <- function(text,issues) remember("marks",place_figures,text,issues)

place_figures <- function(text,issues) {
  if (!length(issues)) return(list())
  states <- c(Number="absent",Sign="sign","Unit or sign"="unit")
  found <- list()
  for (x in number_spans(text)) {
    before <- substr(text,1L,x$from)
    after <- substr(text,x$to+1L,nchar(text))
    mark <- "(?:USD|EUR|GBP|[$\u00a3\u20ac\u00a5])?"
    near <- paste0(regmatches(before,regexpr(paste0(mark,"\\s*$"),before,perl=TRUE)),
                   substr(text,x$from+1L,x$to),
                   regmatches(after,regexpr(paste0("^\\s*",mark),after,perl=TRUE)))
    money <- writing_currency(near)
    sign <- regmatches(before,regexpr("[<>\u2264\u2265\u2a7d\u2a7e](?==?\\s*$)",before,perl=TRUE))
    limit <- if (!length(sign)) "" else if (sign %in% c("<","\u2264","\u2a7d")) "below" else "above"
    for (issue in issues) {
      same <- switch(issue$by,
        number=identical(x$value,issue$value),
        limit=identical(limit,issue$sign) && identical(x$value,issue$value),
        currency=any(money==issue$value & names(money)==issue$sign))
      if (!same) next
      found[[length(found)+1L]] <- c(x,list(state=states[[issue$type]]))
      break
    }
  }
  found
}

covering <- function(x,rows) Filter(function(r) r$from<=x$from && r$to>=x$to,rows)

# Give each figure one state. Read the whole paragraph against the citations
# around the figure, so a range that ends before a unit cannot change its value.
paragraph_figures <- function(text,passages,cited,lost) {
  issues <- function(pages) figure_marks(text,figure_issues(text,pages))
  every <- issues(passages)
  # Figures in one sentence have the same citations. Read those once.
  read <- list()
  # A citation at the cursor belongs to the whole paragraph.
  whole <- Filter(function(l) l$from==l$to,lost)
  out <- list()
  for (x in number_spans(text)) {
    # A range that holds the digits holds the figure, with or without its unit.
    figure <- substr(text,x$from+1L,x$to)
    digits <- c(x["from"],to=x$from+attr(regexpr("^.*[0-9]",figure),"match.length"))
    near <- covering(digits,cited)
    divided <- vapply(near,function(l) l$split,logical(1))
    # One of these citations is enough. Read them together, because one can give
    # the number alone while another contradicts its direction or currency.
    if (any(!divided)) {
      key <- paste(vapply(near[!divided],function(l) l$link,""),collapse=" ")
      if (is.null(read[[key]]))
        read[[key]] <- list(issues(unlist(lapply(near[!divided],function(l) l$pages),use.names=FALSE)))
      if (!figure_overlap(x,read[[key]][[1L]])) next
    }
    mark <- Filter(function(m) figure_overlap(x,list(m)),every)
    if (length(mark) && length(near)>1L) {
      # Open the passage that raised this reason, not one that says nothing.
      raised <- Filter(function(l) any(vapply(issues(l$pages),function(m)
        m$from==x$from && m$state==mark[[1L]]$state,logical(1))),near)
      if (length(raised)) mark[[1L]]$link <- raised[[1L]]$link
    }
    # A source that changed may still hold the figure, so nothing can be said.
    gone <- covering(digits,lost)
    if (!length(gone) && (length(mark) || length(near))) gone <- c(whole,if (!length(near)) lost)
    x <- if (length(gone)) c(x,list(state="unavailable",link=gone[[1L]]$link)) else
      if (length(mark)) mark[[1L]] else
      if (any(divided)) c(x,list(state="split",link=near[[which(divided)[1L]]]$link)) else
      if (length(near)) c(x,list(state="elsewhere",link=near[[1L]]$link))
    if (!is.null(x$state)) out[[length(out)+1L]] <- x
  }
  out
}

# A sentence can quote two sources. Each quotation needs only one of the
# citations around it, not a citation around other words. Return "shared" if
# each has one and "unread" if a changed source may hold the rest.
quotation_note <- function(cited,all,lost,end) {
  has <- function(q,quotes) any(grepl(quote_fold(q),quote_fold(quotes),fixed=TRUE))
  reach <- function(rows) lapply(rows,function(l) {
    if (l$from==l$to) {l$from <- 0L; l$to <- end}
    l
  })
  others <- reach(Filter(function(o) o$link!=cited$link,all))
  lost <- reach(lost)
  note <- "shared"
  for (q in unique(quoted_text(cited$text))) {
    if (has(q,cited$quotes)) next
    for (at in gregexpr(q,cited$text,fixed=TRUE)[[1L]]) {
      x <- list(from=cited$from+at-1L,to=cited$from+at-1L+nchar(q))
      if (any(vapply(covering(x,others),function(o) has(q,o$quotes),logical(1)))) next
      if (!length(covering(x,lost))) return(NULL)
      note <- "unread"
    }
  }
  note
}

figure_overlap <- function(x,rows) any(vapply(rows,function(r) x$from<r$to && r$from<x$to,logical(1)))

# Prefer the citation around the figure, then the first in the paragraph.
figure_link <- function(x,links) {
  around <- Filter(function(l) l$from<=x$from && l$to>=x$to,links)
  if (length(around)) around[[1L]]$id else if (length(links)) links[[1L]]$id
}

review_label <- function(x) {
  verdict <- if (!isTRUE(x$current) || is.null(x$verdict)) "needs_investigation" else x$verdict
  text <- switch(verdict,verified="verified by a person",incorrect="marked incorrect by a person",
                 needs_investigation="needs investigation","not reviewed")
  notes <- c(if (isTRUE(x$pending)) "unsaved change",
             if (isTRUE(x$comparison$recheck)) "cited wording changed after citing")
  if (length(notes)) paste0(text," (",paste(notes,collapse=", "),")") else text
}

# Say what a clean copy would leave out. The key ties an approval to this list.
# Figures without evidence and causal words are common, so count them.
review_open <- function(doc,checks) {
  at <- vapply(doc$blocks,function(b) b$id,"")
  links <- Filter(function(x) review_label(x)!="verified by a person",checks$links)
  linked <- vapply(checks$figures,function(x) x$state!="unlinked",logical(1))
  kind <- vapply(checks$flags,function(f) sub("^Citation ","",f$type),"")
  where <- vapply(checks$flags,function(f) f$position,0L)
  out <- list(
    cited=length(checks$links),
    citations=lapply(links,function(x) list(position=match(x$block,at),label=x$label,page=x$page,
                                            status=review_label(x))),
    figures=lapply(checks$figures[linked],function(x) list(position=match(x$block,at),text=x$text,state=x$state)),
    warnings=open_warnings(checks$flags,kind),
    uncited=list(paragraphs=sum(kind=="Citation"),figures=sum(!linked)),
    causal=length(unique(where[kind=="Causality"])))
  c(out,list(key=digest::digest(enc2utf8(as_json(out)),algo="sha256",serialize=FALSE)))
}

# The list already names unavailable citations, changed wording and figures.
# A paragraph repeats a warning that one of its citations gave.
open_warnings <- function(flags,kind) {
  out <- list()
  given <- list()
  for (i in order(!startsWith(vapply(flags,function(f) f$type,""),"Citation "))) {
    f <- flags[[i]]
    listed <- kind[i] %in% c("Quote","Possible contradiction") ||
      (kind[i]=="Source" && startsWith(f$message,"A linked passage"))
    again <- any(vapply(given,function(o) o$position==f$position && endsWith(o$message,f$message),logical(1)))
    if (!listed || again || identical(f$note,"shared")) next
    message <- if (!identical(f$note,"unread")) f$message else
      sub("(A|This) quotation differs from the linked excerpts\\.$",
          "\\1 quotation cannot be compared because a cited source changed.",f$message)
    given[[length(given)+1L]] <- f
    out[[length(out)+1L]] <- list(position=f$position,type=kind[i],message=message)
  }
  out[order(vapply(out,function(o) o$position,0L))]
}

review_line <- function(checks) {
  labels <- vapply(checks$links,review_label,"")
  if (!length(labels)) return(NULL)
  kinds <- unique(labels)
  counts <- vapply(kinds,function(k) sum(labels==k),0L)
  paste0("*Review status: ",length(labels)," citation",if (length(labels)!=1L) "s",". ",
    paste(counts,kinds,collapse=", "),
    ". A status covers the cited claim or finding, not the sentence around it.*")
}

# Return one element per character so that a mark can be added or a character
# replaced without moving the citation offsets. Escape only what a Markdown
# reader would act on, so ordinary text stays readable in the file.
markdown_characters <- function(text,heading=FALSE,numbered=FALSE) {
  chars <- strsplit(text,"")[[1L]]
  if (!length(chars)) return(character())
  n <- nchar(text)
  # A block mark also acts after a list marker, as in "- > 65 years".
  start <- "^\\s*(?:(?:[-+]|[0-9]{1,9}[.)])[ \\t]+)*\\K"
  mark <- function(pattern) {
    at <- gregexpr(paste0("(*UCP)(?m)",pattern),text,perl=TRUE)[[1L]]
    at[at>0L & at<=n]
  }
  punctuation <- c("[\\\\`*]","(?<![\\p{L}\\p{N}])_|_(?![\\p{L}\\p{N}])","(?<=\\S)~|^ {0,3}\\K~",
    "<(?=[A-Za-z/!?])","&(?=(?:#[0-9]+|#[xX][0-9A-Fa-f]+|[A-Za-z][A-Za-z0-9]*);)",
    "\\[(?=\\^)","\\](?=[(\\[])",paste0(start,"\\[(?=[^\\]]{0,999}\\]:)"),
    paste0(start,"#(?=#{0,5}(?:\\s|$))"),paste0(start,">"),"^\\s*\\K[-+](?=\\s+[0-9.])",
    if (!numbered) "^\\s*[0-9]{1,9}\\K[.)](?=\\s|$)",paste0(start,"[-=|:](?=[-=|: ]*$)"))
  if (heading) punctuation <- c(punctuation,"#(?=#*\\s*$)")
  at <- unique(unlist(lapply(punctuation,mark)))
  # Readers link a plain web address as it stands. A backslash would join it,
  # and a mark inside or at its end cannot open emphasis.
  address <- gregexpr(paste0("(*UCP)(?i)(?<![\\p{L}\\p{N}_])(?:(?:https?|ftp)://|www\\.[a-z0-9-]+(?=\\.))",
    "[a-z0-9.-]*[a-z0-9](?:[:/?#][^\\s<]*)?[*_~]*"),text,perl=TRUE)[[1L]]
  if (address[1L]>0L)
    at <- setdiff(at,unlist(Map(seq.int,address,length.out=attr(address,"match.length"))))
  # Four leading spaces or a tab would start a code block.
  indent <- gregexpr("(?m)^(?: {0,3}\\t| {4})[ \\t]*",text,perl=TRUE)[[1L]]
  drop <- if (indent[1L]>0L) unlist(Map(seq.int,indent,length.out=attr(indent,"match.length")))
  chars[at] <- paste0("\\",chars[at])
  chars[drop] <- ""
  if (heading) chars[chars=="\n"] <- " "
  chars
}

markdown_label <- function(x) {
  paste(markdown_characters(gsub("[\r\n]+"," ",x)),collapse="")
}

# Readers renumber a list from its first item. Return the last number of a run
# that keeps its own numbers, NA for a run that would change, or NULL.
markdown_numbers <- function(text,last=NULL) {
  at <- regmatches(text,gregexpr("(?m)^\\s*\\K[0-9]{1,9}(?=[.)](?:\\s|$))",text,perl=TRUE))[[1L]]
  if (!length(at)) return(NULL)
  n <- as.numeric(at)
  if (nchar(at[1L])>2L || any(diff(n)!=1) || (!is.null(last) && n[1L]!=last+1)) return(NA_real_)
  n[length(n)]
}

writing_markdown <- function(doc,checks,status=FALSE) {
  labels <- checks$links
  ids <- vapply(labels,function(x) x$id,"")
  last <- NULL
  lines <- vapply(doc$blocks,function(b) {
    text <- b$text
    plain <- b$style=="paragraph"
    number <- markdown_numbers(text,if (plain) last)
    numbered <- !is.null(number) && !is.na(number)
    last <<- if (plain && numbered) number
    # A range excludes the quotation marks. Keep the footnote outside
    # the closing mark without changing the stored Unicode offsets.
    positions <- vapply(b$links,function(x) {
      if (x$from==0L || x$to<=x$from) return(x$to)
      marks <- paste0(substr(text,x$from,x$from),substr(text,x$to+1L,x$to+1L))
      x$to+as.integer(marks %in% c("\u201c\u201d","\"\"","\u00ab\u00bb","\u2018\u2019",
        "\u00bb\u00ab","\u2039\u203a","\u203a\u2039","\u201e\u201c","\u201a\u2018","\u300c\u300d"))
    },numeric(1))
    chars <- c(markdown_characters(text,b$style %in% c("heading","subheading"),numbered),"")
    for (at in unique(positions)) {
      notes <- match(vapply(b$links[positions==at],function(x) x$id,""),ids)
      # A bracket or colon here would turn the footnote into a link or a definition.
      if (chars[at+1L] %in% c("(","[",":")) chars[at+1L] <- paste0("\\",chars[at+1L])
      chars[at+1L] <- paste0(paste0("[^",notes,"]",collapse=""),chars[at+1L])
    }
    text <- paste(chars,collapse="")
    switch(b$style,heading=paste("#",text),subheading=paste("##",text),
           quotation=paste0("> ",gsub("\n","\n> ",text,fixed=TRUE)),text)
  },"")
  notes <- vapply(seq_along(labels),function(i) {
    x <- labels[[i]]
    extra <- vapply(x$support,function(l) paste0(markdown_label(l$label),", p. ",
      paste(unlist(l$pages),collapse=", "),if (!l$current) " (source changed)" else ""),"")
    paste0("[^",i,"]: ",markdown_label(x$label),", p. ",x$page,
           if (!x$current) " (source changed)" else "",
           if (length(extra)) paste0(". Additional evidence \u00b7 ",paste(extra,collapse=". ")) else "",
           if (status) paste0(". Status: ",review_label(x)))
  },"")
  paste(c(if (status) review_line(checks),lines,notes),collapse="\n\n")
}

# Status labels are part of the export unless a person has seen the list of
# what a clean copy leaves out.
writing_export <- function(dir,revision,status=TRUE,seen=NULL) project_lock(dir,{
  row <- writing_read(dir)
  if (row$revision!=writing_int(revision)) stop("Another window changed this manuscript.")
  verify_steps(dir,check_plan(dir))
  checks <- writing_checks(dir,row)
  left <- review_open(row$doc,checks)
  if (!isTRUE(status) && !identical(left$key,seen))
    stop("The review status changed. Read the list again before making a clean copy.")
  home <- private_dir(file.path(dirname(dir),"Manuscripts"))
  tmp <- private_dir(tempfile(".pending-",home))
  on.exit(unlink(tmp,recursive=TRUE,expand=FALSE))
  files <- c("manuscript.md","manuscript.json","changes.jsonl","checks.json")
  replace_text(file.path(tmp,files[1]),writing_markdown(row$doc,checks,isTRUE(status)))
  write_json(file.path(tmp,files[2]),row)
  history <- sqlite(dir,paste0("SELECT ",writing_record_sql(dir)," FROM writing ORDER BY revision;"),TRUE)
  lines <- strsplit(history,"\n",fixed=TRUE)[[1L]]
  if (length(lines)!=row$revision || any(lines=="incomplete"))
    stop("The manuscript history is incomplete. Restore a verified backup.")
  replace_text(file.path(tmp,files[3]),lines)
  write_json(file.path(tmp,files[4]),checks)
  meta <- list(schema_version=1L,id=short_id(),project=basename(dir),created=stamp(),
               revision=row$revision,pending=length(row$doc$pending),status_labels=isTRUE(status),
               not_verified=length(left$citations),hashes=part_hashes(tmp,files))
  write_json(file.path(tmp,"manifest.json"),meta)
  dest <- job_path(home,meta$id)
  if (!file.rename(tmp,dest)) stop("Could not publish the manuscript.")
  list(folder=dest,manifest=meta)
})

# A failed check must not look like a draft with nothing to mark.
figures_reply <- function(root,project,revision) tryCatch({
  dir <- job_path(root,project)
  row <- writing_read(dir)
  if (row$revision==writing_int(revision)) list(figures=writing_checks(dir,row)$figures)
},error=function(e) list(failed=TRUE))

writing_server <- function(input,output,session,root,current) {
  bundle <- NULL
  output$writingDownload <- shiny::downloadHandler(
    filename=function() "reviewr-manuscript.zip",
    content=function(file) {
      if (is.null(bundle) || !identical(bundle$manifest$project,shiny::isolate(current())))
        stop("Export the current manuscript first.")
      zip::zipr(file,verify_bundle(bundle),root=bundle$folder,include_directories=FALSE)
    })
  shiny::outputOptions(output,"writingDownload",suspendWhenHidden=FALSE)
  shiny::observeEvent(input$writing,{
    x <- input$writing
    reply <- function(data) session$sendCustomMessage("writing",list(project=x$project,
      token=x$token,action=x$action,data=data))
    tryCatch({
      if (!identical(x$project,current())) stop("Reopen the selected project.")
      dir <- job_path(root,current())
      if (job_status(dir)$state!="complete") stop("Finish the review first.")
      if (x$action=="version") {
        reply(list(row=writing_read(dir,writing_int(x$prior))))
      } else if (x$action=="latest") {
        reply(list(row=writing_read(dir)))
      } else if (x$action=="check") {
        row <- writing_read(dir)
        if (row$revision!=x$revision) stop("Another window changed this manuscript.")
        reply(writing_checks(dir,row,offers=TRUE))
      } else if (x$action=="clean") {
        row <- writing_read(dir)
        if (row$revision!=x$revision) stop("Another window changed this manuscript.")
        reply(review_open(row$doc,writing_checks(dir,row)))
      } else if (x$action=="export") {
        bundle <<- writing_export(dir,x$revision,!identical(x$status,FALSE),x$seen)
        reply(bundle$manifest)
      } else {
        reply(list(row=writing_save(dir,x)))
      }
    },error=function(e) {
      problem <- conditionMessage(e)
      newer <- if (identical(current(),x$project) && startsWith(problem,"Another window"))
        writing_read(job_path(root,current()))
      reply(list(error=problem,latest=newer))
    })
  })
  # Marks follow the saved text. Typing continues in the browser. A save waits
  # for this check, so the browser asks less often when a check is slow.
  shiny::observeEvent(input$figures,{
    x <- input$figures
    if (!identical(x$project,current())) return()
    found <- figures_reply(root,current(),x$revision)
    session$sendCustomMessage("figures",c(list(project=x$project,token=x$token,revision=x$revision),found))
  })
}
