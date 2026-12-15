#!/usr/bin/env python3
"""⌘Q twice to quit (QuitAgain.swift): the first ⌘Q says to press it again
and quits nothing, one too late or held down doesn't count as the second,
the second in time quits, and with the setting off the first quits."""
import os
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("quit-again")


def launch_shown():
    """On screen: a window that can't be seen has nowhere to say it, and quits."""
    if os.path.exists(sv.SOCK):
        os.remove(sv.SOCK)
    before = sv.running()
    subprocess.run(["open", "-n", "--env", f"SEARCH_PROBE={sv.W}", "--env", "SEARCH_PROBE_SHOWN=1", sv.APP])
    for _ in range(150):
        if os.path.exists(sv.SOCK):
            break
        time.sleep(0.1)
    time.sleep(3)
    sv.started.update((sv.running() - before) & sv.holding())


def press(held=False):
    sv.cmd({"do": "press", "code": 12, "chars": "q", "mods": ["cmd"] + (["repeat"] if held else [])})


def said():
    return sv.cmd({"do": "split", "action": "state"}).get("announced", "")


def gone(within=8.0):
    end = time.time() + within
    while time.time() < end:
        if not sv.pids():
            return True
        time.sleep(0.1)
    return False


def main():
    sv.setup(sidebar=True)
    try:
        launch_shown()
        press()
        assert sv.pids(), "the first ⌘Q quit"
        assert said() == "Press ⌘Q again to quit", f"the first ⌘Q said {said()!r}"
        print("first ⌘Q: says to press it again")

        time.sleep(2.2)
        press()
        assert sv.pids(), "a ⌘Q after the line went quit"
        print("a ⌘Q too late: asks again")

        press(held=True)
        assert sv.pids(), "⌘Q held down quit"
        print("⌘Q held: not a second press")

        press()
        assert gone(), "the second ⌘Q didn't quit within 8 s"
        print("second ⌘Q: quit")

        subprocess.run(["defaults", "write", sv.SUITE, "quit.twice", "-bool", "false"])
        launch_shown()
        press()
        assert gone(), "with it off, ⌘Q didn't quit at once"
        print("off: ⌘Q quits at once")
    finally:
        sv.quit()
    print("quit_again: ok")


if __name__ == "__main__":
    main()
