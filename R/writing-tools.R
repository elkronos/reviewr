# Some PDF fonts store a printed minus or hyphen as a soft hyphen. Beside a
# figure, read it as the page shows it. Keep this rule aligned with
# inst/worker/coding.R, which applies it when a review reads its papers.
soft_signs <- function(x) {
  figure <- "(?:\\p{Sc}\\s?)?[.,]?\\p{Nd}"
  gsub(paste0("\u00ad(?=",figure,")|(?<![\\p{L}\\p{M}])\u00ad(?=\\s*",figure,")|",
              "(?<=\\p{Nd})\u00ad(?=\\p{L})"),"-",enc2utf8(x),perl=TRUE)
}

# Local checks are prompts for inspection, never a support verdict.
writing_numbers <- function(text) {
  text <- soft_signs(text)
  # A middle dot before a power of ten multiplies. Elsewhere it is a point.
  value <- gsub("(?<=[0-9])\\s*[\u00b7\u22c5]\\s*(?=10[\\^\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079])",
                "x",text,perl=TRUE)
  value <- gsub("\u00ba(?=\\s?[CF]\\b)","\u00b0",value,perl=TRUE)
  value <- gsub("\u2109","\u00b0F",gsub("\u2103","\u00b0C",value,fixed=TRUE),fixed=TRUE)
  value <- chartr("\u2212\u00b7\u22c5\u00b5","-..\u03bc",value)
  value <- gsub("\\b[Mm]inus\\s+(?=\\.?[0-9])","-",value,perl=TRUE)
  # Papers also set a minus as a dash. Directly after a digit, unit or word it
  # is a range, and with a space on each side it separates.
  value <- gsub("(?<![\\p{L}\\p{N}%\u00b0)])(?<![0-9%]\\s)[\u2010-\u2013](?=\\.?[0-9])",
                "-",value,perl=TRUE)
  # Read a superscript as a power only on ten. Elsewhere it can mark a footnote.
  value <- writing_powers(value)
  # Keep a separated sign with its number. Do not turn a range into a minus.
  value <- gsub("(?<=[0-9%])-(?=[0-9])"," ",value,perl=TRUE)
  # Keep this unit list aligned with the browser's tracked-change tokenizer.
  unit <- paste0("(?:percentage\\s+points?|percent|hours?|minutes?|seconds?|days?|weeks?|months?|years?|",
    "thousand|million|billion|trillion|\u00b0\\s?[CF]|mm\\s?Hg|mcg|IU|k?U|fold|miles?|acres?|hectares?|degrees\\s(?:C|F|Celsius|Fahrenheit)|",
    "(?:kilo|centi|milli|micro|nano)?(?:grams?|lit(?:re|er)s?|met(?:re|er)s?|moles?)|[kMGT]B|ppm|ppb|",
    "[kmn\u03bcp]?mol|[kmcn\u03bc]?m|[km\u03bcnp]?g|[md\u03bcn]?[Ll]|[m\u03bcnpf]?M|[m\u03bcn]?s|",
    "[kMG]?Hz|[khM]?Pa|[kM]?J|kcal|[kM]?W|[mk]?V|m?Sv|m?Gy|hrs?|min|h|d|wk|yrs?)(?:\u00b2|\u00b3)?\\b")
  value <- gsub(paste0("(*UCP)\\s*\\.?\\s*(",unit,")[\u207b-]\u00b9"),"/\\1",value,perl=TRUE)
  value <- gsub(paste0("(*UCP)\\s*\\.?\\s*(",unit,")[\u207b-]([\u00b2\u00b3])"),"/\\1\\2",value,perl=TRUE)
  value <- gsub(paste0("(*UCP)(?<=[0-9])[-\u2010\u2011](?=",unit,")"),"",value,perl=TRUE)
  number <- "(?:(?:[0-9]{1,3}(?:[\u2009\u202f\u00a0 ][0-9]{3}(?![0-9]))+|[0-9]+)(?:[.,][0-9]+)*|\\.[0-9]+)"
  power <- "(?:\\s*[x\u00d7*]\\s*10\\^[+-]?[0-9]+|\\^[+-]?[0-9]+)"
  pattern <- paste0("(*UCP)(?:[+-]\\s*)?",number,"(?:[eE][+-]?[0-9]+|",power,")?",
    "(?:\\s*(?:%|",unit,")(?:\\s*(?:/|per\\b)\\s*",unit,")*)?")
  hits <- regmatches(value,gregexpr(pattern,value,perl=TRUE))[[1L]]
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
  unique(sub("^[+-]?\\K\\.","0.",hits,perl=TRUE))
}

