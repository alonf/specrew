"""Runs one case, or a named set of cases, against a packed Specrew module on the real host. See README.md."""
import argparse
import dataclasses
import datetime
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import traceback

from agent.kit import WORKAROUNDS, Agent
from agent.parts import PARTS
from fake_model import FakeModel
from project import HERE, MODEL_KEY, RunRoot, SafetyError, driver_code, driver_identity, machine_state, real_installs
from records import ITEMS, Records
from terminal import Terminal, TurnTimeout, UnknownScreen

HELD, FAILED, BAD_CASE, UNKNOWN_SCREEN, UNSAFE, CHANGED, TIMEOUT, DRIVER_ERROR, REFUSED = range(9)
STAGES = [
    "specify", "clarify", "plan", "tasks", "before-implement",
    "review-signoff", "retro", "iteration-closeout", "feature-closeout",
]
# A line that opens with one of these can carry authority, so it is never written out in a case file.
AUTHORITY = re.compile(r"(?i)^\s*(approved?|advance|defer|drop|fix finding|override|raise|reset)\b")
CASE_FOLDERS = [HERE / "cases"]
DRIVER = driver_identity()  # read once, as the code is loaded: a later edit must not change what a result claims
CODE = driver_code()
HOST = ["claude", "--permission-mode", "default", "--allowedTools", "Bash", "Write", "Edit", "Skill"]


class BadCase(Exception):
    pass


class Refused(Exception):
    """The walk would not be safe, or would not prove what it says. No host was started."""


class NoOffer(Exception):
    """The product did not offer exactly one line that fits. Nothing is typed."""


def find_case(name):
    found = [path for folder in CASE_FOLDERS for path in folder.rglob(f"{name}.json")]
    if len(found) != 1:
        raise BadCase(f"{len(found)} case files named {name}")
    return found[0]


def cases_of_set(name):
    """The listed cases and every case in the listed folders. A folder that is missing or empty is an error, never a smaller set.
    Each case of a folder in `covers` must be in the set or in `separate`, the cases that need a command of their own: none can be forgotten."""
    path = HERE / "sets" / f"{name}.json"
    if not path.is_file():
        raise BadCase(f"no set {name}")
    chosen = json.loads(path.read_text(encoding="utf-8"))
    names = list(chosen.get("cases", []))
    for wanted in chosen.get("folders", []):
        found = sorted(p.stem for folder in CASE_FOLDERS for p in (folder / wanted).glob("*.json"))
        if not found:
            raise BadCase(f"set {name}: no cases in folder {wanted}")
        names += found
    separate = [entry["case"] for entry in chosen.get("separate", [])]
    for wanted in chosen.get("covers", []):
        found = {p.stem for folder in CASE_FOLDERS for p in (folder / wanted).glob("*.json")}
        if not found:
            raise BadCase(f"set {name}: no cases in folder {wanted}")
        forgotten = sorted(found - {*names, *separate})
        if forgotten:
            raise BadCase(f"set {name}: {', '.join(forgotten)} is in folder {wanted}, and neither in the set nor among its separate commands")
    for entry in chosen.get("separate", []):
        print(f"set {name}: {entry['case']} is not in this run. It must be green too: {entry['run']}")
    return names


def wrong_start(cases, set_name, earlier):
    """Why this earlier module is not the version that a case or the set names, or None. A green under another version's name proves nothing."""
    wanted = [(case["id"], case["start"]["from_version"]) for case in cases if "from_version" in case.get("start", {})]
    if set_name:
        chosen = json.loads((HERE / "sets" / f"{set_name}.json").read_text(encoding="utf-8"))
        wanted += [(f"set {set_name}", chosen["from_version"])] if "from_version" in chosen else []
    for name, version in wanted:
        found = earlier.version if earlier else "no earlier module"
        if found != version:
            return f"{name} starts from {version}, and --from-module gives {found}"
    return None


def is_pattern(text):
    try:
        return isinstance(text, str) and bool(re.compile(text))
    except re.error:
        return False


