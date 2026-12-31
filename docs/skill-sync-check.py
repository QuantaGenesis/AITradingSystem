"""Executable design example. No network, database or trading service is used.

Run with Python 3.10+ from this directory using python3 skill-sync-check.py.
One group has one skill at v3 (revision 41). The server publishes v4 (42)
and then removes the skill (43). Responses can arrive after the removal.
"""

from dataclasses import dataclass
from itertools import permutations


@dataclass
class Replica:
    observed: int = 41
    applied: int = 41
    minimum: int = 0
    installed: int | None = 3
    staging: int | None = None

    def receive(self, event: str) -> None:
        if event == "timeout":
            return  # Missing data is never an authoritative empty list.
        revision = 43 if event in {"revoke", "empty_manifest"} else 42
        if revision < self.observed or revision <= self.applied:
            return
        self.observed = revision
        if revision == 43:
            self.minimum = 43
            self.staging = None
            if event == "empty_manifest":
                self.installed = None
                self.applied = revision
        elif event == "update_manifest":
            self.staging = revision
        elif event == "verified_body" and self.staging == revision:
            self.installed = 4
            self.applied = revision
            self.staging = None

    def readable(self) -> bool:
        return self.installed is not None and self.minimum <= self.applied


def check() -> None:
    events = ("update", "update_manifest", "verified_body", "revoke", "empty_manifest", "timeout")
    total = 0
    for delivery in permutations(events):
        agent = Replica()
        for event in delivery:
            before = agent.applied
            agent.receive(event)
            agent.receive(event)  # repeat delivery
            assert before <= agent.applied <= agent.observed, delivery
            if agent.observed == 43:
                assert not agent.readable(), delivery
            if agent.applied == 43:
                assert agent.installed is None and agent.staging is None, delivery
        assert agent.applied == 43 and agent.installed is None, delivery
        total += 1

    offline = Replica()
    for step in ("update", "update_manifest", "verified_body", "timeout"):
        offline.receive(step)
    assert offline.applied == 42 and offline.installed == 4 and offline.readable()
    offline.receive("empty_manifest")  # reconnect, no revoke notification received
    assert offline.applied == 43 and not offline.readable()
    print(f"OK: {total} delivery orders with duplicates and one reconnect case")


if __name__ == "__main__":
    check()
