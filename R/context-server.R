# Preview and pin tokens belong to a single Shiny session. A browser may
# select an object or ask to save a preview, never supply an approved diff.
context_server <- function(input,session,root,current) {
  state <- new.env(parent=emptyenv())
  state$pinned <- NULL
  state$offered <- NULL
  send <- function(type,data) session$sendCustomMessage(type,data)
  shiny::observeEvent(input$contextAction,{
    x <- input$contextAction
    reply <- function(data) send("contextReply",list(project=x$project,request=x$request,data=data))
    tryCatch({
      if (!identical(x$project,current())) stop("Reopen the selected review.")
      dir <- job_path(root,current())
      offer <- function(proposal,method) {
        state$offered <- list(token=short_id(),proposal=proposal,method=method)
        state$offered
      }
      if (x$op=="settings") {
        reply(workflow_info(dir))
      } else if (x$op=="preview") {
        state$offered <- NULL
        reply(offer(settings_preview(dir,x$version,x$patch),"form"))
      } else if (x$op=="commit") {
        if (is.null(state$offered) || !identical(state$offered$token,x$token)) stop("Preview that revision again.")
        offer_to_save <- state$offered
        state$offered <- NULL
        info <- settings_commit(dir,offer_to_save$proposal,offer_to_save$method)
        send("job",catalogue(dir))
        reply(info)
      } else if (x$op=="pin") {
        ctx <- if (x$type=="paragraph") paragraph_context(dir,x$block,x$revision,x[["selection"]]) else
          step_context(dir,x$step)
        state$pinned <- list(token=short_id(),project=current(),context=ctx)
        reply(c(state$pinned,list(entries=target_history(read_thread(dir),ctx))))
      } else if (x$op=="ask") {
        if (is.null(state$pinned) || !identical(state$pinned$project,current()) ||
            !identical(state$pinned$token,x$token)) stop("Reopen the question.")
        turn <- context_turn(dir,state$pinned$context,x$question,x$include)
        entries <- read_thread(dir)
        send("thread",list(project=current(),entries=thread_summary(entries)))
        reply(list(entries=target_history(entries,state$pinned$context),offer=if (!is.null(turn$proposal))
          offer(turn$proposal,"conversation")))
      } else stop("Unknown context action.")
    },error=function(e) reply(list(error=conditionMessage(e))))
  })
}
