"""The throwaway project and its private home. Everything lives under one run root that the driver marked as its own."""
import hashlib
import json
import msvcrt
import os
import pathlib
import shutil
import subprocess
import time
import uuid

from job import Job

MACHINE_STATE = pathlib.Path(__file__).resolve().parent.parent / "support" / "real-host-machine-state.ps1"
INSTALLS = MACHINE_STATE.with_name("real-host-installs.ps1")
MARKER = ".specrew-real-host-root"
NOTE = "made-by.json"  # beside each saved project
HERE = pathlib.Path(__file__).resolve().parent
SCRIPTS = ".specify/extensions/specrew-speckit/scripts"
# The throwaway session, its hooks and the scripted commands get these variables and no others. README.md lists them for review.
# PASSED keep the value of the shell that starts the walk: what Windows and its programs need, and nothing personal or secret.
PASSED = (
    "SYSTEMROOT", "WINDIR", "SYSTEMDRIVE", "COMSPEC", "PATHEXT", "OS", "TEMP", "TMP",
    "NUMBER_OF_PROCESSORS", "PROCESSOR_ARCHITECTURE", "PROCESSOR_IDENTIFIER", "PROCESSOR_LEVEL", "PROCESSOR_REVISION",
    "PROGRAMDATA", "ALLUSERSPROFILE", "PUBLIC", "PROGRAMFILES", "PROGRAMFILES(X86)", "PROGRAMW6432",
    "COMMONPROGRAMFILES", "COMMONPROGRAMFILES(X86)", "COMMONPROGRAMW6432",
)
# SET get a value from the driver. USERNAME, USERDOMAIN and COMPUTERNAME are made up; a program can still ask Windows for the real ones. PATH and PSModulePath are the shell's own, with the walk's folders in front.
SET = (
    "HOME", "USERPROFILE", "HOMEDRIVE", "HOMEPATH", "APPDATA", "LOCALAPPDATA", "CLAUDE_CONFIG_DIR", "CODEX_HOME",
    "SPECREW_USER_HOME_OVERRIDE", "SPECREW_MODULE_PATH", "PSModulePath", "PATH", "npm_config_prefix", "npm_config_cache",
    "UV_TOOL_DIR", "UV_TOOL_BIN_DIR", "UV_CACHE_DIR", "ANTHROPIC_BASE_URL", "ANTHROPIC_AUTH_TOKEN", "DISABLE_AUTOUPDATER",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC", "TERM", "USERNAME", "USERDOMAIN", "COMPUTERNAME",
)

# Programs that Specrew may start and a walk must not: other hosts, and the GitHub tool, whose sign-in the private home does not replace.
STAND_INS = ("codex", "copilot", "gh")
# The product's own rule for who may start a review. Only "campaign" keeps every review inside the walk: see README.md.
AUTHORITY = "scripts/internal/continuous-co-review/review-authority-cutover.ps1"
DETACHED = (".specrew/review/pending", ".specrew/runtime/co-review-navigator-state.json")  # where Specrew records a detached review
COMPILER = pathlib.Path(os.environ["SYSTEMROOT"]) / "Microsoft.NET" / "Framework64" / "v4.0.30319" / "csc.exe"  # part of Windows
# The key of a real-model walk. It has its own name, so that the developer's daily tools do not pick it up.
MODEL_KEY = "SPECREW_WALK_ANTHROPIC_API_KEY"


class SafetyError(Exception):
    """The project or home is not one this driver created. Nothing may be typed."""


def long_path(path):
    """Windows refuses paths over 260 characters unless they carry this prefix. The host stores some that long."""
    return "\\\\?\\" + str(path) if os.name == "nt" else str(path)


def leave_out(folder, names):
    """Programs that other tools unpack into the home. They are large, hold no state, and come back by themselves."""
    return [n for n in names if (pathlib.Path(folder).name, n) in (("copilot", "pkg"), ("plugins", "marketplaces"))]


def real_home():
    script = "[Environment]::GetFolderPath('UserProfile')"
    done = subprocess.run(["pwsh", "-NoProfile", "-Command", script], capture_output=True, text=True, check=True)
    return pathlib.Path(done.stdout.strip()).resolve()


def machine_state():
    command = ["pwsh", "-NoProfile", "-File", str(MACHINE_STATE)]
    return subprocess.run(command, capture_output=True, text=True, encoding="utf8", check=True).stdout.splitlines()


def real_installs(user_folder=None):
    """The real npm global and uv folders, one line per file, and the versions of Squad and Spec Kit. Reads only."""
    command = ["pwsh", "-NoProfile", "-File", str(INSTALLS), *(["-UserFolder", str(user_folder)] if user_folder else [])]
    return subprocess.run(command, capture_output=True, text=True, encoding="utf8", check=True).stdout.splitlines()


