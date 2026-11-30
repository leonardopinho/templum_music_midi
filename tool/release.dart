// Release helper: bumps the version, writes the CHANGELOG entry from the git
// history, runs the checks, commits and tags. Pushing the tag triggers the
// "Publish to pub.dev" GitHub Action.
//
// Usage:
//   dart run tool/release.dart <patch|minor|major|X.Y.Z> [options]
//
// Options:
//   --dry-run       Show the new version and CHANGELOG entry; change nothing.
//   --push          Push the branch and the tag (starts the publish workflow).
//   --yes, -y       Don't ask for confirmation.
//   --skip-checks   Don't run `flutter analyze` / `flutter test`.
//   --allow-dirty   Allow uncommitted changes (they are NOT included).
//
// CHANGELOG entries come from commit subjects since the last `v*` tag, grouped
// by Conventional Commit type (feat, fix, perf, refactor, docs, ...). A `!`
// after the type (`feat!:`) or a `BREAKING CHANGE` footer marks a breaking
// change. Release commits (`chore: release ...`) are skipped.

import 'dart:io';

Future<void> main(List<String> args) async {
  final flags = args.where((a) => a.startsWith('-')).toSet();
  final positional = args.where((a) => !a.startsWith('-')).toList();
  final dryRun = flags.contains('--dry-run');
  final push = flags.contains('--push');
  final yes = flags.contains('--yes') || flags.contains('-y');
  final skipChecks = flags.contains('--skip-checks');
  final allowDirty = flags.contains('--allow-dirty');

  if (positional.length != 1 || flags.contains('--help') || flags.contains('-h')) {
    _usage();
    exit(positional.isEmpty && !flags.contains('--help') ? 64 : 0);
  }

  final pubspec = File('pubspec.yaml');
  final changelog = File('CHANGELOG.md');
  if (!pubspec.existsSync()) _fail('Run this from the package root (pubspec.yaml not found).');

  final pubspecText = pubspec.readAsStringSync();
  final versionMatch = RegExp(r'^version:\s*(\S+)\s*$', multiLine: true).firstMatch(pubspecText);
  if (versionMatch == null) _fail('No `version:` line in pubspec.yaml.');
  final current = versionMatch.group(1)!;
  final name = RegExp(r'^name:\s*(\S+)', multiLine: true).firstMatch(pubspecText)?.group(1) ?? 'package';
  final next = _bump(current, positional.single);
  final tag = 'v$next';

  // ---- Git state ----
  if (!allowDirty) {
    final status = (await _git(['status', '--porcelain'])).trim();
    if (status.isNotEmpty) {
      _fail('Working tree has uncommitted changes. Commit/stash them or use --allow-dirty.\n$status');
    }
  }
  if ((await _git(['tag', '--list', tag])).trim().isNotEmpty) {
    _fail('Tag $tag already exists.');
  }
  final branch = (await _git(['rev-parse', '--abbrev-ref', 'HEAD'])).trim();

  // ---- CHANGELOG entry from commits ----
  final lastTag = await _lastTag();
  final range = lastTag == null ? 'HEAD' : '$lastTag..HEAD';
  const sep = '\u001e';
  final log = await _git(['log', range, '--no-merges', '--pretty=format:%s%n%b$sep']);
  final entry = _buildEntry(next, log.split(sep));

  stdout
    ..writeln('$name: $current -> $next  (tag $tag, branch $branch)')
    ..writeln(lastTag == null ? 'Commits: all history' : 'Commits since $lastTag')
    ..writeln('')
    ..writeln(entry);

  if (dryRun) {
    stdout.writeln('--dry-run: nothing changed.');
    return;
  }

  if (!yes) {
    stdout.write('Proceed${push ? ' and push' : ''}? [y/N] ');
    final answer = stdin.readLineSync()?.trim().toLowerCase();
    if (answer != 'y' && answer != 'yes' && answer != 's' && answer != 'sim') {
      stdout.writeln('Aborted.');
      exit(1);
    }
  }

  // ---- Write files ----
  pubspec.writeAsStringSync(
    pubspecText.replaceRange(versionMatch.start, versionMatch.end, 'version: $next'),
  );
  final oldChangelog = changelog.existsSync() ? changelog.readAsStringSync() : '';
  changelog.writeAsStringSync(_insertEntry(oldChangelog, entry));
  stdout.writeln('Updated pubspec.yaml and CHANGELOG.md.');

  // ---- Checks ----
  if (!skipChecks) {
    try {
      await _run('flutter', ['analyze', '--no-fatal-infos']);
      await _run('flutter', ['test']);
    } catch (e) {
      // Roll back the file changes so the tree stays clean.
      await _git(['checkout', '--', 'pubspec.yaml', 'CHANGELOG.md']);
      _fail('Checks failed; changes reverted.\n$e');
    }
  }

  // ---- Commit, tag, push ----
  await _git(['add', 'pubspec.yaml', 'CHANGELOG.md']);
  await _git(['commit', '-m', 'chore: release $next']);
  await _git(['tag', '-a', tag, '-m', '$name $next']);
  stdout.writeln('Committed and tagged $tag.');

  if (push) {
    await _run('git', ['push', 'origin', branch]);
    await _run('git', ['push', 'origin', tag]);
    stdout.writeln('Pushed. The "Publish to pub.dev" workflow is now running.');
  } else {
    stdout
      ..writeln('To publish:')
      ..writeln('  git push origin $branch && git push origin $tag');
  }
}

