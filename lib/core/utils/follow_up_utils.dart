import '../preferences.dart';
import 'package:flutter/material.dart';

enum FollowUpLight { red, yellow, green }

/// 客戶燈號
/// 綠：30天內
/// 黃：31～40天
/// 紅：41天以上
FollowUpLight customerFollowUpLightFor(DateTime? lastUpdate) {
  if (lastUpdate == null) return FollowUpLight.red;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(
    lastUpdate.year,
    lastUpdate.month,
    lastUpdate.day,
  );

  final days = today.difference(date).inDays;

  if (days <= Preferences.values[0]) return FollowUpLight.green;
  if (days <= Preferences.values[1]) return FollowUpLight.yellow;
  return FollowUpLight.red;
}

String customerFollowUpLabel(FollowUpLight light) => Preferences.label(0,light.index);

FollowUpLight followUpLightFor(DateTime? lastUpdate,{int group=1}) {
  if (lastUpdate == null) return FollowUpLight.red;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(
    lastUpdate.year,
    lastUpdate.month,
    lastUpdate.day,
  );

  final days = today.difference(date).inDays;

  if (days <= Preferences.values[2*group]) return FollowUpLight.green;
  if (days <= Preferences.values[2*group+1]) return FollowUpLight.yellow;
  return FollowUpLight.red;
}

Color followUpColor(FollowUpLight light) {
  switch (light) {
    case FollowUpLight.red:
      return Colors.red;
    case FollowUpLight.yellow:
      return Colors.amber.shade700;
    case FollowUpLight.green:
      return Colors.green;
  }
}

String followUpLabel(FollowUpLight light,{int group=1}) => Preferences.label(group,light.index);

int followUpPriority(FollowUpLight light) {
  switch (light) {
    case FollowUpLight.red:
      return 0;
    case FollowUpLight.yellow:
      return 1;
    case FollowUpLight.green:
      return 2;
  }
}

Widget followUpDot(
  FollowUpLight light, {
  double size = 12,
}) {
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: followUpColor(light),
      shape: BoxShape.circle,
    ),
  );
}
