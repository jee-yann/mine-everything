"""Measure what a play session costs the client: frame rate, memory by tag, instance counts.

    python tests/run_perf.py <Studio exe> [--first-visit] [--film-sets] [--shot] [--touch] [--lag 0]

Runs the same solo session as run_dig.py (the miner loads in and digs straight down) with a probe
(tests/perf/Probe.client.luau) beside it, and prints a summary of its MINING_PERF lines. Every line
goes to perf-trace.log in the system temp folder. Studio is not a phone: compare runs with each other, not with the Creator Dashboard's numbers.
"""

import argparse
import json
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_dig  # noqa: E402

TESTS = Path(__file__).resolve().parent


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("studio", type=Path)
    args.add_argument("--lag", type=float, default=0.0)
    args.add_argument("--first-visit", action="store_true", help="a new miner, as on a first join")
    args.add_argument("--film-sets", action="store_true", help="also fetch the film's sets once, as the film does, and hand them back")
    args.add_argument("--shot", action="store_true", help="a screenshot of the HUD once ready (tmp-capture-storage)")
    args.add_argument("--touch", action="store_true", help="the touch screen HUD layout")
    parsed = args.parse_args()
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    studio = parsed.studio.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="endless-mining-perf-") as temp:
        folder = Path(temp)
        project_path = run_dig.make_project(folder, parsed.lag, False, parsed.first_visit, "0,-6", 0, False, False, 0, False, touch=parsed.touch)
        project = json.loads(project_path.read_text(encoding="utf-8"))
        project["tree"]["ReplicatedStorage"].setdefault("$attributes", {}).update(PerfFilmSets=parsed.film_sets, PerfShot=parsed.shot)
        project["tree"]["StarterPlayer"]["StarterPlayerScripts"]["PerfProbe"] = {"$path": str(TESTS / "perf" / "Probe.client.luau")}
        project_path.write_text(json.dumps(project), encoding="utf-8")
        place = folder / "Perf.rbxlx"
        subprocess.run(["rojo", "build", project_path, "-o", place], check=True)
        print(f"place: {place.stat().st_size / 1e6:.1f} MB")
        startup = None
        if sys.platform == "win32":
            startup = subprocess.STARTUPINFO()
            startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
            startup.wShowWindow = subprocess.SW_HIDE
        started = time.time()
        subprocess.run(
            [studio, "--task", "RunScript", "--localPlaceFile", place, "--runScriptFile", TESTS / "Dig.spec.luau",
             "--outputFile", folder / "Perf.log", "--quitAfterExecution"],
            check=True, startupinfo=startup, timeout=300,
        )
        lines = run_dig.studio_lines(started, ("MINING_PERF", "MINING_DIG_RESULT"))
    trace = Path(tempfile.gettempdir()) / "perf-trace.log"
    trace.write_text("\n".join(lines) + "\n", encoding="utf-8")
    events = [json.loads(line.split(" ", 1)[1]) for line in lines if line.startswith("MINING_PERF ")]
    for event in events:
        if event["kind"] in ("error", "gear", "goal"):
            print(f"{event['kind']}: {event}")
        if event["kind"] == "filmSets":
            print(f"film sets: {event}")
        if event["kind"] in ("start", "ready"):
            print(f"{event['kind']:6} t={event['t']:6.2f}s  census={event['census']}  memory={event['memory']}")
    samples = [e for e in events if e["kind"] == "sample" and e.get("ready")]
    if samples:
        fps = [s["fps"] for s in samples]
        print(f"samples {len(samples)}: fps median {statistics.median(fps)} min {min(fps)}; "
              f"worst frame {max(s['worstMs'] for s in samples)} ms; frames over 33 ms {sum(s['slow'] for s in samples)}")
        last = samples[-1]
        print(f"last: memory={last['memory']}")
        print("last stats: " + ", ".join(f"{k}={last.get(k)}" for k in
              ("instanceCount", "primitives", "moving", "contacts", "recvKbps", "heartbeatMs", "physicsMs", "renderCpuMs", "frameMs")))
        censuses = [s for s in samples if "census" in s]
        if censuses:
            print(f"last census: {censuses[-1]['census']}")
    results = [line for line in lines if line.startswith("MINING_DIG_RESULT ")]
    print(results[-1] if results else "MINING_DIG_RESULT none")
    print(f"trace: {trace} ({len(lines)} lines)")


if __name__ == "__main__":
    main()
