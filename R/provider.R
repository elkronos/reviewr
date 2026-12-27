# Both adapters use the built-in mock model. Prices are fictional integer
# cents per attempt, independent of the package's zero-cost mock usage.
provider_price <- function(purpose) {
  maximum <- switch(provider_choice(purpose,c("review","chat")),review=8L,chat=4L)
  list(tariff="practice-1",model="mock-model",destination="Local harnessr mock",
       maximum=maximum,usual=provider_charge(maximum))
}

provider_charge <- function(maximum) as.integer(maximum*3L/4L)

provider_session <- function() {
  vault <- new.env(parent=emptyenv())
  vault$clock <- as.numeric(Sys.time())
  vault
}

provider_revoke <- function(vault) {
  vault$ticket <- vault$credential <- vault$project <- vault$retry <- NULL
  invisible(NULL)
}

provider_connect <- function(dir,vault) {
  provider_revoke(vault)
  vault$clock <- as.numeric(Sys.time())
  vault$expires <- vault$clock+600
  vault$project <- check_plan(dir)$id
  vault$credential <- paste0("rv-test-",short_id())
  invisible(TRUE)
}

provider_check <- function(dir,vault,until=vault$expires) {
  force(vault)
  now <- as.numeric(Sys.time())
  if (!identical(vault$project,basename(dir)) || is.null(vault$credential) ||
      now<vault$clock || now>=vault$expires || now>=until) {
    provider_revoke(vault)
    stop("This test session expired or was revoked. Start a new session.")
  }
  vault$clock <- now
  invisible(TRUE)
}

provider_plan <- function(dir,x,run,request) {
  purpose <- provider_choice(x[["purpose"]],c("review","chat"))
  scenario <- provider_choice(x[["scenario"]],c("success","failure","timeout","price"))
  price <- provider_price(purpose)
  ledger <- provider_ledger(dir)
  budget <- ledger$budget
  ceiling <- whole_cents(x[["ceiling"]],TRUE)
  selection <- provider_scope(dir,purpose,x[["selected"]])
  scope <- provider_digest(list(purpose=purpose,model=price$model,selected=x[["selected"]],
                                messages=selection$messages))
  prev <- ledger$runs[[run]]
  if (!is.null(prev) && (!identical(prev$state,"failed") || !identical(prev$project,basename(dir)) ||
      !identical(prev$scope,scope) || !identical(prev$ceiling,ceiling) ||
      !identical(prev$tariff,price$tariff))) stop("The retry scope or price changed. Start a new request.")
  spent <- if (is.null(prev)) 0L else prev$spent
  if (spent+price$maximum>ceiling) stop("The maximum would exceed this run's limit, including retries.")
  if (budget$blocked || price$maximum>budget$remaining)
    stop("Resolve any pending cost and check the remaining project limit.")
  list(project=basename(dir),home=basename(ledger$home),request=request,run=run,
       attempt=if (is.null(prev)) 1L else prev$attempt+1L,purpose=purpose,scenario=scenario,
       price=price,ceiling=ceiling,spent=spent,scope=scope,selection=selection,
       budget=budget[c("cap","revision","spent","remaining","requests")])
}

provider_preview <- function(dir,vault,x=NULL,retry=FALSE) {
  provider_check(dir,vault)
  vault$ticket <- NULL
  if (retry) {
    if (is.null(vault$retry)) stop("No confirmed failure is available for retry.")
    run <- vault$retry$run
    x <- vault$retry$selection
    x$scenario <- "success"
  } else {
    run <- short_id()
    x <- x[c("purpose","scenario","ceiling","selected")]
  }
  plan <- provider_plan(dir,x,run,short_id())
  until <- min(vault$clock+120,vault$expires)
  vault$ticket <- list(plan=plan,input=x,until=until,credential=vault$credential)
  c(plan[c("request","attempt","purpose","scenario","price","ceiling","spent","selection","budget")],
    list(validSeconds=floor(until-vault$clock)))
}

# A governor applies independently of the rehearsal ledger. No provider URL,
# model setting, user-supplied client or external retry path exists here.
provider_mock <- function(messages,price,scenario) {
  client <- harnessr::hr_mock_client(if (scenario=="failure") "RETRY" else "OK")
  governor <- harnessr::hr_governor(max_calls=1L,max_cost_usd=price$maximum/100,
    max_output_tokens=16L,allowed_models="mock-model",allow_unpriced=FALSE)
  trace <- harnessr::hr_trace(governor=governor)
  on.exit(client$reset(),add=TRUE)
  result <- harnessr::hr_call(client,messages,model="mock-model",trace=trace,
                            max_output=16L,label="offline rehearsal")
  if (!isTRUE(result$ok) || trace$calls!=1L || length(client$calls())!=1L)
    stop("The mock did not return a usable receipt.")
  if (scenario=="timeout") return(list(state="timeout",cost=NULL))
  if (identical(result$text,"RETRY")) return(list(state="failed",cost=1L))
  if (!identical(result$text,"OK")) stop("The mock reply could not be confirmed.")
  list(state="complete",cost=price$usual)
}

provider_decide <- function(dir,vault,id,consent) {
  ticket <- vault$ticket
  if (is.null(ticket) || !identical(ticket$plan$request,id))
    stop("Preview the request in this session first.")
  vault$ticket <- NULL
  if (!isTRUE(consent)) return(list(state="denied"))
  p <- ticket$plan
  check <- function() {
    provider_check(dir,vault,ticket$until)
    if (!identical(vault$credential,ticket$credential)) stop("The test session changed.")
    fresh <- provider_price(p$purpose)
    if (p$scenario=="price") fresh$maximum <- fresh$maximum+1L
    if (!identical(fresh,p$price)) stop("Price changed. No request sent. Preview the new terms.")
  }
  check()
  home <- allowance_home(dir)
  project_lock(home,{
    check()
    if (!identical(provider_plan(dir,ticket$input,p$run,id),p))
      stop("The selection, allowance or run changed. Preview again.")
    provider_reserve(home,p)
    tryCatch({
      check()
      scope <- provider_scope(dir,p$purpose,ticket$input$selected)
      if (!identical(scope,p$selection)) stop("Selection changed.")
      check()
    },error=function(e) {
      provider_receipt(home,id,"cancelled",0L)
      stop("The approval or evidence changed. No request sent.")
    })
    # A crash or an unrecognized reply after this point leaves a durable hold.
    vault$retry <- NULL
    receipt <- tryCatch(provider_mock(scope$messages,p$price,p$scenario),
      error=function(e) stop("No confirmed receipt. Check the held request before continuing."))
    provider_receipt(home,id,receipt$state,receipt$cost)
    if (receipt$state=="failed") vault$retry <- list(run=p$run,selection=ticket$input)
    c(receipt,list(request=id,purpose=p$purpose,attempt=p$attempt))
  })
}