def driver_identity(folder=HERE, beside=(MACHINE_STATE, INSTALLS)):
    """Which driver ran: the commit, whether its files equal that commit, and a hash of the files that holds without git."""
    def git(*arguments):
        done = subprocess.run(["git", "-C", str(folder), "--no-optional-locks", *arguments], capture_output=True, text=True, encoding="utf8")
        return done.stdout.strip() if done.returncode == 0 else None

    files = [f for f in folder.rglob("*") if f.is_file() and "__pycache__" not in f.parts]
    named = sorted([(f.relative_to(folder).as_posix(), f) for f in files] + [(f"beside/{f.name}", f) for f in beside])
    digest = hashlib.sha256()
    for name, file in named:
        text = file.read_bytes().replace(b"\r\n", b"\n")  # a checkout may change line endings
        digest.update(name.encode() + b"\0" + hashlib.sha256(text).digest())
    changes = git("status", "--porcelain", "--untracked-files=all", "--", str(folder), *map(str, beside))
    return {"commit": git("rev-parse", "HEAD"), "committed": changes == "", "content": digest.hexdigest()[:12]}


def driver_code(folder=HERE):
    """A hash of the code that a walk runs through. Tests, cases and documents do not count: they do not change what a saved project went through."""
    digest = hashlib.sha256()
    for file in sorted(f for f in folder.rglob("*") if f.suffix in (".py", ".cs") and "__pycache__" not in f.parts and not f.name.startswith("test_")):
        digest.update(file.relative_to(folder).as_posix().encode() + b"\0" + hashlib.sha256(file.read_bytes().replace(b"\r\n", b"\n")).digest())
    return digest.hexdigest()[:12]


