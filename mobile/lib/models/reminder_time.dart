import 'package:flutter/material.dart';

/// One reminder time for a medication, which can be switched on or off.
class ReminderTime {
  final String? id;
  final TimeOfDay time;
  final bool enabled;
  final List<int> repeatDays;

  const ReminderTime(
    this.time, {
    this.id,
    this.enabled = true,
    this.repeatDays = const [1, 2, 3, 4, 5, 6, 7],
  });

  ReminderTime copyWith({
    String? id,
    TimeOfDay? time,
    bool? enabled,
    List<int>? repeatDays,
  }) {
    return ReminderTime(
      time ?? this.time,
      id: id ?? this.id,
      enabled: enabled ?? this.enabled,
      repeatDays: repeatDays ?? this.repeatDays,
    );
  }

  String toApiTime() =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';

  static TimeOfDay parseApiTime(String? raw) {
    if (raw == null) {
      return const TimeOfDay(hour: 8, minute: 0);
    }
    final parts = raw.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (hour == null || minute == null) {
      return const TimeOfDay(hour: 8, minute: 0);
    }
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  factory ReminderTime.fromJson(Map<String, dynamic> json) {
    final rawDays = json['repeat_days'];
    final days = rawDays is List
        ? rawDays
            .map((d) => d is int ? d : int.tryParse(d.toString()))
            .whereType<int>()
            .where((d) => d >= 1 && d <= 7)
            .toList()
        : const [1, 2, 3, 4, 5, 6, 7];
    return ReminderTime(
      parseApiTime(json['time_of_day']?.toString()),
      id: json['id']?.toString(),
      enabled: json['is_enabled'] != false,
      repeatDays: days.isEmpty ? const [1, 2, 3, 4, 5, 6, 7] : (days..sort()),
    );
  }
}
