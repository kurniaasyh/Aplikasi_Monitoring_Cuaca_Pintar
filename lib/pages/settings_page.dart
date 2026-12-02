import 'package:flutter/material.dart';
import 'package:flutter_aplikasi_cuaca/main.dart';
import 'package:flutter_aplikasi_cuaca/services/notification_service.dart';
import 'package:flutter_aplikasi_cuaca/services/background_task_service.dart';
import 'package:flutter_aplikasi_cuaca/pages/monitoring_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = MyApp.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // BAGIAN TAMPILAN
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Tampilan',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          Card(
            child: SwitchListTile(
              secondary: Icon(
                app.isDarkMode ? Icons.dark_mode : Icons.light_mode,
              ),
              title: const Text('Mode Gelap'),
              subtitle: Text(
                app.isDarkMode
                    ? 'Tema gelap sedang digunakan'
                    : 'Tema terang sedang digunakan',
              ),
              value: app.isDarkMode,
              onChanged: (value) {
                app.toggleTheme();
              },
            ),
          ),

          const SizedBox(height: 20),

          // BAGIAN PREFERENSI CUACA
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Preferensi Cuaca',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(Icons.thermostat),
              title: const Text('Satuan Suhu'),
              subtitle: const Text(
                'Pilih satuan temperatur yang digunakan',
              ),
              trailing: DropdownButton<bool>(
                value: app.isCelsius,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(
                    value: true,
                    child: Text('°C'),
                  ),
                  DropdownMenuItem(
                    value: false,
                    child: Text('°F'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    app.setTemperatureUnit(value);
                  }
                },
              ),
            ),
          ),

          const SizedBox(height: 20),

          // BAGIAN NOTIFIKASI
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Notifikasi',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_active),
                  title: const Text('Izin Notifikasi'),
                  subtitle: const Text(
                    'Izinkan aplikasi mengirim pengingat cuaca',
                  ),
                  trailing: TextButton(
                    child: const Text('Aktifkan'),
                    onPressed: () async {
                      try {
                        final granted =
                            await NotificationService.requestPermission();

                        if (!context.mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              granted == true
                                  ? 'Izin notifikasi berhasil diberikan.'
                                  : 'Izin notifikasi belum diberikan.',
                            ),
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gagal meminta izin: $e')),
                        );
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notification_important),
                  title: const Text('Uji Notifikasi'),
                  subtitle: const Text(
                    'Kirim satu notifikasi percobaan',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    try {
                      await NotificationService.showTestNotification();

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Notifikasi percobaan dikirim.'),
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Notifikasi gagal dikirim: $e'),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cloud_sync),
                  title: const Text('Uji Background Task'),
                  subtitle: const Text(
                    'Jalankan tugas latar belakang setelah satu menit',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    try {
                      await BackgroundTaskService.scheduleTestTask();

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Background Task berhasil dijadwalkan. '
                            'Tekan Home dan tunggu notifikasi.',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Gagal menjadwalkan task: $e'),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          const SizedBox(height: 20),

// DAFTAR PEMANTAUAN CUACA
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.cloud_sync,
                color: Colors.blue,
              ),
              title: const Text(
                'Daftar Pemantauan Cuaca',
              ),
              subtitle: const Text(
                'Lihat dan hentikan pemantauan kota',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MonitoringPage(),
                  ),
                );
              },
            ),
          ),

          // INFORMASI APLIKASI
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Tentang',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          const Card(
            child: ListTile(
              leading: Icon(Icons.cloud),
              title: Text('Smart Weather'),
              subtitle: Text(
                'Aplikasi pemantauan cuaca berbasis Flutter',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
