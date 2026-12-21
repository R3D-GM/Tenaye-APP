import 'package:flutter/material.dart';

/// One reminder time for a medication, which can be switched on or off.
class ReminderTime {
  final TimeOfDay time;
  final bool enabled;

  const ReminderTime(this.time, {this.enabled = true});

  ReminderTime copyWith({TimeOfDay? time, bool? enabled}) {
    return ReminderTime(
      time ?? this.time,
      enabled: enabled ?? this.enabled,
    );
  }
}