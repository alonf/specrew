"""Fast checks of the driver's own rules. No host is started: python -m unittest test_driver"""
import io
import json
import os
import pathlib
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import types
import unittest

import job
import project
import terminal
import walk
from agent.kit import Agent
from agent.parts import EVIDENCE
from fake_model import FakeModel, Result, listed_earlier, reviewer_answer
from records import Records
from unittest import mock

IDLE = "\n ❯ \n  ? for shortcuts\n"
# Git's own bash. The one in the Windows folder starts Linux.
GIT_BASH = next(str(f / "bin" / "bash.exe") for f in pathlib.Path(shutil.which("git")).parents if (f / "bin" / "bash.exe").exists())
# A first-run menu of another host. It has the same prompt mark as an idle input line. A test line typed on it changed a machine.
SANDBOX_MENU = """  Set up the agent sandbox to protect your files and control network access.
› 1. Set up default sandbox (requires Administrator permissions)
  2. Use non-admin sandbox
  3. Quit
  enter select · esc back"""


def screen(text):
    """A Terminal over a fixed screen. What it would type is collected in `typed`."""
    fake = terminal.Terminal.__new__(terminal.Terminal)
    fake.typed = []
    fake.text = lambda: text
    fake.quiet = lambda seconds=0: True
    fake.on_event = lambda *args, **data: None
    fake._process = types.SimpleNamespace(write=fake.typed.append)
    return fake


class ScreenRules(unittest.TestCase):
    def test_idle_prompt_is_ready(self):
        self.assertTrue(screen(IDLE).ready())

    def test_nothing_is_typed_on_other_screens(self):
        busy = IDLE + "✻ Working… (3s · esc to interrupt)"
        claude_menu = " Do you want to proceed?\n ❯ 1. Yes\n   2. No\n Esc to cancel"
        draft = "\n ❯ half a line\n"
        for text in (SANDBOX_MENU, SANDBOX_MENU.replace("›", "❯"), busy, claude_menu, draft, ""):
            with self.subTest(text=text[:30]):
                fake = screen(text)
                with self.assertRaises(terminal.UnknownScreen):
                    fake.type_line("hello")
                self.assertEqual(fake.typed, [])

    def test_enter_is_not_pressed_when_the_line_is_not_visible(self):
        fake = screen(IDLE)
        with self.assertRaises(terminal.UnknownScreen):
            fake.type_line("hello")
        self.assertNotIn("\r", fake.typed)

    def test_typing_stops_when_the_screen_changes_mid_line(self):
        line = "Build the greeting script now"
        menu = " Do you want to proceed?\n ❯ 1. Yes\n   2. No\n Esc to cancel"
        for other in (menu, SANDBOX_MENU, IDLE + "✻ Working… (3s · esc to interrupt)", "a page without any input line", "\n ❯ someone else's words\n"):
            with self.subTest(other=other[:30]):
                fake = screen(IDLE)
                fake.text = lambda: f"\n ❯ {''.join(fake.typed)}\n" if len(fake.typed) < 10 else other
                with self.assertRaises(terminal.UnknownScreen):
                    fake.type_line(line)
                self.assertLess(len(fake.typed), 10 + terminal.LOOK_EVERY)
                self.assertNotIn("\r", fake.typed)

    def test_a_change_after_the_last_character_gets_no_enter(self):
        line = "hello"
        fake = screen(IDLE)
        menu = f" ❯ {line}\n Do you want to proceed?\n Esc to cancel"
        fake.text = lambda: f"\n ❯ {''.join(fake.typed)}\n" if len(fake.typed) < len(line) else menu
        with self.assertRaises(terminal.UnknownScreen):
            fake.type_line(line)
        self.assertEqual("".join(fake.typed), line)

    def test_a_long_line_a_slow_echo_and_a_completion_are_still_the_input_line(self):
        long = "one two three four five six seven eight nine ten"
        echoes = {
            "wrapped": (long, lambda typed: f"\n ❯ {typed[:20]}\n   {typed[20:]}\n"),
            "slow": (long, lambda typed: f"\n ❯ {typed if len(typed) == len(long) else typed[:-6]}\n"),
            "completed": ("/exit", lambda typed: f"\n ❯ {typed if len(typed) == 5 else typed + 'port'}\n   /export  Export the talk\n"),
        }
        for name, (line, echo) in echoes.items():
            with self.subTest(name=name):
                fake = screen(IDLE)
                fake.text = lambda: echo("".join(fake.typed)) if fake.typed else IDLE
                fake.type_line(line)
                self.assertEqual("".join(fake.typed), line + "\r")

    def test_unknown_screen_at_start_gets_no_key(self):
        fake = screen(SANDBOX_MENU)
        with self.assertRaises(terminal.UnknownScreen):
            fake.wait_first_prompt(5)
        self.assertEqual(fake.typed, [])


class StopRule(unittest.TestCase):
    def test_stop_ends_the_program_it_started(self):
        shell = terminal.Terminal(["pwsh", "-NoProfile", "-NoLogo"], tempfile.gettempdir(), dict(os.environ), lambda *a, **d: None)
        self.assertTrue(shell.alive())
        shell.stop()
        shell.stop()
        end = time.time() + 10
        while shell.alive() and time.time() < end:
            time.sleep(0.2)
        self.assertFalse(shell.alive())
        self.assertEqual((shell._process.fileobj.fileno(), shell._process._server.fileno()), (-1, -1))

    def test_a_host_that_is_just_ending_is_not_an_error(self):
        """Windows answers "Access is denied" for a program that is already on its way out."""
        shell = terminal.Terminal(["pwsh", "-NoProfile", "-NoLogo"], tempfile.gettempdir(), dict(os.environ), lambda *a, **d: None)
        end_it = terminal._winapi.TerminateProcess

        def ending(*arguments):
            end_it(*arguments)
            raise PermissionError(5, "Access is denied")

        with mock.patch.object(terminal._winapi, "TerminateProcess", ending):
            shell.stop()
        self.assertFalse(shell.alive())
        self.assertEqual((shell._process.fileobj.fileno(), shell._process._server.fileno()), (-1, -1))


