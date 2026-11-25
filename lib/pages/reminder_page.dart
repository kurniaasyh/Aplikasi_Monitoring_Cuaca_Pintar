import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/database_service.dart';
import '../services/notification_service.dart';

class ReminderPage extends StatefulWidget {
  const ReminderPage({super.key});

  @override
  State<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends State<ReminderPage> {
  List<Map<String, Object?>> reminders = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadReminders();
  }

  // Mengambil daftar pengingat dari SQLite.
  Future<void> loadReminders() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      if (mounted) {
        setState(() {
          reminders = [];
          isLoading = false;
        });
      }
      return;
    }

    try {
      final result = await DatabaseService.instance.getReminders(
        user.uid,
      );

      if (!mounted) return;

      setState(() {
        reminders = result;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('LOAD REMINDERS ERROR: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
      });
    }
  }

  // Dialog untuk mengisi judul dan pesan pengingat.
  Future<Map<String, String>?> showReminderForm() async {
    final titleController = TextEditingController(
      text: 'Pengingat Cuaca',
    );

    final bodyController = TextEditingController(
      text: 'Saatnya memeriksa kondisi cuaca.',
    );

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Pengingat Baru'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Judul Pengingat',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 15),
              TextField(
                controller: bodyController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Pesan Pengingat',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  {
                    'title': titleController.text.trim(),
                    'body': bodyController.text.trim(),
                  },
                );
              },
              child: const Text('Lanjut'),
            ),
          ],
        );
      },
    );

    titleController.dispose();
    bodyController.dispose();

    return result;
  }

  // Membuat jadwal pengingat baru.
  Future<void> createReminder() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      showMessage('Silakan login terlebih dahulu.');
      return;
    }

    // 1. Mengisi judul dan pesan.
    final details = await showReminderForm();

    if (!mounted || details == null) return;

    final title = details['title'] ?? '';
    final body = details['body'] ?? '';

    if (title.isEmpty || body.isEmpty) {
      showMessage('Judul dan pesan tidak boleh kosong.');
      return;
    }

    // 2. Memilih tanggal.
    final now = DateTime.now();

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );

    if (selectedDate == null || !mounted) return;

    // 3. Memilih jam.
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        now.add(const Duration(minutes: 5)),
      ),
    );

    if (selectedTime == null || !mounted) return;

    final scheduledAt = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    // 4. Memastikan jadwal berada di masa depan.
    if (!scheduledAt.isAfter(DateTime.now())) {
      showMessage('Pilih waktu yang masih akan datang.');
      return;
    }

    // 5. Memeriksa izin notifikasi.
    try {
      final permission = await NotificationService.requestPermission();

      if (!mounted) return;

      if (permission == false) {
        showMessage('Izin notifikasi belum diberikan.');
        return;
      }

      // 6. Membuat ID notifikasi.
      final notificationId = NotificationService.generateNotificationId();

      int? reminderId;

      try {
        // 7. Simpan jadwal ke SQLite.
        reminderId = await DatabaseService.instance.addReminder(
          userId: user.uid,
          notificationId: notificationId,
          title: title,
          body: body,
          scheduledAt: scheduledAt,
        );

        // 8. Jadwalkan notifikasi Android.
        await NotificationService.scheduleReminder(
          id: notificationId,
          title: title,
          body: body,
          scheduledAt: scheduledAt,
        );
      } catch (e) {
        // Jika penjadwalan gagal, hapus data SQLite
        // agar tidak ada jadwal yang tersimpan tanpa notifikasi.
        if (reminderId != null) {
          await DatabaseService.instance.deleteReminder(
            userId: user.uid,
            reminderId: reminderId,
          );
        }

        await NotificationService.cancelReminder(notificationId);

        rethrow;
      }

      if (!mounted) return;

      await loadReminders();

      if (!mounted) return;

      showMessage('Pengingat berhasil dijadwalkan.');
    } catch (e) {
      debugPrint('CREATE REMINDER ERROR: $e');

      if (!mounted) return;

      showMessage('Gagal membuat pengingat: $e');
    }
  }

  // Menghapus pengingat dan membatalkan notifikasinya.
  Future<void> deleteReminder(
    Map<String, Object?> reminder,
  ) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Pengingat'),
          content: const Text(
            'Apakah kamu yakin ingin menghapus pengingat ini?',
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
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      final reminderId = reminder['id'] as int;

      final notificationId = reminder['notification_id'] as int;

// Batalkan notifikasi Android.
      await NotificationService.cancelReminder(notificationId);

      // Hapus jadwal dari SQLite.
      await DatabaseService.instance.deleteReminder(
        userId: user.uid,
        reminderId: reminderId,
      );

      await loadReminders();

      if (!mounted) return;

      showMessage('Pengingat berhasil dihapus.');
    } catch (e) {
      debugPrint('DELETE REMINDER ERROR: $e');

      if (!mounted) return;

      showMessage('Gagal menghapus pengingat: $e');
    }
  }

  // Format tanggal dan jam.
  String formatDateTime(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      timestamp,
    ).toLocal();

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;

    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$day/$month/$year • $hour:$minute';
  }

  // Menampilkan pesan.
  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alarm & Scheduler'),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : reminders.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(25),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.alarm,
                          size: 80,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Belum ada pengingat',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Tekan tombol di bawah untuk '
                          'membuat pengingat cuaca.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: reminders.length,
                  itemBuilder: (context, index) {
                    final reminder = reminders[index];

                    final title = reminder['title'] as String;

                    final body = reminder['body'] as String;

                    final scheduledAt = reminder['scheduled_at'] as int;

                    final isPast =
                        !DateTime.fromMillisecondsSinceEpoch(scheduledAt)
                            .isAfter(DateTime.now());

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: Icon(
                          Icons.notifications_active,
                          color: isPast ? Colors.grey : Colors.blue,
                          size: 30,
                        ),
                        title: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 5),
                            Text(body),
                            const SizedBox(height: 5),
                            Text(
                              formatDateTime(scheduledAt),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              isPast
                                  ? 'Waktu pengingat telah lewat'
                                  : 'Terjadwal',
                              style: TextStyle(
                                color: isPast ? Colors.grey : Colors.green,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          tooltip: 'Hapus pengingat',
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: () {
                            deleteReminder(reminder);
                          },
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: createReminder,
        icon: const Icon(Icons.alarm_add),
        label: const Text('Buat Pengingat'),
      ),
    );
  }
}
