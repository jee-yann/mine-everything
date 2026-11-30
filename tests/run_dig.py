"""Dig straight down in a solo Studio session with simulated lag, and keep the step-by-step trace.

    python tests/run_dig.py <Studio exe> [--lag 0.2] [--top-gear] [--first-visit] [--cell=0,-6] [--refuse N] [--checks] [--guards]

Prints MINING_DIG_RESULT, and writes every MINING_TRACE line (client and server) to dig-trace.log
in the system temp folder.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"


def make_project(folder, lag, top, first, cell, refuse, watch, checks, guards):
    project = json.loads((ROOT / "default.project.json").read_text(encoding="utf-8"))
    tree = project["tree"]

    def resolve_paths(node):
        if isinstance(node, dict):
            for key, child in node.items():
                if key == "$path":
                    node[key] = str(ROOT / child)
                else:
                    resolve_paths(child)

    resolve_paths(tree)
    tree["ReplicatedStorage"].setdefault("$attributes", {}).update(
        MuteTestMusic=True, MiningTestMode="Dig", MiningTestRun=folder.name, MiningTrace=True,
        DigLag=lag, DigTopGear=top, DigFirstVisit=first, DigCell=cell, TestRefuseEvery=refuse, DigWatchFilm=watch,
        DigChecks=checks, DigGuards=guards,
    )
    server = tree["ServerScriptService"]["Server"]
    server.setdefault("$attributes", {})["StudioMineSeed"] = 74109
    # The driver changes the miner's save before the game accepts the join.
    tree.setdefault("ServerStorage", {})["Server"] = tree["ServerScriptService"].pop("Server")
    tree["ServerScriptService"]["DigDriver"] = {"$path": str(TESTS / "dig" / "Driver.server.luau")}
    tree["StarterPlayer"]["StarterPlayerScripts"]["DigTest"] = {"$path": str(TESTS / "dig" / "Digger.client.luau")}
    path = folder / "Dig.project.json"
    path.write_text(json.dumps(project), encoding="utf-8")
    return path


def studio_lines(started, prefixes):
    logs = Path(os.environ["LOCALAPPDATA"]) / "Roblox" / "logs" if sys.platform == "win32" else Path.home() / "Library" / "Logs" / "Roblox"
    found = []
    for path in sorted(logs.glob("*Studio*.log"), key=lambda p: p.stat().st_mtime):
        if path.stat().st_mtime < started - 5:
            continue
        with path.open(encoding="utf-8", errors="replace") as log:
            for line in log:
                _, hit, rest = line.partition("[FLog::CreatorOutput] ")
                if hit and rest.startswith(prefixes):
                    found.append(rest.rstrip())
    return found


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("studio", type=Path)
    args.add_argument("--lag", type=float, default=0.2)
    args.add_argument("--top-gear", action="store_true")
    args.add_argument("--first-visit", action="store_true", help="a new miner: loading card and film first")
    args.add_argument("--cell", default="0,-6", help="dig-floor cell x,z to dig down from (write --cell=-3,-4)")
    args.add_argument("--refuse", type=int, default=0, help="the server refuses every Nth finished cut")
    args.add_argument("--checks", action="store_true",
                      help="with an ore compass: its first-person marker while digging, then a fall down the shaft")
    args.add_argument("--guards", action="store_true",
                      help="no dig: walk the hall's ledge round a hole by the doorway, then drop onto the pick floor")
    args.add_argument("--watch-film", type=float, default=0, help="with --first-visit, seconds of film before skipping")
    parsed = args.parse_args()
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    studio = parsed.studio.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="endless-mining-dig-") as temp:
        folder = Path(temp)
        project = make_project(folder, parsed.lag, parsed.top_gear, parsed.first_visit, parsed.cell, parsed.refuse, parsed.watch_film, parsed.checks, parsed.guards)
        place = folder / "Dig.rbxlx"
        log = folder / "Dig.log"
        subprocess.run(["rojo", "build", project, "-o", place], check=True)
        startup = None
        if sys.platform == "win32":
            startup = subprocess.STARTUPINFO()
            startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
            startup.wShowWindow = subprocess.SW_HIDE
        started = time.time()
        subprocess.run(
            [studio, "--task", "RunScript", "--localPlaceFile", place, "--runScriptFile", TESTS / "Dig.spec.luau",
             "--outputFile", log, "--quitAfterExecution"],
            check=True, startupinfo=startup, timeout=300,
        )
        output = log.read_text(encoding="utf-8", errors="replace")
        lines = studio_lines(started, ("MINING_TRACE", "MINING_DIG"))
        trace = Path(tempfile.gettempdir()) / "dig-trace.log"
        trace.write_text("\n".join(lines) + "\n", encoding="utf-8")
        for line in output.splitlines():
            if line.startswith("MINING_DIG_LAG"):
                print(line)
        results = [line for line in output.splitlines() + lines if line.startswith("MINING_DIG_RESULT ")]
        print(results[-1] if results else "MINING_DIG_RESULT none\n" + output[-3000:])
        print(f"trace: {trace} ({len(lines)} lines)")
        return 0 if results and " PASS " in results[-1] else 1


if __name__ == "__main__":
    sys.exit(main())
