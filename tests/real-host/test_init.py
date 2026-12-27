"""Specrew's init for a person who has no Copilot and no GitHub sign-in. It needs a packed module and takes minutes:
SPECREW_WALK_MODULE=<folder with Specrew.psd1> python -m unittest test_init"""
import os
import pathlib
import shutil
import tempfile
import unittest

import project


class InitWithoutTheOthers(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.root = project.RunRoot(pathlib.Path(folder.name) / "r")
        self.addCleanup(self.root.close)
        self.module, _ = self.root.module(os.environ["SPECREW_WALK_MODULE"])
        self.env = self.root.environment(self.module, "http://127.0.0.1:9")

    def test_when_copilot_and_the_github_tool_refuse(self):
        self.root.create(self.module, self.env)  # raises when init does not end with 0
        self.assertTrue((self.root.project / ".specrew").is_dir())
        self.assertLessEqual({"copilot", "gh"}, {entry["program"] for entry in self.root.asked()})

    def leave_out(self, *names):
        """These names lead to no program at all. The other names still lead to their stand-ins."""
        tools = self.root.path / "tools"
        tools.mkdir()
        for name in set(project.STAND_INS) - set(names):
            shutil.copy(self.root.stand_ins() / f"{name}.exe", tools)
        kept = []
        for entry in self.env["PATH"].split(os.pathsep):
            if any(shutil.which(name, path=entry) for name in names):
                for tool in ("uv.exe", "uvx.exe"):  # they can share a folder with Copilot
                    if (pathlib.Path(entry) / tool).exists():
                        shutil.copy(pathlib.Path(entry) / tool, tools)
            else:
                kept.append(entry)
        self.env["PATH"] = os.pathsep.join([str(tools), *kept])
        for name in project.STAND_INS:
            found = shutil.which(name, path=self.env["PATH"])
            self.assertEqual(found and pathlib.Path(found).parent, None if name in names else tools, name)
        self.root.check_stand_ins = lambda env: None  # it wants a stand-in for every name

    def test_when_copilot_is_not_installed_and_the_github_tool_has_no_sign_in(self):
        self.leave_out("codex", "copilot")
        self.root.create(self.module, self.env)
        self.assertTrue((self.root.project / ".specrew").is_dir())

    def test_when_the_github_tool_is_not_installed(self):
        """Red on 0.40.0-beta44: init ended with 4 and called the optional tool a missing required one."""
        self.leave_out("gh")
        self.root.create(self.module, self.env)
        self.assertTrue((self.root.project / ".specrew").is_dir())


if __name__ == "__main__":
    unittest.main()
