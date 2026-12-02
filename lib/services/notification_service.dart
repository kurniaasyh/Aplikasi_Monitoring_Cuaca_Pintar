import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    'weather_reminder_channel',
    'Pengingat Cuaca',
    channelDescription: 'Notifikasi pengingat dari Monitoring Cuaca Pintar',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: _androidDetails,
  );

  // ID unik yang aman untuk ID notifikasi Android.
  static int generateNotificationId() {
    return DateTime.now().microsecondsSinceEpoch.remainder(2147483647);
  }

  // Notifikasi ketika diperkirakan hujan.
  static Future<void> showWeatherAlert({
    required int id,
    required String city,
    required int probability,
  }) async {
    await _plugin.show(
      id: id,
      title: 'Peringatan Cuaca - $city',
      body: 'Diperkirakan hujan dalam 24 jam ke depan. '
          'Peluang hujan tertinggi: $probability%.',
      notificationDetails: _notificationDetails,
    );
  }

  // Inisialisasi plugin dan zona waktu perangkat.
  static Future<void> initialize() async {
    tzdata.initializeTimeZones();

    final deviceTimeZone = await FlutterTimezone.getLocalTimezone();

    tz.setLocalLocation(
      tz.getLocation(deviceTimeZone.identifier),
    );

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      settings: initializationSettings,
    );
  }

  // Meminta izin notifikasi Android.
  static Future<bool?> requestPermission() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    return androidPlugin?.requestNotificationsPermission();
  }

  // Menampilkan notifikasi percobaan.
  static Future<void> showTestNotification() async {
    await _plugin.show(
      id: 1000,
      title: 'Monitoring Cuaca Pintar',
      body: 'Notifikasi berhasil diaktifkan!',
      notificationDetails: _notificationDetails,
    );
  }

// Notifikasi khusus ketika Background Task berhasil berjalan.
  static Future<void> showBackgroundTaskNotification() async {
    await _plugin.show(
      id: 1001,
      title: 'Background Task Berhasil',
      body: 'Monitoring Cuaca Pintar berhasil menjalankan '
          'tugas di latar belakang.',
      notificationDetails: _notificationDetails,
    );
  }

  // Menjadwalkan satu pengingat.
  static Future<void> scheduleReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    if (!scheduledAt.isAfter(DateTime.now())) {
      throw ArgumentError(
        'Waktu pengingat harus lebih besar dari waktu sekarang.',
      );
    }

    final scheduledDate = tz.TZDateTime.from(
      scheduledAt,
      tz.local,
    );

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: _notificationDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  // Membatalkan pengingat berdasarkan ID.
  static Future<void> cancelReminder(int id) async {
    await _plugin.cancel(id: id);
  }

  // Mengambil daftar notifikasi yang masih menunggu.
  static Future<List<PendingNotificationRequest>> getPendingReminders() async {
    return _plugin.pendingNotificationRequests();
  }

  // Membatalkan seluruh pengingat.
  static Future<void> cancelAllReminders() async {
    await _plugin.cancelAll();
  }
}
