#!/usr/bin/env python3
"""Inventory published primary Rust translations at one immutable repository commit.

This reads Git blobs, not working-tree metadata. It verifies the pinned ranking,
requires a primary function map plus tracked V production code, deduplicates Rust
paths, and excludes reservation-only records. It does not rerun module correctness
or native integration gates. --output writes a reproducible coverage snapshot.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import subprocess

from repository_layout import MANIFEST, historical_path, historical_paths, relocated_path

ROOT = Path(__file__).resolve().parents[1]
SOURCE_REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
BASELINE = "docs/top200_after150_batch4_coverage.json"
SELECTION = "docs/top400_batch1_selection.json"
IDENTITY_KEYS = ("source_path", "source", "source_file", "rust_path", "file", "path")
REVISION_KEYS = ("source_revision", "source_commit", "upstream_commit", "commit")
PENDING = {"in_progress", "pending", "reserved", "not_started", "failed", "incomplete", "implemented_pending_validation", "ready_for_validation"}
COMPLETE = {"completed", "completed_published", "translated", "passed"}
V_PATH = re.compile(r"(?<![\w])(?:[A-Za-z0-9_./-]+/)?[A-Za-z0-9_.-]+\.v\b")


class Snapshot:
    def __init__(self, revision):
        self.environment = dict(os.environ, GIT_NO_LAZY_FETCH="1")
        self.revision = self.git("rev-parse", "--verify", "--end-of-options", revision + "^{commit}").decode().strip()
        self.tree = self.git("rev-parse", self.revision + "^{tree}").decode().strip()
        self.entries = {}
        for item in self.git("ls-tree", "-r", "-z", "--full-tree", self.revision).split(b"\0"):
            if not item:
                continue
            metadata, path = item.split(b"\t", 1)
            mode, kind, blob = metadata.decode().split()
            if kind == "blob":
                self.entries[path.decode()] = {"mode": mode, "blob": blob}
        self.cache = {}
        self.objects = subprocess.Popen(["git", "-C", str(ROOT), "cat-file", "--batch"],
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        env=self.environment)
        self.aliases = {}
        manifest = MANIFEST.as_posix()
        self.layout = self.json(manifest) if manifest in self.entries else {}
        self.aliases = historical_paths(self.layout)
        # Selection proofs and source maps use the paths recorded when they
        # were written. Resolve them within this exact Git snapshot.
        self.entries = {historical_path(path, self.aliases): entry for path, entry in self.entries.items()}

    def git(self, *arguments):
        return subprocess.check_output(["git", "-C", str(ROOT), *arguments], env=self.environment)

    def read(self, path):
        path = self.path_key(path)
        if path not in self.entries:
            raise RuntimeError(f"No committed file at {self.revision}: {path}")
        blob = self.entries[path]["blob"]
        if blob not in self.cache:
            self.objects.stdin.write(blob.encode() + b"\n")
            self.objects.stdin.flush()
            header = self.objects.stdout.readline().split()
            if len(header) != 3 or header[0].decode() != blob or header[1] != b"blob":
                raise RuntimeError(f"Cannot read committed blob for {path}")
            data = self.objects.stdout.read(int(header[2]))
            if len(data) != int(header[2]) or self.objects.stdout.read(1) != b"\n":
                raise RuntimeError(f"Incomplete committed blob for {path}")
            algorithm = "sha1" if len(blob) == 40 else "sha256"
            actual = hashlib.new(algorithm, b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
            if actual != blob:
                raise RuntimeError(f"Git blob identity mismatch for {path}")
            self.cache[blob] = data
        return self.cache[blob]

    def json(self, path):
        return json.loads(self.read(path))

    def path_key(self, path):
        return path if path in self.entries else historical_path(path, self.aliases)

    def provenance(self, path):
        return {"path": relocated_path(path, self.layout), "git_blob": self.entries[self.path_key(path)]["blob"],
                "sha256": hashlib.sha256(self.read(path)).hexdigest()}

    def close(self):
        self.objects.stdin.close()
        self.objects.stdout.close()
        if self.objects.wait() != 0:
            raise RuntimeError("git cat-file failed")


def source_identity(record):
    identities = {record[key] for key in IDENTITY_KEYS
                  if isinstance(record.get(key), str) and record[key].endswith(".rs")}
    if len(identities) > 1:
        raise RuntimeError(f"Conflicting primary source identities: {sorted(identities)}")
    return next(iter(identities), None)


def function_entries(record):
    for key in ("functions", "source_local_functions", "targets"):
        value = record.get(key)
        if isinstance(value, list) and value:
            return value
        if isinstance(value, dict) and value:
            return list(value.values())
    return []


def v_paths(value):
    if isinstance(value, str):
        return set(V_PATH.findall(value))
    if isinstance(value, dict):
        return set().union(*(v_paths(item) for item in value.values())) if value else set()
    if isinstance(value, list):
        return set().union(*(v_paths(item) for item in value)) if value else set()
    return set()


def is_production_path(path):
    name = Path(path).name
    return (path.endswith(".v") and not name.endswith("_test.v") and "comment" not in name
            and not path.startswith(("docs/", "build/", "examples/", "scripts/")))


def stats(rows, first, last):
    covered = [row["rank"] for row in rows if first <= row["rank"] <= last]
    count = last - first + 1
    return {"rank_range": [first, last], "completed_source_count": len(covered),
            "ranked_source_count": count, "completed_percent": round(100 * len(covered) / count, 6),
            "covered_ranks": covered, "remaining_ranks": [rank for rank in range(first, last + 1) if rank not in covered]}


def inventory(snapshot, selection_path=SELECTION, ranking_limit=400):
    if ranking_limit not in (400, 800):
        raise ValueError("Supported ranking limits are 400 and 800")
    ranking_name = f"top{ranking_limit}"
    ranking_path = ranking_name + ".txt"
    provenance_path = f"docs/{ranking_name}_ranking.json"
    ranking_data = snapshot.read(ranking_path)
    rows = []
    for line in ranking_data.decode().splitlines():
        match = re.fullmatch(r"\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)", line)
        if match:
            rank, size, lines, path = match.groups()
            rows.append({"rank": int(rank), "source_path": path, "source_bytes": int(size), "source_lines": int(lines)})
    if len(rows) != ranking_limit or [row["rank"] for row in rows] != list(range(1, ranking_limit + 1)):
        raise RuntimeError(f"{ranking_path} must contain exactly ranks 1 through {ranking_limit}")
    if f"Source commit: {SOURCE_REVISION}" not in ranking_data.decode():
        raise RuntimeError("Unexpected pinned ranking revision")
    old_ranking_path = "top400.txt" if ranking_limit == 800 else "top 200.txt"
    old_ranking = snapshot.read(old_ranking_path)
    prefix_lines = len(old_ranking.splitlines(keepends=True))
    prefix = b"".join(ranking_data.splitlines(keepends=True)[:prefix_lines])
    if prefix != old_ranking:
        raise RuntimeError(f"{old_ranking_path} is not an identical prefix of {ranking_path}")
    if not ranking_data.startswith(snapshot.read("top 200.txt")):
        raise RuntimeError("The original top200 prefix changed")
    ranking_record = snapshot.json(provenance_path)
    if (ranking_record["source_revision"] != SOURCE_REVISION
            or ranking_record["ranking_sha256"] != hashlib.sha256(ranking_data).hexdigest()):
        raise RuntimeError(f"Pinned ranking provenance does not match {ranking_path}")
    details = {row["rank"]: row for row in ranking_record["entries"]}
    for row in rows:
        detail = details.get(row["rank"], {})
        if (detail.get("source_path") != row["source_path"] or detail.get("bytes") != row["source_bytes"]
                or detail.get("lines") != row["source_lines"]):
            raise RuntimeError(f"Ranking entry/provenance mismatch: rank {row['rank']}")
        row["source_blob"] = detail["source_blob"]
    by_source = {row["source_path"]: row for row in rows}
    baseline = snapshot.json(BASELINE)
    baseline_sources = {row["source_path"] for row in baseline["covered_sources"]}
    if baseline["source_revision"] != SOURCE_REVISION:
        raise RuntimeError("Unexpected historical baseline revision")
    selection = snapshot.json(selection_path)
    metadata_paths = sorted(path for path in snapshot.entries
                            if path.startswith(("docs/", "translations/")) and path.endswith(".json"))
    manifests = [path for path in metadata_paths if path.endswith(("/source_manifest.json", "_selection.json"))]
    manifest_claims = {}
    embedded = []
    for path in manifests:
        data = snapshot.json(path)
        for index, record in enumerate(data.get("modules", [])):
            if not isinstance(record, dict):
                continue
            source = source_identity(record)
            if source not in by_source:
                continue
            claim = {"manifest": path, "json_pointer": f"/modules/{index}", "status": record.get("status", "unspecified")}
            if record.get("published_commit"):
                claim["published_commit"] = record["published_commit"]
            manifest_claims.setdefault(source, []).append(claim)
            if isinstance(record.get("targets"), list) and record["targets"]:
                embedded.append((path, f"/modules/{index}", record, data))
    candidates = []
    for path in metadata_paths:
        if path.endswith(("_translation.json", "_translation_map.json")) or path == "docs/translation_map.json":
            data = snapshot.json(path)
            if isinstance(data, dict):
                candidates.append((path, "", data, data))
    candidates.extend(embedded)
    accepted = {}
    excluded = []
    for path, pointer, record, inherited in candidates:
        source = source_identity(record)
        rejection = {"record": path, "json_pointer": pointer}
        if source is None:
            excluded.append({**rejection, "reason": "No primary Rust source identity; auxiliary map is not a separate source"})
            continue
        if source not in by_source:
            excluded.append({**rejection, "source_path": source, "reason": f"Primary source is outside the pinned {ranking_name}"})
            continue
        row = by_source[source]
        rejection.update(rank=row["rank"], source_path=source)
        declared_rank = next((record.get(key) for key in ("rank", "source_rank", "top200_rank") if isinstance(record.get(key), int)), None)
        if declared_rank is not None and declared_rank != row["rank"]:
            raise RuntimeError(f"Primary source rank mismatch in {path}{pointer}")
        revision = next((record.get(key) for key in REVISION_KEYS if record.get(key)), None)
        if revision is None:
            revision = next((inherited.get(key) for key in REVISION_KEYS if inherited.get(key)), None)
        if revision is None:
            excluded.append({**rejection, "reason": "No pinned source revision; auxiliary or unverified map cannot establish primary completion"})
            continue
        if revision != SOURCE_REVISION:
            raise RuntimeError(f"Unexpected pinned source revision in {path}{pointer}: {revision}")
        declared_blob = next((record.get(key) for key in ("source_blob", "git_blob", "blob", "source_blob_sha", "blob_sha")
                              if isinstance(record.get(key), str) and re.fullmatch(r"[0-9a-f]{40}", record[key])), None)
        if declared_blob is not None and declared_blob != row["source_blob"]:
            raise RuntimeError(f"Primary source blob mismatch in {path}{pointer}")
        validation = record.get("validation", {})
        validation_status = validation.get("status") if isinstance(validation, dict) else None
        status = record.get("status")
        if status in PENDING or validation_status in PENDING:
            excluded.append({**rejection, "reason": "Primary map explicitly incomplete", "status": status or validation_status})
            continue
        functions = function_entries(record)
        if not functions:
            excluded.append({**rejection, "reason": "No primary production function mapping"})
            continue
        targets = {snapshot.path_key(path) for path in v_paths(functions) | v_paths(record.get("targets", []))}
        missing = sorted(target for target in targets if target not in snapshot.entries)
        if missing:
            excluded.append({**rejection, "reason": "Mapped production targets are not committed", "missing_targets": missing})
            continue
        production = {target for target in targets if is_production_path(target)}
        if not production:
            module = record.get("module") or Path(source).stem.replace("_", "")
            module = snapshot.path_key(module) if "/" not in module else module
            production = {target for target in snapshot.entries
                          if (target.startswith(module + "/") or target.startswith(
                              relocated_path(module, snapshot.layout) + "/")) and is_production_path(target)}
        if not production or not any(re.search(rb"(?m)^(?:pub\s+)?fn\s", snapshot.read(target)) for target in production):
            excluded.append({**rejection, "reason": "No committed V production function body"})
            continue
        claims = manifest_claims.get(source, [])
        if validation_status == "passed":
            basis = "Primary map records passing validation and committed production targets"
        elif status in COMPLETE or any(claim["status"] in COMPLETE for claim in claims):
            basis = "Explicit completed manifest/map and committed primary function targets"
        elif source in baseline_sources:
            basis = "Historical completed baseline corroborated by committed primary function targets"
        elif all(isinstance(function, dict) and function.get("status") == "translated" for function in functions):
            basis = "Every primary function entry is marked translated and production targets are committed"
        else:
            excluded.append({**rejection, "reason": "No explicit completion evidence for this primary map"})
            continue
        evidence = {**snapshot.provenance(path), "json_pointer": pointer, "completion_basis": basis,
                    "mapped_production_functions": len(functions), "production_file_count": len(production),
                    "production_paths": sorted(relocated_path(target, snapshot.layout) for target in production)}
        accepted.setdefault(source, []).append(evidence)
    covered = []
    for row in rows:
        if row["source_path"] in accepted:
            covered.append({**row, "status": "published_primary_translation", "evidence": accepted[row["source_path"]]})
    covered_sources = {row["source_path"] for row in covered}
    if not baseline_sources.issubset(covered_sources):
        missing = sorted(baseline_sources - covered_sources)
        raise RuntimeError(f"Historical covered sources lack current primary production evidence: {missing}")
    reservations = []
    superseded = []
    for source, claims in manifest_claims.items():
        pending = [claim for claim in claims if claim["status"] in PENDING]
        if pending:
            item = {"rank": by_source[source]["rank"], "source_path": source, "evidence": pending}
            (superseded if source in covered_sources else reservations).append(item)
    reservation_ranks = {item["rank"] for item in reservations}
    uncovered = [{**row, "status": "reserved_in_progress" if row["rank"] in reservation_ranks else "no_published_primary_translation"}
                 for row in rows if row["source_path"] not in covered_sources]
    selection_rows = [{"rank": entry["rank"], "module": entry["module"], "source_path": entry["source_path"],
                       "manifest_status": entry.get("status", "unspecified"),
                       "published_primary_translation": entry["source_path"] in covered_sources}
                      for entry in selection["modules"]]
    new_rows = [{"rank": row["rank"], "source_path": row["source_path"]}
                for row in covered if row["source_path"] not in baseline_sources]
    return {
        "status": "observed_published_primary_source_inventory",
        "source_revision": SOURCE_REVISION,
        "inspected_repository": {"revision": snapshot.revision, "tree": snapshot.tree,
                                 "read_basis": "Committed Git tree/blobs only; working-tree files and uncommitted metadata are ignored"},
        "count_basis": "Unique pinned Rust source paths with primary production-function mappings, completion evidence, and committed V production code. Multiple maps or modules for the same Rust path count once. Reservations, auxiliary maps, and source inventories alone do not count.",
        "ranking": {**snapshot.provenance(ranking_path), "ranked_source_count": ranking_limit,
                    "provenance": snapshot.provenance(provenance_path),
                    "top200": snapshot.provenance("top 200.txt"), "first200_prefix_identical": True,
                    **({"top400": snapshot.provenance("top400.txt"), "first400_prefix_identical": True} if ranking_limit == 800 else {})},
        "coverage": {"top200": stats(covered, 1, 200), "top400": stats(covered, 1, 400),
                     **({"top800": stats(covered, 1, 800), "ranks401_to800": stats(covered, 401, 800)} if ranking_limit == 800 else {}),
                     "first150": stats(covered, 1, 150), "ranks151_to200": stats(covered, 151, 200),
                     "ranks201_to400": stats(covered, 201, 400), "ranks150_to400": stats(covered, 150, 400)},
        "batch_selection": {**snapshot.provenance(selection_path), "minimum_rank": selection["minimum_rank"],
                            **({"maximum_rank": selection["maximum_rank"]} if "maximum_rank" in selection else {}),
                            "selected_source_count": len(selection_rows),
                            "published_source_count": sum(row["published_primary_translation"] for row in selection_rows),
                            "modules": selection_rows},
        "historical_baseline": {**snapshot.provenance(BASELINE), "completed_source_count": len(baseline_sources),
                                "reviewed_revision": baseline["reviewed_remote_revision"], "all_covered_paths_preserved": True,
                                "newly_covered_source_count": len(new_rows), "newly_covered_sources": new_rows},
        "covered_sources": covered,
        "uncovered_sources": uncovered,
        "excluded_reservations": sorted(reservations, key=lambda item: item["rank"]),
        "historical_reservations_superseded_by_primary_completion": sorted(superseded, key=lambda item: item["rank"]),
        "excluded_primary_candidates": excluded,
        "eligible_untranslated_ranks_at_or_above150": [row["rank"] for row in uncovered if row["rank"] >= 150 and row["rank"] not in reservation_ranks],
        "eligible_untranslated_ranks_at_or_above400": [row["rank"] for row in uncovered if row["rank"] >= 400 and row["rank"] not in reservation_ranks],
        "audit": {"metadata_json_files_in_committed_tree": len(metadata_paths), "primary_map_candidates": len(candidates),
                  "accepted_primary_map_records": sum(len(value) for value in accepted.values()),
                  "unique_completed_sources": len(covered), "duplicate_map_records_counted_once": sum(len(value)-1 for value in accepted.values()),
                  "git_blob_hashes_verified": True, "historical_ledgers_modified": False,
                  "script_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest()},
        "limitations": [
            "This inventories published source translations; it does not measure a complete running editor or native integration.",
            "Existing translation correctness, per-function completeness and native test results are not rerun by this inventory.",
            "Historical primary maps without their own validation status are retained only with explicit manifest completion, historical completed-baseline evidence, or all function entries marked translated.",
            "Unfinished selected modules remain excluded even when their files exist in the working tree. Re-run at the final publication commit to update this snapshot."
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--revision", default="HEAD", help="Repository commit to inspect (default: current HEAD)")
    parser.add_argument("--selection", default=SELECTION,
                        help="Committed batch selection manifest to report (default: first top400 batch)")
    parser.add_argument("--ranking-limit", type=int, choices=(400, 800), default=400,
                        help="Pinned ranking to inspect; defaults to the historical top400 scope")
    parser.add_argument("--output", type=Path, help="Write full JSON here and print a concise summary")
    args = parser.parse_args()
    snapshot = None
    try:
        snapshot = Snapshot(args.revision)
        result = inventory(snapshot, args.selection, args.ranking_limit)
        text = json.dumps(result, indent=2, ensure_ascii=False) + "\n"
        if args.output:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(text)
            print(json.dumps({"revision": result["inspected_repository"]["revision"],
                              "top200": {key:value for key,value in result["coverage"]["top200"].items() if key not in ("covered_ranks", "remaining_ranks")},
                              "top400": {key:value for key,value in result["coverage"]["top400"].items() if key not in ("covered_ranks", "remaining_ranks")},
                              **({"top800": {key:value for key,value in result["coverage"]["top800"].items() if key not in ("covered_ranks", "remaining_ranks")}} if args.ranking_limit == 800 else {}),
                              "published_batch_sources": result["batch_selection"]["published_source_count"],
                              "excluded_reservation_ranks": [row["rank"] for row in result["excluded_reservations"]],
                              "output": str(args.output)}, indent=2))
        else:
            print(text, end="")
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")
    finally:
        if snapshot is not None:
            snapshot.close()


if __name__ == "__main__":
    main()
