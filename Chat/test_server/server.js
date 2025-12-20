// Basit test API server (Node.js + Express)
// Kullanım: node server.js

const express = require('express');
const app = express();
const PORT = 3000;

// Mesaj deposu (gerçek projede database kullan)
const messages = [];

// Middleware
app.use(express.json());

// CORS ayarları (Flutter'dan erişim için)
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', '*');
  res.header('Access-Control-Allow-Headers', 'Content-Type');
  res.header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  if (req.method === 'OPTIONS') return res.sendStatus(200);
  next();
});

// Health check
app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', timestamp: Date.now() });
});

// Mesaj gönder
app.post('/api/messages', (req, res) => {
  const message = req.body;
  
  // Validasyon
  if (!message.id || !message.type || !message.code) {
    return res.status(400).json({ error: 'Invalid message format' });
  }

  // Mesajı kaydet
  messages.push({
    ...message,
    receivedAt: Date.now(),
  });

  console.log(`📨 New message: ${message.sender} -> ${message.code}`);
  console.log(`   Total messages: ${messages.length}`);

  res.status(201).json({ success: true, messageId: message.id });
});

// Mesajları al
app.get('/api/messages', (req, res) => {
  const since = parseInt(req.query.since) || 0;
  
  // Timestamp'ten sonraki mesajları filtrele
  const filtered = messages.filter(msg => msg.ts > since);
  
  console.log(`📤 Fetch request: ${filtered.length} messages (since: ${since})`);
  
  res.json(filtered);
});

// Tüm mesajları listele (debug için)
app.get('/api/messages/all', (req, res) => {
  res.json({
    total: messages.length,
    messages: messages.map(m => ({
      id: m.id.substring(0, 8),
      sender: m.sender,
      code: m.code,
      timestamp: new Date(m.ts).toLocaleString(),
    })),
  });
});

// Mesajları temizle (test için)
app.delete('/api/messages', (req, res) => {
  const count = messages.length;
  messages.length = 0;
  console.log(`🗑️  Cleared ${count} messages`);
  res.json({ success: true, cleared: count });
});

// Server'ı başlat
app.listen(PORT, () => {
  console.log('╔════════════════════════════════════════════╗');
  console.log('║   🌐 Mesh Network Test API Server         ║');
  console.log('╟────────────────────────────────────────────╢');
  console.log(`║   Port: ${PORT}                              ║`);
  console.log('║   Status: Running ✅                       ║');
  console.log('╟────────────────────────────────────────────╢');
  console.log('║   Endpoints:                               ║');
  console.log('║   GET  /api/health                         ║');
  console.log('║   POST /api/messages                       ║');
  console.log('║   GET  /api/messages?since=timestamp       ║');
  console.log('║   GET  /api/messages/all (debug)           ║');
  console.log('║   DELETE /api/messages (clear all)         ║');
  console.log('╟────────────────────────────────────────────╢');
  console.log('║   Flutter bağlantı:                        ║');
  console.log('║   Android Emulator: http://10.0.2.2:3000   ║');
  console.log('║   iOS Simulator: http://localhost:3000     ║');
  console.log('║   Fiziksel cihaz: http://[PC-IP]:3000      ║');
  console.log('╚════════════════════════════════════════════╝');
});
