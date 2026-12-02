
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/database_service.dart';
import '../services/background_task_service.dart';

class MonitoringPage extends StatefulWidget {
  const MonitoringPage({super.key});

  @override
  State<MonitoringPage> createState() => _MonitoringPageState();
}

class _MonitoringPageState extends State<MonitoringPage> {
  List<Map<String, Object?>> monitoredCities = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadMonitoredCities();
  }

  // Mengambil daftar kota dari SQLite.
  Future<void> loadMonitoredCities() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });
      return;
    }

    try {
      final result =
          await DatabaseService.instance.getWeatherMonitors(
        user.uid,
      );

      if (!mounted) return;

      setState(() {
        monitoredCities = result;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD MONITORING ERROR: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage('Gagal mengambil daftar pemantauan.');
    }
  }

  // Menghentikan pemantauan kota.
  Future<void> stopMonitoring(String city) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hentikan Pemantauan'),
          content: Text(
            'Apakah kamu ingin menghentikan pemantauan cuaca $city?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Hentikan'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await BackgroundTaskService.cancelWeatherMonitoring(
        city,
        userId: user.uid,
      );

      if (!mounted) return;

      await loadMonitoredCities();

      if (!mounted) return;

      showMessage('Pemantauan $city berhasil dihentikan.');
    } catch (e) {
      debugPrint('STOP MONITORING ERROR: $e');

      if (!mounted) return;

      showMessage('Gagal menghentikan pemantauan: $e');
    }
  }

  String formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      timestamp,
    ).toLocal();

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pemantauan Cuaca'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
            onPressed: loadMonitoredCities,
          ),
        ],
      ),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : monitoredCities.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(25),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off,
                          size: 75,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Belum ada kota yang dipantau',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Aktifkan pemantauan melalui halaman hasil cuaca.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: loadMonitoredCities,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: monitoredCities.length,
                    itemBuilder: (context, index) {
                      final item = monitoredCities[index];

                      final city = item['city'] as String;
                      final createdAt = item['created_at'] as int;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.cloud_sync),
                          ),
                          title: Text(
                            city,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 5),
                              const Text(
                                'Pemantauan terdaftar',
                              ),
                              Text(
                                'Ditambahkan: ${formatDate(createdAt)}',
                              ),
                              const SizedBox(height: 5),
                              const Text(
                                'Pemeriksaan dilakukan berkala '
                                'melalui Background Task.',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.notifications_off,
                              color: Colors.red,
                            ),
                            tooltip: 'Hentikan pemantauan',
                            onPressed: () {
                              stopMonitoring(city);
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
