"""Exercise the actual recovery step with local fixtures. No network or checkout."""
import subprocess
import sys
import contextlib
import io
from unittest.mock import patch

workflow = {"__name__": "fixture"}
with patch("subprocess.check_output", side_effect=AssertionError("Unexpected call")):
    exec(compile(sys.stdin.read(), "recover-application.yml", "exec"), workflow)

missing = "The job was not acquired by Runner of type hosted even after multiple attempts"
lost = "The hosted runner lost communication with the server."
count = 0


def check(expect, *, event="push", scheduled=False, stale=False, status="completed",
          result="cancelled", note=missing, steps=(), attempt=1, pool="macos-26-intel",
          race=False, other=False, closed=False, multiple=False):
    global count
    count += 1
    run = dict(id=40, path=".github/workflows/application.yml", event=event,
               head_sha="a" * 40, head_branch="main", pull_requests=[dict(number=9)],
               status=status, conclusion=result, run_attempt=attempt)
    if event == "merge_group":
        run["head_branch"] = "gh-readonly-queue/main/pr-9"
    job = dict(id=80, labels=[pool], name="Full application checks",
               conclusion=result, steps=[dict(conclusion=c) for c in steps])
    writes = []
    base = "actions/runs/40"
    revision = "b" * 40 if stale else run["head_sha"]

    def api(path, method="GET"):
        if method == "POST":
            assert path == base + "/rerun-failed-jobs"
            writes.append(path)
            if race:
                raise subprocess.CalledProcessError(1, "fixture")
            return
        assert method == "GET"
        if path == base:
            return dict(run, run_attempt=attempt + int(other or (race and bool(writes))))
        if path == base + "/attempts/" + str(attempt) + "/jobs":
            return {"jobs": [job, job] if multiple else [job]}
        if path == "check-runs/80/annotations":
            return [dict(annotation_level="failure", message=note)]
        if path == "pulls/9":
            return dict(state="closed" if closed else "open", head=dict(sha=revision))
        if path in ("branches/main", "branches/gh-readonly-queue%2Fmain%2Fpr-9"):
            return dict(commit=dict(sha=revision))
        if path == "actions/workflows/application.yml/runs?branch=main&event=push&head_sha=" + revision + "&per_page=1":
            return dict(workflow_runs=[run])
        raise AssertionError(path)

    with contextlib.redirect_stdout(io.StringIO()):
        workflow["recover"]({} if scheduled else dict(workflow_run=run), api)
    assert len(writes) == int(expect), count


check(True)
check(True, scheduled=True)
check(True, attempt=2, pool="macos-latest")
check(True, result="failure", note=lost, steps=["success", None])
check(True, result="timed_out", note="", steps=["success", "cancelled"])
check(True, note="The job exceeded the maximum execution time of 120 minutes.", steps=["cancelled"])
check(False, note="Test timeout", steps=["failure"])
check(True, race=True)
check(True, event="pull_request")
check(True, event="merge_group")
check(False, note="The operation was canceled.")
check(False, result="failure", note="Test failed", steps=["failure"])
check(False, result="failure", note=lost, steps=["failure"])
check(False, result="success")
check(False, result="timed_out", note="", attempt=2)
check(False, stale=True)
check(False, event="pull_request", stale=True)
check(False, event="pull_request", closed=True)
check(False, status="in_progress")
check(False, other=True)
check(False, multiple=True)
check(False, attempt=5, scheduled=True)
check(False, pool="self-hosted")
print("PASS", count, "runner recovery cases")