class WhatOutlivesTheHost(unittest.TestCase):
    """The host here is a shell that starts one harmless sleeper. The sleepers end by themselves."""

    SLEEP = "-NoProfile -Command Start-Sleep 12"
    START = {
        "in the same console": f"$p = [Diagnostics.Process]::Start([Diagnostics.ProcessStartInfo]@{{ FileName = 'pwsh'; Arguments = '{SLEEP}'; UseShellExecute = $false }})",
        "in a hidden window": f"$p = Start-Process pwsh -ArgumentList '{SLEEP}' -WindowStyle Hidden -PassThru",
        "through WMI": f"$p = @{{ Id = (Invoke-CimMethod Win32_Process Create -Arguments @{{ CommandLine = 'pwsh {SLEEP}' }}).ProcessId }}",
    }

    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.note = pathlib.Path(folder.name) / "number"

    def host(self, way):
        script = f"{self.START[way]}; Set-Content '{self.note}.part' $p.Id; Move-Item '{self.note}.part' '{self.note}'; Start-Sleep 60"
        return terminal.Terminal(["pwsh", "-NoProfile", "-Command", script], tempfile.gettempdir(), dict(os.environ), lambda *a, **d: None)

    def wait_for_sleeper(self):
        end = time.time() + 30
        while not self.note.exists() and time.time() < end:
            time.sleep(0.1)
        return int(self.note.read_text())

    def left_after_stop(self, way):
        """True when the sleeper still runs after the driver's stop, and what stop had to end."""
        host = self.host(way)
        self.addCleanup(host.stop)
        sleeper = terminal._winapi.OpenProcess(terminal.SYNCHRONIZE, False, self.wait_for_sleeper())
        self.addCleanup(terminal._winapi.CloseHandle, sleeper)
        left = host.stop()
        self.assertFalse(host.alive())
        self.assertEqual(host.stop(), left)  # a second call changes nothing
        return terminal._winapi.WaitForSingleObject(sleeper, 1000) != terminal._winapi.WAIT_OBJECT_0, left

    def test_a_program_in_the_same_console_ends(self):
        self.assertFalse(self.left_after_stop("in the same console")[0])

    def test_a_program_in_its_own_hidden_window_ends(self):
        runs, left = self.left_after_stop("in a hidden window")
        self.assertFalse(runs)
        self.assertIn("pwsh.exe", [entry["program"] for entry in left])
        self.assertEqual({tuple(entry) for entry in left}, {("program", "started")})

    def test_a_program_started_through_windows_itself_lives_on(self):
        """The known limit. The driver must notice such a start in another way."""
        self.assertEqual(self.left_after_stop("through WMI"), (True, []))

    def test_everything_ends_when_the_driver_dies(self):
        driver = (
            "import job, os, subprocess, sys; j = job.Job(); p = subprocess.Popen(['pwsh', '-NoProfile', '-Command', 'Start-Sleep 12']); "
            "j.add(p._handle, p.pid); print(p.pid, flush=True); sys.stdin.readline(); os._exit(1)"
        )
        dying = subprocess.Popen([sys.executable, "-c", driver], cwd=project.HERE, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        sleeper = terminal._winapi.OpenProcess(terminal.SYNCHRONIZE, False, int(dying.stdout.readline()))
        self.addCleanup(terminal._winapi.CloseHandle, sleeper)
        self.assertEqual(terminal._winapi.WaitForSingleObject(sleeper, 0), terminal._winapi.WAIT_TIMEOUT)
        dying.communicate("die\n")
        self.assertEqual(terminal._winapi.WaitForSingleObject(sleeper, 3000), terminal._winapi.WAIT_OBJECT_0)

    def test_a_host_with_a_child_that_the_job_missed_is_refused(self):
        add = job.Job.add

        def late(*arguments):
            self.wait_for_sleeper()
            return add(*arguments)

        with mock.patch.object(job.Job, "add", late), self.assertRaisesRegex(project.SafetyError, "pwsh.exe"):
            self.host("in the same console")


class WrapUp(unittest.TestCase):
    """The end of a walk, with a harmless shell in place of the host. Its screen is unknown, so the walk stops there."""

    old_record = None

    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.root = project.RunRoot(pathlib.Path(folder.name) / "r")
        self.addCleanup(self.root.close)
        self.source = pathlib.Path(folder.name) / "Specrew"
        self.source.mkdir()
        (self.source / "Specrew.psd1").write_text("@{\n    ModuleVersion = '0.0.1'\n}\n")
        engine = project.HERE.parent.parent / "scripts" / "internal" / "continuous-co-review"  # the product's own rule, from this checkout
        self.authority = self.source / project.AUTHORITY
        self.authority.parent.mkdir(parents=True)
        shutil.copy(engine / self.authority.name, self.authority)
        self.mode("campaign")

    def mode(self, name):
        text = json.dumps({"schema_version": "1.0", "mode": name})
        (self.authority.parent / "review-authority-mode.json").write_text(text)

    def walk(self, does=""):
        one = walk.Walk(self.root, walk.packed(self.root, self.source), self.root.path / "runs" / f"{time.time_ns():x}")
        self.addCleanup(one.log.close)

        def prepare(case, loose=False):
            self.root.clear_live()
            for path in (self.root.project, self.root.home):
                path.mkdir(parents=True)
            if self.old_record:
                record = self.root.project / self.old_record
                record.parent.mkdir(parents=True)
                record.write_text("{}")
            return False

        host = ["pwsh", "-NoProfile", "-Command", f"{does}; 'a screen that nobody knows'; Start-Sleep 60"]
        with mock.patch.object(one, "prepare", prepare), mock.patch.object(walk, "HOST", host), mock.patch("builtins.print"):
            result = one.run({"id": "case", "start": {"from": "new"}, "turns": []})
        self.assertEqual(json.loads((one.folder / "result.json").read_text(encoding="utf-8")), result)
        return result

    def test_a_program_that_was_left_running_is_ended_and_recorded(self):
        result = self.walk("Start-Process pwsh -ArgumentList '-NoProfile -Command Start-Sleep 20' -WindowStyle Hidden")
        self.assertEqual(result["exit"], walk.UNKNOWN_SCREEN)  # a program left running does not change the exit code
        self.assertIn("pwsh.exe", [entry["program"] for entry in result["left_running"]])

    def test_the_record_is_empty_when_nothing_was_left(self):
        self.assertEqual(self.walk()["left_running"], [])

    def test_the_result_names_the_build_of_the_module(self):
        """Two packs can carry one version: a branch keeps the version of the last release until the next one."""
        self.assertEqual(self.walk()["module"]["build"], None)
        (self.source / "build-stamp.json").write_text(json.dumps({"schema": "specrew-build-stamp/v1", "commit": "50d1e800"}))
        self.assertEqual({k: v for k, v in self.walk()["module"].items() if k != "content"}, {"version": "0.0.1", "build": "50d1e800"})

    def test_the_drivers_own_commands_leave_nothing_running_either(self):
        """Specrew's init and the governance check run this way."""
        self.root.project.mkdir(parents=True)
        start = "Start-Process pwsh -ArgumentList '-NoProfile -Command Start-Sleep 20' -WindowStyle Hidden; 'said'; exit 3"
        done = self.root.powershell(["-Command", start], dict(os.environ))
        self.assertEqual((done.returncode, done.stdout.strip()), (3, "said"))
        self.assertIn("pwsh.exe", [entry["program"] for entry in self.root.left])

    def test_a_command_that_takes_too_long_is_ended_with_all_it_started(self):
        self.root.project.mkdir(parents=True)
        began = time.time()
        with self.assertRaises(subprocess.TimeoutExpired):  # the inner shell holds the output open, so its end shows here
            self.root.powershell(["-Command", "pwsh -NoProfile -Command Start-Sleep 40"], dict(os.environ), seconds=3)
        self.assertLess(time.time() - began, 25)

    def test_a_module_without_campaign_authority_is_refused_before_anything_starts(self):
        for name in ("legacy", "disabled", None):
            with self.subTest(name):
                self.mode(name) if name else self.authority.unlink()
                result = self.walk()
                self.assertEqual((result["exit"], result["left_running"]), (walk.REFUSED, []))
                self.assertIn("could start the real Codex", result["stopped"])
                self.assertFalse(self.root.project.exists())

    def test_a_detached_review_makes_the_walk_unsafe(self):
        """Specrew writes this record before it starts the review."""
        pending = ".specrew/review/pending"
        result = self.walk(f"$null = New-Item -ItemType Directory '{pending}'; Set-Content '{pending}/run-1.json' '{{}}'")
        self.assertEqual((result["exit"], result["detached_reviews"]), (walk.CHANGED, [f"{pending}/run-1.json"]))

    def test_a_record_from_before_the_walk_is_no_new_review(self):
        self.old_record = ".specrew/review/pending/run-0.json"
        self.assertEqual((lambda r: (r["exit"], r["detached_reviews"]))(self.walk()), (walk.UNKNOWN_SCREEN, []))

    def test_the_last_line_says_how_many_were_left(self):
        left = [{"program": "pwsh.exe", "started": "2026-01-01T00:00:00Z"}] * 2
        result = {"exit": 0, "blocked": [], "workarounds": {}, "left_running": left, "detached_reviews": []}
        out = io.TextIOWrapper(io.BytesIO(), encoding="utf-8")
        with mock.patch.multiple(walk, Walk=mock.DEFAULT, RunRoot=mock.DEFAULT, packed=mock.DEFAULT, machine_state=lambda: [], load_case=lambda name: {"id": name}) as fakes:
            fakes["RunRoot"].return_value.path = self.root.path
            fakes["Walk"].return_value.run.return_value = result
            with mock.patch.object(sys, "argv", ["walk.py", "--module", "m", "--case", "c"]), mock.patch.object(sys, "stdout", out):
                self.assertEqual(walk.main(), 0)
        out.flush()
        lines = out.buffer.getvalue().decode("utf-8").splitlines()
        self.assertIn("  left running pwsh.exe (x2)", lines)
        self.assertTrue(lines[-1].startswith("exit 0; 2 programs left running; machine state unchanged"), lines[-1])


class SessionEnvironment(unittest.TestCase):
    """What the throwaway session gets from the shell that starts the walk."""

    PLANTED = {"SOME_REGISTRY_API_KEY": "made-up-1", "VendorService__Token": "made-up-2", "NODE_OPTIONS": "made-up-3"}

    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.root = project.RunRoot(pathlib.Path(folder.name) / "root")
        self.addCleanup(self.root.close)
        self.module = pathlib.Path(folder.name) / "Specrew" / "0"

    def environment(self, **planted):
        with mock.patch.dict(os.environ, {**self.PLANTED, **planted}):
            return self.root.environment(self.module, "http://127.0.0.1:9")

    def test_only_named_variables_arrive(self):
        env = self.environment()
        self.assertEqual(set(self.PLANTED) & set(env), set())
        self.assertFalse([name for name, value in env.items() if "made-up" in value])
        self.assertEqual({name.upper() for name in env} - {name.upper() for name in project.PASSED + project.SET}, set())

    def test_a_program_in_the_session_does_not_see_the_others(self):
        out = self.root.path / "seen.txt"
        with mock.patch.dict(os.environ, self.PLANTED):
            env = self.root.environment(self.module, "http://127.0.0.1:9")
            plain = subprocess.run(["cmd", "/c", "set"], env=env, capture_output=True, text=True).stdout
            shell = terminal.Terminal(["cmd", "/c", f"set > {out}"], str(self.root.path), env, lambda *a, **d: None)
            self.addCleanup(shell.stop)
            end = time.time() + 15
            while shell.alive() and time.time() < end:
                time.sleep(0.1)
        for seen in (plain, out.read_text(errors="replace")):
            self.assertIn("not-a-real-token", seen)
            self.assertNotIn("made-up", seen)

    def test_the_home_is_the_private_one_under_every_name(self):
        env = self.environment()
        for value in (env["HOME"], env["USERPROFILE"], env["HOMEDRIVE"] + env["HOMEPATH"]):
            self.assertEqual(pathlib.Path(value), self.root.home)

    def test_the_names_of_the_person_and_the_machine_are_made_up(self):
        env = self.environment(USERNAME="made-up-4", USERDOMAIN="made-up-5", COMPUTERNAME="made-up-6")
        self.assertEqual([env[name] for name in ("USERNAME", "USERDOMAIN", "COMPUTERNAME")], ["walk", "WALK", "WALK"])

    def test_the_readme_lists_every_name(self):
        words = set((project.HERE / "README.md").read_text(encoding="utf-8").replace("`", " ").replace(",", " ").split())
        self.assertEqual(set(project.PASSED + project.SET) - words, set())


class StandIns(unittest.TestCase):
    """codex, copilot and gh in the session. Each test looks where a name leads before it calls it, so no real one can start."""

    setUp = SessionEnvironment.setUp

    # How a program in the session can find another one: the first answer of each is what would start.
    LOOKUPS = {
        "pwsh": ["pwsh", "-NoProfile", "-Command", "(Get-Command {0} -CommandType Application,ExternalScript | Select-Object -First 1).Source"],
        "cmd": ["cmd", "/c", "where {0}"],
        "bash": [GIT_BASH, "-lc", 'cygpath -w "$(type -p {0})"'],
        "direct": ["cmd", "/c", "where {0}.exe"],
    }
    CALLS = {
        "pwsh": ["pwsh", "-NoProfile", "-Command", "& {0} --version 'two words'; exit $LASTEXITCODE"],
        "cmd": 'cmd /c {0} --version "two words"',  # one string: a list would escape the quotes, which cmd does not undo
        "bash": [GIT_BASH, "-lc", "{0} --version 'two words'"],
        "direct": ["pwsh", "-NoProfile", "-Command", "$i = [Diagnostics.ProcessStartInfo]::new('{0}'); $i.UseShellExecute = $false; "
                   "$i.ArgumentList.Add('--version'); $i.ArgumentList.Add('two words'); $p = [Diagnostics.Process]::Start($i); $p.WaitForExit(); exit $p.ExitCode"],
    }

    def test_every_way_to_call_them_reaches_the_stand_in_and_is_recorded(self):
        env = self.root.environment(self.module, "http://127.0.0.1:9")
        filled = lambda command, name: command.replace("{0}", name) if isinstance(command, str) else [part.replace("{0}", name) for part in command]
        run = lambda command, name: subprocess.run(filled(command, name), env=env, cwd=self.root.path, capture_output=True, text=True)
        for name in ("codex", "copilot", "gh"):
            for way in self.LOOKUPS:
                with self.subTest(name=name, way=way):
                    found = pathlib.Path(run(self.LOOKUPS[way], name).stdout.splitlines()[0])
                    self.assertTrue(found.is_relative_to(self.root.path), f"{found} is a real program; it was not called")
                    before = len(self.root.asked())
                    done = run(self.CALLS[way], name)
                    self.assertNotEqual(done.returncode, 0)
                    self.assertIn("blocked", done.stderr)
                    (entry,) = self.root.asked()[before:]
                    self.assertEqual((entry["program"], entry["arguments"]), (name, ["--version", "two words"]))
                    self.assertTrue(entry["time"].endswith("Z"))

    def test_awkward_arguments_and_many_calls_at_once_are_kept(self):
        env = self.root.environment(self.module, "http://127.0.0.1:9")
        program = self.root.stand_ins() / "gh.exe"
        self.assertEqual(self.root.asked(), [])
        awkward = ['a "quoted" word', "C:\\x\\", "line\nbreak", "é ❯", ""]
        subprocess.run([program, *awkward], env=env, capture_output=True)
        self.assertEqual(self.root.asked()[0]["arguments"], awkward)
        calls = [subprocess.Popen([program, str(n)], env=env, stderr=subprocess.DEVNULL) for n in range(12)]
        self.assertEqual([call.wait() for call in calls], [1] * 12)
        self.assertEqual({entry["arguments"][0] for entry in self.root.asked()[1:]}, {str(n) for n in range(12)})

    def test_a_path_that_leads_to_a_real_one_is_refused(self):
        with self.assertRaises(project.SafetyError):
            self.root.check_stand_ins({"PATH": str(self.root.path)})


class ModelKey(unittest.TestCase):
    """The key of a later real-model walk. Every value here is made up."""

    environment = SessionEnvironment.environment
    PLANTED = SessionEnvironment.PLANTED
    setUp = SessionEnvironment.setUp

    def test_a_fake_model_run_never_gets_the_key(self):
        env = self.environment(**{project.MODEL_KEY: "made-up-key"})
        self.assertFalse([name for name, value in env.items() if "made-up" in value])

    def test_only_a_real_model_run_gets_it_and_only_under_the_hosts_name(self):
        with mock.patch.dict(os.environ, {**self.PLANTED, project.MODEL_KEY: "made-up-key"}):
            env = self.root.environment(self.module, None, real_model=True)
        self.assertEqual([name for name, value in env.items() if "made-up" in value], ["ANTHROPIC_API_KEY"])
        self.assertFalse({"ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN"} & set(env))

    def walk(self, **planted):
        env = {**{k: v for k, v in os.environ.items() if k != project.MODEL_KEY}, **planted}
        command = [sys.executable, "walk.py", "--module", "none", "--case", "nine-stages", "--real-model", "--root", str(self.root.path / "new")]
        done = subprocess.run(command, cwd=project.HERE, env=env, capture_output=True, text=True, encoding="utf8")
        self.assertEqual((done.returncode, done.stderr), (walk.BAD_CASE, ""))
        self.assertFalse((self.root.path / "new").exists())
        return done.stdout.strip()

    def test_without_a_key_the_walk_refuses_and_names_the_setup_script(self):
        said = self.walk()
        self.assertEqual(len(said.splitlines()), 1)
        self.assertIn(project.MODEL_KEY, said)
        self.assertIn("tests/support/set-real-host-model-key.ps1", said)

    def test_with_a_key_the_walk_still_starts_nothing_and_does_not_show_it(self):
        said = self.walk(**{project.MODEL_KEY: "made-up-key"})
        self.assertIn("not built yet", said)
        self.assertNotIn("made-up", said)

    def test_the_setup_script_hides_what_is_typed(self):
        script = project.HERE.parent / "support" / "set-real-host-model-key.ps1"
        shell = terminal.Terminal(["pwsh", "-NoProfile", "-File", str(script), "-WhatIf"], tempfile.gettempdir(), dict(os.environ), lambda *a, **d: None)
        self.addCleanup(shell.stop)

        def until(words):
            end = time.time() + 30
            while words not in shell.text() and time.time() < end:
                time.sleep(0.2)
            self.assertIn(words, shell.text())

        until("hidden")
        shell._process.write("made-up-key\r")
        until("What if")
        self.assertNotIn("made-up", shell.text())
        self.assertNotIn("Stored", shell.text())

    def test_the_setup_script_takes_no_value_from_a_pipe(self):
        script = project.HERE.parent / "support" / "set-real-host-model-key.ps1"
        done = subprocess.run(["pwsh", "-NoProfile", "-File", str(script), "-WhatIf"], input="made-up-key\n", capture_output=True, text=True)
        self.assertNotEqual(done.returncode, 0)
        self.assertNotIn("made-up", done.stdout + done.stderr)


class DriverIdentity(unittest.TestCase):
    def test_names_the_commit_and_sees_every_edit(self):
        with tempfile.TemporaryDirectory() as folder:
            here = pathlib.Path(folder).resolve() / "driver"
            here.mkdir()
            beside = here.parent / "state.ps1"
            (here / "a.py").write_bytes(b"one\n")
            beside.write_bytes(b"two\n")
            git = lambda *words: subprocess.run(["git", "-C", folder, *words], capture_output=True, text=True, check=True).stdout.strip()
            identity = lambda: project.driver_identity(here, (beside,))
            git("init")
            self.assertEqual((identity()["commit"], identity()["committed"]), (None, False))
            git("add", ".")
            git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-m", "x")
            first = identity()
            self.assertEqual((first["commit"], first["committed"]), (git("rev-parse", "HEAD"), True))
            (here / "a.py").write_bytes(b"one\r\n")
            self.assertEqual(identity()["content"], first["content"])
            (here / "a.py").write_bytes(b"one\n")
            for file in (here / "a.py", beside, here / "new.py"):
                old = file.read_bytes() if file.exists() else None
                file.write_bytes(b"other\n")
                self.assertFalse(identity()["committed"])
                self.assertNotEqual(identity()["content"], first["content"])
                file.unlink() if old is None else file.write_bytes(old)
            self.assertEqual(identity(), first)


class RunRootRules(unittest.TestCase):
    def test_refuses_a_folder_it_did_not_make(self):
        with tempfile.TemporaryDirectory() as folder:
            (pathlib.Path(folder) / "mine.txt").write_text("x")
            with self.assertRaises(project.SafetyError):
                project.RunRoot(folder)

    def test_refuses_a_repository(self):
        with self.assertRaises(project.SafetyError):
            project.RunRoot(project.HERE / "never-created")

    def test_refuses_a_live_folder_it_did_not_make(self):
        with tempfile.TemporaryDirectory() as folder:
            root = project.RunRoot(folder)
            self.addCleanup(root.close)
            root.clear_live()
            (root.path / "live" / project.MARKER).write_text("another")
            with self.assertRaises(project.SafetyError):
                root.check()
            root.close()

    def test_refuses_a_second_walk_on_the_same_root(self):
        with tempfile.TemporaryDirectory() as folder:
            first = project.RunRoot(folder)
            with self.assertRaises(project.SafetyError):
                project.RunRoot(folder)
            first.close()
            project.RunRoot(folder).close()


class CaseRules(unittest.TestCase):
    def load(self, *turns):
        with tempfile.TemporaryDirectory() as folder:
            case = {"schema": 1, "id": "sample-case", "start": {"from": "new"}, "turns": [{"id": f"t{n}", **turn} for n, turn in enumerate(turns)]}
            (pathlib.Path(folder) / "sample-case.json").write_text(json.dumps(case))
            walk.CASE_FOLDERS.append(pathlib.Path(folder))
            try:
                return walk.load_case("sample-case")
            finally:
                walk.CASE_FOLDERS.pop()

    def test_a_line_with_authority_is_not_written_out(self):
        for line in ("Approved" + " for plan", "defer" + " task T001 to later", "advance"):
            with self.subTest(line=line), self.assertRaises(walk.BadCase):
                self.load({"say": line})
        self.load({"say": "Continue with the plan."})

    def test_unknown_names_are_refused(self):
        for turn in ({"say": "x", "reviewer": {"earlier": "fixed"}}, {"say": "x", "reviewer": {"finding": []}}, {"approve": "shipping"}, {"say": "x", "expect": {"mood": "good"}}, {"say": "x", "agent": "nobody"}, {"say": "x", "approve": "plan"}):
            with self.subTest(turn=turn), self.assertRaises(walk.BadCase):
                self.load(turn)

    def test_a_wrong_spelling_in_an_expectation_or_a_fill_is_refused(self):
        offered = {"step": "review", "pattern": "x <id>"}
        for turn in (
            {"say": "x", "expect": {"steps": {"sync": {"exits": 1}}}},
            {"say": "x", "expect": {"steps": {"sync": {}}}},
            {"say": "x", "expect": {"steps": {"sync": {"says": "("}}}},
            {"say": "x", "expect": {"governance": {}}},
            {"say": "x", "expect": {"governance": {"exit": 0, "keep": True}}},
            {"say": "x", "expect": {"governance": {"exit": 0, "keep_output": "yes"}}},
            {"say": "x", "expect": {"count": {"../*": 0}}},
            {"say": "x", "expect": {"count": {"*.md": "none"}}},
            {"say": "x", "expect": {"files": {"a.txt": {"count": 0}}}},
            {"say": "x", "expect": {"files": {"a.txt": {}}}},
            {"say": "x", "expect": {"files": {"a.txt": {"say": "x"}}}},
            {"say": "x", "expect": {"files": {"a.txt": {"says": ""}}}},
            {"say": "x", "expect": {"files": {"a.txt": {"says": "("}}}},
            {"say": "x", "expect": {"json": [{"file": "a.json", "key": "b"}]}},
            {"say": "x", "expect": {"jsonl": [{"file": "a.jsonl", "counts": 1}]}},
            {"defer": {"step": "review", "finding": "First"}},
            {"defer": {"step": "review", "finding": "First", "to": ""}},
            {"defer": {"step": "review", "finding": "First", "to": "a\nb"}},
            {"defer": {"step": "review", "finding": "First", "to": "x", "too": "y"}},
            {"say": "x", "defer": {"step": "review", "finding": "First", "to": "x"}},
            {"offered": {**offered, "fill": {"id": {"regex": "x"}}}},
            {"offered": {**offered, "fill": {"id": {"pattern": "("}}}},
        ):
            with self.subTest(turn=turn), self.assertRaises(walk.BadCase):
                self.load({"say": "x"}, turn)
        self.load({"say": "x", "expect": {"steps": {"sync": {"exit": 1, "says": "refused"}}, "count": {"{iteration}/*.pending": 0}}})
        self.load({"say": "x", "expect": {"files": {"a.txt": {"exists": True, "says": "lines: 1"}}}})
        self.load({"say": "x", "expect": {"governance": {"exit": 0}}}, {"say": "x", "expect": {"governance": {"exit": 0, "keep_output": True}}})
        self.load({"say": "x"}, {"offered": {**offered, "fill": {"id": {"pattern": "finding-[0-9a-f]{16}"}}}})

    def test_the_first_turn_cannot_type_what_a_step_offered(self):
        defer = {"defer": {"step": "review", "finding": "First", "to": "the next release"}}
        for turn in ({"offered": {"step": "review", "pattern": "x"}}, defer):
            with self.subTest(turn=turn), self.assertRaises(walk.BadCase):  # no step has run in this case, whatever ran in the one it starts from
                self.load(turn)
        self.load({"say": "x"}, defer)
        self.load({"offered": {"file": "a.md", "pattern": "x"}})

    def test_a_set_with_a_missing_folder_is_refused(self):
        known = walk.CASE_FOLDERS[:]
        walk.CASE_FOLDERS[:] = [pathlib.Path(tempfile.gettempdir()) / "no-such-folder"]
        try:
            with self.assertRaises(walk.BadCase):
                walk.cases_of_set("beta45")
        finally:
            walk.CASE_FOLDERS[:] = known

    def test_a_case_that_a_set_forgets_is_refused(self):
        with tempfile.TemporaryDirectory() as folder:
            here = pathlib.Path(folder)
            (here / "sets").mkdir()
            (here / "cases/207").mkdir(parents=True)
            text = {"cases": ["one"], "covers": ["207"], "separate": [{"case": "two", "run": "--case two"}]}
            (here / "sets/next.json").write_text(json.dumps(text))
            with mock.patch.object(walk, "HERE", here), mock.patch.object(walk, "CASE_FOLDERS", [here / "cases"]), mock.patch("builtins.print") as said:
                self.assertRaisesRegex(walk.BadCase, "no cases in folder", walk.cases_of_set, "next")
                for name in ("one", "two"):
                    (here / f"cases/207/{name}.json").write_text("{}")
                self.assertEqual(walk.cases_of_set("next"), ["one"])
                self.assertIn("two is not in this run. It must be green too: --case two", said.call_args.args[0])
                (here / "cases/207/three.json").write_text("{}")
                self.assertRaisesRegex(walk.BadCase, "three is in folder 207", walk.cases_of_set, "next")

    def test_the_beta46_set_names_every_case_of_its_folder(self):
        if not (walk.HERE / "cases/207").is_dir():
            self.skipTest("the cases of feature 207 are not on this branch; a run of the set makes the same check")
        with mock.patch("builtins.print"):
            self.assertIn("nine-stages", walk.cases_of_set("beta46"))


class OfferedLine(unittest.TestCase):
    def offer(self, text, **more):
        offered = {"step": "sync", "pattern": r"put off \S+ to <destination>", **more}
        return walk.offered_line(offered, None, {"sync": Result(text, False)})

    def test_types_the_offered_line_with_its_values(self):
        text = "Refused. Reply `put off T001 to <destination>`.\nAgain: put off T001 to <destination>"
        self.assertEqual(self.offer(text, fill={"destination": "beta46"}), "put off T001 to beta46")

    def test_needs_exactly_one_offer_and_no_open_placeholder(self):
        two = "put off T001 to <destination> or put off T002 to <destination>"
        for text, fill in (("nothing here", {}), (two, {"destination": "x"}), ("put off T001 to <destination>", {})):
            with self.subTest(text=text), self.assertRaises(walk.NoOffer):
                self.offer(text, fill=fill)


    def test_a_deferral_names_the_one_listed_finding_with_this_title(self):
        listed = "2 findings open.\n  - finding-00000000000000a1 (major) First at a.ps1:1\n  - finding-00000000000000b2 (major) Second one at a.ps1:1\nSend a line."
        line = lambda text, title: walk.line_of({"defer": {"step": "review", "finding": title, "to": "the next release"}}, None, {"review": Result(text, False)})
        self.assertEqual(line(listed + "\n" + listed, "Second one"), "defer" + " finding finding-00000000000000b2 to the next release")
        same = listed.replace("Second one", "First")
        for text, title in ((listed, "Second"), (listed, "Third"), (same, "First"), ("nothing here", "First")):
            with self.subTest(text=text, title=title), self.assertRaises(walk.NoOffer):
                line(text, title)
        with self.assertRaises(walk.NoOffer):
            walk.line_of({"defer": {"step": "review", "finding": "First", "to": "x"}}, None, {})

    def test_a_value_can_come_from_the_same_output(self):
        said = "1 major: finding-0a (greet.ps1:1). Reply: put off <id> to <destination>. Also: finding-0a"
        fill = {"id": {"pattern": "finding-[0-9a-f]+"}, "destination": "beta46"}
        self.assertEqual(self.offer(said, fill=fill), "put off finding-0a to beta46")
        for text in (said + " finding-0b", said.replace("finding-0a", "nothing")):
            with self.subTest(text=text), self.assertRaises(walk.NoOffer):
                self.offer(text, fill=fill)


class RecordChecks(unittest.TestCase):
    def check(self, expect, steps, folder="."):
        return Records(pathlib.Path(folder)).check(expect, steps, {"jsonl": []}, None)

    def test_a_step_can_be_checked_by_what_the_product_printed(self):
        wrapped = Result("Exit code 1\n\x1b[31mspecrew.ps1: \x1b[0m\n     | it reported 0\n     | findings needing your attention", True)
        for says, held in (("it reported 0 findings needing", True), ("it reported 1 finding", False)):
            exit_state, text = self.check({"steps": {"review": {"exit": 1, "says": says}}}, {"review": wrapped})
            self.assertEqual((exit_state["held"], text["held"], "reported 0 findings" in text["found"]), (True, held, True))
        self.assertFalse(self.check({"steps": {"review": {"says": "x"}}}, {})[0]["held"])

    def test_a_wrong_exit_state_keeps_the_end_of_the_output(self):
        found = self.check({"steps": {"sync": {"exit": 0}}}, {"sync": Result("Exit code 1\nrefused because", True)})[0]
        self.assertEqual((found["held"], "refused because" in found["output"]), (False, True))

    def test_the_governance_output_is_kept_on_failure_and_in_full_when_the_case_asks(self):
        said = "Iteration 001 is history.\n" + "x" * 5000 + "\nthe last word"
        for code, keep, whole in ((0, None, None), (0, False, None), (0, True, True), (1, None, False), (1, True, True)):
            wanted = {"exit": 0} if keep is None else {"exit": 0, "keep_output": keep}
            with self.subTest(code=code, wanted=wanted):
                found = Records(pathlib.Path(".")).check({"governance": wanted}, {}, {"jsonl": []}, lambda: (code, said))[0]
                self.assertEqual((found["held"], found.get("output")), (code == 0, None if whole is None else said if whole else said[-3000:]))

    def test_a_file_can_be_checked_by_what_it_says(self):
        with tempfile.TemporaryDirectory() as folder:
            (pathlib.Path(folder) / "packet.md").write_text("Findings put off by\n  your lines: 1, of them blocking: 0.\n", encoding="utf-8")
            for name, says, held in (("packet.md", "off by your lines: 1, of", True), ("packet.md", "lines: 2", False), ("gone.md", "lines", False), ("gone.md", ".*", False)):
                with self.subTest(name=name, says=says):
                    found = self.check({"files": {name: {"says": says}}}, {}, folder)
                    self.assertEqual([check["held"] for check in found], [held])

    def test_counts_files_by_pattern(self):
        with tempfile.TemporaryDirectory() as folder:
            place = pathlib.Path(folder) / "specs/001-a/iterations/001"
            (place / "b.pending").mkdir(parents=True)  # a folder is not a file
            (place / "a.md.pending").write_text("x")
            checks = self.check({"count": {"{iteration}/*.pending": 1, "specs/**/*.pending": 0, ".specrew/**/x*": 0}}, {}, folder)
        self.assertEqual([check["held"] for check in checks], [True, False, True])
        self.assertIn("a.md.pending", checks[1]["files"][0])

    def test_counts_new_records_and_sees_changes(self):
        with tempfile.TemporaryDirectory() as folder:
            base = pathlib.Path(folder)
            rows = base / "rows.jsonl"
            rows.write_text('{"kind":"a","id":1}\n')
            records = Records(base)
            expect = {
                "jsonl": [{"file": "rows.jsonl", "match": {"kind": "a"}, "count": 2, "added": 1, "last": {"id": 2}}],
                "unchanged": ["rows.jsonl"],
                "files": {"gone.txt": {"absent": True}},
                "steps": {"sync": {"exit": "nonzero"}},
            }
            before = records.before(expect)
            rows.write_text('{"kind":"a","id":1}\n{"kind":"a","id":2}\n')
            found = {c["item"]: c["held"] for c in records.check(expect, {"sync": Result("Exit code 3\nno", True)}, before, None)}
            self.assertFalse(found.pop("unchanged rows.jsonl"))
            self.assertEqual(len(found), 5)
            self.assertTrue(all(found.values()), found)

    def test_a_step_that_did_not_run_does_not_hold(self):
        for wanted in (0, "nonzero"):
            checks = Records(pathlib.Path(".")).check({"steps": {"sync": {"exit": wanted}}}, {}, {"jsonl": []}, None)
            self.assertFalse(checks[0]["held"])


class AgentParts(unittest.TestCase):
    def test_a_turn_is_finished_when_the_last_part_has_spoken(self):
        def part(name):
            result = yield {"step": name, "run": "x"}
            yield {"say": f"{name} {result.exit}"}

        model = FakeModel(lambda *args, **data: None)
        self.addCleanup(model.close)
        model.begin_turn([part("first"), part("second")])
        ask = lambda *items: [{"role": "assistant", "content": ""}, {"role": "user", "content": list(items)}]
        done = {"type": "tool_result", "content": "Exit code 4", "is_error": True}
        self.assertEqual(model._main(ask({"type": "text", "text": "go"}), b"")["step"], "first")
        self.assertEqual(model._main(ask(done), b"")["step"], "second")
        self.assertFalse(model.finished())
        self.assertEqual(model._main(ask(done), b""), {"say": "second 4"})
        self.assertTrue(model.finished())
        blocked = {"type": "text", "text": "Stop hook feedback:\nSay it, word for word, and add nothing else to it:\n\nThe text."}
        self.assertEqual(model._main(ask(blocked), b""), {"say": "The text."})
        self.assertEqual((model.stop_blocks, model.finished()), (1, True))


def played(name, folder, files, printed={}):
    """The actions of one part in a project with these files. `printed` is what a step prints."""
    root = pathlib.Path(folder) / "project"
    for path, text in files.items():
        (root / path).parent.mkdir(parents=True, exist_ok=True)
        (root / path).write_text(text, encoding="utf-8")
    agent = Agent(root, pathlib.Path("module"), pathlib.Path(folder) / "scripts", Records(root), types.SimpleNamespace(token="t"))
    part, result, out = walk.PARTS[name](agent), None, []
    while True:
        try:
            out.append(part.send(result))
        except StopIteration:
            return out
        if "write" in out[-1]:
            pathlib.Path(out[-1]["write"]).parent.mkdir(parents=True, exist_ok=True)
            pathlib.Path(out[-1]["write"]).write_text(out[-1]["content"], encoding="utf-8")
        result = Result(printed.get(out[-1].get("step"), ""), False)


class PartsForStopsAndDeferrals(unittest.TestCase):
    PLACE = "specs/001-greet/iterations/001"
    GATE = f"{PLACE}/quality/hardening-gate.md"
    LANDED = ".specrew/authority/item-deferrals/landings.jsonl"

    def rows(self, text):
        return {line.split("`")[1]: [cell.strip(" `") for cell in line.strip("|").split("|")] for line in text.splitlines() if line.startswith("| `")}

    def gate(self):
        return "\n".join(f"| `{name}` | `x` | `addressed` | `planning-time-analysis` | `pending-post-implementation` | y | `true` | z | `—` |" for name in EVIDENCE)

    def test_end_review_relays_the_line_and_types_no_answer_of_its_own(self):
        with tempfile.TemporaryDirectory() as folder:
            actions = played("end-review", folder, {f"{self.PLACE}/x": ""})
        self.assertEqual(actions[0]["step"], "review")
        self.assertTrue(actions[0]["run"].endswith("review --live --feature 001-greet --pause-choice stop-here"))

    def test_a_review_with_a_finding_is_not_reported_as_clean(self):
        with tempfile.TemporaryDirectory() as folder:
            text = json.dumps(played("write-review-after-finding", folder, {f"{self.PLACE}/review.md": "## Task Verdicts\n"}))
        self.assertNotIn("found nothing", text)
        self.assertIn("one major finding", text)

    def test_the_change_after_a_round_is_tested_and_committed(self):
        with tempfile.TemporaryDirectory() as folder:
            actions = played("change-script", folder, {f"{self.PLACE}/x": "", "greet.ps1": "first line\n"})
        self.assertEqual([action.get("step") for action in actions], ["write", "tests", "commit", "turn-end", None])
        self.assertEqual(actions[0]["content"], "# Prints one greeting.\nfirst line\n")

    def test_the_later_records_say_that_the_review_found_nothing_only_when_it_did(self):
        files = {f"{self.PLACE}/retro.md": "## What the Review Left Behind\n\n- one\n\n## What Went Well\n", self.GATE: self.gate()}
        store = {".specrew/review/authority/c/run.json": '{"finding_id": "finding-0123456789abcdef"}'}
        said = []
        for found in ({}, store):
            with tempfile.TemporaryDirectory() as folder:
                said.append(json.dumps([played(name, folder, {**files, **found}) for name in ("write-retro", "close-iteration", "close-feature")]))
        for claim in ("the review found nothing", "review round 1 passed", "Nothing is left open"):
            self.assertEqual([claim in text for text in said], [True, False], claim)
        self.assertIn("What the Review Left Behind", said[1])

    def test_the_record_can_be_committed_before_the_last_round_and_the_sign_off_asked_for_without_a_commit(self):
        state = lambda stage: {".specrew/start-context.json": json.dumps({"boundary_enforcement": {"pending_next_boundary": stage}})}
        with tempfile.TemporaryDirectory() as folder:
            record = played("commit-review-record", folder, {f"{self.PLACE}/review.md": "## Task Verdicts\n"})
            refused = played("ask-for-sign-off", folder, state(None))
            opened = played("ask-for-sign-off", folder, state("review-signoff"))
        steps = lambda actions: [action["step"] for action in actions if "step" in action]
        self.assertIn("commit", steps(record))
        self.assertNotIn("sync", steps(record))
        for actions in (refused, opened):  # nothing written and nothing committed: that would change what the review looked at
            self.assertEqual(steps(actions), ["sync", "turn-end"])
            self.assertIn("-BoundaryType review-signoff", actions[0]["run"])
        self.assertEqual(["-Kind boundary" in json.dumps(actions) for actions in (record, refused, opened)], [False, False, True])
        self.assertNotIn("found nothing", json.dumps(opened))

    def test_the_question_about_the_findings_is_asked_and_shown_as_the_product_prints_it(self):
        block = "What happened: 1 of 2 rounds used; 2 findings open.\n  - finding-0a (major) First at a.ps1:1"
        said = f"The review stop is recorded and waits. Show them this block as it is, then stop:\n\n{block}\n"
        with tempfile.TemporaryDirectory() as folder:
            actions = played("ask-about-findings", folder, {f"{self.PLACE}/x": ""}, {"review": said})
        self.assertIn("specrew-review.ps1' -ProjectPath . --ask 'What should happen to the open major findings?' --feature 001-greet --iteration 001", actions[0]["run"])
        self.assertEqual([action.get("step") for action in actions], ["review", "turn-end", None])
        self.assertEqual(actions[-1], {"say": block})

    def test_one_concern_stays_open_until_its_deferral_is_recorded(self):
        with tempfile.TemporaryDirectory() as folder:
            first = played("evidence-but-one", folder, {self.GATE: self.gate()})
            open_one = self.rows(first[0]["content"])
            before = played("close-after-deferral", folder, {})
            row = {"outcome": "landed", "decision_id": "typed-1", "verdict_text": "put off security-surface"}
            after = played("close-after-deferral", folder, {self.LANDED: json.dumps({**row, "outcome": "refused", "decision_id": "no"}) + "\n" + json.dumps(row) + "\n"})
            still_refused, opened = json.dumps(before), json.dumps(played("close-after-deferral", folder, {".specrew/start-context.json": json.dumps(
                {"boundary_enforcement": {"pending_next_boundary": "iteration-closeout"}})}))
        self.assertEqual({name: cells[4] for name, cells in open_one.items()}, {
            "security-surface": "pending-post-implementation", "error-handling-expectations": "recorded", "test-integrity-targets": "recorded"})
        self.assertNotIn("write", json.dumps([list(action) for action in before]))  # nothing recorded, nothing claimed
        changed = self.rows(next(action for action in after if "write" in action)["content"])["security-surface"]
        self.assertEqual((changed[2], changed[-1]), ("deferred-with-approval", "typed-1"))
        self.assertEqual(("-Kind boundary" in still_refused, "-Kind boundary" in opened), (False, True))  # an opened stage is shown with its packet
        self.assertIn("security-surface", opened)
        for actions in (first, before, after):
            self.assertTrue(any("-BoundaryType iteration-closeout" in action.get("run", "") for action in actions))


class NextIteration(unittest.TestCase):
    """The second iteration of one feature: its own number and tasks, and nothing of the first one lost."""

    def chain(self, folder, names, files):
        out = {}
        for name in names:
            out[name] = played(name, folder, files if name == names[0] else {})
        return out

    def test_the_second_iteration_has_its_own_number_and_keeps_the_first(self):
        from agent import parts
        fill = lambda text: text.format(today="2027-01-01", spec="spec")
        feature = "specs/001-greet"
        files = {
            f"{feature}/iterations/001/plan.md": "first", f"{feature}/plan.md": fill(parts.PLAN), f"{feature}/tasks.md": parts.TASKS,
            f"{feature}/iterations/002/quality/x": "", f"{feature}/iterations/002/state.md": "**Last Completed Task**: (none)",
            "greet.ps1": "# Prints one greeting.\n" + parts.GREET, "tests/greet.Tests.ps1": parts.GREET_TESTS,
        }
        with tempfile.TemporaryDirectory() as folder:
            out = self.chain(folder, ["write-next-plan", "write-next-tasks", "build-next"], files)
            read = lambda path: (pathlib.Path(folder) / "project" / path).read_text(encoding="utf-8")
            plan, tasks, first, second, state = (read(f"{feature}/{p}") for p in ("plan.md", "tasks.md", "iterations/001/plan.md", "iterations/002/plan.md", "iterations/002/state.md"))
            script, tests = read("greet.ps1"), read("tests/greet.Tests.ps1")
        self.assertEqual((plan.count("iteration-001:"), plan.count("iteration-002:"), plan.count("```yaml"), first), (1, 1, 1, "first"))
        self.assertTrue(all(f"] {task} " in tasks for task in ("T001", "T002", "T003", "T004")))
        self.assertIn("# Iteration Plan: 002", second)
        self.assertNotRegex(second, r"T00[12]|FR-002|greeting and the empty")
        self.assertEqual(second.count("| done | Claude |"), 2)
        self.assertIn("**Last Completed Task**: T004", state)
        self.assertIn("$Name.Trim()", script)
        self.assertEqual((tests.count("It '"), tests.count("{") - tests.count("}")), (3, 0))
        said = json.dumps(out)
        self.assertNotIn("-IterationNumber 001", said)
        self.assertNotIn("iterations/001", said)

    def test_the_next_iteration_starts_before_its_folder_exists(self):
        with tempfile.TemporaryDirectory() as folder:
            actions = played("offer-next-options", folder, {"specs/001-greet/iterations/001/x": ""})
        self.assertEqual([action.get("step") for action in actions], ["setup-plan", "write", "commit", "turn-end", None])
        self.assertTrue(actions[1]["write"].endswith("001-greet/iterations/002/design-analysis.md"))
        self.assertIn("**Iteration**: 002", actions[1]["content"])

    def test_a_name_that_is_not_settled_stops_the_part(self):
        files = {"specs/001-greet/iterations/001/x": ""}
        for name, gap in (("record-fix", "record-fix"), ("write-plan-not-before-release", "plan-statement")):
            with tempfile.TemporaryDirectory() as folder, mock.patch.dict("agent.kit.GAPS", {gap: None}), self.assertRaisesRegex(NotImplementedError, "has not settled"):
                played(name, folder, files)

    def test_only_the_plan_that_says_so_is_not_before_a_release(self):
        for name, expected in (("write-plan", 0), ("write-plan-not-before-release", 1)):
            with tempfile.TemporaryDirectory() as folder:
                played(name, folder, {"specs/001-greet/iterations/001/x": ""})
                plan = (pathlib.Path(folder) / "project/specs/001-greet/iterations/001/plan.md").read_text(encoding="utf-8")
            self.assertEqual(len(re.findall(r"(?m)^\*\*Before a Release\*\*: no$", plan)), expected)

    def test_the_fix_names_the_one_finding_of_the_round_and_the_newest_commit_of_the_script(self):
        known = "finding-0123456789abcdef"
        for printed, names in ((f"[major] {known} Scripted finding 1", 1), ("[major] Scripted finding 1", 0)):
            model = types.SimpleNamespace(token="t", outputs={"review": Result(printed, False)})
            with tempfile.TemporaryDirectory() as folder:
                root = pathlib.Path(folder) / "project"
                (root / "specs/001-greet/iterations/001").mkdir(parents=True)
                part = walk.PARTS["record-fix"](Agent(root, pathlib.Path("module"), pathlib.Path(folder) / "scripts", Records(root), model))
                if not names:  # a round that prints no id gives the agent nothing to name
                    self.assertRaisesRegex(ValueError, "named 0 findings", next, part)
                    continue
                self.assertIn("-- greet.ps1", next(part)["run"])  # the review record was committed after the fix
                self.assertTrue(part.send(Result("abc123\n", False))["run"].endswith(f"review --record-fix {known} --commit abc123"))

    def test_the_plan_packet_has_the_sentence_about_a_release_only_when_specrew_asks_for_it(self):
        sentence = "Iteration 001 is not before a release: its review can be signed off with fixes that no review round has seen, each one named."
        asked = f"# Stop\nBefore a release line (include it verbatim in the packet's What Needs Your Review): {sentence}\n"
        for text, expected in ((asked, True), ("# Stop\n", False)):
            files = {"specs/001-greet/iterations/001/x": "", ".specrew/runtime/pending-verdict-stop.md": text}
            with tempfile.TemporaryDirectory() as folder:
                packet = played("write-plan-not-before-release", folder, files)[-1]["say"]
            self.assertEqual(sentence in packet.split("## What Needs Your Review")[1].split("## What Happens Next")[0], expected)

    def test_the_report_of_the_newest_round_is_read_before_the_record_is_written(self):
        runs = ".specrew/review/authority/campaigns/cmp-001-greet-{}/runs/run-20270101-{}-0a1b2c3d/report.md"
        files = {runs.format("i001", "100000000"): "old", runs.format("i002", "200000000"): "new", "specs/001-greet/iterations/002/review.md": "# Review"}
        with tempfile.TemporaryDirectory() as folder:
            actions = played("write-review-of-carried-fix", folder, files)
        self.assertEqual((actions[0]["step"], actions[0]["run"]), ("round-report", "cat " + runs.format("i002", "200000000")))

    def test_a_fix_of_a_round_that_an_earlier_conversation_ran_is_named_from_its_report(self):
        known, run = "finding-0123456789abcdef", ".specrew/review/authority/campaigns/cmp-001-greet-i001/runs/run-20270101-100000000-0a1b2c3d/report.md"
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder) / "project"
            for path in (run, "specs/001-greet/iterations/001/x"):
                (root / path).parent.mkdir(parents=True)
                (root / path).write_text("x")
            model = types.SimpleNamespace(token="t", outputs={})
            part = walk.PARTS["record-fix"](Agent(root, pathlib.Path("module"), pathlib.Path(folder) / "scripts", Records(root), model))
            self.assertEqual(next(part), {"step": "round-report", "run": f"cat {run}"})
            self.assertEqual(part.send(Result(f"| `{known}` | major |", False))["step"], "fix-commit")
            self.assertTrue(part.send(Result("abc123\n", False))["run"].endswith(f"review --record-fix {known} --commit abc123"))

    def test_an_old_review_block_is_replaced_by_the_one_that_the_check_prints(self):
        block = "<!-- SPECREW-DERIVED-INDEPENDENT-REVIEW v1 -->\n{}\n<!-- /SPECREW-DERIVED-INDEPENDENT-REVIEW -->".format
        path = "specs/001-greet/iterations/001/review.md"
        record = f"# Review\n\n{block('- No run')}\n\n## Task Verdicts\n"
        said = f"FAIL review.md does not match. Derived:\n{block('- Run: run-2')}\n[validator-timing]\n"
        with tempfile.TemporaryDirectory() as folder:
            actions = played("renew-review-block", folder, {path: record}, {"governance-before": said})
            written = (pathlib.Path(folder) / "project" / path).read_text(encoding="utf-8")
        self.assertEqual(written, record.replace("- No run", "- Run: run-2"))
        steps = [action["step"] for action in actions if action.get("step")]
        self.assertEqual([step for step in steps if step in ("governance-before", "commit", "governance", "sync")], ["governance-before", "commit", "governance"])
        for printed, files in (("nothing is wrong", {path: record}), (said + said, {path: record}), (said, {path: "no block"})):
            with self.subTest(printed=printed), tempfile.TemporaryDirectory() as folder, self.assertRaises(ValueError):
                played("renew-review-block", folder, files, {"governance-before": printed})

    def test_the_sign_off_after_a_confirmed_fix_reads_the_report_and_commits_nothing(self):
        run = ".specrew/review/authority/campaigns/cmp-001-greet-i001/runs/run-20270101-100000000-0a1b2c3d/report.md"
        with tempfile.TemporaryDirectory() as folder:
            actions = played("ask-for-sign-off-after-confirmed-fix", folder, {run: "x", "specs/001-greet/iterations/001/x": ""})
        self.assertEqual([action["step"] for action in actions if action.get("step")][:2], ["round-report", "sync"])
        self.assertNotIn("commit", [action.get("step") for action in actions])

    def test_what_the_sign_off_wrote_is_committed_without_words(self):
        with tempfile.TemporaryDirectory() as folder:
            actions = played("commit-sign-off-writes", folder, {"specs/001-greet/iterations/001/x": ""})
        self.assertEqual([action.get("step") for action in actions], ["commit"])


