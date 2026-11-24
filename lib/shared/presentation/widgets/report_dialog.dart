import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:randomchat/data/repositories/report_repo.dart';
import 'package:randomchat/core/theme.dart';
import 'package:randomchat/core/services/request_error_service.dart';

/// Bottom sheet dialog for reporting a user.
class ReportDialog extends ConsumerStatefulWidget {
  final String reporterUid;
  final String reportedUid;
  final String reportedName;

  const ReportDialog({
    super.key,
    required this.reporterUid,
    required this.reportedUid,
    required this.reportedName,
  });

  /// Shows the report dialog as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required String reporterUid,
    required String reportedUid,
    required String reportedName,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReportDialog(
        reporterUid: reporterUid,
        reportedUid: reportedUid,
        reportedName: reportedName,
      ),
    );
  }

  @override
  ConsumerState<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<ReportDialog> {
  final Set<String> _selectedReasons = <String>{};
  final TextEditingController _details = TextEditingController();
  bool _submitting = false;

  static const List<String> _reasons = [
    'Inappropriate name',
    'Inappropriate photo',
    'Offensive behavior',
    'Spam',
    'Other',
  ];

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_selectedReasons.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await ref.read(reportRepoProvider).submitReport(
            reporterUid: widget.reporterUid,
            reportedUid: widget.reportedUid,
            reason: _selectedReasons.join(', '),
            details:
                _details.text.trim().isEmpty ? null : _details.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted. Thank you.')),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(RequestErrorService.messageFor(error))),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // ── Handle ──
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppPalette.of(context).outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ── Title ──
          Text(
            'Report ${widget.reportedName}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Select a reason for reporting this user',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),

          // ── Reason chips ──
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _reasons.map((reason) {
              final bool selected = _selectedReasons.contains(reason);
              return ChoiceChip(
                label: Text(reason),
                selected: selected,
                selectedColor: AppPalette.of(context).primary.withValues(alpha: 0.2),
                backgroundColor: AppPalette.of(context).surfaceVariant,
                labelStyle: TextStyle(
                  color: selected ? AppPalette.of(context).primary : AppPalette.of(context).onSurface,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
                side: BorderSide(
                  color: selected ? AppPalette.of(context).primary : AppPalette.of(context).outline,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                onSelected: (bool selected) {
                  setState(() {
                    if (selected) {
                      _selectedReasons.add(reason);
                    } else {
                      _selectedReasons.remove(reason);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // ── Details ──
          TextField(
            controller: _details,
            decoration: const InputDecoration(
              hintText: 'Additional details (optional)',
            ),
            maxLines: 3,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),

          // ── Submit ──
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed:
                  _selectedReasons.isEmpty || _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.of(context).error,
              ),
              child: _submitting
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppPalette.of(context).onPrimary,
                      ),
                    )
                  : const Text('Submit Report'),
            ),
          ),
        ],
      ),
    );
  }
}
