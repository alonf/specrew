"""A small model server on localhost. The main conversation is answered by a scripted agent part.

An agent part is a Python generator. It yields one action at a time and receives that action's Result:

    def part(agent):
        result = yield run("status", "git status --short")
        yield say("Done.")
"""
import http.server
import json
import re
import sys
import threading
import time

ANSI = re.compile(r"\x1b\[[0-9;]*m")


class Result:
    def __init__(self, text, is_error):
        self.text = ANSI.sub("", text).replace("\r\n", "\n")
        code = re.match(r"Exit code (\d+)", self.text)
        self.exit = int(code.group(1)) if code else (1 if is_error else 0)


def flat(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(flat(i.get("content", i.get("text", ""))) if isinstance(i, dict) else flat(i) for i in content)
    return str(content)


def listed_earlier(text):
    """The ids of the findings that Specrew asks this reviewer to answer. Ids named anywhere else in the text are not asked about."""
    asked = re.search(r"(?m)^\s*Open findings from earlier rounds\..*\n((?:\s*- finding-[0-9a-f]{16} .*(?:\n|$))+)", text)
    return re.findall(r"(?m)^\s*- (finding-[0-9a-f]{16}) ", asked.group(1)) if asked else []


def reviewer_answer(text, tool_done, findings, examined, earlier=None):
    """The reviewer host asks the same server. The scripted reviewer reports what the case sets, by default nothing.
    `earlier` is its answer for each finding of an earlier round that it is asked about."""
    if tool_done:
        return {"say": "The review is written."}
    find = lambda pattern: (re.search(pattern, text) or [None, ""])[1].strip()
    listed = []
    for number, finding in enumerate(findings, 1):
        scenario = "Failure scenario: a scripted input -> a scripted wrong output."
        defaults = {"local_id": f"F{number}", "severity": "major", "title": f"Scripted finding {number}"}
        listed.append({**defaults, "description": scenario, "location": f"{examined[0]}:1", **finding})
    answers = [{"finding_id": known, "status": earlier} for known in listed_earlier(text)] if earlier else []
    candidate = {
        "schema_version": "1.0",
        "run_id": find(r'run_id = "([^"]+)"'),
        "target_digest": find(r'target_digest = "([^"]+)"'),
        "completion": "complete",
        "verdict": "findings" if listed or (answers and earlier == "still-open") else "pass",
        "summary": f"Scripted reviewer: {len(listed)} finding(s).",
        "findings": listed,
        "examined_paths": examined,
    }
    if answers:
        candidate["finding_resolutions"] = answers
    return {"write": find(r"exact path:\s+([^\r\n]+candidate\.json)"), "content": json.dumps(candidate), "step": "candidate"}


class FakeModel:
    def __init__(self, on_event):
        self.on_event = on_event
        self.lock = threading.RLock()
        self.findings = []  # what the scripted reviewer reports
        self.earlier = None  # and its answer for the findings of earlier rounds
        self.examined = []  # and the files it says it read
        self.outputs = {}  # the newest output of each step, over all turns
        self.token = None  # the newest turn-end token Specrew gave the agent
        self.begin_turn([])
        model = self

        class Handler(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, *args):
                pass

            def send(self, data, kind, status=200):
                self.send_response(status)
                self.send_header("content-type", kind)
                self.send_header("content-length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def do_GET(self):
                self.send(b"", "text/plain", 404)

            def do_POST(self):
                body = self.rfile.read(int(self.headers.get("content-length", 0)))
                request = json.loads(body or b"{}")
                if self.path.split("?")[0].endswith("count_tokens"):
                    self.send(json.dumps({"input_tokens": len(body) // 4}).encode(), "application/json")
                    return
                self.send(model.answer(request, body), "text/event-stream")

        class Server(http.server.ThreadingHTTPServer):
            def handle_error(self, request, client_address):
                error = sys.exc_info()[1]
                if not isinstance(error, ConnectionError):  # a host that ends just drops its connections
                    model.on_event("model-server-error", error=repr(error))

        self._server = Server(("127.0.0.1", 0), Handler)
        self.url = f"http://127.0.0.1:{self._server.server_address[1]}"
        threading.Thread(target=self._server.serve_forever, daemon=True).start()

    def close(self):
        self._server.shutdown()
        self._server.server_close()

    def begin_turn(self, parts):
        with self.lock:
            self._parts = list(parts)
            self._part = None
            self._step = None
            self._failed = None
            self.steps = {}
            self.stop_blocks = 0
            self.requests = 0
            self._spoken = False  # the last action was words, which ends the host's turn

    def finished(self):
        with self.lock:
            return self._spoken and not self._parts

    def failure(self):
        return self._failed

    def _next(self, result):
        while True:
            if self._part is None:
                if not self._parts:
                    return {"say": "(nothing further)"}
                self._part = self._parts.pop(0)
                result = None
            try:
                action = self._part.send(result)
                if "say" not in action or not self._parts:
                    return action
                self._part = None  # words end a turn, so only the last part of a turn speaks
            except StopIteration:
                self._part = None
            except Exception as error:  # a mistake in an agent part must fail the turn, not hang the host
                self._failed = f"{type(error).__name__}: {error}"
                self.on_event("agent-part-failed", error=self._failed)
                self._part, self._parts = None, []
                return {"say": "(the agent part failed)"}

    def answer(self, request, body):
        messages = request.get("messages", [])
        everything = "\n".join(flat(m["content"]) for m in messages)
        if "Review candidate contract 1.0" in everything and "exact path:" in everything:
            done = b'"tool_result"' in body
            action = reviewer_answer(everything, done, self.findings, self.examined, self.earlier)
            if not done:
                self._asked_reviewer(everything)
            self.on_event("reviewer", bytes=len(body), step=action.get("step"))
        elif len(request.get("tools", [])) <= 5:  # a title or a summary, not the conversation
            action = {"say": "walk"}
        else:
            with self.lock:
                action = self._main(messages, body)
        return self._stream_of(action, request.get("model"), len(body))

    def _asked_reviewer(self, text):
        """What Specrew asked the reviewer is a step, so a case can check what the reviewer was told."""
        with self.lock:
            self.steps["reviewer"] = self.outputs["reviewer"] = Result(text, False)
            if self.earlier and not listed_earlier(text):
                self._failed = "the case answers findings of an earlier round, but the reviewer was asked about none"
        self.on_event("reviewer-asked", text=text)

    def _main(self, messages, body):
        self.requests += 1
        tokens = re.findall(rb"-Token ([0-9a-f]{32})", body)
        self.token = tokens[-1].decode() if tokens else self.token
        last = max([i for i, m in enumerate(messages) if m["role"] == "assistant"] or [-1])
        result = None
        blocked = None
        for message in messages[last + 1 :]:
            content = message["content"]
            for item in content if isinstance(content, list) else [{"type": "text", "text": content}]:
                if item.get("type") == "tool_result":
                    result = Result(flat(item.get("content", "")), item.get("is_error"))
                elif item.get("type") == "text":
                    self.on_event("host-text", text=item["text"])
                    if "Stop hook feedback:" in item["text"]:
                        blocked = item["text"].split("Stop hook feedback:", 1)[1]
        if result and self._step:
            self.steps[self._step] = self.outputs[self._step] = result
            self.on_event("result", step=self._step, exit=result.exit, text=result.text)
        if blocked is not None:
            self.stop_blocks += 1
        asked = re.search(r"word for word, and add nothing else to it:\s*\n+([\s\S]+?)(?:\n*</system-reminder>|$)", blocked or "")
        if asked:  # Specrew asks for a text to be shown as it is; the agent does exactly that
            action = {"say": asked.group(1).strip()}
        else:
            action = self._next(result)
        self._step = action.get("step")
        self._spoken = "say" in action
        self.on_event("action", bytes=len(body), action=action)
        return action

    @staticmethod
    def _stream_of(action, model, size):
        ident = f"{time.time_ns():x}"
        if "run" in action:
            tool = ("Bash", {"command": action["run"], "description": action["step"], "timeout": 600000})
        elif "write" in action:
            tool = ("Write", {"file_path": action["write"], "content": action["content"]})
        elif "skill" in action:
            tool = ("Skill", {"skill": action["skill"]})
        else:
            tool = None
        if tool:
            block = {"type": "tool_use", "id": "toolu_" + ident, "name": tool[0], "input": {}}
            delta = {"type": "input_json_delta", "partial_json": json.dumps(tool[1])}
        else:
            block = {"type": "text", "text": ""}
            delta = {"type": "text_delta", "text": action["say"]}
        message = {"id": "msg_" + ident, "type": "message", "role": "assistant", "model": model, "content": []}
        message.update(stop_reason=None, stop_sequence=None, usage={"input_tokens": size // 4, "output_tokens": 1})
        events = [
            {"type": "message_start", "message": message},
            {"type": "content_block_start", "index": 0, "content_block": block},
            {"type": "content_block_delta", "index": 0, "delta": delta},
            {"type": "content_block_stop", "index": 0},
            {
                "type": "message_delta",
                "delta": {"stop_reason": "tool_use" if tool else "end_turn", "stop_sequence": None},
                "usage": {"output_tokens": 50},
            },
            {"type": "message_stop"},
        ]
        return "".join(f"event: {e['type']}\ndata: {json.dumps(e)}\n\n" for e in events).encode()
