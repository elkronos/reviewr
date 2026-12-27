# A manuscript position is never a harnessr sentence number. Map just one
# complete cited sentence into a temporary section with one checked passage.
editorial_sentence <- function(text) {
  endsWith(text,".") && grepl("^[[:alpha:]]",text) &&
    !grepl("[\\[\\]#|*`<>!?\\r\\n\"\u201c\u201d]|\\.(?![0-9]|$)",text,perl=TRUE)
}

editorial_possible <- function(block,link,extra) {
  if (length(extra) || !identical(block$style,"paragraph") ||
      !identical(link$recheck,FALSE) || link$from>=link$to ||
      !editorial_sentence(link$quote) || !length(writing_numbers(link$quote))) return(FALSE)
  span <- writing_span(block$text,link)
  left <- substr(block$text,1L,span$from)
  right <- substring(block$text,span$to+1L)
  identical(span$before,link$anchor) && editorial_sentence(span$before) &&
    (!nzchar(left) || grepl("[.!?][[:space:]]+$",left)) &&
    (!nzchar(right) || grepl("^[[:space:]]",right)) &&
    !any(vapply(block$links,function(l) !identical(l$id,link$id) &&
      l$from<link$to && l$to>link$from,logical(1)))
}

editorial_stop <- function() {
  stop("Could not check this sentence against one passage. Compare the source and edit the text manually.")
}

# A temporary study marker is never saved as part of the manuscript.
editorial_check <- function(x,sentence,stage) {
  if (!identical(x$text_marked,paste0("## Draft\n\n",sentence)) ||
      !identical(x$sentences$sentence,sentence) || !identical(x$sentences$linked,TRUE) ||
      !identical(x$sentences$studies,"1")) editorial_stop()
  backed <- x$figures$backed[x$figures$stage==stage]
  if (stage=="draft") {
    if (!any(backed %in% FALSE)) editorial_stop()
  } else if (!length(backed) || !isTRUE(all(backed))) editorial_stop()
}

# All calls use fixed, local replies. The inline prefix keeps an
# excerpt out of the file/URL form of gr_extract's sources argument.
editorial_projection <- function(before,quote,after,accept) {
  mock <- function(text) harnessr::hr_mock_client(function(messages,params) text)
  record <- harnessr::gr_extract(paste0("Cited passage\n\n",quote),
    fields=harnessr::gr_fields(finding="The cited passage"),recipe="fast",
    client=mock(as_json(list(finding=quote,finding__quote=quote))),
    require_quote=TRUE,on_error="stop")
  if (!identical(record$table$finding,quote) || !isTRUE(record$evidence$verified))
    editorial_stop()
  marked <- sub("\\.$"," [study 1].",before)
  replacement <- paste0(after," [study 1].")
  # The expected warning is checked explicitly against the figure table.
  draft <- withCallingHandlers(harnessr::gr_synthesise(record,
    outline=c(Draft="Cited text"),question="What does the passage say?",
    client=mock(marked),cite_style="marker",references=FALSE),
    gr_synth_unbacked_figures=function(w) invokeRestart("muffleWarning"))
  editorial_check(draft,marked,"draft")
  audit <- list(version=as.character(utils::packageVersion("harnessr")),
                method="gr_recheck",external_calls=0L,cost_usd=0L)
  # Released harnessr 0.9.0 can recheck a whole marked string. Newer
  # builds also validate the exact row selected from a repair proposal.
  if ("gr_accept_repairs" %in% getNamespaceExports("harnessr")) {
    # The only pieces in this projection are the heading and the sentence.
    # Reject a different segmentation even if the proposal looks plausible.
    edit <- list(op="rewrite",sentence=2L,text=replacement,reason="Quote the cited passage.")
    proposal <- harnessr::gr_repair(draft,mode="suggest",
      client=mock(as_json(list(edits=list(edit)))))
    changes <- proposal$changes
    if (!isTRUE(proposal$cost$usd==0) || !identical(changes$status,"suggested") ||
        !identical(changes$before,marked) ||
        !identical(changes$after,replacement) || !is.null(proposal$problem) ||
        !isTRUE(grepl("^[a-f0-9]{64}$",proposal[["proposal_id"]])) ||
        !isTRUE(grepl("^[a-f0-9]{64}$",proposal[["revision"]]))) editorial_stop()
    audit$method <- "gr_accept_repairs"
    audit$cost_usd <- as.integer(proposal$cost$usd)
    audit$revision <- proposal$revision
    audit$proposal_id <- proposal$proposal_id
  }
  if (accept && audit$method=="gr_accept_repairs") {
    apply_row <- getExportedValue("harnessr","gr_accept_repairs")
    result <- apply_row(proposal,draft,1L)
  } else {
    result <- harnessr::gr_recheck(draft,paste0("## Draft\n\n",replacement))
  }
  editorial_check(result,replacement,"edited")
  audit
}

editorial_pending <- function(doc,id) {
  Filter(function(r) !is.null(r$editorial) && !isTRUE(r$conflict) &&
    identical(r$evidence[[1L]]$id,id),doc$pending)
}

editorial_change <- function(dir,block,id,accept=FALSE) {
  link <- block$links[[writing_index(block$links,id)]]
  writing_source(dir,link)
  extra <- Filter(function(l) identical(l$target,link$target),library_state(library_events(dir))$links)
  if (!editorial_possible(block,link,extra) ||
      !any(vapply(passage_checks(link$anchor,link$quote),
                  function(issue) issue$type=="Number",logical(1)))) editorial_stop()
  after <- paste0("\u201c",link$quote,"\u201d")
  audit <- suppressMessages(editorial_projection(link$anchor,link$quote,after,accept))
  list(block=block$id,from=link$from,to=link$to,before=link$anchor,after=after,
       evidence=list(link),editorial=audit,author="harnessr",
       reason="A number differs from the cited passage. Check that the quotation fits your argument.",
       attach=list(list(id=id,from=1L,to=nchar(after)-1L)))
}

editorial_accept <- function(dir,block,r,revision) {
  basis <- writing_read(dir,writing_int(r$basis))
  original <- basis$doc$blocks[[writing_index(basis$doc$blocks,r$block)]]
  if (!identical(original,block)) stop("The paragraph changed. Check it again.")
  if (basis$revision>=revision) stop("The suggestion has an invalid starting version.")
  saved <- writing_read(dir,basis$revision+1L)
  if (!identical(saved$action,"editorial") || !identical(saved$detail$group,r$group) ||
      !identical(saved$doc$pending[[writing_index(saved$doc$pending,r$id)]],r))
    stop("The saved suggestion changed. Reject it and check the paragraph again.")
  expected <- editorial_change(dir,block,r$evidence[[1L]]$id,accept=TRUE)
  if (!identical(expected,r[names(expected)]))
    stop("The suggestion or its checks changed. Reject it and check the paragraph again.")
}
