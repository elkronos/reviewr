# All context is reconstructed from the current local project. No review
# notes, earlier turns or whole files are inputs to the offline rules.
step_context <- function(dir,step) {
  if (!is.numeric(step) || length(step)!=1L || !step %in% 1:5)
    stop("Choose a workflow step.")
  step <- as.integer(step)
  plan <- check_plan(dir)
  info <- workflow_info(dir,plan)
  status <- job_status(dir)
  labels <- c("Plan","Gather","Screen","Extract","Draft")
  done <- step==1L || file.exists(file.path(dir,paste0("stage-",step,".json")))
  summary <- if (step==1L) paste(length(plan$papers),"files in this review.") else
    if (!done) "No completed output yet." else {
      rows <- checked_output(dir,step,paste0("stage-",step,".json"))
      switch(as.character(step),
        "2"=paste(sum(vapply(rows,function(p) p$count,numeric(1))),"pages gathered."),
        "3"=paste(sum(vapply(rows,function(p) p$decision=="include",logical(1))),
                  "of",length(rows),"sources matched."),
        "4"=paste(length(rows),"sources checked."),
        "5"=paste(length(rows$claims),"claims and findings available for review."))
    }
  list(type="step",step=step,label=labels[step],revision=info$revision,version=info$version,
       attempt=status$attempt,state=status$state,done=done,summary=summary,
       values=info$values,editable=info$editable,uncoded=info$uncoded,links=list())
}

paragraph_context <- function(dir,id,revision,selection=NULL) {
  if (job_status(dir)$state!="complete") stop("Finish the review before writing.")
  row <- writing_read(dir)
  if (row$revision!=writing_int(revision)) stop("The paragraph changed. Reopen it before asking.")
  i <- writing_index(row$doc$blocks,id)
  block <- row$doc$blocks[[i]]
  if (!is.null(selection)) {
    selection <- writing_span(block$text,selection)
    if (selection$from==selection$to) selection <- NULL
  }
  pin <- list(type="paragraph",block=id,label=paste("Paragraph",i),revision=row$revision,
              text=block$text,style=block$style,links=block$links,
              choices=writing_sources(dir,block$links))
  if (!is.null(selection)) pin$selection <- selection
  pin
}

selected_context <- function(dir,pin,include) {
  live <- if (pin$type=="paragraph") paragraph_context(dir,pin$block,pin$revision,pin$selection) else
    step_context(dir,pin$step)
  if (!identical(pin,live)) stop("The selected version changed. Reopen the question.")
  if (pin$type=="paragraph") {
    pin$links <- c(pin$links,pin$choices)
    pin$choices <- NULL
  }
  ids <- vapply(pin$links,function(l) l$id,"")
  requested <- unlist(include,use.names=FALSE)
  if (length(requested) && (!is.character(requested) || !all(requested %in% ids) ||
                            anyDuplicated(requested))) stop("Select only the linked excerpts.")
  pin$links <- pin$links[ids %in% requested]
  for (link in pin$links) writing_source(dir,link)
  pin
}

# Recognize only complete, unambiguous requests for an approved field.
setting_request <- function(step,question) {
  q <- sub("[?.!]$","",tolower(trimws(question)))
  q <- sub("^(please |can you )","",q)
  if (step==1L) {
    if (q %in% c("pause after each step","turn on pauses")) return(list(pause=TRUE))
    if (q %in% c("continue after each step","turn off pauses")) return(list(pause=FALSE))
  }
  if (step %in% 2:4) {
    key <- names(pause_stages())[step-1L]
    for (value in c("pause","continue","inherit")) {
      if (q %in% c(paste(value,"after",key),paste(value,"after this step"),
                   if (value=="inherit") "use workflow default")) {
        patch <- list()
        patch[[key]] <- value
        return(patch)
      }
    }
  }
  if (step==3L) {
    if (grepl("^(?:require|use) [0-9]+ matching words?$",q,perl=TRUE))
      return(list(minimum=as.numeric(strsplit(q," ",fixed=TRUE)[[1L]][2L])))
    m <- regexec("^(?:set (?:the )?minimum matching words to |minimum matching words )([0-9]+)$",q,perl=TRUE)
    parts <- regmatches(q,m)[[1L]]
    if (length(parts)) return(list(minimum=as.numeric(parts[2L])))
  }
  NULL
}

