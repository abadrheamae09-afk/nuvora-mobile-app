/// Philippine time helpers for the rider's delivery cards.
///
/// The rider app runs on phones that may be set to another time zone, so every
/// label here is converted to Philippine time (UTC+8) from the real timestamp
/// the Station Hub sends. Nothing is hard-coded.
const Duration philippineOffset = Duration(hours: 8);

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The same instant expressed as Philippine wall-clock fields.
///
/// The returned value uses the UTC flag only to keep the fields honest; do not
/// convert it again.
DateTime toPhilippineTime(DateTime instant) =>
    instant.toUtc().add(philippineOffset);

String _two(int value) => value.toString().padLeft(2, '0');

String _clock(DateTime ph) {
  final hour = ph.hour % 12 == 0 ? 12 : ph.hour % 12;
  final suffix = ph.hour < 12 ? 'AM' : 'PM';
  return '$hour:${_two(ph.minute)} $suffix';
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `2:15 PM` for today, `12 Nov, 2:15 PM` for older parcels.
String phTimeLabel(DateTime instant, {DateTime? now}) {
  final ph = toPhilippineTime(instant);
  final today = toPhilippineTime(now ?? DateTime.now());

  if (_sameDay(ph, today)) return _clock(ph);
  return '${ph.day} ${_months[ph.month - 1]}, ${_clock(ph)}';
}

/// `Assigned 2:15 PM` (today) or `Assigned 12 Nov, 2:15 PM` (older).
String phAssignedLabel(DateTime instant, {DateTime? now}) =>
    'Assigned ${phTimeLabel(instant, now: now)}';

/// A short, human relative label such as `3 min ago`.
String phTimeAgo(DateTime instant, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toUtc();
  final difference = reference.difference(instant.toUtc());

  if (difference.isNegative || difference.inMinutes < 1) return 'Just now';
  if (difference.inMinutes < 60) return '${difference.inMinutes} min ago';
  if (difference.inHours < 24) {
    return '${difference.inHours} hr${difference.inHours == 1 ? '' : 's'} ago';
  }

  final days = difference.inDays;
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  return '${days ~/ 7} wk${days ~/ 7 == 1 ? '' : 's'} ago';
}

/// Reads the real assignment time out of `eta_label` when the Station Hub only
/// sends a clock time (`Assigned 2:15 PM`).
///
/// A time that would sit in the future is treated as yesterday's assignment, so
/// a parcel assigned just before midnight does not look like it is from later
/// today.
DateTime? parseAssignedLabel(String? label, {DateTime? now}) {
  final text = label?.trim() ?? '';
  final match = RegExp(
    r'^Assigned\s+(\d{1,2}):(\d{2})\s*([AaPp][Mm])$',
  ).firstMatch(text);
  if (match == null) return null;

  final hour12 = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour12 < 1 || hour12 > 12 || minute > 59) return null;

  final suffix = match.group(3)!.toUpperCase();
  final hour = (hour12 % 12) + (suffix == 'PM' ? 12 : 0);

  final today = toPhilippineTime(now ?? DateTime.now());
  var wallClock = DateTime.utc(
    today.year,
    today.month,
    today.day,
    hour,
    minute,
  );
  if (wallClock.isAfter(today.add(const Duration(hours: 1)))) {
    wallClock = wallClock.subtract(const Duration(days: 1));
  }

  return wallClock.subtract(philippineOffset);
}
