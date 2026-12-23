"""Parallel evolutionary training using the actual Godot fleet-arena simulation."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import random
import statistics
import subprocess


ROOT = Path(__file__).resolve().parents[1]
NEUTRAL = [1.0] * 15 + [0.0] * 3
EXPANDED = NEUTRAL + [0.0] * 8 + [1.0, 1.0, 0.24, 0.0]
BOUNDS = (
    [(0.45, 2.0)] * 13 + [(0.55, 1.45)] * 2 + [(0.0, 2.1), (-1.25, 2.1), (-1.25, 2.1)]
    + [(-1.3, 1.3)] * 8 + [(0.48, 1.8), (0.65, 1.4), (0.15, 0.46), (-1.0, 1.3)]
)
ENVIRONMENTS = 6


def save(path, data):
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    temporary.replace(path)


def read(path):
    return json.loads(path.read_text())


def breed(rng, first, second, amplitude):
    child = []
    for left, right, (low, high) in zip(first, second, BOUNDS, strict=True):
        value = rng.choice((left, right, (left + right) * 0.5))
        if rng.random() < 0.36:
            value += rng.gauss(0, (high - low) * amplitude)
        child.append(round(max(low, min(high, value)), 4))
    return child


def run_shard(godot, directory, index, jobs):
    prefix = directory / f"worker-{index}"
    source = prefix.with_suffix(".json")
    result = prefix.with_suffix(".jsonl")
    log = prefix.with_suffix(".log")
    if result.exists() and log.exists() and "ERROR:" not in log.read_text():
        try:
            records = [json.loads(line) for line in result.read_text().splitlines() if line.strip()]
        except json.JSONDecodeError:
            records = []
        if [row["id"] for row in records] == [job["id"] for job in jobs]:
            return records
    save(source, jobs)
    with log.open("w") as stream:
        call = subprocess.run(
            [godot, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT),
             "--script", "res://tests/fleet_evolution.gd", "--", "--batch", str(source), str(result)],
            stdout=stream, stderr=subprocess.STDOUT, check=False,
        )
    output = log.read_text()
    if call.returncode or "SCRIPT ERROR:" in output or "ERROR:" in output:
        raise RuntimeError(f"Godot failed. See {log}")
    records = [json.loads(line) for line in result.read_text().splitlines() if line.strip()]
    if [row["id"] for row in records] != [job["id"] for job in jobs]:
        raise RuntimeError(f"Missing or unexpected battle results in {result}")
    return records


def evaluate(settings, name, genomes, opponents, pairs, split):
    directory = Path(settings["output"]) / name
    directory.mkdir(exist_ok=True)
    jobs = []
    for candidate, genes in enumerate(genomes):
        for env in range(settings["environments"]):
            for pair in range(pairs):
                three = pair % 4 == 3
                for seat in range(2):
                    jobs.append({
                        "id": f"{candidate}/{env}/{pair}/{seat}", "genes": genes,
                        "seat": seat, "environment": env,
                        "seed": settings["seed"] + split * 100_003 + env * 4_027 + pair * 527,
                        "validation": split >= 100, "three": three, "extra": pair % 3,
                        "opponent": opponents[(pair + env) % len(opponents)], "seconds": settings["seconds"],
                    })
    rng = random.Random(settings["seed"] + split)
    rng.shuffle(jobs)
    workers = min(settings["workers"], len(jobs))
    print(f"{name}: {len(jobs)} battles over {workers} workers", flush=True)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        futures = [
            pool.submit(run_shard, settings["godot"], directory, worker, jobs[worker::workers])
            for worker in range(workers)
        ]
        rows = [row for future in futures for row in future.result()]
    return {row["id"]: row for row in rows}


def scores(rows, candidates):
    counts = [[0, 0, 0] for _ in range(candidates)]
    margins = [[] for _ in range(candidates)]
    for key, row in rows.items():
        candidate = int(key.split("/")[0])
        counts[candidate][row["result"]] += 1
        margins[candidate].append(row["margin"])
    return [
        (win + 0.5 * draw + 0.05 * statistics.fmean(margin), [win, draw, loss])
        for (win, draw, loss), margin in zip(counts, margins, strict=True)
    ]


def report(rows, settings):
    grouped = [[] for _ in range(settings["environments"])]
    for key, candidate in rows.items():
        identity, env, pair, seat = map(int, key.split("/"))
        if identity != 0:
            continue
        baseline = rows[f"1/{env}/{pair}/{seat}"]
        grouped[env].append((pair, int(candidate["result"] == 0) - int(baseline["result"] == 0)))
    rng = random.Random(settings["seed"])
    blocks = [
        [sum(delta for actual, delta in env if actual == pair) / 2 for pair in sorted({p for p, _ in env})]
        for env in grouped
    ]
    effects = [statistics.fmean(env) for env in blocks]
    trials = sorted(
        statistics.fmean(statistics.fmean(rng.choices(env, k=len(env))) for env in blocks)
        for _ in range(4000)
    )
    absolute_change = statistics.fmean(effects)
    low, high = trials[100], trials[3899]
    return {"results": [count for _, count in scores(rows, 2)], "win_rate_delta": absolute_change,
            "win_rate_delta_by_environment": effects, "paired_bootstrap_95": [low, high],
            "passed": low > 0.0 and min(effects) >= -0.10}


def train(settings):
    output = Path(settings["output"])
    output.mkdir(parents=True, exist_ok=True)
    configuration = output / "configuration.json"
    if configuration.exists() and read(configuration) != settings:
        raise ValueError(f"Resume requires the original settings in {configuration}")
    save(configuration, settings)
    legacy = read(ROOT / "flight/content/fleet_genome.json")["weights"]
    references = (NEUTRAL, NEUTRAL, NEUTRAL, legacy, EXPANDED)
    population = [EXPANDED]
    history = []
    finalists = []
    for generation in range(settings["generations"]):
        checkpoint = output / f"generation-{generation:02d}.json"
        if checkpoint.exists():
            state = read(checkpoint)
        else:
            rng = random.Random(settings["seed"] + generation)
            champions = population.copy()
            while len(population) < settings["population"]:
                parents = [rng.choice(champions) for _ in range(2)]
                amplitude = max(0.08, 0.28 - generation * 0.012)
                if len(population) == settings["population"] - 1:
                    parents = [EXPANDED, EXPANDED]
                    amplitude = 0.35
                population.append(breed(rng, *parents, amplitude))
            opposition = references if not finalists else (*references, finalists[-1])
            rows = evaluate(settings, checkpoint.stem, population, opposition, settings["train_pairs"], generation)
            ranked = sorted(zip(scores(rows, len(population)), population), key=lambda row: row[0][0], reverse=True)
            state = {"winner": ranked[0][0][1], "elites": [genes for _, genes in ranked[:settings["elite_count"]]]}
            save(checkpoint, state)
        population = state["elites"]
        champion = population[0]
        if champion not in finalists:
            finalists.append(champion)
        history.append(state["winner"])
        print(f"Generation {generation + 1}: {state['winner']} (wins/draws/losses)", flush=True)
    candidates = list(reversed(finalists))[:settings["finalists"]]
    selection = evaluate(settings, "selection", candidates, references, settings["selection_pairs"], 100)
    ranking = scores(selection, len(candidates))
    champion_index = max(range(len(candidates)), key=lambda index: ranking[index][0])
    champion = candidates[champion_index]
    audit = evaluate(settings, "audit", [champion, NEUTRAL], (NEUTRAL,), settings["audit_pairs"], 200)
    final = {"weights": champion, "training_history": history, "selection_results": ranking[champion_index][1],
             "audit": report(audit, settings)}
    save(output / "champion.json", final)
    print(json.dumps(final["audit"]), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, help="Godot executable")
    parser.add_argument("--output", type=Path, required=True, help="Run folder, also used to resume")
    parser.add_argument("--workers", type=int, default=6)
    parser.add_argument("--seed", type=int, default=284512)
    parser.add_argument("--smoke", action="store_true")
    args = parser.parse_args()
    settings = vars(args)
    settings["output"] = str(args.output.resolve())
    settings.update(
        population=4 if args.smoke else 16, generations=2 if args.smoke else 16,
        train_pairs=1 if args.smoke else 4, selection_pairs=1 if args.smoke else 8,
        audit_pairs=2 if args.smoke else 24, seconds=3 if args.smoke else 90,
        environments=2 if args.smoke else ENVIRONMENTS, finalists=1 if args.smoke else 4,
        elite_count=2 if args.smoke else 4,
    )
    train(settings)


if __name__ == "__main__":
    main()
