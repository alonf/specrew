"""Expectations on stored records, files and exit states. Never on the agent's words or the screen."""
import hashlib
import json
import re

ITEMS = {"pending", "last_authorized", "history", "approval", "steps", "files", "json", "jsonl", "unchanged", "governance", "count"}


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def one_line(text):
    """Printed text without the line breaks and the margin that PowerShell's error report puts into a sentence."""
    return re.sub(r"\s*\n(?:\s*\d*\s*\|)?\s*", " ", text)


def at(value, dotted):
    for key in dotted.split("."):
        value = value[int(key)] if isinstance(value, list) else value.get(key)
        if value is None:
            return None
    return value


class Records:
    def __init__(self, project):
        self.project = project

    def enforcement(self):
        path = self.project / ".specrew" / "start-context.json"
        return (read_json(path).get("boundary_enforcement") or {}) if path.exists() else {}

    def pending(self):
        return self.enforcement().get("pending_next_boundary") or None

    def approvals(self):
        return self.enforcement().get("verdict_history") or []

    def expand(self, text):
        """{feature} and {iteration} stand for the project's newest feature and iteration folders."""
        for name, pattern in (("{iteration}", "specs/*/iterations/*"), ("{feature}", "specs/*")):
            if name in text:
                found = sorted(p for p in self.project.glob(pattern) if p.is_dir())
                if not found:
                    raise FileNotFoundError(f"{name} does not exist yet")
                text = text.replace(name, found[-1].relative_to(self.project).as_posix())
        return text

    def path(self, text):
        path = (self.project / self.expand(text)).resolve()
        if self.project.resolve() not in path.parents:
            raise ValueError(f"path outside the project: {text}")
        return path

    def fingerprint(self, name):
        if name == "history":
            return json.dumps(self.approvals(), sort_keys=True)
        path = self.path(name)
        return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None

    def matching(self, wanted):
        """The records of a JSON-lines file, or of a list in a JSON file, that carry the wanted values."""
        path = self.path(wanted["file"])
        if not path.exists():
            return []
        if "list" in wanted:
            rows = at(read_json(path), wanted["list"]) or []
        else:
            rows = [json.loads(line) for line in path.read_text(encoding="utf-8-sig").splitlines() if line.strip()]
        return [row for row in rows if all(at(row, key) == value for key, value in wanted.get("match", {}).items())]

    def before(self, expect):
        seen = {name: self.fingerprint(name) for name in expect.get("unchanged", [])}
        seen["jsonl"] = [len(self.matching(wanted)) for wanted in expect.get("jsonl", [])]
        return seen

    def check(self, expect, steps, before, governance):
        """Returns one entry for each expectation: what was expected, what was found, and whether it held."""
        out = []

        def add(item, expected, found, held=None):
            out.append({"item": item, "expected": expected, "found": found, "held": expected == found if held is None else held})

        if "pending" in expect:
            add("pending", expect["pending"], self.pending())
        if "last_authorized" in expect:
            add("last_authorized", expect["last_authorized"], self.enforcement().get("last_authorized_boundary"))
        if "history" in expect:
            add("history", expect["history"], [a["to_boundary"] for a in self.approvals()])
        if "approval" in expect:
            newest = (self.approvals() or [{}])[-1]
            fields = {"boundary": "to_boundary", "host": "host_kind", "source": "evidence_source"}
            for name, value in expect["approval"].items():
                if name == "contains":
                    text = newest.get("verdict_text", "")
                    add("approval contains", value, text, value in text)
                else:
                    add(f"approval {name}", value, newest.get(fields[name]))
        for name, wanted in expect.get("steps", {}).items():
            found = steps[name].exit if name in steps else None
            text = one_line(steps[name].text) if name in steps else ""
            if "exit" in wanted:
                held = found is not None and (found != 0 if wanted["exit"] == "nonzero" else found == wanted["exit"])
                add(f"step {name}", wanted["exit"], found, held)
                if not held:
                    out[-1]["output"] = text[-3000:]
            if "says" in wanted:
                add(f"step {name} says", wanted["says"], text[-3000:], bool(re.search(wanted["says"], text)))
        for name, wanted in expect.get("files", {}).items():
            path = self.path(name)
            if "exists" in wanted:
                add(f"file {name}", wanted["exists"], path.exists())
            if "absent" in wanted:
                add(f"file {name} absent", wanted["absent"], not path.exists())
            if "min_bytes" in wanted:
                size = path.stat().st_size if path.is_file() else -1
                add(f"file {name} bytes", wanted["min_bytes"], size, size >= wanted["min_bytes"])
            if "says" in wanted:
                text = one_line(path.read_text(encoding="utf-8-sig", errors="replace")) if path.is_file() else None
                add(f"file {name} says", wanted["says"], text and text[-3000:], text is not None and bool(re.search(wanted["says"], text)))
        for pattern, wanted in expect.get("count", {}).items():
            files = sorted(p.relative_to(self.project).as_posix() for p in self.project.glob(self.expand(pattern)) if p.is_file())
            add(f"count {pattern}", wanted, len(files))
            out[-1]["files"] = files[:20]
        for wanted in expect.get("json", []):
            path = self.path(wanted["file"])
            add(f"json {wanted['file']} {wanted['key']}", wanted["equals"], at(read_json(path), wanted["key"]) if path.exists() else None)
        for wanted, count in zip(expect.get("jsonl", []), before["jsonl"]):
            rows = self.matching(wanted)
            label = f"jsonl {wanted['file']} {wanted.get('match', {})}"
            if "count" in wanted:
                add(f"{label} count", wanted["count"], len(rows))
            if "added" in wanted:
                add(f"{label} added", wanted["added"], len(rows) - count)
            for key, value in wanted.get("last", {}).items():
                add(f"{label} last {key}", value, at(rows[-1], key) if rows else None)
        for name in expect.get("unchanged", []):
            now = self.fingerprint(name)
            add(f"unchanged {name}", True, now == before[name])
        if "governance" in expect:
            wanted = expect["governance"]
            code, text = governance()
            add("governance", wanted["exit"], code)
            if wanted.get("keep_output"):
                out[-1]["output"] = text
            elif code != wanted["exit"]:
                out[-1]["output"] = text[-3000:]
        return out
