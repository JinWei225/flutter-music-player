import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/library/library_model.dart';
import '../../platform/library_folders.dart';
import '../sleeve.dart';
import 'library_navigation.dart' show fileManagerName;

/// Dialog to manage every library folder: add or remove folders (including
/// defaults), toggle individual folders active/muted, reveal in Finder /
/// Explorer, restore removed defaults, and rescan the library.
class ManageFoldersDialog extends StatefulWidget {
  const ManageFoldersDialog({super.key});

  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => const ManageFoldersDialog(),
  );

  @override
  State<ManageFoldersDialog> createState() => _ManageFoldersDialogState();
}

class _ManageFoldersDialogState extends State<ManageFoldersDialog> {
  String? _status;

  Future<void> _add(LibraryFolders folders) async {
    final result = await folders.add();
    if (!mounted) return;
    setState(() {
      _status = switch (result) {
        AddFolderResult.alreadyIncluded =>
          'That folder is already in your library.',
        AddFolderResult.failed => "Couldn't add that folder.",
        AddFolderResult.added || AddFolderResult.cancelled => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final folders = context.watch<LibraryFolders>();
    final library = context.watch<LibraryModel>();
    final entries = folders.entries;
    final removedDefaults = folders.removedDefaults;
    final revealLabel = 'Show in $fileManagerName';

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Library folders')),
          if (library.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Rescan library',
              onPressed: folders.rescan,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: SizedBox(
        width: 500,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose which folders Mewsic scans. Toggle a folder off to '
                'temporarily exclude its songs without removing it.',
                style: sleeveBody(13, color: s.dim),
              ),
              if (_status != null) ...[
                const SizedBox(height: 10),
                Text(
                  _status!,
                  style: sleeveBody(
                    13,
                    weight: FontWeight.w500,
                    color: s.mew,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: entries.isEmpty && removedDefaults.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No folders configured. Add a folder to scan your music.',
                          textAlign: TextAlign.center,
                          style: sleeveBody(13, color: s.dim),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (entries.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Text(
                                  'All folders have been removed.',
                                  textAlign: TextAlign.center,
                                  style: sleeveBody(13, color: s.dim),
                                ),
                              )
                            else
                              for (final entry in entries)
                                _FolderItemRow(
                                  entry: entry,
                                  revealTooltip: revealLabel,
                                  onToggle: (v) =>
                                      folders.setEnabled(entry.path, v),
                                  onReveal: () => folders.reveal(entry.path),
                                  onRemove: () => folders.remove(entry.path),
                                ),
                            if (removedDefaults.isNotEmpty) ...[
                              const Divider(height: 24),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  'REMOVED DEFAULT FOLDERS',
                                  style: sleeveBody(
                                    11,
                                    weight: FontWeight.w600,
                                    color: s.faint,
                                  ).copyWith(letterSpacing: 0.8),
                                ),
                              ),
                              for (final path in removedDefaults)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.folder_off_rounded,
                                        size: 18,
                                        color: s.faint,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Tooltip(
                                          message: path,
                                          child: Text(
                                            LibraryFolders.shortPath(path),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: sleeveBody(
                                              13,
                                              color: s.dim,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TextButton(
                                        onPressed: () =>
                                            folders.restoreDefault(path),
                                        child: const Text('Restore'),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => _add(folders),
          icon: const Icon(Icons.create_new_folder_rounded, size: 18),
          label: const Text('Add folder'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _FolderItemRow extends StatelessWidget {
  final LibraryFolderEntry entry;
  final String revealTooltip;
  final ValueChanged<bool> onToggle;
  final VoidCallback onReveal;
  final VoidCallback onRemove;

  const _FolderItemRow({
    required this.entry,
    required this.revealTooltip,
    required this.onToggle,
    required this.onReveal,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final active = entry.enabled;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            active ? Icons.folder_rounded : Icons.folder_off_rounded,
            size: 20,
            color: active ? s.mew : s.faint,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Tooltip(
              message: entry.path,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          LibraryFolders.shortPath(entry.path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sleeveBody(
                            14,
                            weight: FontWeight.w500,
                            color: active ? s.text : s.dim,
                          ),
                        ),
                      ),
                      if (entry.isDefault) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: s.hover,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Default',
                            style: sleeveBody(11, color: s.dim),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    active ? entry.path : 'Muted · ${entry.path}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sleeveBody(11, color: s.faint),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: active ? 'Mute folder' : 'Enable folder',
            child: Switch.adaptive(
              value: active,
              onChanged: onToggle,
            ),
          ),
          IconButton(
            tooltip: revealTooltip,
            onPressed: onReveal,
            icon: Icon(Icons.folder_open_rounded, size: 18, color: s.dim),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
          ),
          IconButton(
            tooltip: 'Remove from library',
            onPressed: onRemove,
            icon: Icon(Icons.delete_outline_rounded, size: 18, color: s.dim),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}