# Preserve all content outside each literal phrase, including Unicode ranges.
wording_edits <- function(text) {
  phrases <- c("in order to"="to","due to the fact that"="because","a large number of"="many",
               "at the present time"="now","in spite of the fact that"="although",
               "for the purpose of"="for","with regard to"="about","is able to"="can",
               "on a daily basis"="daily","prior to"="before")
  # Skip quoted passages, including an unfinished quote while drafting.
  # Apostrophes inside a word do not start or end a single-quoted passage.
  protected <- paste0("(?:\"[^\"]*(?:\"|$)|\u201c[^\u201d]*(?:\u201d|$)|",
    "\u201e[^\u201c\u201d]*(?:[\u201c\u201d]|$)|\u201a[^\u2018\u2019]*(?:[\u2018\u2019](?!\\w)|$)|\u300c[^\u300d]*(?:\u300d|$)|",
    "\u2039[^\u203a]*(?:\u203a|$)|\u203a[^\u2039\u203a]*\u2039|\u00bb[^\u00ab\u00bb]*\u00ab|",
    "\u00ab[^\u00bb]*(?:\u00bb|$)|(?<!\\w)['\u2018](?s:.*?)(?:['\u2019](?!\\w)|$))(*SKIP)(*F)")
  at <- gregexpr(paste0("(*UCP)(?i)",protected,"|\\b(?:",paste(names(phrases),collapse="|"),
                       ")\\b"),text,perl=TRUE)[[1L]]
  if (at[1L]<0) return(list())
  lapply(seq_along(at),function(i) {
    a <- at[i]-1L
    b <- a+attr(at,"match.length")[i]
    before <- substr(text,a+1L,b)
    after <- phrases[[tolower(before)]]
    if (grepl("^[A-Z]",before)) substr(after,1,1) <- toupper(substr(after,1,1))
    list(from=a,to=b,before=before,after=after)
  })
}

# Protect quotes and word boundaries using the complete paragraph, then
# offer only changes wholly inside the selected range.
selected_edits <- function(context) {
  edits <- wording_edits(context$text)
  s <- context$selection
  if (is.null(s)) return(edits)
  Filter(function(e) e$from>=s$from && e$to<=s$to,edits)
}

paragraph_reply <- function(context,question) {
  ideas <- writing_ideas(context,question)
  if (!is.null(ideas)) return(ideas)
  text <- context$text
  quotes <- vapply(context$links,function(l) l$quote,"")
  request <- tolower(sub(":.*","",question))
  check <- grepl("\\b(check|verify|validate|contradict|avoid|not|never|don't|don\u2019t)\\b",request)
  if (!check && grepl("shorten|concise|tighten|clarity|simplif|suggest wording|suggest edits|reword|rewrite",request)) {
    if (identical(context$style,"quotation"))
      return(list(answer="This paragraph is a quotation. Check the wording against the source."))
    edits <- selected_edits(context)
    if (!length(edits)) return(list(answer=paste("No phrase matched the local wording rules.",
      "Use Suggest edits to write an alternative. I have not checked the meaning.")))
    return(list(answer=paste("I found",length(edits),if (length(edits)==1L) "possible wording change." else "possible wording changes.",
      "Check that each keeps the meaning before accepting."),edits=edits))
  }
  if (grepl("check|support|evidence|number|figure|citation|source|verify|quote|validat|contradict",question,ignore.case=TRUE)) {
    if (!is.null(context$selection)) text <- context$selection$before
    if (!length(quotes)) return(list(answer="No excerpts were included. Add one to compare the wording and figures."))
    absent <- setdiff(writing_numbers(text),excerpt_numbers(quotes))
    checks <- passage_checks(text,quotes)
    anchored <- unlist(lapply(context$links,function(l) {
      if (is.null(l$from)) return(NULL)
      note <- if (isTRUE(l$recheck)) paste(l$target,"- Recheck the citation anchor after editing.")
      if (l$to==l$from) return(note)
      left <- l$from
      right <- l$to
      if (!is.null(context$selection)) {
        left <- max(left,context$selection$from)
        right <- min(right,context$selection$to)
      }
      if (right<=left) return(note)
      span <- substr(context$text,left+1L,right)
      c(note,vapply(passage_checks(span,l$quote),function(f)
        paste(l$target,"-",f$type,"-",f$message),""))
    }),use.names=FALSE)
    return(list(answer=paste(c(
      if (length(absent)) paste("Figures absent from the included excerpts:",paste(absent,collapse=", ")) else
        if (!length(anchored)) "I found no unmatched figures in this comparison.",
      anchored,
      vapply(checks,function(f) paste(f$type,"-",f$message),""),
      vapply(context$links,function(l) paste0(l$target," \u00b7 p. ",l$page," \u00b7 \u201c",l$quote,"\u201d"),""),
      "Check the surrounding page. This comparison cannot establish support or causality."),collapse="\n")))
  }
  list(answer="I can check figures against included excerpts, sketch an outline or suggest concise wording. Try one of the prompts.")
}

