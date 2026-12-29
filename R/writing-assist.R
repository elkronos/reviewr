# A saved reply is a set of alternatives. The app owns the paragraph, ranges
# and citations. The offline writer only sees the explicitly selected inputs.
writing_sources <- function(dir,attached) {
  linked <- vapply(attached,function(l) l$target,"")
  rows <- lapply(checked_draft(dir)$claims,function(row) {
    x <- as_target(row,"finding")
    if (x$id %in% linked) return(NULL)
    list(id=paste0("source-",x$id),target=x$id,source_version=x$hash,
         record=x$record,page=x$page,quote=x$quote)
  })
  Filter(Negate(is.null),rows)
}

writing_source <- function(dir,link) {
  item <- resolve_claim(dir,link$target)
  plan <- check_plan(dir)
  paper <- checked_source(dir,item$index)
  if (!identical(read_json(file.path(dir,"recipe.json")),workflow_recipe(plan)) ||
      !identical(item$file,paper$file) || !identical(item$hash,paper$hash) ||
      !identical(item$hash,link$source_version) ||
      !identical(item$quote,link$quote) || !identical(item$page,link$page) ||
      !identical(item$record,link$record))
    stop("The cited evidence changed. Check the original source.")
  checked_pages(dir,item)
  item
}

# These are cues to inspect the exact passage, never a support verdict.
writing_direction <- function(x) {
  patterns <- c(increase="increas(ed|es|ing)|rose|ris(en|ing)|grew|higher",
                decrease="decreas(ed|es|ing)|fell|fall(en|ing)|declined|lower",
                stable="unchanged|remained at|stable|no change")
  if (grepl("\\b(not|never|without|didn't|no (increase|decrease))\\b",x,ignore.case=TRUE))
    return(NULL)
  matches <- vapply(patterns,function(p) grepl(paste0("\\b(",p,")\\b"),x,
                                                  ignore.case=TRUE),logical(1))
  if (sum(matches)==1L) names(patterns)[matches]
}

# Quoted wording in the marks a writer is likely to use. An apostrophe in
# or at the end of a word is not a quotation mark.
quoted_text <- function(text) {
  # German and Danish turn the angled marks around. The first one decides.
  angled <- function(open,close) {
    first <- regmatches(text,regexpr(paste0("[",open,close,"]"),text))
    if (identical(first,close)) paste0(close,"[^",open,close,"]+",open) else paste0(open,"[^",close,"]+",close)
  }
  apostrophe <- "(?<!\\s)['\u2019](?!\\w)"
  # "the libraries' visits" does not close a quotation that ends further on.
  plural <- paste0("(?!(?<=[sS].)\\s+\\w(?s:(?:(?!(?<!\\w)['\u2018]\\w).)*?)",
    "(?:(?<![sS\\s])['\u2019](?!\\w)|(?<=[sS])['\u2019](?!\\w|\\s+\\w)))")
  marked <- regmatches(text,gregexpr(paste0("(*UCP)\"[^\"]+\"|\u201c[^\u201c\u201d]+[\u201d\"]|",
    "\u201e[^\u201c\u201d]+[\u201c\u201d]|\u201a[^\u2018\u2019]+[\u2018\u2019](?!\\w)|\u300c[^\u300d]+\u300d|",
    angled("\u00ab","\u00bb"),"|",angled("\u2039","\u203a"),"|",
    "(?<!\\w)['\u2018](?![\\s0-9]|(?i:tis|twas|em|til|cause|n|bout|round)\\b)(?s:(?:(?!(?<!\\w)['\u2018]\\w).)+?)",
    apostrophe,plural),text,perl=TRUE))[[1L]]
  trimws(substr(marked,2L,nchar(marked)-1L),whitespace="[\\h\\v]")
}

# Curly marks, line breaks, fixed-width spaces and a minus stored as a soft
# hyphen do not change the wording.
quote_fold <- function(text) {
  gsub("(*UCP)\\s+"," ",chartr("\u2018\u2019\u201c\u201d","''\"\"",soft_signs(text)),perl=TRUE)
}

# The whole block is quoted wording unless it opens with its own marks. It can
# join sentences from several linked excerpts.
quotation_found <- function(text,quotes) {
  fold <- function(x) chartr("\"","'",quote_fold(x))
  if (length(quoted_text(text)) && grepl("^\\s*[\"'\u2018\u201a\u201c\u201e\u00ab\u00bb\u2039\u203a\u300c]",text)) return(TRUE)
  found <- function(x) any(grepl(fold(trimws(x)),fold(quotes),fixed=TRUE))
  found(text) || all(vapply(strsplit(text,"(?<=[.!?])\\s+|\n+",perl=TRUE)[[1L]],found,logical(1)))
}

