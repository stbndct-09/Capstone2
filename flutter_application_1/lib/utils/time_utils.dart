import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Utility class for consistent 24-hour time formatting throughout the app
class TimeUtils {
  /// Format time in 24-hour format (HH:mm)
  static String formatTime24Hour(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  /// Format time in 24-hour format from DateTime
  static String formatDateTime24Hour(DateTime dateTime) {
    return DateFormat('HH:mm').format(dateTime);
  }

  /// Format time in 24-hour format from string
  static String formatTimeString24Hour(String timeString) {
    try {
      // Handle formats like "9:00", "09:00", "14:30"
      final parts = timeString.split(':');
      if (parts.length >= 2) {
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      }
      return timeString;
    } catch (e) {
      return timeString;
    }
  }

  /// Parse time string to TimeOfDay in 24-hour format
  static TimeOfDay? parseTimeString(String timeString) {
    try {
      final parts = timeString.split(':');
      if (parts.length >= 2) {
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);
        return TimeOfDay(hour: hour, minute: minute);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Generate time slots in 24-hour format
  static List<String> generateTimeSlots24Hour({
    int startHour = 9,
    int endHour = 18,
    int intervalMinutes = 60,
  }) {
    final List<String> slots = [];

    for (int hour = startHour; hour <= endHour; hour++) {
      for (int minute = 0; minute < 60; minute += intervalMinutes) {
        if (hour == endHour && minute > 0) break; // Don't go past end hour
        final timeSlot =
            '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        slots.add(timeSlot);
      }
    }

    return slots;
  }

  /// Show time picker with 24-hour format
  static Future<TimeOfDay?> showTimePicker24Hour(
    BuildContext context, {
    TimeOfDay? initialTime,
  }) {
    return showTimePicker(
      context: context,
      initialTime: initialTime ?? TimeOfDay.now(),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            alwaysUse24HourFormat: true, // Force 24-hour format
          ),
          child: child!,
        );
      },
    );
  }

  /// Format date and time together in 24-hour format
  static String formatDateAndTime24Hour(DateTime dateTime) {
    return DateFormat('yyyy-MM-dd HH:mm').format(dateTime);
  }

  /// Format date and time for display in 24-hour format
  static String formatDateTimeDisplay24Hour(DateTime dateTime) {
    return DateFormat('EEEE, MMMM d, yyyy HH:mm').format(dateTime);
  }

  /// Check if time is in 24-hour format
  static bool isTime24HourFormat(String timeString) {
    final regex = RegExp(r'^([01]?[0-9]|2[0-3]):[0-5][0-9]$');
    return regex.hasMatch(timeString);
  }

  /// Convert 12-hour format to 24-hour format
  static String convertTo24Hour(String time12Hour) {
    try {
      final time = TimeOfDay.fromDateTime(
        DateFormat('h:mm a').parse(time12Hour),
      );
      return formatTime24Hour(time);
    } catch (e) {
      return time12Hour; // Return original if conversion fails
    }
  }

  /// Get current time in 24-hour format
  static String getCurrentTime24Hour() {
    final now = DateTime.now();
    return formatDateTime24Hour(now);
  }

  /// Format time range in 24-hour format
  static String formatTimeRange24Hour(String startTime, String endTime) {
    return '${formatTimeString24Hour(startTime)} - ${formatTimeString24Hour(endTime)}';
  }
}