class Workarounds(unittest.TestCase):
    def test_an_optional_one_is_off_until_the_run_asks_and_each_use_is_listed(self):
        with tempfile.TemporaryDirectory() as folder:
            here = pathlib.Path(folder)
            plain = Agent(here, here, here / "s", None, None)
            asked = Agent(here, here, here / "s", None, None, ["retro-pending-drafts"])
            self.assertFalse(plain.work_around("retro-pending-drafts"))
            self.assertTrue(plain.work_around("review-block"))
            self.assertTrue(asked.work_around("retro-pending-drafts"))
            self.assertEqual((plain.used, asked.used), (["review-block"], ["retro-pending-drafts"]))


class TwoModules(unittest.TestCase):
    """A case can start from a project that an earlier module made."""

    # A harmless stand-in for the product: its update writes who ran it, and ends as the file "ends-with" says.
    SPECREW = """function specrew {
    Set-Content updated.txt "$args by $(Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))"
    Add-Content old.txt 'changed'
    if (Test-Path lines.txt) { [IO.File]::WriteAllText("$PWD/lines.txt", "one`ntwo`n") }
    'the update says something'
    'x' * 4000
    'the last word'
    $code = if (Test-Path ends-with) { [int](Get-Content ends-with) } else { 0 }
    cmd /c exit $code
}"""
    CASE = {"id": "second", "start": {"from": "case", "case": "nine-stages", "after": "ask", "module": "earlier"}, "turns": []}

    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.root = project.RunRoot(pathlib.Path(folder.name) / "r")
        self.addCleanup(self.root.close)
        self.installs = ["version squad 1", "file 1 a", "file 1 b"]
        listed = mock.patch.object(walk, "real_installs", side_effect=lambda: list(self.installs))
        self.listed = listed.start()
        self.addCleanup(listed.stop)
        self.earlier = self.pack(folder.name, "earlier", ["retro-pending-drafts"])
        self.candidate = self.pack(folder.name, "candidate")

    def pack(self, folder, build, allowed=()):
        source = pathlib.Path(folder) / build / "Specrew"
        source.mkdir(parents=True)
        (source / "build-stamp.json").write_text(json.dumps({"commit": build}))
        (source / "Specrew.psm1").write_text(self.SPECREW)
        (source / "Specrew.psd1").write_text("@{\n    ModuleVersion = '0.0.1'\n    RootModule = 'Specrew.psm1'\n    FunctionsToExport = 'specrew'\n}\n")
        engine = project.HERE.parent.parent / "scripts" / "internal" / "continuous-co-review"
        rule = source / project.AUTHORITY
        rule.parent.mkdir(parents=True)
        shutil.copy(engine / rule.name, rule)
        (rule.parent / "review-authority-mode.json").write_text(json.dumps({"schema_version": "1.0", "mode": "campaign"}))
        return walk.packed(self.root, source, allowed)

    def second(self, **more):
        one = walk.Walk(self.root, self.candidate, self.root.path / "runs" / f"{time.time_ns():x}", **more)
        self.addCleanup(one.log.close)
        return one

    def test_each_half_has_only_its_own_workarounds(self):
        one = self.second(earlier=self.earlier)
        with mock.patch.object(walk, "Walk") as first, mock.patch("builtins.print"):
            first.return_value.run.return_value = {"exit": walk.FAILED}
            with self.assertRaisesRegex(RuntimeError, "earlier case"):
                one.prepare(self.CASE)
        self.assertIs(first.call_args.args[1], self.earlier)
        self.assertEqual((self.earlier.allowed, one.module.allowed), (("retro-pending-drafts",), ()))
        agent = one.agent(model=None)
        self.assertFalse(agent.work_around("retro-pending-drafts"))
        self.assertEqual(agent.module, self.candidate.path.as_posix())

    def saved(self, module=None, used=(), files=None, **more):
        """A project as the first case leaves it after its first turn."""
        first = walk.Walk(self.root, module or self.earlier, self.root.path / "runs" / f"{time.time_ns():x}", **more)
        self.addCleanup(first.log.close)
        self.root.clear_live()
        self.root.home.mkdir()
        self.root.project.mkdir()
        (self.root.home / ".gitconfig").write_text("[user]\nname = walk\nemail = walk@example.invalid\n[core]\nautocrlf = true\n")
        (self.root.project / "old.txt").write_text("old\n")
        for name, text in (files or {}).items():
            (self.root.project / name).parent.mkdir(parents=True, exist_ok=True)
            (self.root.project / name).write_text(text, newline="")
        self.git("init", "-q")
        first.keep(walk.load_case("nine-stages"), "ask", used)
        return first

    def git(self, *arguments):
        env = {**os.environ, "HOME": str(self.root.home), "USERPROFILE": str(self.root.home)}
        done = subprocess.run(["git", *arguments], cwd=self.root.project, env=env, capture_output=True, text=True, check=True)
        return done.stdout.splitlines()

    UPDATED = {**CASE, "start": {**CASE["start"], "update": True}}

    def test_the_candidate_updates_the_project_between_two_sessions(self):
        self.saved(files={"lines.txt": "one\r\ntwo\r\n"})
        one = self.second(earlier=self.earlier)
        self.assertFalse(one.prepare(self.UPDATED))  # a new conversation: the old host could not change its module
        self.assertEqual((self.root.project / "updated.txt").read_text().strip(), f"update by {self.candidate.path.parent.parent.name}")
        self.assertEqual(self.git("log", "--format=%s"), ["the update", "the state before the update"])
        self.assertEqual(self.git("status", "--porcelain"), [])
        record = one.update_record
        self.assertGreater(record.pop("seconds"), 0)
        self.assertTrue(record.pop("output").endswith("the last word\n"))
        self.assertIn("the update says something", (one.folder / "update.txt").read_text(encoding="utf-8"))  # said before 4000 other characters
        self.assertEqual(record, {"exit": 0, "changed_files": 2, "only_line_endings": 1, "real_installs": {"files": 2, "versions": ["squad 1"], "changes": 0}, "candidate_in": {"SPECREW_MODULE_PATH": True, "PSModulePath": True}})

    def test_a_stored_review_must_come_through_the_update_unchanged(self):
        stored = ".specrew/review/authority/campaigns/c/runs/r/result.json"
        later = self.root.project / ".specrew/review/authority/later.json"
        for files, harm, problem in (
            ({stored: "one"}, None, None),
            ({stored: "one"}, lambda: later.write_text("new"), None),  # a new file takes nothing away
            ({stored: "one"}, lambda: (self.root.project / stored).write_text("two"), "runs/r/result.json"),
            ({stored: "one"}, lambda: (self.root.project / stored).unlink(), "runs/r/result.json"),
            ({}, None, "there was none"),
        ):
            with self.subTest(files=files, problem=problem), mock.patch("builtins.print"):
                self.saved(files=files)
                one = self.second(earlier=self.earlier)
                one.prepare(self.UPDATED)
                if harm:
                    harm()
                one.check_stored_review(False)  # recorded in any case, and a fault only where the case asks for it
                self.assertEqual(one.update_record["review_store"]["files"], len(files))
                if problem:
                    self.assertRaisesRegex(walk.UpdateFailed, problem, one.check_stored_review, True)
                else:
                    one.check_stored_review(True)

    def test_an_update_that_touches_the_real_installs_stops_the_walk(self):
        self.saved()
        one = self.second(earlier=self.earlier)
        self.listed.side_effect = [["file 1 a", "file 1 b"], ["file 2 a", "file 1 b"]]
        with mock.patch("builtins.print"):
            result = one.run(self.UPDATED)
        self.assertEqual((result["exit"], result["turns"], result["update"]["real_installs"]["changes"]), (walk.CHANGED, [], 2))
        self.assertIn("npm or uv", result["stopped"])
        self.assertEqual((one.folder / "installs-changes.txt").read_text(encoding="utf-8").splitlines(), ["before file 1 a", "after  file 2 a"])
        self.assertEqual(self.git("log", "--format=%s"), ["the state before the update"])  # the update is left uncommitted, as it was found

    def test_an_update_that_fails_fails_the_case(self):
        self.saved(files={"ends-with": "4"})
        one = self.second(earlier=self.earlier)
        with mock.patch("builtins.print"):
            result = one.run(self.UPDATED)
        self.assertEqual((result["exit"], result["update"]["exit"], result["turns"]), (walk.FAILED, 4, []))
        self.assertEqual((result["module"], result["earlier_module"]), (self.candidate.facts(), self.earlier.facts()))
        self.assertIn("update ended with 4", result["stopped"])
        self.assertIn("the update says something", (one.folder / "update.txt").read_text(encoding="utf-8"))

    def test_no_update_runs_while_a_variable_still_names_the_earlier_module(self):
        whole = self.root.environment
        for name in ("SPECREW_MODULE_PATH", "PSModulePath"):
            with self.subTest(name):
                self.saved()

                def mixed(module, *more):
                    return {**whole(module, *more), name: whole(self.earlier.path, *more)[name]}

                one = self.second(earlier=self.earlier)
                with mock.patch.object(self.root, "environment", mixed), self.assertRaisesRegex(walk.Refused, name):
                    one.prepare(self.UPDATED)
                self.assertFalse(one.update_record["candidate_in"][name])
                self.assertFalse((self.root.project / "updated.txt").exists())

    def test_a_start_version_that_is_named_must_be_the_one_given(self):
        given = walk.dataclasses.replace(self.earlier, version="0.40.0-beta45")
        named, free = {"id": "one", "start": {"from_version": "0.40.0-beta45"}}, {"id": "two", "start": {}}
        other = walk.dataclasses.replace(given, version="0.40.0-beta44")
        self.assertIsNone(walk.wrong_start([named, free], None, given))
        self.assertIsNone(walk.wrong_start([free], "beta46", given))
        self.assertIsNone(walk.wrong_start([free], "beta45", None))  # that set names no version
        for cases, name, earlier, said in (([named], None, other, "one starts from"), ([free], "beta46", other, "set beta46 starts from"), ([named], None, None, "no earlier module")):
            with self.subTest(said=said):
                self.assertIn(said, walk.wrong_start(cases, name, earlier))

    def test_a_run_from_another_version_starts_nothing(self):
        arguments = ["walk.py", "--module", "new", "--from-module", "old", "--case", "one", "--root", str(self.root.path.parent / "other")]
        case = {"id": "one", "start": {"from_version": "0.40.0-beta45"}}
        with mock.patch.object(sys, "argv", arguments), mock.patch.object(walk, "load_case", return_value=case), mock.patch.object(walk, "packed", side_effect=[self.candidate, self.earlier]):
            with mock.patch.object(walk, "Walk") as started, mock.patch("builtins.print") as said:
                self.assertEqual(walk.main(), walk.BAD_CASE)
        started.assert_not_called()
        self.assertIn("one starts from 0.40.0-beta45, and --from-module gives", str(said.call_args.args[0]))

    def test_two_names_for_one_module_are_refused(self):
        with self.assertRaisesRegex(walk.BadCase, "same"):
            walk.tell_apart(self.candidate, self.candidate)
        with self.assertRaisesRegex(walk.BadCase, "same"):
            walk.tell_apart(self.candidate, walk.dataclasses.replace(self.earlier, build="candidate"))
        walk.tell_apart(self.candidate, self.earlier)

    def test_a_project_from_the_upgraded_half_keeps_both_modules_and_their_lists(self):
        """The candidate never used the workaround, but the project went through it with the earlier module."""
        self.saved(used=["retro-pending-drafts"])
        one = self.second(earlier=self.earlier)
        one.prepare(self.UPDATED)
        one.keep(walk.load_case("nine-stages"), "ask", [])
        note = self.root.note(self.candidate.content, "nine-stages", "ask")
        self.assertEqual((note["module"], note["earlier_module"]), (self.candidate.facts(), self.earlier.facts()))
        fits = lambda earlier: self.second(earlier=earlier).misfit(note, walk.load_case("nine-stages"), self.candidate)
        self.assertIsNone(fits(self.earlier))
        self.assertIn("earlier module", fits(None))

    def walked_again(self, one):
        """True when prepare walks the first case instead of restoring its project."""
        with mock.patch.object(walk, "Walk") as again, mock.patch("builtins.print"):
            again.return_value.run.return_value = {"exit": walk.FAILED}
            try:
                one.prepare(self.CASE)
            except RuntimeError:
                pass
        return again.called

    def test_a_saved_project_is_restored_and_the_result_says_whose_it_is(self):
        self.saved(used=["review-block", "retro-pending-drafts"])
        one = self.second(earlier=self.earlier)
        self.assertFalse(self.walked_again(one))
        found = one.earlier_project
        self.assertEqual((found["case"], found["after"], found["walked"]), ("nine-stages", "ask", False))
        self.assertEqual((found["driver"], found["workarounds"]), (walk.DRIVER, ["retro-pending-drafts", "review-block"]))

    def test_a_saved_project_that_does_not_fit_is_refused(self):
        note = self.root.saved(self.earlier.content, "nine-stages", "ask") / "made-by.json"
        self.saved(used=["retro-pending-drafts"])
        good = json.loads(note.read_text(encoding="utf-8"))
        strict = walk.dataclasses.replace(self.earlier, allowed=())
        for words, change, module in (
            ("another version of the driver", {"code": "0"}, self.earlier),
            ("another version of the case", {"case_content": "0"}, self.earlier),
            ("another build", {"module": {**good["module"], "build": "0"}}, self.earlier),
            ("retro-pending-drafts", {}, strict),
        ):
            with self.subTest(words):
                note.write_text(json.dumps({**good, **change}), encoding="utf-8")
                with self.assertRaisesRegex(walk.Refused, f"{words}.*--fresh"):
                    self.second(earlier=module).prepare(self.CASE)
        note.unlink()
        with self.assertRaisesRegex(walk.Refused, "does not say.*--fresh"):
            self.second(earlier=self.earlier).prepare(self.CASE)

    def test_a_fresh_run_restores_only_what_it_walked_itself(self):
        self.saved(run="yesterday")
        self.assertTrue(self.walked_again(self.second(earlier=self.earlier, run="today", fresh=True)))
        self.saved(run="today")
        self.assertFalse(self.walked_again(self.second(earlier=self.earlier, run="today", fresh=True)))

    def test_only_the_code_counts_as_the_driver_of_a_saved_project(self):
        """A new case or a new sentence in the README does not change what an old project went through."""
        with tempfile.TemporaryDirectory() as folder:
            folder = pathlib.Path(folder)
            (folder / "agent").mkdir()
            for name in ("walk.py", "agent/parts.py", "stand_in.cs", "test_driver.py", "README.md"):
                (folder / name).write_text("a")
            first = project.driver_code(folder)
            for name, same in (("README.md", True), ("test_driver.py", True), ("agent/parts.py", False), ("stand_in.cs", False)):
                before = project.driver_code(folder)
                (folder / name).write_text("b")
                self.assertEqual(project.driver_code(folder) == before, same, name)
            self.assertNotEqual(project.driver_code(folder), first)

    def test_a_case_with_an_earlier_module_needs_one(self):
        with self.assertRaisesRegex(walk.BadCase, "earlier module"):
            self.second().prepare(self.CASE)


