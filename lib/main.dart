import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'agent_tools.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AegisSwarmApp());
}

class AegisSwarmApp extends StatelessWidget {
  const AegisSwarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aegis Multi-Agent Swarm',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF090D16),
        colorScheme: const ColorScheme.dark(primary: Color(0xFF00F0FF), secondary: Color(0xFF8B5CF6)),
      ),
      home: const SwarmCommandCenter(),
    );
  }
}

class SwarmCommandCenter extends StatefulWidget {
  const SwarmCommandCenter({super.key});
  @override
  State<SwarmCommandCenter> createState() => _SwarmCommandCenterState();
}

class _SwarmCommandCenterState extends State<SwarmCommandCenter> {
  final AegisSwarmEngine _swarm = AegisSwarmEngine();
  final TextEditingController _inputCtrl = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final List> _feed = [];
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
    // FIX: Android 15 Audio Focus lock bachane ke liye pehle TTS rokein
    await _tts.stop();
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted) return;

    final available = await _speech.initialize(
      onError: (_) => setState(() => _isListening = false),
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') {
          if (mounted) setState(() => _isListening = false);
        }
      },
    );

    if (available) {
      setState(() => _isListening = true);
      await _speech.listen(
        listenOptions: SpeechListenOptions(localeId: "hi_IN"),
        onResult: (res) {
          setState(() => _inputCtrl.text = res.recognizedWords);
          if (res.finalResult) {
            setState(() => _isListening = false);
            _dispatchToSwarm(res.recognizedWords);
          }
        },
      );
    }
  }

  Future<void> _dispatchToSwarm([String? voiceText]) async {
    final query = (voiceText ?? _inputCtrl.text).trim();
    if (query.isEmpty || _isBusy) return;
    _inputCtrl.clear();
    await _tts.stop();

    setState(() {
      _feed.add({'type': 'user', 'text': query});
      _isBusy = true;
    });

    final result = await _swarm.runMultiAgentSwarm(query, (AgentStepLog step) {
      if (!mounted) return;
      setState(() {
        _feed.add({
          'type': 'agent_talk',
          'from': step.fromAgent,
          'to': step.toAgent,
          'text': step.message,
        });
      });
    });

    final finalReply = result['finalAnswer'] as String;
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _feed.add({'type': 'final', 'text': finalReply});
    });

    if (_voiceEnabled) await _tts.speak(finalReply);
  }

  @override
  void dispose() {
    _speech.stop();
    _tts.stop();
    _inputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('AEGIS // 4-AGENT SWARM', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF00F0FF))),
            Text('Commander • Recon • Termux • Coder', style: TextStyle(fontSize: 10, color: Colors.white60)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(_voiceEnabled ? Icons.volume_up : Icons.volume_off, color: const Color(0xFF00F0FF)),
            onPressed: () {
              if (_voiceEnabled) _tts.stop();
              setState(() => _voiceEnabled = !_voiceEnabled);
            },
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
                ActionChip(
                  label: const Text("Full System & Server Audit"),
                  onPressed: () => _dispatchToSwarm("Phone status aur http://127.0.0.1:3000 check karke fix batao"),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Termux + Code Team"),
                  onPressed: () => _dispatchToSwarm("Termux me gitleaks detect chalao aur security tips do"),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _feed.length,
              itemBuilder: (context, i) {
                final item = _feed[i];
                final type = item['type'];

                if (type == 'agent_talk') {
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.sync_alt, size: 15, color: Color(0xFF8B5CF6)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "${item['from']} ➔ ${item['to']}",
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFA78BFA), fontFamily: 'monospace'),
                              ),
                              const SizedBox(height: 2),
                              Text(item['text'], style: const TextStyle(fontSize: 12, color: Colors.white70)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final isUser = type == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF1E293B) : const Color(0xFF131C31),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isUser ? Colors.white24 : const Color(0xFF00F0FF).withValues(alpha: 0.5)),
                    ),
                    child: Text(item['text'] ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                  ),
                );
              },
            ),
          ),
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.all(6),
              child: Text("Agents aapas me baat karke kaam poora kar rahe hain...", style: TextStyle(color: Color(0xFF00F0FF), fontSize: 12)),
            ),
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
                    decoration: const InputDecoration(hintText: 'Team ko task dein...', border: InputBorder.none),
                    onSubmitted: (_) => _dispatchToSwarm(),
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00F0FF)), onPressed: () => _dispatchToSwarm()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
