import 'package:flutter/material.dart';

/// One notification, for example a medication reminder.
class AppNotification {
  final String title;
  final String body;
  final String timeLabel;
  final IconData icon;
  bool read;

  AppNotification({
    required this.title,
    required this.body,
    required this.timeLabel,
    required this.icon,
    this.read = false,
  });
}