figure_issues <- function(text,passages) remember("issues",read_figure_issues,text,passages)

read_figure_issues <- function(text,passages) {
  issues <- list()
  add <- function(type,value,by,message,sign=NULL)
    issues[[length(issues)+1L]] <<- list(type=type,value=value,by=by,message=message,sign=sign)
  # A quotation can continue across pages. Read figures and direction
  # separately so the next page cannot supply a unit, digits or a sign.
  nums <- excerpt_numbers(passages)
  magnitude <- function(x) sub("[^0-9.,]+$","",sub("^[-+]","",x))
  for (n in setdiff(writing_numbers(text),nums)) {
    matches <- nums[magnitude(nums)==magnitude(n)]
    type <- if (!length(matches)) "Number" else
      if (!any(startsWith(matches,"-")==startsWith(n,"-"))) "Sign" else "Unit or sign"
    add(type,n,"number",paste("Check",n,"against the cited wording."))
  }
  limits <- writing_limits(text)
  source <- writing_limits(paste(passages,collapse="\n"))
  for (i in seq_along(limits)) {
    same <- names(source)[source==limits[[i]]]
    if (length(same) && !names(limits)[i] %in% same)
      add("Sign",limits[[i]],"limit",paste("Check the direction of the limit",limits[[i]],"against the cited wording."),
          names(limits)[i])
  }
  money <- writing_currency(text)
  source <- writing_currency(paste(passages,collapse="\n"))
  for (i in seq_along(money)) {
    same <- names(source)[source==money[[i]]]
    if (length(same) && !names(money)[i] %in% same)
      add("Unit or sign",money[[i]],"currency",paste("Check the currency of",money[[i]],"against the cited wording."),
          names(money)[i])
  }
  issues
}

passage_checks <- function(text,quotes,passages=quotes)
  remember("checks",read_passage_checks,text,quotes,passages)

read_passage_checks <- function(text,quotes,passages) {
  issues <- list()
  add <- function(type,msg) issues[[length(issues)+1L]] <<- list(type=type,message=msg)
  if (!length(quotes) || !nzchar(trimws(text))) return(issues)
  for (q in quoted_text(text)) {
    if (!any(grepl(quote_fold(q),quote_fold(quotes),fixed=TRUE)))
      add("Quote","A quotation differs from the linked excerpts.")
  }
  for (x in figure_issues(text,passages)) add(x$type,x$message)
  direction <- writing_direction(text)
  for (q in unique(passages)) {
    other <- writing_direction(q)
    if (!is.null(direction) && !is.null(other) && !identical(direction,other)) {
      add("Possible contradiction",paste("The text suggests",direction,
        "but an excerpt suggests",paste0(other,"."),"Check the outcome and time period."))
      break
    }
  }
  if (grepl("\\b(caus(ed|es)|led to|resulted in|proved)\\b",text,ignore.case=TRUE))
    add("Causality","Check whether the study design supports causal wording.")
  issues
}

# Record the precise substring contributed by each selected source. Quoting
# an excerpt never imports the corresponding claim, judgment or note.
quoted_draft <- function(links,selection=FALSE) {
  text <- ""
  spans <- list()
  for (link in links) {
    prefix <- if (selection) "" else if (nzchar(text)) " Another passage states, " else "The source reports, "
    text <- paste0(text,prefix,"\u201c")
    first <- nchar(text)
    text <- paste0(text,link$quote)
    spans[[length(spans)+1L]] <- list(id=link$id,from=first,to=nchar(text))
    text <- paste0(text,"\u201d")
  }
  list(title=if (selection) "Replace selection with a quotation" else "Draft with citations",
       text=text,spans=spans,replace=selection)
}

