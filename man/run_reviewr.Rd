\name{run_reviewr}
\alias{run_reviewr}
\title{Open a local review workspace}
\usage{
run_reviewr(root = file.path(path.expand("~"), "Documents", "reviewr-projects"),
  port = 8776L, launch.browser = TRUE)
}
\arguments{
\item{root}{Private folder for local project files and review records.}
\item{port}{Local port for the Shiny session.}
\item{launch.browser}{Whether to open the local URL.}
}
\description{Open a local workspace for checking evidence, editing manuscripts,
correcting metadata and inspecting workflows and code changes. The server
listens on the loopback interface and reserves the projects folder until
it exits. Close an earlier server before switching versions. Workflows use
local documents and scripted clients. No provider key is needed.}
\value{The result of \code{shiny::runApp()} when the server exits.}
\examples{
if (interactive()) run_reviewr()
}
