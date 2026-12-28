# Browser messages select records already belonging to the active project.
# Source paths, quotations and fingerprints are always resolved on the server.
stage_data <- function(dir, i) {
  file <- file.path(dir, paste0("stage-", i, ".json"))
  if (file.exists(file)) read_json(file) else NULL
}

catalogue <- function(dir) {
  p <- check_plan(dir)
  status <- job_status(dir)
  screen <- stage_data(dir, 3L)
  draft <- if (status$state == "complete") checked_draft(dir) else NULL
  pending <- if (length(draft$claims))
    strsplit(sqlite(dir, "SELECT DISTINCT target FROM drafts;"), "\n", fixed = TRUE)[[1L]]
  targets <- review_targets(dir, draft, pending, latest_references(dir))
  papers <- screen
  if (is.null(papers)) papers <- stage_data(dir, 2L)
  if (is.null(papers)) papers <- p$papers
  complete <- vapply(2:5, function(i) file.exists(file.path(dir, paste0("stage-", i, ".json"))),
                     logical(1))
  list(id = p$id, question = p$question, state = status$state, step = status$step,
    runBlock = run_block(p),
    attempt = if (status$state=="planned") "planned" else status$attempt,
    lineage = p[["lineage"]][c("first","parent","reason")],
    coded = any(vapply(p$papers,function(x) !is.null(x$coding),logical(1))),
    exercise = any(vapply(p$papers,function(x) isTRUE(x$coding$exercise),logical(1))),
    restored = !is.null(p$restored_from), message = status$message, completed = 1L + sum(complete),
    stopping = identical(status$state, "running") &&
      file.exists(file.path(dir, status$attempt, "requested")),
    settings = workflow_info(dir,p), manual = isTRUE(p$manual), papers = lapply(papers, function(paper) {
      paper[intersect(names(paper), c("index", "name", "count", "decision", "reason", "page", "hits"))]
    }),
    manuscript=if (status$state=="complete") writing_read(dir),
    claims = targets$claims, findings = targets$findings)
}

resolve_claim <- function(dir, key) {
  if (!is.character(key) || length(key)!=1L || is.na(key) ||
      !grepl("^(claim|finding)-[1-9][0-9]*$",key) || !identical(job_status(dir)$state,"complete"))
    stop("Reopen the current draft to select a citation.")
  claims <- checked_draft(dir)$claims
  kind <- sub("-.*","",key)
  found <- Filter(function(x) identical(x$id,sub("^finding-","claim-",key)),claims)
  if (length(found)!=1L)
    stop("Reopen the current draft to select a citation.")
  as_target(found[[1]],kind)
}

source_view <- function(dir, claim, page, render_page = page_cache()) {
  if (!original_unchanged(dir, claim))
    stop("The source has changed. Start a new review to inspect this version.")
  pages <- checked_pages(dir,claim)
  if (is.null(page)) page <- claim$page
  if (length(page) != 1L || !is.numeric(page) || !is.finite(page) || page < 1L ||
      page > length(pages) || page != floor(page)) stop("This page is unavailable.")
  pdf <- endsWith(claim$file, ".pdf")
  image <- if (pdf) render_page(dir, claim, page) else NULL
  row <- get_review(dir,claim$id)
  support <- library_state(library_events(dir))$links
  links <- library_checked_links(dir,Filter(function(l) l$target==claim$id,support))
  list(project = basename(dir), id = claim$id, page = page, text = pages[[page]],
       invalidLink=library_recheck(links,claim$id,NULL),
       links=library_ids(links,claim$id),recheck=library_recheck(links,claim$id,row),
       pdf = pdf, image = image,
       review = row)
}

# Listening on 127.0.0.1 does not stop a web page open in the same browser.
# A browser names the page that opened a connection. Serve only our own page,
# under a name that can only mean this computer.
local_request <- function(req) {
  host <- req[["HTTP_HOST"]]
  origin <- req[["HTTP_ORIGIN"]]
  # Only a browser is steered by another page, and a browser always sends Host.
  if (is.null(host)) return(is.null(origin))
  grepl("^(?:127[.]0[.]0[.]1|localhost)(?::[0-9]{1,5})?$",host,ignore.case=TRUE) &&
    (is.null(origin) || identical(tolower(origin),paste0("http://",tolower(host))))
}

# Another window can save to the same review. File sizes and times say cheaply
# that something changed. The counts then say what, without reading the papers.
watch_files <- function(dir) {
  size <- function(names) unname(as.list(file.info(file.path(dir,names),extra_cols=FALSE)[,c("size","mtime")]))
  list(job=size(c("plan.json","status.json")),saved=size(c("reviews.sqlite3","reviews.sqlite3-wal")))
}

