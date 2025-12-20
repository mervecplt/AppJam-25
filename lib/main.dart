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
    final data = await _dbHelper.getMessages();
    setState(() {
      _messages = data;
    });
  }

  void _addMessage() async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    // Basit bir ID ve içerik oluşturuyoruz
    await _dbHelper.insertMessage({
      'id': timestamp.toString(),
      'content': 'Otomatik Mesaj ${DateTime.now().toString().split('.')[0]}',
      'timestamp': timestamp,
    });
    _refreshMessages();
  }

  void _readMessage() async {
    // Veritabanından en eski mesajı alıp "okundu" sayarak siliyoruz.
    // getMessages() timestamp DESC (yeniden eskiye) sıraladığı için,
    // en eski mesaj listenin sonundadır.
    if (_messages.isNotEmpty) {
      final messageToRead = _messages.last;
      await _dbHelper.deleteMessage(messageToRead['id']);
      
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