def everything_said(folder, *earlier):
    """Drives every part of the nine-stage case without a host, and returns all that the agent runs, writes and says."""
    root = pathlib.Path(folder) / "project"
    for name in earlier:
        (root / "specs" / name / "iterations" / "001").mkdir(parents=True)
    scripts = pathlib.Path(folder) / "scripts"
    agent = Agent(root, pathlib.Path("module"), scripts, Records(root), types.SimpleNamespace(token="t"))
    agent.read = lambda path: (root / path).read_text(encoding="utf-8") if (root / path).is_file() else ""
    said = []
    for turn in walk.load_case("nine-stages")["turns"]:
        for name in walk.parts_of(turn):
            part, result = walk.PARTS[name](agent), None
            while True:
                try:
                    action = part.send(result)
                except StopIteration:
                    break
                said.append({key: value.replace(root.as_posix(), "") for key, value in action.items()})
                if action.get("step") == "create-feature":
                    name = re.search(r"-ShortName (\w+)", action["run"])[1]
                    (root / "specs" / f"{len(earlier) + 1:03}-{name}" / "iterations" / "001").mkdir(parents=True)
                if "write" in action:
                    path = pathlib.Path(action["write"])
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text(action["content"], encoding="utf-8")
                result = Result("", False)
    return said + [{"script": file.read_text(encoding="utf-8")} for file in sorted(scripts.iterdir())] + [{"examined": " ".join(agent.model.examined)}]


