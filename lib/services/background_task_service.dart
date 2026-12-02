import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'database_service.dart';
import 'api_service.dart';
import 'notification_service.dart';

// Nama task.
const String backgroundTestTask = 'background_test_task';
const String weatherMonitorTask = 'weather_monitor_task';

// Callback WorkManager.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    DartPluginRegistrant.ensureInitialized();

    try {
      switch (taskName) {
        // Pengujian background task.
        case backgroundTestTask:
          await NotificationService.initialize();

          await NotificationService.showBackgroundTaskNotification();

          debugPrint('BACKGROUND TEST BERHASIL');

          return true;

        // Pemeriksaan cuaca otomatis.
        case weatherMonitorTask:
          final city = inputData?['city']?.toString().trim();
          final userId = inputData?['userId']?.toString();

          if (city == null ||
              city.isEmpty ||
              userId == null ||
              userId.isEmpty) {
            debugPrint('DATA PEMANTAUAN TIDAK LENGKAP');
            return true;
          }

          await NotificationService.initialize();

          return await checkWeatherForecast(
            city,
            userId: userId,
          );

        default:
          debugPrint('TASK TIDAK DIKENAL: $taskName');
          return true;
      }
    } catch (e, stackTrace) {
      debugPrint('BACKGROUND TASK ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);

      // WorkManager dapat mencoba kembali.
      return false;
    }
  });
}

// Memeriksa prakiraan hujan.
Future<bool> checkWeatherForecast(
  String city, {
  required String userId,
}) async {
  debugPrint('MEMERIKSA CUACA KOTA: $city');

  // Mengambil data forecast dari OpenWeatherMap.
  final forecast = await ApiService.getForecast(city);

  final forecastList = forecast['list'];

  if (forecastList is! List || forecastList.isEmpty) {
    debugPrint('DATA FORECAST KOSONG');
    return false;
  }

  bool rainExpected = false;
  double highestProbability = 0;

  // Delapan periode pertama = sekitar 24 jam.
  for (final item in forecastList.take(8)) {
    final weatherList = item['weather'];

    final condition = weatherList is List && weatherList.isNotEmpty
        ? weatherList.first['main'].toString().toLowerCase()
        : '';

    final rawProbability = item['pop'];

    final probability = rawProbability is num ? rawProbability.toDouble() : 0.0;

    if (probability > highestProbability) {
      highestProbability = probability;
    }

    // Deteksi kondisi hujan atau peluang hujan minimal 60%.
    if (condition.contains('rain') || probability >= 0.60) {
      rainExpected = true;
    }
  }

  final prefs = await SharedPreferences.getInstance();

  final cityKey = city.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  final userKey = userId.replaceAll(
    RegExp(r'[^a-zA-Z0-9]+'),
    '_',
  );

  final alertKey = 'last_weather_alert_${userKey}_$cityKey';

  // Jika tidak diperkirakan hujan, reset cooldown.
  if (!rainExpected) {
    await prefs.remove(alertKey);

    debugPrint('TIDAK ADA PERINGATAN HUJAN UNTUK $city');

    return true;
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  final lastAlert = prefs.getInt(alertKey) ?? 0;

  // Batasi notifikasi yang sama menjadi maksimal satu
  // kali setiap enam jam selama kondisi hujan terdeteksi.
  const cooldown = Duration(hours: 6);

  if (now - lastAlert >= cooldown.inMilliseconds) {
    final probabilityPercent = (highestProbability * 100).round();

    await NotificationService.showWeatherAlert(
      id: weatherNotificationId(city),
      city: city,
      probability: probabilityPercent,
    );

    await prefs.setInt(alertKey, now);

    debugPrint('PERINGATAN HUJAN DIKIRIM: $city');
  } else {
    debugPrint('NOTIFIKASI HUJAN MASIH DALAM COOLDOWN');
  }

  return true;
}

// Membuat ID notifikasi yang konsisten berdasarkan kota.
int weatherNotificationId(String city) {
  var hash = 0;

  for (final code in city.toLowerCase().codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }

  return 2000 + (hash % 1000000);
}

class BackgroundTaskService {
  // Inisialisasi WorkManager.
  static Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher);
  }

  // Pengujian background task satu kali.
  static Future<void> scheduleTestTask() async {
    await Workmanager().registerOneOffTask(
      'background-test-${DateTime.now().millisecondsSinceEpoch}',
      backgroundTestTask,
      initialDelay: const Duration(minutes: 1),
      constraints: Constraints(
        networkType: NetworkType.notRequired,
      ),
    );
  }

  // Mengaktifkan pemantauan cuaca suatu kota.
  static Future<void> scheduleWeatherMonitoring(
    String city, {
    required String userId,
  }) async {
    final cleanCity = city.trim();

    if (cleanCity.isEmpty || userId.isEmpty) {
      throw ArgumentError('Kota dan user ID harus diisi.');
    }

    final uniqueName = _weatherUniqueName(cleanCity, userId);

    // Hentikan jadwal lama yang menggunakan nama sebelum
    // pemisahan berdasarkan user ID.
    await Workmanager().cancelByUniqueName(
      _legacyWeatherUniqueName(cleanCity),
    );

    // Daftarkan pekerjaan berkala.
    await Workmanager().registerPeriodicTask(
      uniqueName,
      weatherMonitorTask,
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
      inputData: {
        'city': cleanCity,
        'userId': userId,
      },
    );

    try {
      // Simpan kota ke SQLite setelah WorkManager berhasil
      // menerima pendaftaran jadwal.
      await DatabaseService.instance.addWeatherMonitor(
        userId: userId,
        city: cleanCity,
      );
    } catch (e) {
      // Batalkan jadwal apabila penyimpanan lokal gagal.
      await Workmanager().cancelByUniqueName(uniqueName);
      rethrow;
    }
  }

  // Menghentikan pemantauan cuaca suatu kota.
  static Future<void> cancelWeatherMonitoring(
    String city, {
    required String userId,
  }) async {
    final cleanCity = city.trim();

    // Batalkan jadwal berdasarkan user dan kota.
    await Workmanager().cancelByUniqueName(
      _weatherUniqueName(cleanCity, userId),
    );

    // Bersihkan jadwal lama jika masih ada.
    await Workmanager().cancelByUniqueName(
      _legacyWeatherUniqueName(cleanCity),
    );

    // Hapus dari SQLite.
    await DatabaseService.instance.removeWeatherMonitor(
      userId: userId,
      city: cleanCity,
    );
  }

  static String _weatherUniqueName(
    String city,
    String userId,
  ) {
    final cityKey = city.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

    final userKey = userId.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');

    return 'weather_monitor_${userKey}_$cityKey';
  }

// Nama jadwal lama sebelum menggunakan user ID.
  static String _legacyWeatherUniqueName(String city) {
    final cityKey = city.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

    return 'weather_monitor_$cityKey';
  }
}