writing_powers <- function(text) {
  raised <- "\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079"
  at <- gregexpr(paste0("(?<![0-9.,])10\\K[\u207a\u207b]?[",raised,"]+"),text,perl=TRUE)
  regmatches(text,at) <- lapply(regmatches(text,at),function(x) if (length(x))
    paste0("^",chartr("\u207b\u207a\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079",
                      "-+0123456789",x)) else x)
  text
}

# The same amount in another currency is another figure. A source that names
# no currency says nothing about it.
writing_currency <- function(text) {
  text <- gsub("\\bUSD\\b","$",gsub("\\bEUR\\b","\u20ac",gsub("\\bGBP\\b","\u00a3",text)))
  figure <- "[0-9][0-9.,]*"
  hits <- regmatches(text,gregexpr(paste0("[$\u00a3\u20ac\u00a5]\\s*",figure,"|",figure,"\\s*[$\u00a3\u20ac\u00a5]"),text,perl=TRUE))[[1L]]
  value <- sub("[.,]+$","",gsub("[^0-9.,]","",hits))
  names(value) <- gsub("[0-9.,\\s]","",hits,perl=TRUE)
  value
}

# "p < 0.05" and "p > 0.05" share a figure but say opposite things.
writing_limits <- function(text) {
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
  for (i in seq_along(row$doc$blocks)) {
    b <- row$doc$blocks[[i]]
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
      if (valid && link$to>link$from) {
        available <- offers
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
      }
      if (isTRUE(link$recheck)) flag("Anchor","The cited wording changed. Check its location.")
      refs[[link$id]] <- list(id=link$id,target=link$target,block=b$id,
        label=if (is.null(item)) link$target else item$label,page=link$page,
        source_version=link$source_version,current=valid,verdict=item$verdict,comparison=comparison)
      if (length(extra)) refs[[link$id]]$support <- lapply(extra,function(l)
        list(id=l$id,label=labels[[l$source]]$label,source_version=l$source_version,
             current=l$current,pages=lapply(l$spans,function(s) s$page)))
    }
    if (!length(quotes)) next
    # A quotation block often has no marks of its own.
    if (b$style=="quotation" && !quotation_found(b$text,quotes))
      flag("Quote","This quotation differs from the linked excerpts.")
    # A citation covering the whole paragraph already showed this warning.
    # Keep the complete set of checks for the machine-readable export.
    for (issue in passage_checks(b$text,quotes,passages)) {
      if (!issue$message %in% covered) flag(issue$type,issue$message)
    }
  }
  list(flags=flags,links=unname(refs),unchecked="Possible contradictions use direction words. Check meaning, causality and scientific validity yourself.")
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

writing_markdown <- function(doc,checks) {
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
           if (length(extra)) paste0(". Additional evidence \u00b7 ",paste(extra,collapse=". ")) else "")
  },"")
  paste(c(lines,notes),collapse="\n\n")
}

writing_export <- function(dir,revision) project_lock(dir,{
  row <- writing_read(dir)
  if (row$revision!=writing_int(revision)) stop("Another window changed this manuscript.")
  verify_steps(dir,check_plan(dir))
  checks <- writing_checks(dir,row)
  home <- private_dir(file.path(dirname(dir),"Manuscripts"))
  tmp <- private_dir(tempfile(".pending-",home))
  on.exit(unlink(tmp,recursive=TRUE,expand=FALSE))
  files <- c("manuscript.md","manuscript.json","changes.jsonl","checks.json")
  replace_text(file.path(tmp,files[1]),writing_markdown(row$doc,checks))
  write_json(file.path(tmp,files[2]),row)
  history <- sqlite(dir,paste0("SELECT ",writing_record_sql(dir)," FROM writing ORDER BY revision;"),TRUE)
  lines <- strsplit(history,"\n",fixed=TRUE)[[1L]]
  if (length(lines)!=row$revision || any(lines=="incomplete"))
    stop("The manuscript history is incomplete. Restore a verified backup.")
  replace_text(file.path(tmp,files[3]),lines)
  write_json(file.path(tmp,files[4]),checks)
  meta <- list(schema_version=1L,id=short_id(),project=basename(dir),created=stamp(),
               revision=row$revision,pending=length(row$doc$pending),hashes=part_hashes(tmp,files))
  write_json(file.path(tmp,"manifest.json"),meta)
  dest <- job_path(home,meta$id)
  if (!file.rename(tmp,dest)) stop("Could not publish the manuscript.")
  list(folder=dest,manifest=meta)
})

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
      } else if (x$action=="export") {
        bundle <<- writing_export(dir,x$revision)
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
}
