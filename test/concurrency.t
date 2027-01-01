#!/usr/bin/env python3

###############################################################################
#
# Copyright 2026, Gothenburg Bit Factory.
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included
# in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
# OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
# THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# https://opensource.org/license/mit
#
###############################################################################

import os
import subprocess
import sys
import unittest

# Ensure python finds the local simpletap module
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

from basetest import Timew, TestCase


class TestConcurrency(TestCase):
    def setUp(self):
        """Executed before each test in the class"""
        self.t = Timew()
        self.t("export")

    def popen(self, *args):
        return subprocess.Popen([self.t.timew, *args],
                                env=self.t.env,
                                stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE,
                                text=True)

    def test_concurrent_writes_are_not_lost(self):
        """Concurrent invocations should not lose each other's changes"""
        hours = range(10, 24)
        processes = [self.popen("track", f"2024-01-01T{h}:00", "-", f"2024-01-01T{h}:30", f"tag{h}")
                     for h in hours]

        for process in processes:
            _, err = process.communicate(timeout=15)
            self.assertEqual(process.returncode, 0, err)

        self.assertEqual([interval["tags"] for interval in self.t.export()],
                         [[f"tag{h}"] for h in hours])

    def test_blocked_write_fails_but_read_succeeds(self):
        """While another process holds the database, writing should fail and reading should succeed"""
        holder = self.popen("config", "foo", "bar")

        # Wait for the confirmation prompt, the process now holds the database.
        prompt = holder.stdout.read(1)
        self.assertNotEqual(prompt, "")

        self.assertEqual(self.t.export(), [])

        _, _, err = self.t.runError("track 2024-01-01T10:00 - 2024-01-01T11:00 foo", timeout=15)
        self.assertIn("in use by another process", err)
        self.assertEqual(self.t.export(), [])

        holder.communicate("yes\n", timeout=5)
        self.assertEqual(holder.returncode, 0)

        self.t("track 2024-01-01T10:00 - 2024-01-01T11:00 foo")
        self.assertEqual(len(self.t.export()), 1)

    def test_extension_can_write(self):
        """An extension should be able to write, even if its arguments contain a command name"""
        extension = os.path.join(self.t.extdir, "myext")
        with open(extension, "w") as f:
            f.write("#!/bin/sh\n"
                    "cat > /dev/null\n"
                    f"{self.t.timew} track 2024-01-01T10:00 - 2024-01-01T11:00 foo\n")
        os.chmod(extension, 0o755)

        self.t("myext start", timeout=15)
        self.assertEqual(len(self.t.export()), 1)


if __name__ == "__main__":
    from simpletap import TAPTestRunner

    unittest.main(testRunner=TAPTestRunner())
