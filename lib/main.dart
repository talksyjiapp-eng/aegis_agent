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
      title: 'Aegis Vision & Soul AI',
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
  State createState() => _SwarmCommandCenterState();
}

class _SwarmCommandCenterState extends State {
  final AegisSwarmEngine _swarm = AegisSwarmEngine();
  final TextEditingController _inputCtrl = TextEditingController();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final List _feed = [];
  bool _isListening = false;
  bool _isBusy = false;
  bool _voiceEnabled = true;
  bool _orbActive = false;
  String _currentMood = "FRIENDLY";

  @override
  void initState() {
    super.initState();
    _initVoice();
    _checkOrb();
  }

  Future _checkOrb() async {
    final active = await _swarm.isAccessibilityActive();
    if (mounted) setState(() => _orbActive = active);
  }

  Future _initVoice() async {
    await Permission.microphone.request();
    await _tts.setLanguage("hi-IN");
    await _tts.awaitSpeakCompletion(true);
    try {
      final voices = await _tts.getVoices;
      if (voices is List) {
        for (final v in voices) {
          final name = v.toString().toLowerCase();
          if (name.contains('hi-in') && (name.contains('network') || name.contains('wavenet') || name.contains('neural'))) {
            await _tts.setVoice({"name": v["name"], "locale": v["locale"]});
            break;
          }
        }
      }
    } catch (_) {}
  }

  Future _speakWithRealEmotion(String text, String mood) async {
    if (!_voiceEnabled) return;
    final sentences = text.split(RegExp(r'(?<=[.!?।])\s+'));
    for (final s in sentences) {
      final clean = s.trim();
      if (clean.isEmpty) continue;
      if (mood == 'empathetic') {
        await _tts.setPitch(0.86);
        await _tts.setSpeechRate(0.42);
      } else if (mood == 'happy') {
        await _tts.setPitch(1.16);
        await _tts.setSpeechRate(0.54);
      } else if (mood == 'calm') {
        await _tts.setPitch(0.92);
        await _tts.setSpeechRate(0.45);
      } else {
        await _tts.setPitch(clean.endsWith('?') ? 1.10 : 1.02);
        await _tts.setSpeechRate(0.49);
      }
      await _tts.speak(clean);
      await Future.delayed(const Duration(milliseconds: 180));
    }
  }

  Future _listenVoice() async {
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

  Future _dispatchToSwarm([String? voiceText]) async {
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

    final finalReply = result['finalAnswer'].toString();
    final detectedMood = result['mood']?.toString() ?? 'friendly';
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _currentMood = detectedMood.toUpperCase();
      _feed.add({'type': 'final', 'text': finalReply});
    });

    await _speakWithRealEmotion(finalReply, detectedMood);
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AEGIS // VISION & SOUL AI', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF00F0FF))),
            Text('Orb: ${_orbActive ? "ACTIVE" : "OFF"} • Mood: $_currentMood', style: const TextStyle(fontSize: 10, color: Colors.cyanAccent)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.accessibility_new, color: _orbActive ? Colors.greenAccent : Colors.orangeAccent),
            onPressed: () async {
              await _swarm.openAccessibilitySettings();
              await Future.delayed(const Duration(seconds: 2));
              _checkOrb();
            },
          ),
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
                  label: Text(_orbActive ? "Corner Orb ON ✅" : "Enable Corner Orb ⚡"),
                  onPressed: () async {
                    await _swarm.openAccessibilitySettings();
                    await Future.delayed(const Duration(seconds: 2));
                    _checkOrb();
                  },
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Screen Dekho 👁️"),
                  onPressed: () => _dispatchToSwarm("Meri screen par abhi kya dikh raha hai dekho aur samjhao"),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Open Insta"),
                  onPressed: () => _dispatchToSwarm("Insta open kro"),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _feed.length,
              itemBuilder: (context, i) {
                final item = _feed[i] as Map;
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
                        const Icon(Icons.visibility, size: 15, color: Color(0xFFA78BFA)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "${item['from']} -> ${item['to']}",
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFA78BFA), fontFamily: 'monospace'),
                              ),
                              const SizedBox(height: 2),
                              Text(item['text'].toString(), style: const TextStyle(fontSize: 12, color: Colors.white70)),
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
                    child: Text(item['text']?.toString() ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                  ),
                );
              },
            ),
          ),
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.all(6),
              child: Text("Aegis screen aur dil se soch raha hai...", style: TextStyle(color: Color(0xFF00F0FF), fontSize: 12)),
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
                    decoration: const InputDecoration(hintText: 'Bolein ya screen command dein...', border: InputBorder.none),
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
