import '../core/engine.dart';
import 'strings.dart';

List<String> _split(String key) => tr(key).split(',');

String monthShort(int month) => _split('months')[month - 1].trim();
String monthLong(int month) => _split('months_long')[month - 1].trim();
String weekdayShort(DateTime day) => _split('weekdays')[day.weekday - 1].trim();

/// «12 gen» / «12 Jan».
String dayMonth(DateTime day) => '${day.day} ${monthShort(day.month)}';

/// «23–27 gen» se stesso mese, «30 gen – 3 feb» altrimenti.
String rangeShort(DateTime from, DateTime to) {
  if (from.year == to.year && from.month == to.month) {
    return '${from.day}–${to.day} ${monthShort(to.month)}';
  }
  return '${dayMonth(from)} – ${dayMonth(to)}';
}

String nightsText(int nights) =>
    nights == 1 ? tr('night_one') : tr('nights_word', [nights]);

String peopleText(int people) =>
    people == 1 ? tr('one_person', [people]) : tr('many_people', [people]);

/// «sab 23 – mer 27 gen · 4 notti» per il dettaglio.
String detailDates(DateTime from, DateTime to, int nights) {
  final left = '${weekdayShort(from)} ${from.day}';
  final rightMonth = from.month == to.month ? '' : ' ${monthShort(to.month)}';
  final right = '${weekdayShort(to)} ${to.day}$rightMonth';
  return '$left – $right · ${nightsText(nights)}';
}

/// «23 gennaio» / «23 Jan».
String dayMonthLong(DateTime day) => '${day.day} ${monthLong(day.month)}';

String clock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

String carrierOf(TripOption option) {
  if (option.carrier.trim().isNotEmpty) return option.carrier.trim();
  if (option.airlines.isNotEmpty) return option.airlines.join(' ');
  return '';
}