watch_counts <- function(dir) strsplit(library_version(dir),"/",fixed=TRUE)[[1L]]

# Send the same rows that follow a library change, with the saved decisions.
watch_update <- function(dir,before,after) {
  update <- list(project=basename(dir),writing=as.integer(after[4L]))
  if (identical(before[1:3],after[1:3])) return(update)
  view <- library_view(dir)
  c(update,list(rows=reference_list(dir),targets=view$targets,links=view$links,reviews=decision_rows(dir)))
}

reviewr_server <- function(root, workers) {
  force(root)
  force(workers)
  function(input, output, session) {
    if (!local_request(session$request)) return(session$close())
    current <- shiny::reactiveVal(NULL)
    render_page <- page_cache()
    slot <- NULL
    seen <- NULL
    state <- NULL
    map_server(input,session,root,current)
    project_tools(input,output,session,root,current,render_page)
    writing_server(input,output,session,root,current)
    context_server(input,session,root,current)
    dispatch <- function(type, data) session$sendCustomMessage(type, data)
    message_user <- function(text) dispatch("problem", list(message = text))
    recent <- function() dispatch("recent", list(reviews = recent_plans(root)))
    open <- function(id) {
      dir <- job_path(root, id)
      if (!file.exists(file.path(dir, "plan.json"))) stop("That review is unavailable.")
      open_project(dir)
      # Prepare the destination before replacing the active project. Each
      # visit owns a new draft slot until the reader selects a saved draft.
      start <- list(id=id,files=watch_files(dir),counts=watch_counts(dir))
      view <- catalogue(dir)
      entries <- thread_summary(read_thread(dir))
      replace_text(file.path(root, "last"), id)
      slot <<- short_id()
      seen <<- start
      state <<- view$state
      current(id)
      # Opening the same running review again must keep following it.
      if (state == "running") tick(shiny::isolate(tick()) + 1L)
      dispatch("opened", view)
      dispatch("thread", list(project = id, entries = entries))
    }
    home <- function() {
      summary <- intake_summary(intake_state(root))
      current(NULL)
      dispatch("home",summary)
    }
    session$onFlushed(function() {
      tryCatch({
        recent()
        requested <- shiny::parseQueryString(shiny::isolate(session$clientData$url_search))[["project"]]
        if (valid_id(requested)) return(open(requested))
        last <- file.path(root, "last")
        pending <- file.path(intake_dir(root),"pending.json")
        resume <- file.exists(pending) && (!file.exists(last) || file.mtime(pending)>=file.mtime(last)) &&
          tryCatch(length(intake_state(root)$items)>0L,error=function(e) {
            if (!file.exists(last)) stop(e)
            message_user(conditionMessage(e))
            FALSE
          })
        if (file.exists(last) && !resume) open(readLines(last, n = 1L, warn = FALSE))
        else home()
      }, error = function(e) {
        # A missing project must not leave the new review form uninitialized.
        tryCatch(home(),error=function(problem) {
          # Offer Recent reviews and a retry without replacing the damaged list.
          summary <- intake_summary(empty_intake())
          summary$problem <- conditionMessage(problem)
          dispatch("home",summary)
        })
        message_user(conditionMessage(e))
      })
    }, once = TRUE)
    update_intake <- function(x,upload=NULL) {
      tryCatch({
        if (!is.null(current())) stop("Open New review to add papers.")
        op <- if (is.null(upload)) x$op else "add"
        if (!op %in% c("add","remove","clear","question")) stop("Unknown paper list action.")
        state <- intake_update(root,x$revision,op,x$question,upload,x$item)
        dispatch("intake",list(token=x$token,summary=intake_summary(state)))
      },error=function(e) dispatch("intake",list(token=x$token,error=conditionMessage(e))))
    }
    shiny::observeEvent(input$papers,update_intake(input$uploadIntent,input$papers))
    shiny::observeEvent(input$intake,update_intake(input$intake))
    shiny::observeEvent(input$command, {
      x <- input$command
      tryCatch({
        if (x$op == "new") {
          home()
        } else if (x$op == "recent") {
          recent()
        } else if (x$op == "open") {
          open(x$id)
        } else if (x$op == "trial") {
          id <- citation_trial(root)
          open(id)
          recent()
        } else if (x$op == "plan") {
          id <- if (isTRUE(x$demo)) new_plan(root,x$question,example_files()) else
            intake_update(root,x$revision,"plan",x$question)
          open(id)
          recent()
        } else {
          if (!identical(x$project, current())) stop("This review has changed. Reopen it.")
          dir <- job_path(root, current())
          if (x$op == "run") {
            if (is.null(x[["version"]])) stop("Reopen the plan to confirm the settings.")
            workers[[current()]] <- start_worker(dir, expected=x$expected,version=x[["version"]])
            tick(tick() + 1L)
            dispatch("job", catalogue(dir))
          } else if (x$op == "stop") {
            stop_worker(dir, x$expected)
            dispatch("job", catalogue(dir))
          } else if (x$op == "ask") {
            thread <- ask_step(dir, x$step, x$prompt)
            dispatch("thread", list(project = current(), entries = thread_summary(thread), focus = TRUE))
          } else if (x$op == "source") {
            claim <- resolve_claim(dir, x$id)
            view <- source_view(dir, claim, x$page, render_page)
            if (isTRUE(x$opening)) view$backups <- draft_list(dir, claim)
            view$request <- x$request
            dispatch("source", view)
          } else if (x$op == "backup") {
            claim <- resolve_claim(dir, x$id)
            write_draft(dir, claim, slot, x)
            dispatch("backedUp", list(project = current(), id = x$id, serial = x$serial))
          } else if (x$op == "discard") {
            claim <- resolve_claim(dir, x$id)
            cleanup <- draft_cleanup(claim$id, if (isTRUE(x$own)) slot, x$recovered)
            if (nzchar(cleanup)) sqlite(dir, cleanup)
            dispatch("discarded", list(project = current(), id = x$id, own = x$own,
              backups = draft_list(dir, claim)))
          } else if (x$op == "history") {
            claim <- resolve_claim(dir,x$id)
            dispatch("history",list(project=current(),id=claim$id,rows=history_for(dir,claim$id)))
          } else if (x$op %in% c("save","restoreDecision")) {
            # Library changes and review publication share this lock. Never
            # let a slower window publish its older decision after a newer one.
            result <- project_lock(dir,{
              claim <- resolve_claim(dir,x$id)
              row <- if (x$op=="restoreDecision") {
                restore_decision(dir,claim,x$revision,x$prior)
              } else if (isTRUE(x$editLink)) {
                save_review(dir,claim,x$status,x$notes,x$revision,x$resultPage,
                            slot,x$recovered,expected_links=x[["links"]])
              } else save_review(dir,claim,x$status,x$notes,x$revision,expected_links=x[["links"]])
              exported <- tryCatch(publish_reviews(dir),error=function(e) FALSE)
              list(project=current(),id=claim$id,review=row,exported=exported,
                   backups=draft_list(dir,claim))
            })
            dispatch("saved",result)
          }
        }
      }, error = function(e) {
        detail <- list(message = conditionMessage(e), op = x$op, id = x$id,
                       project = x$project, request = x$request)
        if (x$op %in% c("save","restoreDecision") && identical(current(), x$project)) {
          detail$latest <- tryCatch({
            claim <- resolve_claim(job_path(root, current()), x$id)
            get_review(job_path(root, current()), claim$id)
          }, error = function(e) NULL)
        }
        dispatch("problem", detail)
      })
    })
    tick <- shiny::reactiveVal(0L)
    shiny::observe({
      tick()
      id <- current()
      if (is.null(id)) return()
      dir <- job_path(root, id)
      tryCatch({
        snapshot <- catalogue(dir)
        dispatch("job", snapshot)
        state <<- snapshot$state
        if (state == "running") {
          shiny::invalidateLater(160, session)
        } else if (!is.null(workers[[id]]) && !workers[[id]]$is_alive()) {
          workers[[id]] <- NULL
        }
      }, error = function(e) message_user(conditionMessage(e)))
    })
    shiny::observe({
      shiny::invalidateLater(2000,session)
      id <- shiny::isolate(current())
      if (is.null(id) || !identical(seen$id,id)) return()
      dir <- job_path(root,id)
      files <- watch_files(dir)
      if (identical(files,seen$files)) return()
      # A running job already reports its own progress. A finished one is final,
      # and sending it again would replace a source or text in use.
      if (!state %in% c("running","complete") && !identical(files$job,seen$files$job)) tick(shiny::isolate(tick())+1L)
      # If the review cannot be read now, look again on the next pass. The
      # next action in this window reports a lasting problem.
      tryCatch({
        counts <- seen$counts
        if (!identical(files$saved,seen$files$saved) && job_status(dir)$state=="complete") {
          counts <- watch_counts(dir)
          if (!identical(counts,seen$counts)) dispatch("elsewhere",watch_update(dir,seen$counts,counts))
        }
        seen <<- list(id=id,files=files,counts=counts)
      },error=function(e) NULL)
    })
  }
}

