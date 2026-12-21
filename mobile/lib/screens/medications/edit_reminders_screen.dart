import 'package:flutter/material.dart';
import '../../models/reminder_time.dart';
import '../../theme/app_theme.dart';

/// Edit the reminder times of one medication: switch each on or off,
/// remove it, or add a new time. "Save" returns the new list.
class EditRemindersScreen extends StatefulWidget {
  final String medicationName;
  final List<ReminderTime> initial;

  const EditRemindersScreen({
    super.key,
    required this.medicationName,
    required this.initial,
  });

  @override
  State<EditRemindersScreen> createState() => _EditRemindersScreenState();
}

class _EditRemindersScreenState extends State<EditRemindersScreen> {
  late List<ReminderTime> _items;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initial);
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 12, minute: 0),
    );
    if (picked == null || !mounted) return;

    if (_items.any((item) => _minutes(item.time) == _minutes(picked))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That time is already in the list.')),
      );
      return;
    }

    setState(() {
      _items.add(ReminderTime(picked));
      _items.sort((a, b) => _minutes(a.time).compareTo(_minutes(b.time)));
    });
  }

  void _save() {
    // TODO: save with HealthApiService.createReminder / deleteReminder
    Navigator.pop(context, _items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit reminders')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              widget.medicationName,
              style: const TextStyle(
                  fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),

            if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No reminder times yet.',
                  style: TextStyle(fontSize: 14, color: AppColors.textMuted),
                ),
              ),

            for (int i = 0; i < _items.length; i++) _buildRow(i),

            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _addTime,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text(
                  '+ Add reminder time',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 14),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Save',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final item = _items[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.time.format(context),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color:
                    item.enabled ? AppColors.textPrimary : AppColors.textMuted,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => setState(() => _items.removeAt(index)),
            icon: const Icon(Icons.delete_outline,
                size: 20, color: AppColors.textMuted),
          ),
          Switch(
            value: item.enabled,
            activeColor: AppColors.accent,
            onChanged: (value) =>
                setState(() => _items[index] = item.copyWith(enabled: value)),
          ),
        ],
      ),
    );
  }
}