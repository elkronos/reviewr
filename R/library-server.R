# Selection and navigation stay in one session. Only the server constructs
# page ranges and the immutable proposal that the confirmation refers to.
library_server <- function(input,session,root,current,reply,render_page) {
  pending <- search <- comparison <- papers <- NULL
  function(dir,x) {
    op <- x$op
    if (job_status(dir)$state!="complete") stop("Finish the review first.")
    if (op=="library") {
      reply("library",library_view(dir))
    } else if (op=="libraryFind") {
      papers <<- NULL
      start <- paper_search_start(dir,x$query,x$source)
      papers <<- paper_search_step(dir,start,start$token)
      reply("libraryFind",paper_search_results(papers))
    } else if (op=="libraryFindMore") {
      papers <<- paper_search_step(dir,papers,x$token,x$move)
      reply("libraryFind",paper_search_results(papers))
    } else if (op=="libraryFindPage") {
      reply("libraryHit",list(index=x$index,page=paper_search_page(dir,papers,x,render_page)))
    } else if (op=="libraryCompare") {
      comparison <<- comparison_view(dir,x)
      reply("libraryCompare",comparison[c("project","token","position","revision","text","view")])
    } else if (op=="libraryComparePage") {
      reply("libraryPage",comparison_page(dir,x,comparison,render_page))
    } else if (op=="librarySearch") {
      p <- source_paper(dir,x[["source"]])
      matches <- library_matches(library_pages(dir,p),x[["quote"]])
      search <<- list(project=current(),source=p$index,matches=matches)
      reply("libraryMatches",list(matches=matches))
    } else if (op=="libraryPage") {
      spans <- NULL
      if (!is.null(x[["link"]])) {
        links <- library_state(library_events(dir))$links
        chosen <- Filter(function(z) identical(z$id,x$link) && z$source==x$source,links)
        if (!length(chosen)) stop("This link changed. Reopen linked evidence.")
        spans <- chosen[[1L]]$spans
      } else if (!is.null(x[["occurrence"]])) {
        if (!identical(search$project,current()) || !isTRUE(search$source==x$source) ||
            !isTRUE(x$occurrence %in% seq_along(search$matches))) stop("Find this wording again.")
        spans <- search$matches[[x$occurrence]]$spans
      }
      reply("libraryPage",library_page(dir,list(source=x$source,page=x$page,spans=spans),render_page))
    } else if (op=="libraryPreview") {
      proposal <- library_preview(dir,x)
      pending <<- list(token=short_id(),value=proposal)
      reply("libraryPreview",list(token=pending$token,event=proposal$event))
    } else if (op=="librarySave" || op=="libraryRestore") {
      exported <- TRUE
      if (op=="librarySave") {
        if (is.null(pending) || !identical(pending$token,x$id)) stop("Preview the change again.")
        proposal <- pending$value
        pending <<- NULL
        exported <- library_commit(dir,proposal)
      } else {
        upload <- input$originalFile
        if (!isTRUE(nrow(upload)==1L)) stop("Choose the original file.")
        library_relink(dir,x$id,upload$datapath)
      }
      view <- library_view(dir)
      view$message <- if (op=="libraryRestore") "Original restored. Your decisions are unchanged." else
        if (isTRUE(exported)) "Saved locally." else "Saved locally. Review export pending."
      session$sendCustomMessage("referenceLabels",list(project=current(),rows=reference_list(dir),
                                                        targets=view$targets,links=view$links))
      reply("library",view)
    }
  }
}