reviewr_app <- function(root) {
  root <- private_dir(root)
  recovery <- workspace_recovery(root)
  folder <- basename(dirname(root))
  if (!nzchar(Sys.which("sqlite3"))) stop("Install the SQLite command line shell first.")
  workers <- new.env(parent = emptyenv())
  ui <- shiny::tagList(
    shiny::tags$head(
      shiny::tags$title(if (is.null(recovery)) "reviewr | Evidence workspace" else "Recovered copy | reviewr"),
      if (!is.null(recovery)) shiny::tags$meta(name="reviewr-recovery",content=recovery$id),
      if (identical(root,normalizePath("~/Documents/reviewr-projects",mustWork=FALSE)))
        shiny::tags$meta(name="reviewr-workspace",
          content=paste0("reviewr-default-projects",getOption("reviewr.installation",""))),
      shiny::tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
      shiny::includeCSS(assets("app", "reviewr.css")),
      shiny::includeCSS(assets("app", "writing.css")),
      shiny::includeCSS(assets("app", "context.css")),
      shiny::includeCSS(assets("app", "runs.css")),
      shiny::includeCSS(assets("app", "map.css")),
      shiny::includeCSS(assets("app", "provider.css")),
      shiny::includeCSS(assets("app", "library.css")),
      shiny::includeCSS(assets("app", "patch.css"))
    ),
    if (!is.null(recovery)) shiny::tags$div(id="recovered",role="note",
      shiny::tags$strong("Recovered copy",
        if (grepl(workspace_pattern(),folder)) paste("\u00b7",workspace_date(folder))),
      shiny::tags$div("Changes stay in this copy.")),
    shiny::includeHTML(assets("app", "workspace.html")),
    shiny::tags$div(style = "display:none",
      shiny::downloadLink("exportDownload","Download ZIP"),
      shiny::downloadLink("writingDownload","Download manuscript"),
      shiny::downloadLink("patchDownload","Download reviewed patch"),
      shiny::fileInput("papers", "Papers", multiple = TRUE, accept = c(".pdf", ".txt")),
      shiny::fileInput("originalFile","Restore the original source",accept=c(".pdf",".txt")),
      shiny::fileInput("legacyFile", "Import a reader database copy", accept = ".sqlite3"),
      shiny::fileInput("codingFile", "Read a saved coding result", accept = ".json")),
    shiny::includeScript(assets("app", "provider.js")),
    shiny::includeScript(assets("app", "controls.js")),
    shiny::includeScript(assets("app", "map.js")),
    shiny::includeScript(assets("app", "patch.js")),
    shiny::includeScript(assets("app", "runs.js")),
    shiny::includeScript(assets("app", "library.js")),
    shiny::includeScript(assets("app", "tools.js")),
    shiny::includeScript(assets("app", "queue.js")),
    shiny::includeScript(assets("app", "reading.js")),
    shiny::includeScript(assets("app", "workflow.js")),
    shiny::includeScript(assets("app", "intake.js")),
    shiny::includeScript(assets("app", "start.js")),
    shiny::includeScript(assets("app", "context.js")),
    shiny::includeScript(assets("app", "writing.js")),
    shiny::includeScript(assets("app", "reviewr.js"))
  )
  # Another page could frame the app and place its own controls over it.
  framed <- function(req) isTRUE(tolower(req[["HTTP_SEC_FETCH_DEST"]]) %in% c("iframe","frame","embed","object","fencedframe"))
  page <- function(req) if (local_request(req) && !framed(req)) ui else
    shiny::httpResponse(403L,"text/plain","Open reviewr at its own local address.")
  shiny::shinyApp(ui = page, server = reviewr_server(root, workers))
}

run_reviewr <- function(root = file.path(path.expand("~"), "Documents", "reviewr-projects"),
                        port = 8776L, launch.browser = TRUE) {
  old <- options(shiny.maxRequestSize = 61 * 1024^2)
  on.exit(options(old))
  root <- private_dir(root)
  if (!nzchar(Sys.which("sqlite3"))) stop("Install the SQLite command line shell first.")
  workspace_recovery(root)
  project_lock(root,shiny::runApp(reviewr_app(root),port=port,host="127.0.0.1",
                                  launch.browser=launch.browser),server=TRUE)
}
