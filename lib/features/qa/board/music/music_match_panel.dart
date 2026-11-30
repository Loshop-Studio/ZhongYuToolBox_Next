import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'music_lookup.dart';

/// What the user chose in the matching panel.
class MusicMatchResult {
  const MusicMatchResult({
    required this.details,
    this.cover,
    this.applyLyrics = true,
    this.applyInfo = true,
  });

  final MusicDetails details;
  final Uint8List? cover;
  final bool applyLyrics;
  final bool applyInfo;

  MusicCandidate get candidate => details.candidate;
}

/// Online lyrics/metadata matching, ported from the source project's panel.
Future<MusicMatchResult?> showMusicMatchPanel(
  BuildContext context, {
  required String title,
  required String artist,
  required int durationMs,
  MusicLookupService? service,
}) {
  return showDialog<MusicMatchResult>(
    context: context,
    builder: (_) => _MusicMatchDialog(
      title: title,
      artist: artist,
      durationMs: durationMs,
      service: service ?? MusicLookupService(),
    ),
  );
}

class _MusicMatchDialog extends StatefulWidget {
  const _MusicMatchDialog({
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.service,
  });

  final String title;
  final String artist;
  final int durationMs;
  final MusicLookupService service;

  @override
  State<_MusicMatchDialog> createState() => _MusicMatchDialogState();
}

class _MusicMatchDialogState extends State<_MusicMatchDialog> {
  late final TextEditingController _titleController =
      TextEditingController(text: widget.title);
  late final TextEditingController _artistController =
      TextEditingController(text: widget.artist);
  final Set<String> _providers = <String>{
    'netease',
    'lrclib',
    'kugou',
    'qq',
  };

  bool _searching = false;
  bool _applying = false;
  String? _error;
  List<String> _warnings = <String>[];
  List<MusicCandidate> _candidates = <MusicCandidate>[];
  String? _bestId;

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _error = null;
      _warnings = <String>[];
    });
    try {
      final result = await widget.service.search(
        MusicSearchRequest(
          title: _titleController.text.trim(),
          artist: _artistController.text.trim(),
          durationMs: widget.durationMs,
          providers: _providers.toList(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _candidates = result.candidates;
        _warnings = result.warnings;
        _bestId = result.autoMatch ? result.bestCandidateId : null;
        _searching = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = musicErrorText(error);
      });
    }
  }

  Future<void> _apply(MusicCandidate candidate) async {
    if (_applying) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final details = await widget.service.details(candidate);
      Uint8List? cover;
      final coverUrl = details.candidate.coverUrl ?? candidate.coverUrl;
      if (coverUrl != null && coverUrl.isNotEmpty) {
        try {
          cover = await widget.service.fetchCover(coverUrl);
        } catch (_) {
          cover = null;
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(
        MusicMatchResult(
          details: details,
          cover: cover,
          applyLyrics: details.hasLyrics,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = musicErrorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('在线匹配'),
      content: SizedBox(
        width: 640,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _titleController,
                    decoration: const InputDecoration(
                      labelText: '歌曲名',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _artistController,
                    decoration: const InputDecoration(
                      labelText: '歌手',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _searching ? null : _search,
                  child: _searching
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('搜索'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: <Widget>[
                for (final entry in musicProviderLabels.entries)
                  FilterChip(
                    label: Text(entry.value),
                    selected: _providers.contains(entry.key),
                    onSelected: _searching
                        ? null
                        : (selected) => setState(() {
                            if (selected) {
                              _providers.add(entry.key);
                            } else {
                              _providers.remove(entry.key);
                            }
                          }),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            if (_warnings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _warnings.join('\n'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: _candidates.isEmpty
                  ? Center(
                      child: Text(
                        _searching ? '正在查询各来源…' : '输入歌曲名后搜索，或直接使用文件标签',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      itemCount: _candidates.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final candidate = _candidates[index];
                        final best = candidate.key == _bestId;
                        return ListTile(
                          dense: true,
                          title: Row(
                            children: [
                              if (best) ...[
                                const Icon(Icons.check_circle, size: 14),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Text(
                                  candidate.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${musicProviderLabels[candidate.provider] ?? candidate.provider}'
                            ' · ${candidate.artist.isEmpty ? '未知歌手' : candidate.artist}'
                            ' · ${_formatDuration(candidate.durationMs)}'
                            '${candidate.album.isEmpty ? '' : ' · ${candidate.album}'}'
                            '${candidate.hasWordTiming == true ? ' · 逐字' : candidate.hasLyrics == true ? ' · 有歌词' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                candidate.score.toStringAsFixed(1),
                                style: theme.textTheme.labelSmall,
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: _applying
                                    ? null
                                    : () => _apply(candidate),
                                child: const Text('使用'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            if (_applying)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  String _formatDuration(int milliseconds) {
    if (milliseconds <= 0) return '--:--';
    final seconds = milliseconds ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