class RunRoot:
    def __init__(self, path):
        self.path = pathlib.Path(path).resolve()
        if any((parent / ".git").exists() for parent in [self.path, *self.path.parents]):
            raise SafetyError("the run root is inside a repository")
        marker = self.path / MARKER
        if self.path.exists() and any(self.path.iterdir()) and not marker.exists():
            raise SafetyError("the run root exists and was not made by this driver")
        self.path.mkdir(parents=True, exist_ok=True)
        if not marker.exists():
            marker.write_text(uuid.uuid4().hex)
        # One walk at a time: two would share the live folder. Windows frees the lock when the process ends, however it ends.
        self.left = []  # programs that a walk left running and the driver ended, oldest first
        self._lock = open(self.path / "lock", "a+")
        try:
            self._lock.seek(0)
            msvcrt.locking(self._lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            self._lock.close()
            raise SafetyError("another walk is using this run root") from None
        self.project = self.path / "live" / "project"
        self.home = self.path / "live" / "home"

    def close(self):
        self._lock.close()

    def check(self):
        """Called before every typed line."""
        ident = (self.path / MARKER).read_text() if (self.path / MARKER).exists() else None
        for folder in (self.project, self.home):
            if not ident or folder.resolve().parent.parent != self.path:
                raise SafetyError(f"{folder.name} is not inside the run root")
        if (self.path / "live" / MARKER).read_text() != ident:
            raise SafetyError("the live folder was not made by this driver")
        if self.home.resolve() == real_home():
            raise SafetyError("the home is the real one")

    def clear_live(self):
        """Moves the last live folder aside. The driver deletes nothing."""
        live = self.path / "live"
        if live.exists():
            (self.path / "old").mkdir(exist_ok=True)
            live.rename(self.path / "old" / f"{time.time_ns():x}")
        live.mkdir()
        shutil.copy(self.path / MARKER, live / MARKER)

    def module(self, source):
        """Copies the packed module under test into the run root. Returns its folder and a hash of its content."""
        source = pathlib.Path(source).resolve()
        if not (source / "Specrew.psd1").is_file():
            raise FileNotFoundError(f"no Specrew.psd1 in {source}")
        digest = hashlib.sha256()
        for file in sorted(f for f in source.rglob("*") if f.is_file()):
            digest.update(file.relative_to(source).as_posix().encode() + b"\0" + hashlib.sha256(file.read_bytes()).digest())
        key = digest.hexdigest()[:12]
        target = self.path / "modules" / key / "Specrew" / source.name
        if not target.exists():
            shutil.copytree(source, target)
        return target, key

    def stand_ins(self):
        """The folder with a stand-in under each name. They are real programs: Windows finds no script when a program starts another."""
        source = HERE / "stand_in.cs"
        folder = self.path / "stand-ins" / hashlib.sha256(source.read_bytes().replace(b"\r\n", b"\n")).hexdigest()[:12]
        if not all((folder / f"{name}.exe").exists() for name in STAND_INS):
            folder.mkdir(parents=True, exist_ok=True)
            built = folder / "stand-in.exe"
            done = subprocess.run([COMPILER, "/nologo", f"/out:{built}", source], capture_output=True, text=True)
            if done.returncode:
                raise SafetyError(f"the stand-ins could not be built: {done.stdout[-500:]}")
            for name in STAND_INS:
                shutil.copy(built, folder / f"{name}.exe")
        return folder

    def check_stand_ins(self, env):
        """Called before a session starts: every one of these names must lead to its stand-in."""
        for name in STAND_INS:
            found = shutil.which(f"{name}.exe", path=env["PATH"])
            if not found or pathlib.Path(found).parent != self.stand_ins():
                raise SafetyError(f"{name} does not lead to its stand-in")

    def asked(self):
        """What the stand-ins were asked, oldest first, in every walk on this run root."""
        record = self.stand_ins() / "asked.jsonl"
        return [json.loads(line) for line in record.read_text(encoding="ascii").splitlines()] if record.exists() else []

    def review_authority(self, module, env):
        """What the module itself says: "campaign", "legacy" or "disabled". None when it does not say."""
        if not (module / AUTHORITY).is_file():
            return None
        script = f". '{module / AUTHORITY}'; (Get-ContinuousCoReviewAuthorityDecision).mode"
        done = subprocess.run(["pwsh", "-NoProfile", "-Command", script], cwd=self.path, env=env, capture_output=True, text=True, timeout=60)
        return done.stdout.strip() if done.returncode == 0 else None

    def detached_reviews(self):
        """The records of reviews that Specrew started through WMI, with a hash of each."""
        places = [self.project / place for place in DETACHED]
        files = [f for place in places for f in ([place] if place.is_file() else place.rglob("*")) if f.is_file()]
        return {f.relative_to(self.project).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in files}

    def review_store(self):
        """The stored review of the project, with a hash of each file."""
        store = self.project / ".specrew" / "review" / "authority"
        return {f.relative_to(store).as_posix(): hashlib.sha256(f.read_bytes()).hexdigest() for f in store.rglob("*") if f.is_file()}

    def environment(self, module, model_url, real_model=False):
        """What the session may see. Only a real-model run gets the key, under the name the host reads."""
        env = {name: os.environ[name] for name in PASSED if name in os.environ}
        home, npm = self.home, self.home / "npm"
        env.update(
            HOME=str(home),
            USERPROFILE=str(home),
            HOMEDRIVE=home.drive,
            HOMEPATH=str(home)[len(home.drive):],
            APPDATA=str(home / "AppData" / "Roaming"),
            LOCALAPPDATA=str(home / "AppData" / "Local"),
            CLAUDE_CONFIG_DIR=str(home / ".claude"),
            CODEX_HOME=str(home / ".codex"),
            SPECREW_USER_HOME_OVERRIDE=str(home),
            SPECREW_MODULE_PATH=str(module),
            PSModulePath=str(module.parent.parent) + os.pathsep + os.environ.get("PSModulePath", ""),
            PATH=os.pathsep.join([str(self.stand_ins()), str(npm), os.environ["PATH"]]),
            npm_config_prefix=str(npm),
            npm_config_cache=str(self.path / "npm-cache"),
            UV_TOOL_DIR=str(home / "uv-tools"),
            UV_TOOL_BIN_DIR=str(npm),
            UV_CACHE_DIR=str(self.path / "uv-cache"),
            ANTHROPIC_BASE_URL=model_url or "",
            ANTHROPIC_AUTH_TOKEN="not-a-real-token",
            DISABLE_AUTOUPDATER="1",
            CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC="1",
            TERM="xterm-256color",
            USERNAME="walk",
            USERDOMAIN="WALK",
            COMPUTERNAME="WALK",
        )
        if real_model:
            del env["ANTHROPIC_BASE_URL"], env["ANTHROPIC_AUTH_TOKEN"]
            env["ANTHROPIC_API_KEY"] = os.environ[MODEL_KEY]
        return env

    def create(self, module, env):
        """A new repository and home, and the packed module's own init."""
        self.check_stand_ins(env)
        self.clear_live()
        for folder in (self.project, self.home / "npm", self.home / ".claude", self.home / "AppData/Roaming", self.home / "AppData/Local"):
            folder.mkdir(parents=True)
        config = str(self.home / ".gitconfig")
        for name, value in (("user.name", "walk"), ("user.email", "walk@example.invalid")):
            subprocess.run(["git", "config", "--file", config, name, value], check=True)
        subprocess.run(["git", "init", "-q", str(self.project)], check=True, env=env)
        first_run = {"hasTrustDialogAccepted": True, "hasCompletedProjectOnboarding": True}
        settings = {"hasCompletedOnboarding": True, "theme": "dark", "projects": {self.project.as_posix(): first_run}}
        (self.home / ".claude" / ".claude.json").write_text(json.dumps(settings))
        done = self.specrew(module, "init --agents 'claude'", env)
        if done.returncode:
            raise RuntimeError(f"init ended with {done.returncode}\n{done.stdout[-3000:]}\n{done.stderr[-2000:]}")
        return done.stdout

    def specrew(self, module, command, env):
        """A command of this module, in the project. Exit 97 means that PowerShell loaded another module."""
        script = (
            f"Import-Module '{module / 'Specrew.psd1'}'; if ((Get-Module Specrew).ModuleBase -ne '{module}') {{ exit 97 }}; "
            f"specrew {command}; exit $LASTEXITCODE"
        )
        return self.powershell(["-Command", script], env, 600)

    def names_module(self, module, env):
        """Which of the two variables lead to this module. With one alone, PowerShell or Specrew itself can load another."""
        holders = [folder for folder in env["PSModulePath"].split(os.pathsep) if folder and (pathlib.Path(folder) / "Specrew").is_dir()]
        first = pathlib.Path(holders[0]) if holders else None
        return {"SPECREW_MODULE_PATH": pathlib.Path(env["SPECREW_MODULE_PATH"]) == module, "PSModulePath": first == module.parent.parent}

    def git(self, script, env):
        done = self.powershell(["-Command", script], env)
        if done.returncode:
            raise RuntimeError(f"git ended with {done.returncode}\n{done.stdout[-1000:]}\n{done.stderr[-1000:]}")
        return done.stdout.splitlines()

    def commit(self, message, env):
        """Commits all of the project, also when nothing is open. Returns how many files the commit holds, and how many more git had listed
        as changed: those differ only in line endings, which git does not store."""
        listed = self.git("git status --porcelain --untracked-files=all; exit $LASTEXITCODE", env)
        self.git(f"git add -A && git commit -q --allow-empty -m '{message}'; exit $LASTEXITCODE", env)
        held = self.git("git show --name-only --no-renames --format= HEAD; exit $LASTEXITCODE", env)
        return len(held), len(listed) - len(held)

    def powershell(self, arguments, env, seconds=300):
        """One command in the project, in a job of its own: what it leaves running is ended and joins the record."""
        job = Job()
        with subprocess.Popen(
            ["pwsh", "-NoProfile", *arguments], cwd=self.project, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            encoding="utf8", errors="replace", stdin=subprocess.DEVNULL,
        ) as process:
            try:
                outside = job.add(process._handle, process.pid)
                if outside:
                    raise SafetyError(f"a command had already started {', '.join(outside)}, which the driver cannot end")
                out, errors = process.communicate(timeout=seconds)
            finally:
                self.left += job.close()
        return subprocess.CompletedProcess(process.args, process.returncode, out, errors)

    def governance(self, env):
        """The project's own governance check, run by the driver itself."""
        iterations = sorted(self.project.glob("specs/*/iterations/*"))
        arguments = ["-File", f"{SCRIPTS}/validate-governance.ps1", "-ProjectPath", "."]
        if iterations:
            arguments += ["-IterationPath", iterations[-1].relative_to(self.project).as_posix()]
        done = self.powershell(arguments, env)
        return done.returncode, done.stdout + done.stderr

    def saved(self, key, case, turn):
        return self.path / "saved" / key / case / turn

    def save(self, key, case, turn, note):
        """`note` says who made the project. It is written last, so a copy that was cut short has none."""
        target = self.saved(key, case, turn)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists():
            (self.path / "old").mkdir(exist_ok=True)
            target.rename(self.path / "old" / f"{time.time_ns():x}")
        (self.path / "live" / NOTE).unlink(missing_ok=True)
        shutil.copytree(long_path(self.path / "live"), long_path(target), symlinks=True, ignore=leave_out)
        (target / NOTE).write_text(json.dumps(note, indent=2), encoding="utf-8")

    def note(self, key, case, turn):
        """Who made a saved project. Empty when it does not say."""
        file = self.saved(key, case, turn) / NOTE
        return json.loads(file.read_text(encoding="utf-8")) if file.is_file() else {}

    def restore(self, key, case, turn):
        source = self.saved(key, case, turn)
        self.clear_live()
        shutil.copytree(long_path(source), long_path(self.path / "live"), symlinks=True, dirs_exist_ok=True)