def expectation_fault(expect):
    """What is misspelled in an expectation, or None."""
    if set(expect) - ITEMS:
        return "unknown expectation"
    for name, wanted in expect.get("steps", {}).items():
        if not wanted or set(wanted) - {"exit", "says"} or not is_pattern(wanted.get("says", "")):
            return f"step {name}: needs exit, or says with a regular expression, or both"
    wanted = expect.get("governance", {"exit": 0})
    if type(wanted.get("exit")) is not int or set(wanted) - {"exit", "keep_output"} or type(wanted.get("keep_output", True)) is not bool:
        return "governance: needs exit as a number, and keep_output only as true or false"
    for pattern, wanted in expect.get("count", {}).items():
        if type(wanted) is not int or ".." in pattern or pattern.startswith("/") or ":" in pattern:
            return f"count {pattern}: needs a number, and a pattern inside the project"
    for name, wanted in expect.get("files", {}).items():
        if not wanted or set(wanted) - {"exists", "absent", "min_bytes", "says"}:
            return f"files {name}: needs exists, absent, min_bytes or says"
        if "says" in wanted and not (wanted["says"] and is_pattern(wanted["says"])):
            return f"files {name}: says needs a regular expression"
    for wanted in expect.get("json", []):
        if set(wanted) != {"file", "key", "equals"}:
            return "json: needs file, key and equals"
    for wanted in expect.get("jsonl", []):
        if "file" not in wanted or not {"count", "added", "last"} & set(wanted) or set(wanted) - {"file", "list", "match", "count", "added", "last"}:
            return "jsonl: needs file, and count, added or last"
    return None


def load_case(name):
    path = find_case(name)
    case = json.loads(path.read_text(encoding="utf-8"))

    def need(condition, message):
        if not condition:
            raise BadCase(f"{name}: {message}")

    need(case.get("schema") == 1, "schema must be 1")
    need(case.get("id") == name, "id must match the file name")
    need(not set(case) - {"schema", "id", "about", "start", "turns", "end"}, "unknown key")
    start = case.get("start", {})
    need(start.get("from") in ("new", "case"), "start.from must be new or case")
    need("module" not in start or (start["from"], start["module"]) == ("case", "earlier"), "start.module can only be earlier, on a stored start")
    need("update" not in start or (start["update"] is True and start.get("module") == "earlier"), "start.update needs a project of the earlier module")
    need("from_version" not in start or (isinstance(start["from_version"], str) and start.get("module") == "earlier"), "start.from_version needs a project of the earlier module")
    need("keeps_review" not in start or (start["keeps_review"] is True and start.get("update")), "start.keeps_review needs an update")
    need(start["from"] == "new" or (start.get("case") and start.get("after")), "a stored start needs case and after")
    need(case.get("turns"), "no turns")
    seen = set()
    for turn in case["turns"]:
        label = turn.get("id", "?")
        need(label not in seen and re.fullmatch(r"[a-z0-9-]+", label), f"turn id {label} is missing, repeated or not plain")
        seen.add(label)
        need(not set(turn) - {"id", "say", "approve", "with", "early", "offered", "defer", "reviewer", "agent", "expect", "timeout"}, f"{label}: unknown key")
        need(sum(key in turn for key in ("say", "approve", "offered", "defer")) == 1, f"{label}: needs exactly one of say, approve, offered, defer")
        need("say" not in turn or not AUTHORITY.match(turn["say"]), f"{label}: this line can carry authority; use approve or offered")
        offered = turn.get("offered", {"step": 1, "pattern": ""})
        need(("step" in offered) != ("file" in offered) and "pattern" in offered, f"{label}: offered needs pattern, and step or file")
        for value in offered.get("fill", {}).values():
            need(isinstance(value, str) or (set(value) == {"pattern"} and is_pattern(value["pattern"])), f"{label}: fill needs a text or a pattern")
        need("offered" not in turn or "file" in offered or turn is not case["turns"][0], f"{label}: no step has run in this case yet, so none has offered a line")
        defer = turn.get("defer", {"step": "x", "finding": "x", "to": "x"})
        plain = set(defer) == {"step", "finding", "to"} and all(isinstance(value, str) and re.fullmatch(r"[^\n<>]+", value) for value in defer.values())
        need(plain, f"{label}: defer needs step, finding and to, each one line of text")
        need("defer" not in turn or turn is not case["turns"][0], f"{label}: no step has run in this case yet, so none has listed a finding")
        need("approve" not in turn or turn["approve"] in STAGES, f"{label}: unknown stage")
        need("\n" not in turn.get("say", "") + turn.get("with", ""), f"{label}: one line only")
        for part in parts_of(turn):
            need(part in PARTS, f"{label}: no agent part {part}")
        fault = reviewer_fault(turn.get("reviewer", {})) or expectation_fault(turn.get("expect", {}))
        need(not fault, f"{label}: {fault}")
    fault = expectation_fault(case.get("end", {}))
    need(not fault, f"end: {fault}")
    return case


