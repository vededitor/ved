#!/usr/bin/env python3
"""Write compact batch-18 coverage attribution from immutable Git snapshots.

Usage: python3 scripts/write_top800_after400_batch18_coverage.py --revision FULL_40_CHARACTER_SHA

Run only after the caller confirms the exact final source commit. The fixed
output is docs/top800_after400_batch18_coverage.json. No compilation, remote
access, source edits, or full inventory output is performed.
"""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import re
import subprocess
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import audit_top400_coverage as coverage_reader
from audit_top400_coverage import SOURCE_REVISION, Snapshot, inventory

BASELINE = 'build/batch18_baseline_inventory.json'
SELECTION = 'docs/top800_after400_batch18_selection.json'
OUTPUT = 'docs/top800_after400_batch18_coverage.json'
READER = 'scripts/audit_top400_coverage.py'
EXPECTED_BASELINE = 747
EXPECTED_BATCH = 20


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def source_set_sha256(paths):
    return sha256(json.dumps(sorted(paths), separators=(',', ':')).encode())


def full_revision(value):
    if not re.fullmatch(r'[0-9a-f]{40}', value):
        raise argparse.ArgumentTypeError('Supply an explicit full 40-character lowercase commit SHA')
    return value


def ranked_sources(data):
    rows = [*data['covered_sources'], *data['uncovered_sources']]
    indexed = {row['source_path']: row for row in rows}
    require(len(rows) == len(indexed) == 800, 'Inventory must contain 800 unique ranked source paths')
    require({row['rank'] for row in rows} == set(range(1, 801)), 'Inventory ranks are not exactly 1 through 800')
    return indexed


def source_identity(row):
    return tuple(row[key] for key in ('rank', 'source_path', 'source_blob', 'source_bytes', 'source_lines'))


