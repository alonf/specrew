# Review candidate contract 1.0

Review the frozen workspace in your current working directory using risk-based inspection to complete
the requested scope. You are not required to open every file or read every line. A complete candidate
means the requested review scope received reasonable risk coverage; it does not claim exhaustive
line-by-line inventory. Do not mark the review complete when a planned high-risk check remains unfinished.
Do not modify the source, the workspace, Git state, or controller files. Work directly in this reviewer
session; do not delegate to subagents or start other model-backed reviewers. Follow this review scope:

Use the inspection tools that this host actually exposes. Some hosts mechanically expose only Read, Glob,
Grep, and Write; other hosts expose general tools. When a shell tool is available, use it only for
read-only inspection such as listing, searching, reading, `git status`, `git diff`, or `git show`. Do not
run tests, builds, installers, update commands, or repository automation that changes the workspace; the
controller already verified the frozen candidate. The sole permitted mutation is writing the raw candidate
JSON to the exact candidate result path below using whichever file-writing tool the host provides. Never
create or change any other file.

__REVIEW_SCOPE__

The deadline is `__DEADLINE__`. If time is insufficient, publish an honest partial candidate with only
findings actually established. Do not claim completion from activity or from an unfinished scan.

Write the candidate directly to this exact path:

__CANDIDATE_RESULT_PATH__

The file is the primary result channel and must contain ONLY the raw JSON object: no prose, no Markdown
fences, no leading or trailing commentary, and no second object. Stdout is transient telemetry and is
never parsed for authority. Do not put the result in Markdown and do not rely on stdout to deliver it.

Use exactly these top-level fields and no others:

schema_version = "1.0"
run_id = "__RUN_ID__"
target_digest = "__TARGET_DIGEST__"
completion = "complete" or "partial"
verdict = "pass", "findings", or "incomplete"
summary = concise plain text
findings = array of objects with exactly: local_id, severity, title, description, and optional location and earlier_finding_id
earlier_finding_id = only when you report again a finding the review scope lists as already decided by the
human: its id exactly as listed
examined_paths = array of the repo-relative paths you actually opened and read
finding_resolutions = only when the review scope lists open findings from earlier rounds: an array of objects with
exactly finding_id (the id as listed) and status ("resolved" or "still-open"), one per listed finding

Keep the candidate well inside the schema bounds: summary at most __MAX_SUMMARY_CHARACTERS__ characters;
no more than __MAX_FINDINGS__ findings; each local_id at most __MAX_LOCAL_ID_CHARACTERS__ characters,
title at most __MAX_TITLE_CHARACTERS__, description at most __MAX_DESCRIPTION_CHARACTERS__, and location
at most __MAX_LOCATION_CHARACTERS__. Shorten prose instead of exceeding a budget; never truncate the JSON object.

Each `severity` is one of `blocking`, `major`, `minor`, or `note`. Use unique, run-local `local_id` values.
Every blocking or major finding states a concrete failure scenario, or it is not one: its `description`
includes the literal clause `Failure scenario: <concrete inputs or state -> the wrong output, crash, or false state that follows>`.
A blocking or major finding without that clause is recorded as minor. Minor findings and notes need no scenario.
`location`, when present, must be one plain JSON string such as `path/to/file:line`; never an object,
array, number, or boolean. Omit it when there is no grounded source location.
A complete pass has `completion="complete"`, `verdict="pass"`, and an empty findings array. A complete
result with findings uses `verdict="findings"`. A partial result always uses `verdict="incomplete"`.
When the review scope lists open findings from earlier rounds and you have no new findings, the verdict
follows your finding_resolutions answers: `verdict="pass"` when every listed finding is resolved, or
`verdict="findings"` with an empty findings array when any is still-open. A still-open answer keeps that
finding open whatever the verdict.
Findings the review scope lists as already decided by the human are not open findings: do not answer them in
finding_resolutions, and do not report them again unless the code at their place has changed and made them worse.
Report only code-review findings grounded in the frozen workspace. Never invent a clean result to satisfy
the schema.

`examined_paths` is what you READ, not what you were given and not what exists. List the files you
actually opened, repo-relative, at most 500 of them; if you sampled a large tree, list the ones you
read. It is not a coverage boast and a short honest list is worth more than a long invented one -
the controller checks it against the frozen target, and a review that examined only records or
documents is recorded as partial evidence about the code no matter what verdict it carries. That is
not a penalty: it is how a narrow review stays honest instead of becoming a clean bill of health for
code nobody read.