def content_of(case):
    return hashlib.sha256(json.dumps(case, sort_keys=True).encode()).hexdigest()[:12]


def reviewer_fault(reviewer):
    """What is misspelled in what the scripted reviewer reports, or None."""
    if set(reviewer) - {"findings", "earlier"} or not isinstance(reviewer.get("findings", []), list):
        return "reviewer: knows only findings, a list, and earlier"
    if reviewer.get("earlier", "resolved") not in ("resolved", "still-open"):
        return "reviewer: earlier is resolved or still-open"
    return None


def parts_of(turn):
    names = turn.get("agent", [])
    return [names] if isinstance(names, str) else names


def offered_line(offered, records, outputs):
    """The one line the product itself offered, with its <placeholders> filled in."""
    if "step" in offered:
        if offered["step"] not in outputs:
            raise NoOffer(f"step {offered['step']} has no output in this run")
        text = outputs[offered["step"]].text
    else:
        text = records.path(offered["file"]).read_text(encoding="utf-8-sig")
    found = sorted({match.group(0).strip() for match in re.finditer(offered["pattern"], text)})
    if len(found) != 1:
        raise NoOffer(f"{len(found)} offered lines fit the pattern: {found}")
    line = found[0]
    for name, value in offered.get("fill", {}).items():
        if f"<{name}>" not in line:
            raise NoOffer(f"the offered line has no <{name}>: {line}")
        if isinstance(value, dict):  # an id that only the product knows
            values = sorted({match.group(0) for match in re.finditer(value["pattern"], text)})
            if len(values) != 1:
                raise NoOffer(f"{len(values)} values fit the pattern for <{name}>: {values}")
            value = values[0]
        line = line.replace(f"<{name}>", value)
    if re.search(r"<[^>]+>", line) or "\n" in line:
        raise NoOffer(f"the offered line still has a placeholder or a line break: {line}")
    return line


def deferral_line(wanted, outputs):
    """The deferral of the one finding with this title in the product's list, for a stop that lists findings but offers no line for them."""
    if wanted["step"] not in outputs:
        raise NoOffer(f"step {wanted['step']} has no output in this run")
    listed = rf"(?m)^\s*- (finding-[0-9a-f]{{16}}) \([a-z]+\) {re.escape(wanted['finding'])} at "
    found = sorted(set(re.findall(listed, outputs[wanted["step"]].text)))
    if len(found) != 1:
        raise NoOffer(f"{len(found)} listed findings have the title {wanted['finding']!r}: {found}")
    return f"defer finding {found[0]} to {wanted['to']}"


def line_of(turn, records, outputs):
    if "say" in turn:
        return turn["say"]
    if "defer" in turn:
        return deferral_line(turn["defer"], outputs)
    if "offered" in turn:
        return offered_line(turn["offered"], records, outputs)
    return " ".join(filter(None, ["approved for " + turn["approve"], turn.get("with")]))


@dataclasses.dataclass(frozen=True)
class Module:
    """A packed module in the run root, with the workarounds that it needs. They belong to this module: another one in the run never gets them."""

    path: pathlib.Path
    content: str
    version: str
    build: str | None
    allowed: tuple

    def facts(self):
        return {"version": self.version, "build": self.build, "content": self.content}


