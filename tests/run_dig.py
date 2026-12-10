"""Dig straight down in a solo Studio session with simulated lag, and keep the step-by-step trace.

    python tests/run_dig.py <Studio exe> [--lag 0.2] [--top-gear] [--first-visit] [--cell=0,-6] [--refuse N] [--checks] [--guards] [--shots LEVEL] [--depth-shots] [--surface N] [--caves] [--sale] [--phone-camera] [--first-trip] [--phone] [--touch] [--cave-fall [--cave-delay S]] [--bore] [--gamepad]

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


def make_project(folder, lag, top, first, cell, refuse, checks, guards, shots, depth_shots, surface=0, caves=False, touch=False, sale=False, phone=False, first_trip=False, phone_layout=False, cave_fall=False, cave_delay=2.5, bore=False, gamepad=False):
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
        DigLag=lag, DigTopGear=top, DigFirstVisit=first, DigCell=cell, TestRefuseEvery=refuse,
        DigChecks=checks, DigGuards=guards, DigShots=shots, DigDepthShots=depth_shots, DigSurface=surface,
        DigCaves=caves, TestReveal=first, TestTouchLayout=touch, DigSale=sale, DigPhoneCamera=phone, TestPhone=phone or phone_layout, DigFirstTrip=first_trip,
        DigCaveFall=cave_fall, DigCaveDelay=cave_delay, DigBore=bore,
        TestGamepad=gamepad, DigGamepad=gamepad,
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


def save_shots(lines):
    """Screenshots printed by the client (--shots): MINING_DIG_SHOT <n> <width> <height> <part>/<parts> <base64 zstd RGBA>."""
    import base64
    from PIL import Image
    import zstandard
    shots = {}
    for line in lines:
        if not line.startswith("MINING_DIG_SHOT "):
            continue
        _, n, w, h, part, data = line.split(" ", 5)
        index, count = (int(x) for x in part.split("/"))
        shot = shots.setdefault(int(n), {"size": (int(w), int(h)), "count": count, "parts": {}})
        shot["parts"][index] = data
    for n, shot in sorted(shots.items()):
        if len(shot["parts"]) != shot["count"]:
            print(f"shot {n}: {len(shot['parts'])} of {shot['count']} parts arrived")
            continue
        raw = zstandard.ZstdDecompressor().decompress(base64.b64decode("".join(shot["parts"][i] for i in range(1, shot["count"] + 1))))
        path = Path(tempfile.gettempdir()) / f"forge-{n}.png"
        Image.frombytes("RGBA", shot["size"], raw).save(path)
        print(f"saved {path}")


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("studio", type=Path)
    args.add_argument("--lag", type=float, default=0.2)
    args.add_argument("--top-gear", action="store_true")
    args.add_argument("--first-visit", action="store_true", help="a new miner: no film, then the first trip's analytics")
    args.add_argument("--cell", default="0,-6", help="dig-floor cell x,z to dig down from (write --cell=-3,-4)")
    args.add_argument("--refuse", type=int, default=0, help="the server refuses every Nth finished cut")
    args.add_argument("--checks", action="store_true",
                      help="with an ore compass: its first-person marker while digging, then a fall down the shaft")
    args.add_argument("--guards", action="store_true",
                      help="no dig: walk the hall's ledge round a hole by the doorway, then drop onto the pick floor")
    args.add_argument("--shots", type=int, default=0,
                      help="no dig: play the forge scene for this Power level and save screenshots of it (forge-*.png in temp)")
    args.add_argument("--depth-shots", action="store_true",
                      help="no dig: play the first-visit depths scene and take screenshots (tmp-capture-storage)")
    args.add_argument("--surface", type=int, default=0,
                      help="no dig: this many trips up from the bottom of a shaft with R; each must end outside")
    args.add_argument("--touch", action="store_true", help="the touch screen HUD layout, on this desktop")
    args.add_argument("--caves", action="store_true",
                      help="no dig: the big caves' rock, a bare HUD at first, a cave visit and a cache reel (screenshots in tmp-capture-storage), the fold tabs")
    args.add_argument("--sale", action="store_true",
                      help="no dig: a new miner's first sale, one tap at the counter, and its cash-in (screenshots in tmp-capture-storage)")
    args.add_argument("--phone-camera", action="store_true",
                      help="no dig: a phone's camera goes into first person down the mine and back out on the surface")
    args.add_argument("--first-trip", action="store_true",
                      help="no dig: a new miner's hand on the Mine button, a tap that mines a block, the hand gone after it")
    args.add_argument("--phone", action="store_true", help="a phone (TestPhone): first person down the mine")
    args.add_argument("--cave-fall", action="store_true",
                      help="dig straight down into a big cave whose blocks reach the client late; the miner must land on its floor")
    args.add_argument("--bore", action="store_true",
                      help="every cut also empties the three cells two to four blocks under it (as a Bore enchant): the dig must not stick")
    args.add_argument("--cave-delay", type=float, default=2.5, help="with --cave-fall: how late the cave's blocks reach the client (s)")
    args.add_argument("--gamepad", action="store_true", help="a controller (TestGamepad): the menus by its buttons")
    parsed = args.parse_args()
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    studio = parsed.studio.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="endless-mining-dig-") as temp:
        folder = Path(temp)
        project = make_project(folder, parsed.lag, parsed.top_gear, parsed.first_visit, parsed.cell, parsed.refuse, parsed.checks, parsed.guards, parsed.shots, parsed.depth_shots, parsed.surface, parsed.caves, parsed.touch, parsed.sale, parsed.phone_camera, parsed.first_trip, parsed.phone, parsed.cave_fall, parsed.cave_delay, parsed.bore, gamepad=parsed.gamepad)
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
        if parsed.shots:
            save_shots(lines)
        lines = [line for line in lines if not line.startswith("MINING_DIG_SHOT ")]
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