writing_ideas <- function(context,question) {
  links <- context$links
  # Duplicate anchors for the same passage do not count as more evidence.
  keys <- vapply(links,function(l) provider_digest(list(l$source_version,l$page,l$quote)),"")
  links <- links[!duplicated(keys)]
  chosen <- context$selection$before
  if (is.null(chosen) || !nzchar(trimws(chosen))) chosen <- context$text
  focus <- if (grepl(":",question,fixed=TRUE)) sub("^[^:]*:","",question) else chosen
  if (!nzchar(trimws(focus)) && length(links)) focus <- links[[1L]]$quote
  focus <- trimws(gsub("[[:space:]]+"," ",focus))
  if (nchar(focus)>100L) focus <- paste0(substr(focus,1L,97L),"...")
  if (!nzchar(focus)) focus <- "the review question"
  focus <- sub("[.?!]+$","",focus)
  prompt <- tolower(sub(":.*","",question))
  option <- function(title,text) list(title=title,text=text,spans=list(),replace=FALSE)
  has <- function(p) grepl(p,prompt,perl=TRUE)
  # A mention of a draft in a validation request is not an instruction
  # to create one. Only an explicit writing prompt offers an insertion.
  prompt <- trimws(sub("^(?:please |can you |could you |help me )+","",trimws(prompt),perl=TRUE))
  if (has("\\b(check|verify|validate|contradict|avoid|not|never|don't|don\u2019t)\\b")) return(NULL)
  if (has("^(?:draft|compose|write (?:a |the )?(?:passage|paragraph)|insert (?:a )?quote|replace (?:the )?selection)\\b")) {
    if (!length(links)) return(list(answer="Choose at least one excerpt to draft from. No text was proposed."))
    replace <- has("replace (the )?selection")
    if (replace && (is.null(context$selection) || length(links)!=1L))
      return(list(answer="Select text in the paragraph and include exactly one excerpt to replace it."))
    options <- list(quoted_draft(links,replace))
    intro <- "Check the exact wording and its context. Accepting adds the text and its citation links together."
  } else if (has("^(?:(?:suggest|propose|write|compare|give me) )?(?:(?:a|two|some|working|possible) )*(?:thesis|theses|argument)\\b")) {
    if (!length(links)) return(list(answer="Choose an excerpt for a working thesis, or brainstorm questions first."))
    # A working thesis is an interpretation to test, never a generated finding.
    first <- quoted_draft(links)
    first$title <- "Limits of the evidence"
    directions <- unique(unlist(lapply(links,function(l) writing_direction(l$quote))))
    claim <- if (length(directions)>1L)
      "The reports describe different patterns. Differences in measurement could account for the contrast." else
      "The reported observations leave competing explanations open."
    first$text <- paste(first$text,claim)
    second <- first
    second$title <- "Measurement"
    second$text <- paste(quoted_draft(links)$text,
      "The interpretation depends on what was measured and over which period.")
    options <- list(first,second)
    intro <- "Two working theses to test. Citations cover the quotations only. The interpretation needs your review."
  } else if (has("^(?:(?:suggest|make|sketch|write|create) )?(?:(?:a|an|two) )?(?:outline|structure)\\b")) {
    options <- list(
      option("Organize by question",paste0("1. State the question behind ",focus,
        "\n2. Compare the reported findings and how each outcome was measured",
        "\n3. Explain what the evidence leaves unresolved")),
      option("Organize by evidence",paste0("1. Define the scope of ",focus,
        "\n2. Group studies by design, population and time period",
        "\n3. Reconcile disagreements and identify missing comparisons")))
    intro <- "Choose a structure to adapt. These are planning prompts, without citations."
  } else if (has("^(?:suggest |explore )?(?:brainstorm|directions?|research gaps?|topics?)\\b")) {
    options <- list(
      option("Compare explanations",paste0("What else might explain the observations concerning ",focus,"?")),
      option("Look for exceptions",paste0("In which populations or settings might the evidence about ",focus," differ?")),
      option("Find the gap",paste0("Which missing comparison would most change the interpretation of ",focus,"?")))
    intro <- "Three directions to explore. These are questions, without supporting claims."
  } else return(NULL)
  if (identical(context$style,"quotation"))
    return(list(answer="Keep this quotation intact. Start a paragraph to draft or plan around it."))
  list(answer=paste(c(intro,vapply(options,function(o) o$text,"")),collapse="\n\n"),
       intro=intro,options=options)
}

# The browser sends only a saved turn ID and a choice. Regenerate the
# complete preview from the pinned inputs before it enters review.
writing_option <- function(pin,turn,choice) {
  reply <- writing_ideas(pin,turn$question)
  if (is.null(reply$options) || !identical(reply$options,turn$options) ||
      !identical(reply$answer,turn$answer) || !identical(reply$intro,turn$intro))
    stop("The writing suggestion changed. Ask again.")
  i <- writing_int(choice,length(reply$options))
  if (i<1L) stop("Choose a suggestion.")
  option <- reply$options[[i]]
  at <- if (option$replace) pin$selection else list(from=nchar(pin$text),to=nchar(pin$text),before="")
  prefix <- if (option$replace || !nzchar(pin$text)) "" else
    if (grepl("\n",option$text,fixed=TRUE)) "\n" else if (grepl("[[:space:]]$",pin$text)) "" else " "
  after <- paste0(prefix,option$text)
  spans <- lapply(option$spans,function(s) {
    list(id=s$id,from=s$from+nchar(prefix),to=s$to+nchar(prefix))
  })
  list(block=pin$block,changes=list(c(at,list(after=after))),reason=option$title,
       evidence=pin$links,turn=turn$id,choice=i,attach=spans)
}