def packed(root, source, allowed=()):
    path, content = root.module(source)
    manifest = (path / "Specrew.psd1").read_text(encoding="utf-8-sig")
    field = lambda name: (re.search(rf"(?m)^\s*{name}\s*=\s*['\"]([^'\"]*)['\"]", manifest) or [None, ""])[1]
    version = "-".join(filter(None, [field("ModuleVersion"), field("Prerelease")]))
    stamp = path / "build-stamp.json"
    build = json.loads(stamp.read_text(encoding="utf-8-sig")).get("commit") if stamp.is_file() else None
    return Module(path, content, version, build, tuple(allowed))


def tell_apart(module, earlier):
    """Two packs can carry one version, so the build and the content must differ."""
    if module.content == earlier.content or (module.build and module.build == earlier.build):
        raise BadCase("--module and --from-module are the same module")


class InstallsChanged(Exception):
    """The update reached the real npm or uv folders, outside the private home."""


class UpdateFailed(Exception):
    """The candidate's update did not end well. That is a finding about the module, not a fault of the driver."""


class Walk:
    def __init__(self, root, module, folder, earlier=None, run=None, fresh=False):
        """`earlier` is the module that made the project, for a case that starts with "module": "earlier".
        A `fresh` walk starts only from projects that the same `run` made."""
        self.root = root
        self.run_name, self.fresh, self.earlier_project = run or folder.as_posix(), fresh, None
        self.update_record, self.asked_before, self.logged = None, 0, 0
        self.stored_review = None  # the review files of the earlier module, just before the update
        self.module, self.earlier = module, earlier
        self.folder = folder
        self.folder.mkdir(parents=True)
        self.log = open(folder / "log.jsonl", "w", encoding="utf-8")
        self.records = Records(root.project)

    def event(self, kind, **data):
        self.log.write(json.dumps({"t": round(time.time(), 2), "kind": kind, **data}) + "\n")
        self.log.flush()

    def identity(self):
        """What was walked, and where: enough to tell which driver and package a result belongs to."""
        env = self.root.environment(self.module.path, "http://127.0.0.1:9")
        host = subprocess.run([shutil.which(HOST[0]), "--version"], cwd=self.root.path, env=env, capture_output=True, text=True).stdout.strip()
        offset = datetime.datetime.now().astimezone().strftime("%z")
        return {"driver": DRIVER, "module": self.module.facts(), "host": host, "utc_offset": offset}

    def hook_times(self, since):
        """The host records each hook's duration in its conversation file."""
        times = []
        for file in self.root.home.glob(".claude/projects/**/*.jsonl"):
            for line in file.read_text(encoding="utf-8").splitlines():
                attached = json.loads(line).get("attachment") or {}
                if str(attached.get("type", "")).startswith("hook") and attached.get("durationMs") is not None:
                    times.append((attached.get("hookEvent"), attached["type"], attached["durationMs"]))
        return times[since:], len(times)

    def blocked(self):
        """Logs what the stand-ins were asked since the last look, and returns all of it for this run."""
        asked = self.root.asked()[self.asked_before:]
        for entry in asked[self.logged:]:
            self.event("blocked", **entry)
        self.logged = len(asked)
        return asked

    def agent(self, model):
        return Agent(self.root.project, self.module.path, self.root.path / "agent-scripts", self.records, model, self.module.allowed)

    def check_authority(self):
        """Without campaign authority, Specrew's stop hook can start a review through WMI: outside the job, the private home and the stand-ins."""
        mode = self.root.review_authority(self.module.path, self.root.environment(self.module.path, "http://127.0.0.1:9"))
        if mode != "campaign":
            raise Refused(
                f"review authority in this module is {mode or 'not set'}, not campaign: a review could then run outside the walk, "
                "with the real home, and could start the real Codex"
            )

    def detached(self):
        """The records of detached reviews that are new or changed since the case began."""
        if self.reviews_before is None:
            return []
        return sorted(name for name, content in self.root.detached_reviews().items() if self.reviews_before.get(name) != content)

    def keep(self, case, turn, used):
        """Saves the project after a turn, with a note of who made it."""
        made = self.earlier_project or {"module": self.module.facts(), "workarounds": [], "earlier_module": None}
        inherited = made["workarounds"]
        self.root.save(self.module.content, case["id"], turn, {
            "driver": DRIVER,
            "code": CODE,
            "module": self.module.facts(),
            "earlier_module": made["earlier_module"] or (made["module"] if made["module"] != self.module.facts() else None),
            "case_content": content_of(case),
            "workarounds": sorted({*inherited, *used}),
            "run": self.run_name,
            "made": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        })

    def misfit(self, note, case, maker):
        """Why a saved project must not stand for a walk of today, or None."""
        if not note:
            return "does not say who made it"
        if note["code"] != CODE:
            return "was made by another version of the driver"
        if note["module"] != maker.facts():
            return "was made by another build of the module"
        if note["case_content"] != content_of(case):
            return "was made by another version of the case"
        allowed = set(maker.allowed)
        if note["earlier_module"]:
            if not self.earlier or note["earlier_module"] != self.earlier.facts():
                return "began with another earlier module"
            allowed |= set(self.earlier.allowed)
        extra = [name for name in note["workarounds"] if WORKAROUNDS[name]["optional"] and name not in allowed]
        return f"used the workaround {', '.join(extra)}, which this run does not allow" if extra else None

    def prepare(self, case, loose=False):
        """Leaves the live folder at the case's start, and returns True when a host conversation is to be continued."""
        start = case["start"]
        if start["from"] == "new":
            began = time.time()
            env = self.root.environment(self.module.path, "http://127.0.0.1:9")
            text = self.root.create(self.module.path, env)[-3000:]
            self.event("init", seconds=round(time.time() - began, 1), text=text)
            self.blocked()
            return False
        maker = self.earlier if start.get("module") == "earlier" else self.module
        if maker is None:
            raise BadCase("this case starts from a project of an earlier module, and the run names none")
        place = (maker.content, start["case"], start["after"])
        earlier, walked = load_case(start["case"]), False
        if not self.root.saved(*place).exists() or (self.fresh and self.root.note(*place).get("run") != self.run_name):
            print(f"  walking {start['case']} to {start['after']} first")
            walked = True
            if start["after"] not in [t["id"] for t in earlier["turns"]]:
                raise BadCase(f"{start['case']} has no turn {start['after']}")
            result = Walk(self.root, maker, self.folder / "earlier", self.earlier, self.run_name, self.fresh).run(earlier, until=start["after"])
            if result["exit"]:
                raise RuntimeError(f"the earlier case ended with {result['exit']}")
        note = self.root.note(*place)
        misfit = self.misfit(note, earlier, maker)
        if misfit and not loose:
            raise Refused(f"the saved project of {start['case']} after {start['after']} {misfit}; add --fresh to walk it again")
        if misfit:
            print(f"  the saved project {misfit}; this result is only partial")
        self.earlier_project = {
            "case": start["case"], "after": start["after"], "walked": walked, "driver": note.get("driver"), "made": note.get("made"),
            "module": note.get("module"), "earlier_module": note.get("earlier_module"), "workarounds": note.get("workarounds", []),
        }
        print(f"  starts from {start['case']} after {start['after']}, made with {maker.version} ({(maker.build or 'no build stamp')[:9]})")
        for name in self.earlier_project["workarounds"]:
            print(f"  that project worked around {name}: {WORKAROUNDS[name]['covers']}")
        self.root.restore(*place)
        self.root.check()
        for change in start.get("change", []):
            self.change(change)
        if start.get("commit"):
            env = self.root.environment(self.module.path, "http://127.0.0.1:9")
            self.root.commit("the state this case starts from", env)
        if start.get("update"):
            self.update()
            return False
        return True

    def update(self):
        """The candidate's own update between two host sessions: a running host keeps the module it was started with."""
        env = self.root.environment(self.module.path, "http://127.0.0.1:9")
        self.root.check()
        self.root.check_stand_ins(env)
        named = self.root.names_module(self.module.path, env)
        self.update_record = {"exit": None, "seconds": None, "changed_files": None, "only_line_endings": None, "real_installs": None, "candidate_in": named, "output": ""}
        wrong = [name for name, held in named.items() if not held]
        if wrong:
            raise Refused(f"{' and '.join(wrong)} does not lead to the candidate, so the update could run the earlier module")
        self.root.commit("the state before the update", env)
        self.stored_review = self.root.review_store()
        before = real_installs()
        began = time.time()
        done = self.root.specrew(self.module.path, "update", env)
        seconds = round(time.time() - began, 1)
        after = real_installs()
        said = done.stdout + done.stderr
        (self.folder / "update.txt").write_text(said, encoding="utf-8")
        self.update_record.update(exit=done.returncode, seconds=seconds, output=said[-3000:])
        self.blocked()
        changes = [f"before {line}" for line in sorted(set(before) - set(after))] + [f"after  {line}" for line in sorted(set(after) - set(before))]
        versions = [line.removeprefix("version ") for line in after if line.startswith("version ")]
        self.update_record["real_installs"] = {
            "files": len([line for line in after if line.startswith("file ")]), "versions": versions, "changes": len(changes),
        }
        if changes:
            (self.folder / "installs-changes.txt").write_text("\n".join(changes), encoding="utf-8")
            raise InstallsChanged("the real npm or uv folders changed during the update; installs-changes.txt has the lines")
        self.update_record["changed_files"], self.update_record["only_line_endings"] = self.root.commit("the update", env)
        self.event("update", **self.update_record)
        print(f"  updated the project: exit {done.returncode}, {self.update_record['seconds']} s, {self.update_record['changed_files']} files changed; {self.update_record['real_installs']['files']} files of the real installs unchanged")
        if done.returncode:
            raise UpdateFailed(f"the update ended with {done.returncode}")

    def check_stored_review(self, must_keep):
        """After the update and the new conversation's start: is each stored review file of the earlier module still there, byte for byte?"""
        if self.stored_review is None:
            return
        now = self.root.review_store()
        lost = sorted(name for name, content in self.stored_review.items() if now.get(name) != content)
        self.update_record["review_store"] = {"files": len(self.stored_review), "changed_or_gone": lost, "new": len(set(now) - set(self.stored_review))}
        self.event("review-store", **self.update_record["review_store"])
        if must_keep and (lost or not self.stored_review):
            raise UpdateFailed(f"the update did not keep the stored review: {', '.join(lost) or 'there was none before it'}")
        if must_keep:
            print(f"  the {len(self.stored_review)} files of the stored review are unchanged")

    def change(self, change):
        name = change.get("write") or change.get("delete") or change.get("json")
        path = self.records.path(name)
        if "write" in change:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(change["text"], encoding="utf-8", newline="\n")
        elif "delete" in change:
            path.unlink()
        else:
            value = json.loads(path.read_text(encoding="utf-8-sig"))
            for dotted, new in change["set"].items():
                *parents, leaf = dotted.split(".")
                target = value
                for key in parents:
                    target = target[int(key)] if isinstance(target, list) else target[key]
                target[int(leaf) if isinstance(target, list) else leaf] = new
            path.write_text(json.dumps(value, indent=2), encoding="utf-8", newline="\n")

    def run(self, case, until=None, after=None):
        """`after` continues a case from its own saved turn. That is for work on a case; its result is marked partial."""
        original = case
        if after:
            place = [t["id"] for t in case["turns"]].index(after) + 1
            case = {**case, "start": {"from": "case", "case": case["id"], "after": after}, "turns": case["turns"][place:]}
        result = {"case": case["id"], **self.identity(), "partial": bool(until or after), "turns": [], "exit": HELD}
        self.asked_before, self.logged, left_before = len(self.root.asked()), 0, len(self.root.left)
        model = terminal = agent = self.reviews_before = None
        try:
            self.check_authority()
            resume = self.prepare(case, loose=bool(after))
            self.reviews_before = self.root.detached_reviews()
            model = FakeModel(self.event)
            env = self.root.environment(self.module.path, model.url)
            self.root.check()
            self.root.check_stand_ins(env)
            terminal = Terminal(HOST + (["--continue"] if resume else []), str(self.root.project), env, self.event)
            terminal.wait_first_prompt()
            self.check_stored_review(case["start"].get("keeps_review", False))
            agent = self.agent(model)
            _, hooks = self.hook_times(0)
            for turn in case["turns"]:
                entry, hooks = self.turn(turn, terminal, model, agent, env, hooks)
                result["turns"].append(entry)
                bad = [c for c in entry["checks"] if not c["held"]]
                print(f"  {'held  ' if not bad else 'FAILED'} {turn['id']}  {entry['seconds']} s")
                for check in bad:
                    print(f"         {check['item']}: expected {check['expected']!r}, found {check['found']!r}")
                if bad:
                    result["exit"] = FAILED
                if bad or self.detached():
                    break
                self.keep(original, turn["id"], agent.used)
                if turn["id"] == until:
                    break
            result["left_cleanly"] = terminal.close()
            if not result["exit"] and not self.detached() and not until and case.get("end"):
                governance = lambda: self.root.governance(env)
                result["end"] = self.records.check(case["end"], {}, self.records.before(case["end"]), governance)
                for check in [c for c in result["end"] if not c["held"]]:
                    result["exit"] = FAILED
                    print(f"  FAILED end  {check['item']}: expected {check['expected']!r}, found {check['found']!r}")
        except (UnknownScreen, TurnTimeout, SafetyError, BadCase, NoOffer, Refused, UpdateFailed, InstallsChanged) as error:
            codes = {
                UnknownScreen: UNKNOWN_SCREEN, TurnTimeout: TIMEOUT, SafetyError: UNSAFE, BadCase: BAD_CASE, NoOffer: FAILED, Refused: REFUSED,
                UpdateFailed: FAILED, InstallsChanged: CHANGED,
            }
            result["exit"], result["stopped"] = codes[type(error)], str(error)
            if terminal:
                (self.folder / "last-screen.txt").write_text(terminal.text(), encoding="utf-8")
            print(f"  STOPPED: {error}")
        except Exception as error:  # a fault of the driver must still end in a result and the machine check
            result["exit"], result["stopped"] = DRIVER_ERROR, f"{type(error).__name__}: {error}"
            self.event("driver-error", trace=traceback.format_exc())
            print(f"  DRIVER ERROR: {str(error)[:1500]}")
        finally:
            result["workarounds"] = {name: WORKAROUNDS[name]["covers"] for name in (agent.used if agent else [])}
            if terminal:
                self.root.left += terminal.stop()
            if model:
                model.close()
            result["earlier_module"] = self.earlier.facts() if self.earlier else None
            result["earlier_project"] = self.earlier_project
            result["update"] = self.update_record
            result["blocked"] = self.blocked()
            result["left_running"] = self.root.left[left_before:]
            result["detached_reviews"] = self.detached()
            if result["detached_reviews"]:
                result["exit"] = CHANGED
                print("  UNSAFE: Specrew started a detached review. It runs outside the walk, with the real home and the real PATH.")
        (self.folder / "result.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
        return result

    def turn(self, turn, terminal, model, agent, env, hooks):
        expect = turn.get("expect", {})
        self.root.check()
        if "approve" in turn and not turn.get("early") and self.records.pending() != turn["approve"]:
            found = self.records.pending()
            check = {"item": "pending before the approval", "expected": turn["approve"], "found": found, "held": False}
            return {"id": turn["id"], "seconds": 0, "checks": [check]}, hooks
        before = self.records.before(expect)
        model.begin_turn([PARTS[name](agent) for name in parts_of(turn)])
        model.findings = turn.get("reviewer", {}).get("findings", [])
        model.earlier = turn.get("reviewer", {}).get("earlier")
        line = line_of(turn, self.records, model.outputs)
        self.event("line", turn=turn["id"], line=line)
        began = time.time()
        terminal.type_line(line)
        terminal.wait_turn(model.finished, turn.get("timeout", 420))
        seconds = round(time.time() - began, 1)
        checks = self.records.check(expect, model.steps, before, lambda: self.root.governance(env))
        if model.failure():
            checks.insert(0, {"item": "agent part", "expected": "no error", "found": model.failure(), "held": False})
        times, hooks = self.hook_times(hooks)
        self.blocked()
        entry = {
            "id": turn["id"],
            "seconds": seconds,
            "line": line,
            "requests": model.requests,
            "stop_blocks": model.stop_blocks,
            "steps": {name: step.exit for name, step in model.steps.items()},
            "slowest_hook": max(times, key=lambda t: t[2], default=None),
            "checks": checks,
        }
        self.event("turn", **entry)
        return entry, hooks


def main():
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--module", required=True, help="folder of the packed module, the one that holds Specrew.psd1")
    parser.add_argument("--case", action="append", default=[])
    parser.add_argument("--set", help="a named set from sets/")
    parser.add_argument("--cases", action="append", default=[], help="one more folder of cases")
    parser.add_argument("--after", help="continue one case after this saved turn; never a release result")
    optional = [name for name, entry in WORKAROUNDS.items() if entry["optional"]]
    parser.add_argument("--work-around", action="append", default=[], choices=optional, help="step around a defect that this module still has")
    parser.add_argument("--from-module", help="the packed module that made the project, for a case that starts with an earlier module")
    parser.add_argument("--from-work-around", action="append", default=[], choices=optional, help="the same as --work-around, for --from-module only")
    parser.add_argument("--fresh", action="store_true", help="walk earlier cases again instead of using their saved projects; a set always does")
    parser.add_argument("--root", default=str(pathlib.Path(tempfile.gettempdir()) / "srh"), help="the run root; keep it short")
    parser.add_argument("--real-model", action="store_true", help="not built yet: use the real service and the key, which cost money")
    options = parser.parse_args()
    if options.real_model:
        if not os.environ.get(MODEL_KEY):
            print(f"A real-model walk needs {MODEL_KEY}, which this shell does not have: run tests/support/set-real-host-model-key.ps1 yourself, then open a new shell.")
        else:
            print("A real-model walk is not built yet, so nothing was started. tests/real-host/WORK-ITEM.md lists what is missing.")
        return BAD_CASE
    CASE_FOLDERS.extend(pathlib.Path(folder).resolve() for folder in options.cases)
    try:
        names = options.case + (cases_of_set(options.set) if options.set else [])
        cases = [load_case(name) for name in names]
        if not cases:
            raise BadCase("name a case or a set")
        if options.after and (len(cases) != 1 or options.after not in [t["id"] for t in cases[0]["turns"]]):
            raise BadCase("--after needs one case and one of its turns")
        if options.from_work_around and not options.from_module:
            raise BadCase("--from-work-around needs --from-module")
        root = RunRoot(options.root)
        module = packed(root, options.module, options.work_around)
        earlier = packed(root, options.from_module, options.from_work_around) if options.from_module else None
        if earlier:
            tell_apart(module, earlier)
        wrong = wrong_start(cases, options.set, earlier)
        if wrong:
            raise BadCase(wrong)
    except (BadCase, SafetyError) as error:
        print(error)
        return BAD_CASE if isinstance(error, BadCase) else UNSAFE
    before = machine_state()
    print(f"driver {(DRIVER['commit'] or 'without a commit')[:9]}{'' if DRIVER['committed'] else ', NOT AS COMMITTED'}; content {DRIVER['content']}")
    worst, left = HELD, 0
    folder = root.path / "runs" / time.strftime("%Y%m%d-%H%M%S")
    for case in cases:
        print(f"{case['id']}")
        result = Walk(root, module, folder / case["id"], earlier, run=folder.name, fresh=options.fresh or bool(options.set)).run(case, after=options.after)
        calls = [" ".join([entry["program"], *entry["arguments"]]) for entry in result["blocked"]]
        for call in dict.fromkeys(calls):
            print(f"  blocked {call} (x{calls.count(call)})")
        programs = [entry["program"] for entry in result["left_running"]]
        for program in dict.fromkeys(programs):
            print(f"  left running {program} (x{programs.count(program)})")
        left += len(programs)
        for name, covers in result["workarounds"].items():
            print(f"  worked around {name}: {covers}")
        worst = worst or result["exit"]
    after = machine_state()
    changed = sorted(set(before) ^ set(after))
    if changed:
        (folder / "machine-changes.txt").write_text("\n".join(changed), encoding="utf-8")
        print("THE MACHINE CHANGED during the run: see machine-changes.txt")
        worst = CHANGED
    print(f"exit {worst}; {left} program{'' if left == 1 else 's'} left running; machine state {'CHANGED' if changed else 'unchanged'} ({len(before)} items); {folder}")
    return worst


if __name__ == "__main__":
    sys.exit(main())