def generate(revision):
    baseline_bytes = (repo_path(ROOT, BASELINE)).read_bytes()
    baseline = json.loads(baseline_bytes)
    reader_bytes = Path(coverage_reader.__file__).read_bytes()
    require(baseline['status'] == 'observed_published_primary_source_inventory', 'Unexpected baseline status')
    require(baseline['source_revision'] == SOURCE_REVISION, 'Baseline Rust revision differs')
    require(baseline['ranking']['ranked_source_count'] == 800, 'Baseline is not a top800 inventory')
    require(baseline['audit']['script_sha256'] == sha256(reader_bytes), 'Inventory implementation differs from baseline')
    baseline_revision = full_revision(baseline['inspected_repository']['revision'])
    before = Snapshot(baseline_revision)
    after = None
    try:
        require(before.read(READER) == reader_bytes, 'Running inventory differs from baseline committed implementation')
        regenerated = inventory(before, baseline['batch_selection']['path'], ranking_limit=800)
        require(regenerated == baseline, 'Frozen baseline inventory does not reproduce from its immutable commit')

        after = Snapshot(revision)
        require(after.revision == revision, 'Requested final commit identity changed')
        require(after.read(READER) == reader_bytes, 'Running inventory differs from final committed implementation')
        selection = after.json(SELECTION)
        require(selection['source_revision'] == SOURCE_REVISION, 'Selection Rust revision differs')
        require(selection['selection_baseline'] == baseline_revision, 'Selection baseline differs from frozen inventory')
        require(selection['status'] == 'completed', 'Batch selection is not completed')
        require(selection['ranking_file'] == 'top800.txt', 'Selection uses a different ranking')
        require(selection['skipped_ranks'] == [1, 400], 'Selection does not preserve the first400 exclusion')
        require(selection['minimum_rank'] == 401 and selection['maximum_rank'] == 800, 'Selection range differs')
        require(selection['baseline_completed_source_count'] == EXPECTED_BASELINE, 'Selection baseline count differs')
        require(selection['requested_source_count'] == selection['completed_source_count'] == EXPECTED_BATCH,
                'Selection must have exactly20 requested and completed sources')
        selected_rows = selection['modules']
        require(len(selected_rows) == EXPECTED_BATCH, 'Selection does not contain20 rows')
        require(all(row['status'] == 'completed' and row['existing_primary_map'] is False
                    and 400 < row['rank'] <= 800 for row in selected_rows), 'Invalid selected source status or rank')
        for key in ('rank', 'source_path', 'module'):
            require(len({row[key] for row in selected_rows}) == EXPECTED_BATCH, f'Duplicate selected {key}')

        current = inventory(after, SELECTION, ranking_limit=800)
        require(current['ranking'] == baseline['ranking'], 'Pinned top800 ranking or provenance changed')
        before_rows, after_rows = ranked_sources(baseline), ranked_sources(current)
        require({source: source_identity(row) for source, row in before_rows.items()}
                == {source: source_identity(row) for source, row in after_rows.items()},
                'Ranked source identities changed between baseline and final commit')
        for row in selected_rows:
            require(source_identity(row) == source_identity(after_rows[row['source_path']]),
                    f'Selection identity differs from ranking for rank {row["rank"]}')

        baseline_sources = {row['source_path'] for row in baseline['covered_sources']}
        final_sources = {row['source_path'] for row in current['covered_sources']}
        selected_sources = {row['source_path'] for row in selected_rows}
        require(len(baseline_sources) == EXPECTED_BASELINE
                == baseline['coverage']['top800']['completed_source_count']
                == baseline['audit']['unique_completed_sources'], 'Baseline coverage is not747 unique sources')
        require(not (selected_sources & baseline_sources), 'A selected source was already covered in the baseline')
        require(selected_sources <= final_sources, 'A selected source lacks final primary completion evidence')
        regressions = baseline_sources - final_sources
        require(not regressions, f'Baseline coverage regressed: {sorted(regressions)}')
        added = final_sources - baseline_sources
        concurrent = added - selected_sources
        require(added == selected_sources | concurrent and not (selected_sources & concurrent),
                'Added-source attribution is not an exact disjoint partition')
        require(len(final_sources) == EXPECTED_BASELINE + EXPECTED_BATCH + len(concurrent),
                'Coverage attribution does not reconcile')
        require(current['batch_selection']['published_source_count'] == EXPECTED_BATCH,
                'Inventory did not recognize all20 selected sources as published')

        def ranks(paths):
            return sorted(after_rows[path]['rank'] for path in paths)

        coverage = {}
        for name in ('top200', 'top400', 'top800', 'ranks401_to800'):
            record = current['coverage'][name]
            coverage[name] = {key: value for key, value in record.items()
                              if key not in ('covered_ranks', 'remaining_ranks')}
            coverage[name]['remaining_source_count'] = len(record['remaining_ranks'])
        counts = dict(baseline_completed_source_count=EXPECTED_BASELINE,
                      batch_added_source_count=EXPECTED_BATCH,
                      concurrent_added_source_count=len(concurrent),
                      total_added_source_count=len(added),
                      completed_source_count=len(final_sources),
                      remaining_source_count=800 - len(final_sources),
                      baseline_regression_count=0, ranked_source_count=800)
        return dict(
            status='passed', execution_model='immutable_git_source_coverage_attribution',
            source_revision=SOURCE_REVISION,
            inspected_repository=current['inspected_repository'],
            baseline=dict(file=BASELINE, sha256=sha256(baseline_bytes),
                          inspected_repository=baseline['inspected_repository'],
                          completed_source_count=EXPECTED_BASELINE,
                          reproduced_from_immutable_commit=True),
            inventory_implementation=after.provenance(READER),
            generator=dict(path='scripts/write_top800_after400_batch18_coverage.py', sha256=sha256(Path(__file__).read_bytes())),
            ranking=current['ranking'],
            batch_selection=dict(**after.provenance(SELECTION), selection_baseline=baseline_revision,
                                 selected_source_count=EXPECTED_BATCH, skipped_ranks=[1, 400]),
            counts=counts, coverage=coverage,
            attribution=dict(
                baseline=dict(completed_source_count=EXPECTED_BASELINE, all_covered_sources_preserved=True),
                this_batch=dict(added_source_count=EXPECTED_BATCH, ranks=ranks(selected_sources)),
                concurrent_additions=dict(added_source_count=len(concurrent), ranks=ranks(concurrent),
                    basis='Newly covered source paths outside this batch selection between the same two snapshots; these additions are not credited to this batch.'),
                all_additions=dict(added_source_count=len(added), ranks=ranks(added)),
                reconciliation=f'{EXPECTED_BASELINE} baseline + {EXPECTED_BATCH} this batch + {len(concurrent)} concurrent = {len(final_sources)} covered'),
            remaining_ranks=current['coverage']['top800']['remaining_ranks'],
            reserved_remaining_ranks=sorted(row['rank'] for row in current['excluded_reservations']),
            source_set_sha256=dict(baseline=source_set_sha256(baseline_sources),
                                   final=source_set_sha256(final_sources),
                                   this_batch=source_set_sha256(selected_sources),
                                   concurrent_additions=source_set_sha256(concurrent),
                                   all_additions=source_set_sha256(added)),
            checks=dict(baseline_reproduced=True, pinned_ranking_unchanged=True,
                        selected_twenty_absent_from_baseline=True, selected_twenty_present_after=True,
                        baseline_coverage_preserved=True, attribution_is_disjoint_and_complete=True),
            count_basis=current['count_basis'],
            limitations=[
                'Coverage counts unique pinned Rust source paths with published primary completion evidence; this does not measure a complete running editor.',
                'This report does not rerun ownership, behavioral, sanitizer, or native integration validation.',
                'Concurrent means newly covered outside the twenty selected source paths, without inferring an author or session identity.',
                'The caller supplies the final published commit; this generator does not contact a remote or independently confirm publication.',
            ])
    finally:
        if after is not None:
            after.close()
        before.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--revision', required=True, type=full_revision,
                        help='Exact final source commit already confirmed by the caller')
    args = parser.parse_args()
    try:
        report = generate(args.revision)
        output = repo_path(ROOT, OUTPUT)
        output.write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps(dict(revision=args.revision, output=OUTPUT,
                              counts=report['counts'], attribution=report['attribution']), indent=2))
    except (OSError, RuntimeError, ValueError, KeyError, argparse.ArgumentTypeError,
            subprocess.CalledProcessError) as error:
        parser.exit(1, f'{parser.prog}: {error}\n')


if __name__ == '__main__':
    main()
