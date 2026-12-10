import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'agent_tools.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AegisAdvancedApp());
}

class AegisAdvancedApp extends StatelessWidget {
  const AegisAdvancedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aegis Next-Gen Agent',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF090D16),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF00F0FF), secondary: Color(0xFF8B5CF6)),
      ),
      home: const AegisCommandCenter(),
    );
  }
}

class AegisCommandCenter extends StatefulWidget {
  const AegisCommandCenter({super.key});
  @override
  State<AegisCommandCenter> createState() => _AegisCommandCenterState();
}

class _AegisCommandCenterState extends State<AegisCommandCenter> {
  final AegisToolKit _tools = AegisToolKit();
  final TextEditingController _inputCtrl = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final List> _chat = [];
  bool _isListening = false;
  bool _isBusy = false;
  bool _voiceEnabled = true;

  @override
  void initState() {
    super.initState();
    _initVoice();
  }

  Future<void> _initVoice() async {
    await Permission.microphone.request();
    await _tts.setLanguage("hi-IN");
    await _tts.setSpeechRate(0.52);
  }

  Future<void> _listenVoice() async {
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }
    if (await _speech.initialize()) {
      setState(() => _isListening = true);
      _speech.listen(
        localeId: "hi_IN",
        onResult: (res) {
          setState(() => _inputCtrl.text = res.recognizedWords);
          if (res.finalResult) {
            setState(() => _isListening = false);
            _handleCommand(res.recognizedWords);
          }
        },
      );
    }
  }

  Future<void> _handleCommand([String? voiceText]) async {
    final query = (voiceText ?? _inputCtrl.text).trim();
    if (query.isEmpty || _isBusy) return;
    _inputCtrl.clear();
    setState(() {
      _chat.add({'role': 'user', 'text': query});
      _isBusy = true;
    });

    String aiDecision = await _tools.askHybridBrain(query);
    String finalReply = aiDecision;
    String usedToolBadge = "";

    try {
      if (aiDecision.startsWith('{') && aiDecision.endsWith('}')) {
        final data = jsonDecode(aiDecision);
        final tool = data['tool'] ?? 'none';
        final arg = data['arg'] ?? '';
        if (tool != 'none') {
          usedToolBadge = "Tool: $tool";
          String toolOutput = "";
          if (tool == 'diagnostics') toolOutput = await _tools.getSystemDiagnostics();
          if (tool == 'audit_headers') toolOutput = await _tools.inspectServerHeaders(arg);
          if (tool == 'termux') toolOutput = await _tools.triggerTermuxCommand(arg);
          finalReply = await _tools.askHybridBrain(query, toolContext: toolOutput);
        }
      }
    } catch (_) {}

    setState(() {
      _isBusy = false;
      _chat.add({'role': 'agent', 'badge': usedToolBadge, 'text': finalReply});
    });
    if (_voiceEnabled) await _tts.speak(finalReply);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Text('AEGIS // HYBRID AGENT', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF00F0FF))),
        actions: [
          IconButton(
            icon: Icon(_voiceEnabled ? Icons.volume_up : Icons.volume_off, color: const Color(0xFF00F0FF)),
            onPressed: () => setState(() => _voiceEnabled = !_voiceEnabled),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                ActionChip(label: const Text("Battery & Net"), onPressed: () => _handleCommand("Meri battery aur network check karo")),
                const SizedBox(width: 8),
                ActionChip(label: const Text("Audit Localhost"), onPressed: () => _handleCommand("http://127.0.0.1:3000 ke headers check karo")),
                const SizedBox(width: 8),
                ActionChip(label: const Text("Termux Scan"), onPressed: () => _handleCommand("Termux me gitleaks detect chalao")),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _chat.length,
              itemBuilder: (context, i) {
                final item = _chat[i];
                final isUser = item['role'] == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF1E293B) : const Color(0xFF131C31),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isUser ? Colors.white24 : const Color(0xFF00F0FF).withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isUser && (item['badge']?.isNotEmpty ?? false))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text("⚡ ${item['badge']}", style: const TextStyle(fontSize: 11, color: Colors.cyanAccent, fontFamily: 'monospace')),
                          ),
                        Text(item['text'] ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_isBusy) const Padding(padding: EdgeInsets.all(6), child: Text("Aegis soch raha hai...", style: TextStyle(color: Color(0xFF00F0FF), fontSize: 12))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            color: const Color(0xFF111827),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none, color: _isListening ? Colors.redAccent : const Color(0xFF00F0FF)),
                  onPressed: _listenVoice,
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    decoration: const InputDecoration(hintText: 'Command dein ya baat karein...', border: InputBorder.none),
                    onSubmitted: (_) => _handleCommand(),
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00F0FF)), onPressed: () => _handleCommand()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