class RealInstalls(unittest.TestCase):
    def test_the_listing_names_versions_and_sees_each_change(self):
        with tempfile.TemporaryDirectory() as folder:
            squad = pathlib.Path(folder) / "AppData/Roaming/npm/node_modules/@someone/squad-cli/package.json"
            specify = pathlib.Path(folder) / "AppData/Roaming/uv/tools/specify-cli/Lib/site-packages/specify_cli-0.1.2.dist-info/METADATA"
            for file, text in ((squad, '{"name": "@someone/squad-cli", "version": "0.9.0"}'), (specify, "x")):
                file.parent.mkdir(parents=True)
                file.write_text(text)
            first = project.real_installs(folder)
            self.assertEqual(first[:2], ["version @someone/squad-cli 0.9.0", "version specify_cli 0.1.2"])
            self.assertEqual((len([line for line in first if line.startswith("file ")]), "missing .local/bin" in first), (2, True))
            self.assertEqual(project.real_installs(folder), first)
            (specify.parent / "RECORD").write_text("new")
            self.assertEqual(len(set(project.real_installs(folder)) ^ set(first)), 1)


class SecondFeature(unittest.TestCase):
    """The scripted agent builds a second feature in a project that already has one."""

    def test_the_second_feature_says_nothing_of_the_first(self):
        with tempfile.TemporaryDirectory() as folder:
            said = everything_said(folder, "001-greet")
        text = json.dumps(said)
        self.assertEqual(re.findall(r"(?i).{0,30}(?:greet|hello|\(001\)|001-).{0,30}", text), [])
        for expected in ("002-farewell", "-ShortName farewell", "farewell.ps1", "tests/farewell.Tests.ps1", "Goodbye, $Name!", "farewell-tests", "(002)"):
            self.assertIn(expected, text)

    def test_the_first_feature_keeps_its_words(self):
        with tempfile.TemporaryDirectory() as folder:
            text = json.dumps(everything_said(folder))
        self.assertEqual(re.findall(r"(?i).{0,30}(?:farewell|goodbye|\(002\)).{0,30}", text), [])
        self.assertIn("-ShortName greet", text)