// ---------------------------------------------------------------------------

String _bump(String current, String kind) {
  final core = current.split(RegExp(r'[-+]')).first;
  final parts = core.split('.').map(int.tryParse).toList();
  if (parts.length != 3 || parts.contains(null)) _fail('Unsupported version "$current".');
  final (major, minor, patch) = (parts[0]!, parts[1]!, parts[2]!);
  switch (kind) {
    case 'major':
      return '${major + 1}.0.0';
    case 'minor':
      return '$major.${minor + 1}.0';
    case 'patch':
      return '$major.$minor.${patch + 1}';
    default:
      if (!RegExp(r'^\d+\.\d+\.\d+([-+].+)?$').hasMatch(kind)) {
        _fail('Expected patch, minor, major or X.Y.Z — got "$kind".');
      }
      return kind;
  }
}

const _sections = <String, String>{
  'breaking': 'Breaking changes',
  'feat': 'Features',
  'fix': 'Fixes',
  'perf': 'Performance',
  'refactor': 'Refactoring',
  'docs': 'Documentation',
  'other': 'Other changes',
};

String _buildEntry(String version, List<String> commits) {
  final groups = <String, List<String>>{for (final k in _sections.keys) k: []};
  final header = RegExp(r'^(\w+)(\([^)]*\))?(!)?:\s*(.+)$');

  for (final raw in commits) {
    final text = raw.trim();
    if (text.isEmpty) continue;
    final lines = text.split('\n');
    final subject = lines.first.trim();
    final body = lines.skip(1).join('\n');
    if (RegExp(r'^chore(\([^)]*\))?:\s*release\b', caseSensitive: false).hasMatch(subject)) {
      continue;
    }

    final m = header.firstMatch(subject);
    final type = m?.group(1)?.toLowerCase();
    final scope = m?.group(2);
    var description = m?.group(4) ?? subject;
    if (scope != null) description = '${scope.substring(1, scope.length - 1)}: $description';
    description = description[0].toUpperCase() + description.substring(1);

    final breaking = m?.group(3) == '!' || body.contains('BREAKING CHANGE');
    final key = breaking
        ? 'breaking'
        : (_sections.containsKey(type) && type != 'other' ? type! : 'other');
    groups[key]!.add(description);
  }

  final buffer = StringBuffer('## $version\n');
  var any = false;
  for (final e in _sections.entries) {
    final items = groups[e.key]!;
    if (items.isEmpty) continue;
    any = true;
    buffer
      ..writeln()
      ..writeln('**${e.value}**')
      ..writeln();
    for (final item in items) {
      buffer.writeln('* $item');
    }
  }
  if (!any) {
    buffer
      ..writeln()
      ..writeln('* Maintenance release.');
  }
  return buffer.toString();
}

/// Inserts [entry] before the first `## ` heading (keeps any title on top).
String _insertEntry(String changelog, String entry) {
  final idx = changelog.indexOf(RegExp(r'^## ', multiLine: true));
  if (idx < 0) return '$entry\n$changelog';
  return '${changelog.substring(0, idx)}$entry\n${changelog.substring(idx)}';
}

Future<String?> _lastTag() async {
  final r = await Process.run('git', ['describe', '--tags', '--abbrev=0', '--match', 'v*']);
  return r.exitCode == 0 ? (r.stdout as String).trim() : null;
}

Future<String> _git(List<String> args) async {
  final r = await Process.run('git', args);
  if (r.exitCode != 0) _fail('git ${args.join(' ')} failed:\n${r.stderr}');
  return r.stdout as String;
}

Future<void> _run(String cmd, List<String> args) async {
  stdout.writeln('\$ $cmd ${args.join(' ')}');
  final p = await Process.start(cmd, args, runInShell: true, mode: ProcessStartMode.inheritStdio);
  final code = await p.exitCode;
  if (code != 0) throw ProcessException(cmd, args, 'exit code $code', code);
}

Never _fail(String message) {
  stderr.writeln('Error: $message');
  exit(1);
}

void _usage() {
  stdout.writeln('''
Usage: dart run tool/release.dart <patch|minor|major|X.Y.Z> [options]

  --dry-run       Preview the version and CHANGELOG entry; change nothing.
  --push          Push branch + tag (starts the pub.dev publish workflow).
  --yes, -y       Skip the confirmation prompt.
  --skip-checks   Don't run flutter analyze / flutter test.
  --allow-dirty   Allow uncommitted changes (not included in the release).''');
}
