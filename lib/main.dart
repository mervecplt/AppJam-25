import 'package:flutter/material.dart';
import 'database_helper.dart';

void main() {
  runApp(const MaterialApp(home: MessageApp()));
}

class MessageApp extends StatefulWidget {
  const MessageApp({super.key});

  @override
  State<MessageApp> createState() => _MessageAppState();
}

class _MessageAppState extends State<MessageApp> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _refreshMessages();
  }

  void _refreshMessages() async {
    // Önce süresi dolmuş mesajları temizle
    await _dbHelper.deleteExpiredMessages();
    
    final data = await _dbHelper.getMessages();
    setState(() {
      _messages = data;
    });
  }

  void _addMessage() async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    // Test için rastgele role atıyoruz (0 veya 1)
    final int randomRole = DateTime.now().second % 2; 

    // Yeni şemaya uygun veri ekliyoruz
    int result = await _dbHelper.insertMessage({
      'content': 'Otomatik Mesaj ${DateTime.now().toString().split('.')[0]} (Role: $randomRole)',
      'latitude': 41.0082,
      'longitude': 28.9784,
      'timestamp': timestamp,
      'is_synced': 0, // false (0)
      'role': randomRole,
      'status': 0,     // false (0)
      'ttl': timestamp + (24 * 60 * 60 * 1000), // 24 saat TTL
      'email1': 'ornek1@email.com',
      'email2': 'ornek2@email.com',
      'email3': 'ornek3@email.com',
      'name': 'Banu'
    });

    if (mounted) {
      if (result == -1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mesaj engellendi! (Role = 0)'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Mesaj eklendi. (Role = $randomRole)'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }
    _refreshMessages();
  }

  void _readMessage() async {
    // Veritabanından en eski mesajı alıp "okundu" sayarak siliyoruz.
    // getMessages() timestamp DESC (yeniden eskiye) sıraladığı için,
    // en eski mesaj listenin sonundadır.
    if (_messages.isNotEmpty) {
      final messageToRead = _messages.last;
      await _dbHelper.deleteMessage(messageToRead['id'] as int);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Mesaj Okundu: ${messageToRead['content']}'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
      _refreshMessages();
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Veritabanında okunacak mesaj yok!'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dinamik Mesaj DB Testi')),
      body: Column(
        children: [
          // Veritabanındaki mevcut mesajları gösteren liste
          Expanded(
            child: _messages.isEmpty
                ? const Center(child: Text('Veritabanı Boş'))
                : ListView.builder(
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: ListTile(
                          leading: const Icon(Icons.message),
                          title: Text(msg['content']),
                          subtitle: Text('ID: ${msg['id']}'),
                        ),
                      );
                    },
                  ),
          ),
          // Kontrol Butonları
          Container(
            padding: const EdgeInsets.all(16.0),
            color: Colors.grey[200],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: _addMessage,
                  icon: const Icon(Icons.add),
                  label: const Text('Mesaj Yaz'),
                ),
                ElevatedButton.icon(
                  onPressed: _readMessage,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.mark_email_read),
                  label: const Text('Mesaj Oku'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