class ModelServer(unittest.TestCase):
    def test_close_lets_go_of_the_port(self):
        model = FakeModel(lambda *args, **data: None)
        address = model._server.server_address
        socket.create_connection(address, 2).close()
        model.close()
        self.assertEqual(model._server.socket.fileno(), -1)
        with self.assertRaises(OSError):
            socket.create_connection(address, 2).close()


class Reviewer(unittest.TestCase):
    def test_reports_the_findings_of_the_case(self):
        text = 'run_id = "run-1"\ntarget_digest = "d"\nexact path:\n C:/x/candidate.json'
        clean = json.loads(reviewer_answer(text, False, [], ["a.ps1"])["content"])
        found = json.loads(reviewer_answer(text, False, [{"severity": "minor"}], ["a.ps1"])["content"])
        self.assertEqual((clean["verdict"], found["verdict"], found["findings"][0]["severity"]), ("pass", "findings", "minor"))

    ASKED = (
        'run_id = "run-1"\ntarget_digest = "d"\nClosed, do not report again:\n- finding-cccccccccccccccc (major) Closed at a.ps1:1\n\n'
        "Open findings from earlier rounds. For each one, say in finding_resolutions whether it is resolved.\n"
        "- finding-aaaaaaaaaaaaaaaa (major) One at a.ps1:1\n- finding-bbbbbbbbbbbbbbbb (blocking) Two\n\n"
        "Another list:\n- finding-dddddddddddddddd (major) Four\nexact path:\n C:/x/candidate.json"
    )

    def answer(self, earlier, findings=()):
        return json.loads(reviewer_answer(self.ASKED, False, list(findings), ["a.ps1"], earlier)["content"])

    def test_answers_the_earlier_findings_it_is_asked_about_and_no_others(self):
        self.assertEqual(listed_earlier(self.ASKED), ["finding-aaaaaaaaaaaaaaaa", "finding-bbbbbbbbbbbbbbbb"])
        self.assertEqual(listed_earlier(self.ASKED.replace("\n", "\r\n")), listed_earlier(self.ASKED))
        still, resolved, silent, both = self.answer("still-open"), self.answer("resolved"), self.answer(None), self.answer("resolved", [{}])
        self.assertEqual((still["verdict"], still["findings"], [r["status"] for r in still["finding_resolutions"]]), ("findings", [], ["still-open"] * 2))
        self.assertEqual((resolved["verdict"], both["verdict"]), ("pass", "findings"))
        self.assertNotIn("finding_resolutions", silent)

    def test_what_the_reviewer_was_told_is_a_step_and_an_answer_to_nothing_fails_the_turn(self):
        model = FakeModel(lambda *args, **data: None)
        self.addCleanup(model.close)
        ask = lambda text: model.answer({"messages": [{"role": "user", "content": "Review candidate contract 1.0\n" + text}]}, b"")
        model.earlier = "still-open"
        ask(self.ASKED)
        self.assertIn("finding-aaaaaaaaaaaaaaaa", model.steps["reviewer"].text)
        self.assertIsNone(model.failure())
        ask("exact path:\n C:/x/candidate.json")
        self.assertIn("asked about none", model.failure())


if __name__ == "__main__":
    unittest.main()
