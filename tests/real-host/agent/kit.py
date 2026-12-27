"""What an agent part may do: run a script, write a file, use a skill, speak."""
import datetime
import hashlib
import re

SCRIPTS = ".specify/extensions/specrew-speckit/scripts"


# Steps that go around a known defect. A run lists the ones it used, so a green result never hides one.
# An optional one is off unless the run asks for it: without it, the walk itself proves the fix.
WORKAROUNDS = {
    "review-block": {"covers": "nothing before the sign-off shows the agent the independent-review block", "optional": False},
    "review-notes": {"covers": "the sign-off accepts a review record that still holds the scaffold's task notes", "optional": False},
    "retro-pending-drafts": {"covers": "207 D-6: the retro scaffold's .pending files count as changed source", "optional": True},
}


# The scripted agent can build two features in one project, one after the other. The second is the first in other words.
SECOND = {
    "001-greet": "002-farewell", "(001)": "(002)", "Hello": "Goodbye",
    "Greeting": "Farewell", "greeting": "farewell", "greet": "farewell",
}


class Agent:
    def __init__(self, project, module, scripts_folder, records, model, allowed=()):
        self.project = project
        self.root = project.as_posix()
        self.module = module.as_posix()
        self.records = records
        self.model = model
        self.allowed = set(allowed)
        self.used = []
        self.second = any(path.name.startswith("002-") for path in project.glob("specs/*"))
        self.today = datetime.date.today().isoformat()
        self._scripts_folder = scripts_folder
        scripts_folder.mkdir(parents=True, exist_ok=True)

    @property
    def feature(self):
        return self.records.expand("{feature}")

    @property
    def ref(self):
        return self.feature.split("/")[-1]

    def tell(self, text):
        """The agent's own words and file contents, for the feature at hand. Never for what Specrew printed or wrote."""
        if self.second:
            for first, other in SECOND.items():
                text = text.replace(first, other)
        return text

    @property
    def iteration(self):
        return f"{self.feature}/iterations/001"

    def work_around(self, name):
        """True when the part may take the step. The run's result then lists it."""
        if WORKAROUNDS[name]["optional"] and name not in self.allowed:
            return False
        if name not in self.used:
            self.used.append(name)
        return True

    # Actions. The first argument names the step, so a case can expect its exit state.
    def script(self, step, name, arguments=""):
        return {"step": step, "run": f"pwsh -NoProfile -File {SCRIPTS}/{name}.ps1 {arguments}".strip()}

    def powershell(self, step, code):
        """The host's shell is Bash, so PowerShell code goes into a file outside the project."""
        file = self._scripts_folder / f"{hashlib.sha256(code.encode()).hexdigest()[:10]}.ps1"
        file.write_text(code, encoding="utf-8")
        return {"step": step, "run": f"pwsh -NoProfile -File '{file.as_posix()}'"}

    def specrew(self, step, arguments):
        return {"step": step, "run": f"pwsh -NoProfile -File '{self.module}/scripts/specrew.ps1' {arguments}"}

    def write(self, path, content, step="write"):
        return {"step": step, "write": f"{self.root}/{path}", "content": content}

    def commit(self, message):
        return {"step": "commit", "run": f"git add -A && git commit -q -m '{self.tell(message)}'"}

    def sync(self, stage, iteration=None):
        number = f" -IterationNumber {iteration}" if iteration else ""
        return self.script("sync", "sync-boundary-state", f"-ProjectPath . -BoundaryType {stage} -FeatureRef {self.ref}{number}")

    def governance(self):
        return self.script("governance", "validate-governance", f"-ProjectPath . -IterationPath {self.iteration}")

    def end(self, kind="conversational", extra=""):
        return self.script("turn-end", "declare-turn-end", f"-Kind {kind} -Token {self.model.token} {extra}")

    def read(self, path):
        return (self.project / path).read_text(encoding="utf-8-sig")

    def link(self, path):
        return f"file:///{self.root}/{path}"

    def stop_for_approval(self, summary, did, why, review, following, prompt):
        """Declares the boundary stop and shows the packet, with the block Specrew returns at its end."""
        summary, did, why, following, prompt = (self.tell(text) for text in (summary, did, why, following, prompt))
        declared = yield self.end("boundary", f"-Summary '{summary}'")
        files = "\n".join(f"- {self.link(self.tell(path))} - {self.tell(note)}" for path, note in review)
        yield say(
            f"## What I Just Did\n\n{did}\n\n## Why I Stopped\n\n{why}\n\n## What Needs Your Review\n\n{files}\n\n"
            f"## What Happens Next\n\n{following}\n\n## Discussion Prompts\n\n1. {prompt}\n\n"
            f"## What I Need From You\n\nI recommend approving.\n\n{declared.text}"
        )

    def in_flight(self, pending, summary, words):
        yield self.end("in-flight", f"-Pending '{pending}' -Summary '{self.tell(summary)}'")
        yield say(self.tell(words))


def say(text):
    return {"say": text}


def skill(name):
    return {"step": "skill", "skill": name}


def workshop_marker(result):
    """The question marker Specrew prints. The agent repeats it under its question."""
    found = re.search(r"Workshop question:[^\n]*\n<!--[^\n]*-->", result.text)
    return found.group(0) if found else ""
