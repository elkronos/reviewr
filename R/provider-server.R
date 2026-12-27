provider_screen <- function(dir,vault,result=NULL) {
  ledger <- provider_ledger(dir)
  connected <- tryCatch(provider_check(dir,vault),error=function(e) FALSE)
  view <- ledger$budget
  view$nextId <- short_id()
  # Local screens show only safe receipt fields. Selected text and the
  # session credential are never included in the durable budget history.
  recent <- lapply(rev(ledger$rows),function(r) {
    row <- r[c("request","purpose","attempt","state","cost","amount","ceiling","created")]
    if (r$state=="timeout") row$receipt <- provider_charge(r$amount)
    row
  })
  pending <- Filter(function(r) is.null(r$cost),recent)
  list(project=basename(dir),budget=view,connected=connected,retry=!is.null(vault$retry),
       records=utils::head(recent,10L),hold=if (length(pending)) pending[[1L]],result=result)
}

provider_server <- function(input,session,current,reply) {
  vault <- provider_session()
  session$onSessionEnded(function() provider_revoke(vault))
  shiny::observeEvent(current(),provider_revoke(vault),ignoreNULL=FALSE,priority=20)
  shiny::observeEvent(input$closeRehearsal,{ vault$ticket <- NULL })
  function(dir,x) {
    op <- x[["op"]]
    if (op=="practiceSelect") {
      provider_check(dir,vault)
      vault$ticket <- NULL
      reply("practiceSelect",list(rows=unname(provider_choices(dir)),prices=list(
        review=provider_price("review"),chat=provider_price("chat"))))
    } else if (op %in% c("practicePreview","practiceRetry")) {
      reply("practicePreview",provider_preview(dir,vault,x,op=="practiceRetry"))
    } else {
      result <- NULL
      if (op=="practiceBegin") provider_connect(dir,vault)
      if (op=="practiceRevoke") {
        provider_revoke(vault)
        result <- list(state="revoked")
      }
      if (op=="practiceDecide") result <- provider_decide(dir,vault,x[["id"]],x[["consent"]])
      if (op=="practiceResolve") {
        provider_reconcile(dir,x[["id"]],x[["cents"]])
        result <- list(state="reconciled")
      }
      vault$ticket <- NULL
      reply("practice",provider_screen(dir,vault,result))
    }
  }
}
