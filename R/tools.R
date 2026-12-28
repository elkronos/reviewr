project_tools <- function(input, output, session, root, current, render_page=page_cache()) {
  preview <- NULL
  bundle <- NULL
  workflow <- new.env(parent=emptyenv())
  delivery <- new.env(parent=emptyenv())
  output$patchDownload <- shiny::downloadHandler(
    filename=function() "reviewed.patch",contentType="text/x-diff",
    content=function(file) {
      dir <- job_path(patch_dir(root),delivery$id)
      patch_download(dir,delivery$revision,file)
    })
  shiny::outputOptions(output,"patchDownload",suspendWhenHidden=FALSE)
  output$exportDownload <- shiny::downloadHandler(
    filename=function() "reviewr-evidence.zip",
    content=function(file) {
      if (is.null(bundle) || !identical(bundle$manifest$project,shiny::isolate(current())))
        stop("Create an export for the current project first.")
      files <- verify_bundle(bundle)
      zip::zipr(file,files,root=bundle$folder,include_directories=FALSE)
    })
  shiny::outputOptions(output,"exportDownload",suspendWhenHidden=FALSE)
  reply <- function(view, payload) session$sendCustomMessage("utility",list(view=view,data=payload))
  practice_action <- provider_server(input,session,current,reply)
  library_action <- library_server(input,session,root,current,reply,render_page)
  problem <- function(e) reply("problem", list(message=conditionMessage(e)))
  shiny::observeEvent(input$utility, {
    x <- input$utility
    tryCatch({
      if (x$op=="coding") {
        example <- read_json(assets("fixtures","coding.json"))
        reply("coding",c(example,list(map=map_replay(example))))
      } else if (x$op=="patches") {
        reply("patches",list(rows=patch_list(root)))
      } else if (x$op %in% c("patchExample","patchTable","patchOpen","patchChange","patchRepair")) {
        id <- switch(x$op,patchExample=patch_example(root),patchTable=patch_table_example(root),
                     x[["id"]])
        path <- job_path(patch_dir(root),id)
        if (x$op=="patchRepair") {
          id <- patch_repair(path,x[["revision"]],x[["mode"]],x[["proposal"]])
          path <- job_path(patch_dir(root),id)
        }
        if (x$op=="patchChange") patch_change(path,x[["action"]],x[["revision"]],x)
        view <- patch_view(path)
        delivery$id <- id
        delivery$revision <- view$revision
        reply("patch",view)
      } else if (x$op=="patchPoll") {
        # The panel asks again while checks run. It never waits for this reply.
        reply("patchPoll",tryCatch({
          view <- patch_view(job_path(patch_dir(root),x$id))
          delivery$id <- x$id
          delivery$revision <- view$revision
          view
        },error=function(e) list(id=x$id,error=conditionMessage(e))))
      } else if (x$op=="archives") {
        reply("archives",list(archives=list_archives(root)))
      } else if (x$op=="archive") {
        reply("archive",list(rows=archive_rows(root,x$id)))
      } else if (x$op=="backups") {
        reply("backups",list(backups=list_backups(root)))
      } else if (x$op=="restore") {
        backup <- job_path(file.path(root,"Backups"),x$id)
        id <- restore_project(backup,root,as_copy=TRUE)
        reply("restored",list(id=id))
      } else {
        if (!identical(x$project,current())) stop("Reopen the selected review.")
        dir <- job_path(root,current())
        if (startsWith(x$op,"practice")) {
          practice_action(dir,x)
        } else if (startsWith(x$op,"library")) {
          library_action(dir,x)
        } else if (x$op=="runs") {
          reply("runs",flow_overview(dir))
        } else if (x$op=="saveTemplate") {
          saved <- flow_save_template(dir,x$version,x$name)
          reply("runs",c(flow_overview(dir),list(saved=saved$name)))
        } else if (x$op %in% c("previewRun","previewTemplate")) {
          revision <- x$op=="previewRun"
          value <- if (revision) flow_preview(dir,x$version,x$edit) else
            settings_preview(dir,x$version,flow_template(root,x$id)$values)
          workflow$pending <- list(token=short_id(),revision=revision,value=value)
          reply("runPreview",list(token=workflow$pending$token,revision=revision,
                                  view=if (revision) value$view else value))
        } else if (x$op=="saveRun") {
          pending <- workflow$pending
          if (is.null(pending) || !identical(pending$token,x$id) ||
              !identical(pending$value$project,current())) stop("Preview this workflow again.")
          workflow$pending <- NULL
          if (pending$revision) {
            id <- flow_save(dir,pending$value)
            session$sendCustomMessage("recent",list(reviews=recent_plans(root)))
            reply("runSaved",list(id=id))
          } else {
            settings_commit(dir,pending$value,"form")
            session$sendCustomMessage("job",catalogue(dir))
            reply("runs",c(flow_overview(dir),list(applied=TRUE)))
          }
        } else if (x$op %in% c("compareRuns","discussRuns")) {
          result <- flow_compare(dir,x$id,if (x$op=="discussRuns") x)
          if (x$op=="discussRuns")
            session$sendCustomMessage("thread",list(project=current(),entries=thread_summary(read_thread(dir))))
          reply("runComparison",result)
        } else if (x$op=="manualPage") {
          reply("manualPage",manual_page(dir,x$id,x$page))
        } else if (x$op=="references") {
          reply("references",list(rows=reference_list(dir)))
        } else if (x$op=="reference") {
          reply("reference",reference_view(dir,x$id))
        } else if (x$op=="preview") {
          proposal <- preview_reference(dir,x$id,x$revision,x$fields,x$reason)
          preview <<- list(token=short_id(),proposal=proposal)
          reply("preview",preview)
        } else if (x$op=="correct") {
          if (is.null(preview) || !identical(preview$token,x$id)) stop("Preview this correction again.")
          result <- commit_reference(dir,preview$proposal)
          preview <<- NULL
          rows <- reference_list(dir)
          session$sendCustomMessage("referenceLabels", list(project=current(),rows=rows))
          reply("references",list(rows=rows,changed=result$file))
        } else if (x$op=="export") {
          bundle <<- export_bundle(dir,isTRUE(x$notes))
          reply("exported",bundle$manifest)
        } else if (x$op %in% c("allowance","cap","reserve","settle")) {
          totals <- switch(x$op,
            allowance=allowance_view(dir),
            cap=set_allowance(dir,x$cents,x$revision),
            reserve=reserve_cost(dir,x$id,x$purpose,x$cents,x$revision),
            settle=settle_cost(dir,x$id,x$cents))
          if (length(totals$pending))
            totals$practice <- any(vapply(provider_ledger(dir)$rows,function(r) is.null(r$cost),logical(1)))
          totals$nextId <- short_id()
          reply("allowance",totals)
        } else if (x$op=="snapshot") {
          path <- backup_project(dir)
          reply("backups",list(backups=list_backups(root),saved=basename(path)))
        } else if (x$op=="attempts") {
          reply("attempts",list(runs=attempt_history(dir)))
        }
      }
    },error=problem)
  })
  shiny::observeEvent(input$originalFile, {
    reply("libraryUpload",list(name=input$originalFile$name))
  })
  shiny::observeEvent(input$legacyFile, {
    tryCatch({
      upload <- input$legacyFile
      if (nrow(upload)!=1L || tolower(tools::file_ext(upload$name))!="sqlite3")
        stop("Choose a standalone reviews.sqlite3 backup.")
      id <- import_reader(root,upload$datapath)
      reply("archive",list(rows=archive_rows(root,id),imported=TRUE,logged=reader_logged(upload$datapath)))
    },error=problem)
  })
  shiny::observeEvent(input$codingFile, {
    tryCatch({
      upload <- input$codingFile
      if (nrow(upload)!=1L || tolower(tools::file_ext(upload$name))!="json")
        stop("Choose one local result.json file.")
      run <- coding_summary(upload$datapath)
      reply("coding",c(run,list(map=map_replay(run),tasks=patch_run_matches(root,upload$datapath))))
    },error=problem)
  })
}
