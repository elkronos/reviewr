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

paragraph_context <- function(dir,id,revision) {
  if (job_status(dir)$state!="complete") stop("Finish the review before writing.")
  row <- writing_read(dir)
  if (row$revision!=writing_int(revision)) stop("The paragraph changed. Reopen it before asking.")
  i <- writing_index(row$doc$blocks,id)
  block <- row$doc$blocks[[i]]
  list(type="paragraph",block=id,label=paste("Paragraph",i),revision=row$revision,
       text=block$text,style=block$style,links=block$links)
}

selected_context <- function(dir,pin,include) {
  live <- if (pin$type=="paragraph") paragraph_context(dir,pin$block,pin$revision) else
    step_context(dir,pin$step)
  if (!identical(pin,live)) stop("The selected version changed. Reopen the question.")
  ids <- vapply(pin$links,function(l) l$id,"")
  requested <- unlist(include,use.names=FALSE)
  if (length(requested) && (!is.character(requested) || !all(requested %in% ids) ||
                            anyDuplicated(requested))) stop("Select only the linked excerpts.")
  pin$links <- pin$links[ids %in% requested]
  for (link in pin$links) {
    item <- resolve_claim(dir,link$target)
    if (!original_unchanged(dir,item) || !identical(item$hash,link$source_version) ||
        !identical(item$page,link$page) || !identical(item$quote,link$quote) ||
        !identical(item$record,link$record)) stop("A linked excerpt changed. Remove it or restore the source.")
    checked_pages(dir,item)
  }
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

paragraph_reply <- function(context,question) {
  text <- context$text
  quotes <- vapply(context$links,function(l) l$quote,"")
  if (grepl("shorten|concise|tighten|clarity|simplif|suggest|reword|rewrite",question,ignore.case=TRUE)) {
    if (identical(context$style,"quotation"))
      return(list(answer="This paragraph is a quotation. Check the wording against the source."))
    edits <- wording_edits(text)
    if (!length(edits)) return(list(answer=paste("No phrase matched the local wording rules.",
      "Use Suggest edits to write an alternative. I have not checked the meaning.")))
    return(list(answer=paste("I found",length(edits),if (length(edits)==1L) "possible wording change." else "possible wording changes.",
      "Check that each keeps the meaning before accepting."),edits=edits))
  }
  if (grepl("outline|direction|thesis|brainstorm",question,ignore.case=TRUE)) {
    return(list(answer=paste(c(
      paste("1. State the question behind",if (nzchar(trimws(text))) paste0("\u201c",substr(text,1,140),"\u201d") else "this paragraph."),
      if (length(quotes)) paste0("2. Compare the evidence on ",paste(unique(vapply(context$links,
        function(l) paste0(l$target," p. ",l$page),"")),collapse=", "),".") else
        "2. Link a result that bears on the question.",
      "3. Explain what the comparison leaves uncertain and what could change your conclusion."),collapse="\n")))
  }
  if (grepl("check|support|evidence|number|figure|citation|source|verify|quote",question,ignore.case=TRUE)) {
    if (!length(quotes)) return(list(answer="No excerpts were included. Add one to compare the wording and figures."))
    absent <- setdiff(writing_numbers(text),excerpt_numbers(quotes))
    return(list(answer=paste(c(
      if (length(absent)) paste("Figures absent from the included excerpts:",paste(absent,collapse=", ")) else
        "I found no unmatched figures in this comparison.",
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
discussion_proposal <- function(dir,old,id) {
  if (!valid_id(id)) stop("Choose a saved suggestion.")
  matches <- Filter(function(t) identical(t$id,id),read_thread(dir))
  if (length(matches)!=1L) stop("This suggestion is unavailable.")
  turn <- matches[[1L]]
  pin <- turn$context
  if (!identical(turn$project,basename(dir)) || !identical(turn$method,"local rules") ||
      !identical(pin$type,"paragraph") || !identical(pin$revision,old$revision) ||
      !length(turn$edits)) stop("The suggestion needs its original paragraph version.")
  current <- paragraph_context(dir,pin$block,pin$revision)
  live <- selected_context(dir,current,lapply(pin$links,function(l) l$id))
  if (!identical(pin,live) || identical(live$style,"quotation") ||
      !identical(wording_edits(pin$text),turn$edits))
    stop("The suggestion or its evidence changed. Ask again.")
  list(block=pin$block,changes=turn$edits,reason="Simplify wording",evidence=pin$links,turn=id)
}
