import 'package:intl/intl.dart';

abstract final class AppDateFormatters {
  static String shortDateTime(DateTime date) {
    final local = date.toLocal();
    return DateFormat('d MMM yyyy, HH:mm', 'es_MX').format(local);
  }

  static String shortDate(DateTime date) {
    final local = date.toLocal();
    return DateFormat('d MMM yyyy', 'es_MX').format(local);
  }

  static String timeOnly(DateTime date) {
    final local = date.toLocal();
    return DateFormat('HH:mm', 'es_MX').format(local);
  }
}
