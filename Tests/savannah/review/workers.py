"""Threads for the probes' overlapping keys and window requests, whose
errors come back to the scenario: a key that was never delivered fails
it, rather than a capture labelled as the burst's or the reopen's result.

    job = workers.Worker(target=lambda: key(53, "\\x1b")); job.start(); ...; job.join()
    jobs = [workers.Timer(0.2, key, args=(0, "a")), ...]; ...; workers.drain(jobs)
"""
import threading


def _guard(fn, errors):
    def run(*args, **kwargs):
        try:
            return fn(*args, **kwargs)
        except BaseException as error:  # noqa: BLE001 - handed back at join
            errors.append(error)
    return run


class Worker(threading.Thread):
    def __init__(self, target, args=(), kwargs=None, daemon=None):
        self.errors = []
        super().__init__(target=_guard(target, self.errors), args=args, kwargs=kwargs or {}, daemon=daemon)

    def join(self, timeout=None):
        super().join(timeout)
        if self.errors:
            raise self.errors[0]


class Timer(threading.Timer):
    def __init__(self, interval, function, args=None, kwargs=None):
        self.errors = []
        super().__init__(interval, _guard(function, self.errors), args, kwargs)

    def join(self, timeout=None):
        super().join(timeout)
        if self.errors:
            raise self.errors[0]


def drain(jobs):
    """Every job joined, still overlapping as they ran; then the first error."""
    errors = []
    for job in jobs:
        try:
            job.join()
        except BaseException as error:  # noqa: BLE001
            errors.append(error)
    if errors:
        raise errors[0]
