"""Verify the standalone persona-node artifact through its stdio RPC."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from threading import Timer


def verify(binary: Path, fixture: Path) -> None:
    with tempfile.TemporaryDirectory(prefix="persona-lark-node-") as temporary:
        root = Path(temporary)
        test_home = root / "home"
        test_codex = test_home / ".codex"
        test_codex.mkdir(parents=True)
        fake_cli = root / "lark-cli"
        shutil.copyfile(fixture, fake_cli)
        fake_cli.chmod(0o700)
        env = {
            "HOME": str(test_home),
            "PERSONA_HOME": str(test_home),
            "CODEX_HOME": str(test_codex),
            "PATH": str(root) + os.pathsep + os.defpath,
            "SHELL": "/bin/false",
        }
        with subprocess.Popen(
            [str(binary), "node", "--stdio"],
            cwd=root,
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
        ) as node:
            deadline = Timer(30, node.kill)
            deadline.start()
            count = 0

            def call(method: str, **params):
                nonlocal count
                count += 1
                request_id = f"lark-test-{count}"
                node.stdin.write(json.dumps({"id": request_id, "method": method, "params": params}) + "\n")
                node.stdin.flush()
                for line in node.stdout:
                    frame = json.loads(line)
                    if frame.get("id") == request_id:
                        if "error" in frame:
                            raise AssertionError(f"{method} returned {frame['error'].get('code', 'rpc_error')}")
                        assert "synthetic-private-field" not in line, method
                        assert "synthetic-provider-cursor" not in line, method
                        return frame["result"]
                raise AssertionError(f"{method}: standalone node stopped before replying")

            try:
                status = call("larkcli.read.status", profile="work")
                assert status["state"] == "ok" and status["version"] == "1.0.101"
                assert "work" in status["profiles"]
                print("[lark-node] status and profiles passed")

                groups = call("larkcli.read.groups", profile="work")
                assert [group["id"] for group in groups["groups"]] == ["oc_alpha"]
                group = call("larkcli.read.group", profile="work", chat_id="oc_alpha")
                assert group["id"] == "oc_alpha"
                print("[lark-node] group-only list and group verification passed")

                thread = dict(profile="work", chat_id="oc_alpha", limit=2)
                first = call("larkcli.read.thread", **thread)
                assert first["chat"]["kind"] == "group" and not first["chat"].get("reply")
                assert [m["id"] for m in first["messages"]] == ["om_1", "om_2"]
                unnamed, post = first["messages"]
                assert not unnamed.get("text") and unnamed["sender"] == {"id": "ou_example_peer", "name": ""}
                assert post["text"] == "Example title\nFirst line linked label\nSecond line"
                assert post["sender"] == {"id": "ou_synthetic", "name": "Synthetic Sender"}
                assert post["at"] == "2030-01-01T12:00:00.123Z"
                assert not post.get("format") and not post.get("media")
                earlier = call("larkcli.read.thread", before=first["before"], **thread)
                assert [m["text"] for m in earlier["messages"]] == ["Older"]
                assert not earlier.get("before")
                print("[lark-node] recent and earlier pages passed")
            finally:
                deadline.cancel()
                node.stdin.close()
                try:
                    node.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    node.kill()
                    node.wait()


if __name__ == "__main__":
    verify(Path(sys.argv[1]).resolve(strict=True), Path(sys.argv[2]).resolve(strict=True))