step_reply <- function(pin) {
  v <- pin$values
  effect <- workflow_effective(v)
  how <- switch(pin$step,
    if (v$pause) "The workflow pauses by default. Individual steps can override it." else
      "The workflow continues by default. Individual steps can override it.",
    "Gather reads local copies and keeps their page numbers. A scan without selectable text needs manual review.",
    paste("For uncoded papers the minimum number of shared question words is",v$minimum,
          "per sentence. Coded pairs must match their cited page. Review sources without a match."),
    "Extract checks literal wording. A matching quotation can still fail to support a conclusion.",
    "Open citations to check claims and findings independently. Only your saved decisions count.")
  if (pin$step %in% 2:4) how <- paste(how,if (effect[pin$step-1L]) "Pause after this step." else
                                      "Continue after this step.")
  paste(pin$summary,how)
}

context_turn <- function(dir,pin,question,include=list()) project_lock(dir,{
  question <- trimws(writing_text(question))
  if (!nzchar(question)) stop("Write a question first.")
  context <- selected_context(dir,pin,include)
  if (context$type=="paragraph") {
    reply <- paragraph_reply(context,question)
  } else {
    patch <- setting_request(context$step,question)
    if (!is.null(patch)) {
      proposal <- settings_preview(dir,context$version,patch)
      reply <- list(answer="This is a preview. Only you can save it before the run starts.",proposal=proposal)
    } else {
      reply <- list(answer=if (grepl("how|why|explain|check|summar|what|status",question,ignore.case=TRUE))
        step_reply(context) else "I can explain this step or preview a listed setting. No other controls are available.")
    }
  }
  row <- c(list(project=basename(dir),id=short_id(),label=context$label,context=context,
                question=question,method="local rules",created=stamp()),reply)
  sqlite(dir,paste0("INSERT INTO conversation(body) VALUES(",sql_text(as_json(row)),");"))
  row
})

# Only a stored suggestion for the same version can enter tracked changes.
discussion_proposal <- function(dir,old,id,choice=NULL) {
  if (!valid_id(id)) stop("Choose a saved suggestion.")
  matches <- Filter(function(t) identical(t$id,id),read_thread(dir))
  if (length(matches)!=1L) stop("This suggestion is unavailable.")
  turn <- matches[[1L]]
  pin <- turn$context
  if (!identical(turn$project,basename(dir)) || !identical(turn$method,"local rules") ||
      !identical(pin$type,"paragraph") || !identical(pin$revision,old$revision) ||
      (!length(turn$edits) && !length(turn$options))) stop("The suggestion needs its original paragraph version.")
  current <- paragraph_context(dir,pin$block,pin$revision,pin$selection)
  live <- selected_context(dir,current,lapply(pin$links,function(l) l$id))
  if (!identical(pin,live) || identical(live$style,"quotation"))
    stop("The suggestion or its evidence changed. Ask again.")
  if (length(turn$options)) return(writing_option(live,turn,choice))
  if (!is.null(choice) || !identical(selected_edits(pin),turn$edits))
    stop("The suggestion or its evidence changed. Ask again.")
  list(block=pin$block,changes=turn$edits,reason="Simplify wording",evidence=pin$links,turn=id)
}
