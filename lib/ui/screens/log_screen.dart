import 'package:app/constants/colors.dart';
import 'package:app/l10n/generated/app_localizations.dart';
import 'package:app/services/log_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class LogScreen extends StatefulWidget {
  static const routeName = '/logs';

  const LogScreen({Key? key}) : super(key: key);

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  Future<void> _copyAll() async {
    await Clipboard.setData(ClipboardData(text: LogService.instance.export()));
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).logScreenCopied)),
    );
  }

  Future<void> _confirmClear() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.logScreenClearTitle),
        content: Text(l10n.logScreenClearMessage),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.logScreenCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.logScreenClearConfirm),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => LogService.instance.clear());
  }

  String _formatTime(DateTime timestamp) => <int>[
        timestamp.hour,
        timestamp.minute,
        timestamp.second,
      ].map((value) => value.toString().padLeft(2, '0')).join(':');

  Color _levelColor(LogLevel level) {
    switch (level) {
      case LogLevel.debug:
        return Colors.white54;
      case LogLevel.info:
        return AppColors.text;
      case LogLevel.warning:
        return Colors.amber;
      case LogLevel.error:
        return AppColors.red;
    }
  }

  Widget _buildEntry(BuildContext context, LogEntry entry) {
    final l10n = AppLocalizations.of(context);
    final levelColor = _levelColor(entry.level);

    final header = Row(
      children: <Widget>[
        Text(_formatTime(entry.timestamp)),
        const SizedBox(width: 8),
        Text(
          entry.level.name.toUpperCase(),
          style: TextStyle(color: levelColor, fontWeight: FontWeight.w600),
        ),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(entry.message),
        if (entry.error != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            entry.error!,
            style: TextStyle(color: levelColor),
          ),
        ],
      ],
    );

    if (entry.stackTrace == null) {
      return ListTile(title: header, subtitle: body);
    }

    return ExpansionTile(
      title: header,
      subtitle: body,
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            '${l10n.logScreenErrorDetails}\n${entry.stackTrace}',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = LogService.instance.entries;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.logScreenTitle),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: l10n.logScreenCopy,
            onPressed: entries.isEmpty ? null : _copyAll,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.logScreenClear,
            onPressed: entries.isEmpty ? null : _confirmClear,
          ),
        ],
      ),
      body: entries.isEmpty
          ? Center(child: Text(l10n.logScreenEmpty))
          : ListView.separated(
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(),
              itemBuilder: (context, index) =>
                  _buildEntry(context, entries[index]),
            ),
    );
  }
}
