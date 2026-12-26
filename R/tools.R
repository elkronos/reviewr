project_tools <- function(input, session, root, current) {
  reply <- function(view, payload) session$sendCustomMessage("utility",list(view=view,data=payload))
  problem <- function(e) reply("problem", list(message=conditionMessage(e)))
  shiny::observeEvent(input$utility, {
    x <- input$utility
    tryCatch({
      if (x$op=="coding") {
        reply("coding",read_json(assets("fixtures","coding.json")))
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
        if (x$op=="snapshot") {
          path <- backup_project(dir)
          reply("backups",list(backups=list_backups(root),saved=basename(path)))
        } else if (x$op=="attempts") {
          reply("attempts",list(runs=attempt_history(dir)))
        }
      }
    },error=problem)
  })
  shiny::observeEvent(input$legacyFile, {
    tryCatch({
      upload <- input$legacyFile
      if (nrow(upload)!=1L || tolower(tools::file_ext(upload$name))!="sqlite3")
        stop("Choose a standalone reviews.sqlite3 backup.")
      id <- import_reader(root,upload$datapath)
      reply("archive",list(rows=archive_rows(root,id),imported=TRUE))
    },error=problem)
  })
  shiny::observeEvent(input$codingFile, {
    tryCatch({
      upload <- input$codingFile
      if (nrow(upload)!=1L || tolower(tools::file_ext(upload$name))!="json")
        stop("Choose one local result.json file.")
      reply("coding",coding_summary(upload$datapath))
    },error=problem)
  })
}
