# Parse the same YAML that GitHub reads. A skipped, replaced or optional
# application check must not leave a green required job.
require "yaml"

def required(ok, reason)
  raise ArgumentError, reason unless ok
end

def verify(workflow)
  expected={"push"=>{"branches"=>["main"]}, "pull_request"=>{"branches"=>["main"]},
            "workflow_dispatch"=>nil, "merge_group"=>{"types"=>["checks_requested"]}}
  required(workflow["on"]==expected, "Check every application change")
  required(workflow["permissions"]=={"contents"=>"read"}, "Use read-only checkout")
  required(!workflow.key?("concurrency"), "Do not replace pending runs")
  job=workflow.fetch("jobs").fetch("application")
  required((job.keys-%w[name runs-on timeout-minutes defaults env steps]).empty?, "An optional job cannot certify the build")
  runner=%q!${{ contains(fromJSON('["2","4","6","8","10"]'), github.run_attempt) && 'macos-latest' || 'macos-26-intel' }}!
  required(job["runs-on"]==runner && job["timeout-minutes"]==120, "Keep both Mac pools and the full check budget")
  required(job.dig("defaults","run")=={"shell"=>"bash","working-directory"=>"reviewr"}, "Check the app workspace")
  required(job.dig("env","CI_BASE").to_s.include?("pull_request.base.sha") &&
           job.dig("env","CI_BASE").include?("github.event.before"), "A comparison base is missing")
  steps=job.fetch("steps")
  required(steps.size==8, "Inspect the complete job sequence")
  steps.each_with_index do |step,i|
    allowed=%w[name with uses run]
    allowed << "if" if i==7
    required((step.keys-allowed).empty?, "Every required step must run and pass")
  end
  [0,2].each do |index|
    required(steps[index]["uses"].to_s.match?(/\Aactions\/checkout@[a-f0-9]{40}\z/), "Pin checkout")
    settings=steps[index]["with"]
    required(settings["fetch-depth"]==0 && settings["persist-credentials"]==false, "Require history without saved credentials")
  end
  required(steps[0]["with"].keys.sort==%w[fetch-depth path persist-credentials] &&
           steps[0]["with"]["path"]=="reviewr", "Do not override the tested revision")
  required(steps[1]["run"].lines.map(&:strip)==["set -euo pipefail","ruby dev/ci/check-workflow.rb",
    "node dev/ci/check.mjs preflight"], "Run preflight before installing dependencies")
  sha=File.readlines("dev/ci/engines.txt").last.split.last
  required(steps[2].dig("with","repository")=="elkronos/harnessr" &&
           steps[2].dig("with","path")=="harnessr" && steps[2].dig("with","ref")==sha, "Wrong harnessr source")
  required(steps[3]["uses"].to_s.start_with?("r-lib/actions/setup-r@") &&
           steps[3].dig("with","r-version")=="4.6.1", "Check the native R version")
  required(steps[4]["run"]=='Rscript --vanilla dev/ci/dependencies.R --download "$RUNNER_TEMP/dependencies"',
           "Keep downloads in setup")
  required(steps[5]["run"]=='bash dev/ci/run.sh ../harnessr "$RUNNER_TEMP/dependencies" "$RUNNER_TEMP/results"',
           "Run the paired check")
  required(steps[6]["run"]=='node dev/ci/check.mjs report "$RUNNER_TEMP/results" >> "$GITHUB_STEP_SUMMARY"',
           "Re-verify both configurations")
  required(steps[7]["if"]=="failure()" && steps[7]["run"]=='node dev/ci/check.mjs diagnose "$RUNNER_TEMP/results"',
           "Keep diagnostics separate")
end

source=File.read(".github/workflows/application.yml")
verify(YAML.safe_load(source))
failures=[
  proc { |w,s| w["on"]["push"]["paths"]=["site/**"] },
  proc { |w,s| w["on"].delete("pull_request") },
  proc { |w,s| w["concurrency"]={"cancel-in-progress"=>true} },
  proc { |w,s| w["permissions"]["contents"]="write" },
  proc { |w,s| w["jobs"]["application"]["if"]="false" },
  proc { |w,s| w["jobs"]["application"]["runs-on"]="macos-latest" },
  proc { |w,s| w["jobs"]["application"]["timeout-minutes"]=15 },
  proc { |w,s| s[0]["with"]["persist-credentials"]=true },
  proc { |w,s| s[2]["with"]["ref"]="main" },
  proc { |w,s| s[5]["continue-on-error"]=true },
  proc { |w,s| s[5]["run"]+=" || true" },
  proc { |w,s| s[6]["if"]="false" },
  proc { |w,s| s.delete_at(6) }
]
failures.each do |change|
  workflow=YAML.safe_load(source)
  change.call(workflow,workflow.dig("jobs","application","steps"))
  begin
    verify(workflow)
  rescue ArgumentError
    next
  end
  abort "An incomplete workflow passed"
end
puts "PASS  application workflow and #{failures.length} rejected regressions"

recovery=YAML.safe_load(File.read(".github/workflows/recover-application.yml"))
required(recovery["on"]=={"workflow_run"=>{"workflows"=>["Application CI"],"types"=>["completed"]},
  "schedule"=>[{"cron"=>"13,43 * * * *"}]}, "Check completion and missed events")
required(recovery["permissions"]=={"actions"=>"write","checks"=>"read","contents"=>"read",
  "pull-requests"=>"read"}, "Limit permissions to reading metadata and retrying jobs")
required(recovery["jobs"].keys==["recover"],"Use one recovery job")
steps=recovery.dig("jobs","recover","steps")
required(steps.size==1 && steps[0]["shell"]=="python" && steps[0]["env"]=={"GH_TOKEN"=>"${{ github.token }}"} &&
  !steps[0].key?("uses") && !steps[0]["run"].include?("${{"), "Never run triggering code in recovery")
IO.popen(["python3","-I","dev/ci/check-recovery.py"],"w"){|io| io.write(steps[0].fetch("run"))}
required($?.success?,"Recovery fixtures failed")
