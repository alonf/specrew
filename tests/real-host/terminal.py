"""A real host program in a pseudo-terminal. It types only on a screen it recognises."""
import _winapi
import re
import shutil
import threading
import time

import pyte
import winpty

from job import Job
from project import SafetyError

SYNCHRONIZE = 0x00100000
HOST_RIGHTS = SYNCHRONIZE | 0x0001 | 0x0100 | 0x1000  # wait for it, end it, put it in a job, ask for its start time
QUIET = 1.5  # seconds without output before a screen counts as drawn
LOOK_EVERY = 4  # characters typed between two looks at the screen
STEADY = 4.0  # seconds a ready prompt must last before a turn counts as over


class UnknownScreen(Exception):
    """The screen is not one the driver knows. Nothing more may be typed."""


class TurnTimeout(Exception):
    pass


# Dialogs that were seen and read by a person. (name, pattern that must match the whole dialog, keys)
# Add one only after reading what its answer does. Never add an answer that changes the machine.
CLAUDE_DIALOGS = [
    (
        "project MCP server: continue without it",
        r"New MCP server found in this project: squad_state[\s\S]*❯ Continue without using this MCP server",
        "\r",
    ),
]
CLAUDE_MENU = r"(?i)enter to (confirm|select)|esc to cancel|❯\s*\d\.|do you want to"
CLAUDE_IDLE = r"(?m)^\s*[❯>]\s*($|Try )"
CLAUDE_INPUT = r"(?m)^[^\S\n]*[❯>][^\S\n]*(.*)$"
CLAUDE_BUSY = "esc to interrupt"


class Terminal:
    def __init__(self, argv, cwd, env, on_event):
        program = shutil.which(argv[0])
        if not program:
            raise FileNotFoundError(argv[0])
        self.on_event = on_event
        self._screen = pyte.Screen(150, 60)
        self._stream = pyte.Stream(self._screen)
        self._last = time.time()
        self._job, self._left = Job(), []
        self._process = winpty.PtyProcess.spawn([program, *argv[1:]], cwd=cwd, env=env, dimensions=(60, 150))
        # A handle, not a number: Windows can give the number of an ended process to another program.
        self._handle = _winapi.OpenProcess(HOST_RIGHTS, False, self._process.pid)
        # The library cannot start a program inside a job, so the host joins right after its start.
        outside = self._job.add(self._handle, self._process.pid)
        if outside:
            self.stop()
            raise SafetyError(f"the host had already started {', '.join(outside)}, which the driver cannot end")
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        while True:
            try:
                data = self._process.read(65536)
            except Exception:  # the process ended
                return
            self._last = time.time()
            if "\x1b[6n" in data:  # the program asks where the cursor is
                self._process.write("\x1b[1;1R")
            try:
                self._stream.feed(data)
            except Exception as error:  # a sequence the emulator does not know
                self.on_event("screen-sequence-skipped", error=str(error))

    def text(self):
        return "\n".join(line.rstrip() for line in list(self._screen.display) if line.strip())

    def quiet(self, seconds=QUIET):
        return time.time() - self._last >= seconds

    def alive(self):
        return self._process.isalive()

    def ready(self):
        """The idle prompt: an empty input line, and no menu, question or running turn anywhere on the screen."""
        text = self.text()
        return bool(re.search(CLAUDE_IDLE, text)) and not re.search(CLAUDE_MENU, text) and CLAUDE_BUSY not in text

    def taking(self, line, typed):
        """While a line is typed: still the input line, holding this line, and no menu, question or running turn on the screen."""
        text = self.text()
        if re.search(CLAUDE_MENU, text) or CLAUDE_BUSY in text:
            return False
        squeeze = lambda value: re.sub(r"\s", "", value)
        rows = re.findall(CLAUDE_INPUT, text)
        if not rows:
            return False
        shown = squeeze(rows[-1])  # the first row of a wrapped line; it can lag behind the typing, or show a completion after it
        return shown.startswith("Try") or squeeze(line).startswith(shown) or shown.startswith(squeeze(typed))

    def wait_first_prompt(self, seconds=60):
        end = time.time() + seconds
        while time.time() < end:
            time.sleep(0.5)
            if not self.quiet(2):
                continue
            if self.ready():
                return
            known = [d for d in CLAUDE_DIALOGS if re.search(d[1], self.text())]
            if not known:
                raise UnknownScreen("unknown screen at start")
            self.on_event("dialog", name=known[0][0], screen=self.text())
            self._process.write(known[0][2])
            time.sleep(3)
        raise UnknownScreen("no idle prompt after the start")

    def type_line(self, line):
        """Types a line and looks at the screen on the way. Enter only when the line is visible on a screen that still takes it."""
        if not self.ready():
            raise UnknownScreen("not at an idle prompt; nothing was typed")
        for count, character in enumerate(line):
            if count % LOOK_EVERY == 0 and not self.taking(line, line[:count]):
                raise UnknownScreen(f"the screen changed after {count} typed characters; Enter was not pressed")
            self._process.write(character)
            time.sleep(0.01)
        time.sleep(0.8)
        squeeze = lambda value: re.sub(r"\s", "", value)
        if squeeze(line)[-25:] not in squeeze(self.text()):
            raise UnknownScreen("the typed line is not visible; Enter was not pressed")
        if not self.taking(line, line):
            raise UnknownScreen("the screen changed after the line was typed; Enter was not pressed")
        self._process.write("\r")

    def wait_turn(self, finished, seconds):
        """Waits until the agent has nothing left to do and the idle prompt has been steady, hooks included."""
        end = time.time() + seconds
        steady_since = None
        time.sleep(3)
        while time.time() < end:
            time.sleep(0.5)
            if not self.alive():
                raise UnknownScreen("the host program ended during the turn")
            if self.ready() and finished() and self.quiet():
                steady_since = steady_since or time.time()
                if time.time() - steady_since >= STEADY:
                    return
                continue
            steady_since = None
            if self.quiet(5) and re.search(CLAUDE_MENU, self.text()):
                raise UnknownScreen("unknown question during a turn")
        raise TurnTimeout(f"the turn did not end in {seconds} s")

    def close(self):
        """Leaves by the host's own command, so its end-of-session hooks run."""
        if not self.alive():
            return True
        self.type_line("/exit")
        end = time.time() + 60
        while time.time() < end:
            if not self.alive():
                return True
            time.sleep(0.5)
        return False

    def stop(self):
        """Ends the host if it still runs, and everything that it started. Returns what was left beside the host. Safe to call twice."""
        if self._handle is None:
            return self._left
        if self.alive():
            try:
                _winapi.TerminateProcess(self._handle, 1)
            except PermissionError:  # it is already ending
                pass
            if _winapi.WaitForSingleObject(self._handle, 10000) != _winapi.WAIT_OBJECT_0:
                self.on_event("host-still-running")
        _winapi.CloseHandle(self._handle)
        self._handle = None
        # The library's own two sockets. Its close() is not used: it can end a process by number.
        self._process.fileobj.close()
        self._process._server.close()
        self._process.closed = True
        self._left = self._job.close()
        return self._left
