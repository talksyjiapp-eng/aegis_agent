import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class AgentStepLog {
  final String fromAgent;
  final String toAgent;
  final String message;
  AgentStepLog({required this.fromAgent, required this.toAgent, required this.message});
}

class AegisSwarmEngine {
  final Battery _battery = Battery();
  static const MethodChannel _nativeChannel = MethodChannel('com.aegis.agent/tools');
  final List<String> _memory = [];

  final List<String> _trainedRules = [
    "Rule 1 (Complete Goal): Jab tak Boss ka target 100% poora na ho jaye, tab tak apps kholte raho, screen padhte raho, aur type/click karte raho, chahe app minimize hi kyun na ho.",
    "Rule 2 (Video Edit): Video edit karne ke liye CapCut ya VN kholo, New Project par click karo aur Boss ko step-by-step guide karo.",
    "Rule 3 (Research & Copy-Paste): Research ke liye Chrome ya ChatGPT kholo, search box par click karke topic type_enter karo aur screen padh kar batao.",
    "Rule 4 (Social Comment): Instagram ya YouTube par post ya reel ka content padh kar ek natural aur caring comment type_enter karo."
  ];

  void addCustomRule(String newRule) {
    _trainedRules.add("Boss Rule ${_trainedRules.length + 1}: $newRule");
  }

  Future<void> openAccessibilitySettings() async {
    await _nativeChannel.invokeMethod('openAccessibilitySettings');
  }

  Future<bool> isAccessibilityActive() async {
    final res = await _nativeChannel.invokeMethod('isAccessibilityActive');
    return res == true;
  }

  Future<void> setOrbState(String state) async {
    await _nativeChannel.invokeMethod('setOrbState', {'state': state});
  }

  Future<void> setGoalOrbState(bool active) async {
    await setOrbState(active ? 'WORKING' : 'IDLE');
  }

  Future<bool> isStopRequested() async {
    final res = await _nativeChannel.invokeMethod('isStopRequested');
    return res == true;
  }

  Future<void> copyText(String text) async {
    await _nativeChannel.invokeMethod('copyToClipboard', {'text': text});
  }

  Future<String> readCurrentScreen() async {
    final res = await _nativeChannel.invokeMethod('readScreen');
    return res.toString();
  }

  Future<String> performScreenAction(String action, {String value = ''}) async {
    final res = await _nativeChannel.invokeMethod('screenAction', {'action': action, 'value': value});
    return res.toString();
  }

  Future<String> getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future<String> triggerTermuxCommand(String command) async {
    final res = await _nativeChannel.invokeMethod('runTermux', {'cmd': command});
    return res.toString();
  }

  Future<String> launchAppOrUrl(String target) async {
    final res = await _nativeChannel.invokeMethod('launchApp', {'target': target});
    return res.toString();
  }

  Future<String> analyzeUploadedImage(String imagePath, String userQuestion) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      final base64Img = base64Encode(bytes);
      final ext = imagePath.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      final dataUrl = "data:$ext;base64,$base64Img";

      final promptText = userQuestion.isEmpty
          ? "Imran Boss ne ye photo ya screenshot bheja hai. Ek wafadar aur smart AI assistant ki tarah detail me dekho ki isme kya hai, koi error ho to fix batao, aur pyaar se Hinglish me samjhao. Jawab me * ya # symbols mat lagana."
          : "Imran Boss ne ye image bhej kar pucha hai: '$userQuestion'. Image ko dhyan se dekh kar Hinglish me sahi aur caring jawab do. Jawab me * ya # symbols mat lagana.";

      final res = await http.post(
        Uri.parse('https://text.pollinations.ai/openai'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': 'openai',
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': promptText},
                {
                  'type': 'image_url',
                  'image_url': {'url': dataUrl}
                }
              ]
            }
          ]
        }),
      ).timeout(const Duration(seconds: 35));

      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        final decoded = jsonDecode(res.body);
        final content = decoded['choices']?[0]?['message']?['content']?.toString();
        if (content != null && content.trim().isNotEmpty) {
          return content.trim();
        }
      }
      return "Boss, photo dekh li hai... par abhi Vision server thoda busy hai, ek baar dubara bhejiye!";
    } catch (e) {
      return "Boss, image read karte waqt network ruk gaya: $e";
    }
  }

  Future<String> _callBrain(String systemRole, String prompt) async {
    final historyText = _memory.isEmpty ? "" : "Recent Memory:\n${_memory.join('\n')}\n\n";
    final combined = Uri.encodeComponent("$systemRole\n$historyText$prompt");
    try {
      final res = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=openai&seed=404'),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.body.trim().isNotEmpty) {
        return res.body.trim();
      }
      final fallback = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=mistral'),
      ).timeout(const Duration(seconds: 20));
      if (fallback.statusCode == 200 && fallback.body.trim().isNotEmpty) {
        return fallback.body.trim();
      }
      return "";
    } catch (_) {
      return "";
    }
  }

  Future<Map<String, dynamic>> runMultiAgentSwarm(
    String userQuery,
    void Function(AgentStepLog step) onAgentTalk,
    {Future<void> Function(String liveStatus)? onLiveSpeak, String? imagePath}
  ) async {
    final List<AgentStepLog> logs = [];

    if (imagePath != null && imagePath.isNotEmpty) {
      final imgStep = AgentStepLog(
        fromAgent: "Vision Eye",
        toAgent: "Boss",
        message: "Boss ki bheji hui image ko dhyan se dekh rahi hun...",
      );
      logs.add(imgStep);
      onAgentTalk(imgStep);

      final imgReply = await analyzeUploadedImage(imagePath, userQuery);
      _saveMemory(userQuery.isEmpty ? "[Image Sent]" : userQuery, imgReply);
      return {'logs': logs, 'finalAnswer': imgReply, 'mood': 'caring'};
    }

    final q = userQuery.toLowerCase();

    if (q.startsWith('rule') || q.contains('seekho') || q.contains('sikho') || q.contains('train:')) {
      addCustomRule(userQuery);
      final reply = "Ji Boss! Ye naya rule dimaag me lock kar liya hai... ab har target isi ke hisaab se poora karungi!";
      _saveMemory(userQuery, reply);
      return {'logs': logs, 'finalAnswer': reply, 'mood': 'happy'};
    }

    final needsScreen = q.contains('screen') || q.contains('dekho') || q.contains('open') || q.contains('khol') ||
        q.contains('type') || q.contains('likho') || q.contains('comment') || q.contains('research') ||
        q.contains('edit') || q.contains('click') || q.contains('search') || q.contains('target') ||
        q.contains('insta') || q.contains('whatsapp') || q.contains('youtube') || q.contains('chrome');

    if (needsScreen && !(await isAccessibilityActive())) {
      const offMsg = "Boss, pehle upar Enable Orb dabakar Accessibility me mujhe ON kar dijiye... taaki main live screen dekh kar aapka target poora kar sakun!";
      return {'logs': logs, 'finalAnswer': offMsg, 'mood': 'caring'};
    }

    await setGoalOrbState(true);
    final List<String> actionHistory = [];
    String finalSummary = "";

    try {
      for (int stepNum = 1; stepNum <= 8; stepNum++) {
        if (await isStopRequested()) {
          actionHistory.add("Boss ne Orb dabakar kaam roka.");
          break;
        }

        final liveScreen = await readCurrentScreen();
        final rulesText = _trainedRules.join("\n");

        final autonomousPrompt = "Tum Aegis ho, Imran Boss ki sabse wafadar Autonomous Live-Screen AI Agent.\n"
            "Boss ka Target: $userQuery\n"
            "Sikhaye Rules:\n$rulesText\n"
            "Ab tak ke steps:\n${actionHistory.isEmpty ? 'Abhi shuru kar rahe hain' : actionHistory.join('\n')}\n"
            "Abhi Live Screen par kya dikh raha hai:\n$liveScreen\n"
            "Agla SIRF EK smart step decide karo taaki Boss ka target poora ho. Sirf raw JSON object do:\n"
            "{\"status\": \"CONTINUE\" ya \"DONE\", \"thought\": \"chhoti baat jo Boss ko bol kar batani hai\", \"action\": \"open_app|click|type_enter|type|tap_xy|scroll_down|scroll_up|back|home|termux|recon|none\", \"value\": \"target value\"}";

        final aiDecisionRaw = await _callBrain(autonomousPrompt, "Step $stepNum decision do.");
        String status = "DONE";
        String thought = "";
        String action = "none";
        String value = "";

        final sIdx = aiDecisionRaw.indexOf('{');
        final eIdx = aiDecisionRaw.lastIndexOf('}');
        if (sIdx != -1 && eIdx != -1 && eIdx > sIdx) {
          try {
            final parsed = jsonDecode(aiDecisionRaw.substring(sIdx, eIdx + 1));
            status = parsed['status']?.toString().toUpperCase() ?? "DONE";
            thought = parsed['thought']?.toString() ?? "";
            action = parsed['action']?.toString() ?? "none";
            value = parsed['value']?.toString() ?? "";
          } catch (_) {}
        }

        if (thought.isNotEmpty) {
          final stepLog = AgentStepLog(
            fromAgent: "Step $stepNum - Live Vision",
            toAgent: action.toUpperCase(),
            message: thought,
          );
          logs.add(stepLog);
          onAgentTalk(stepLog);
          if (onLiveSpeak != null && status == "CONTINUE") {
            await onLiveSpeak(thought);
          }
        }

        if (status == "DONE" || action == "none") {
          finalSummary = thought;
          break;
        }

        String execResult = "";
        if (action == "open_app") {
          execResult = await launchAppOrUrl(value);
        } else if (action == "click" || action == "type_enter" || action == "type" || action == "tap_xy" || action == "scroll_down" || action == "scroll_up" || action == "back" || action == "home") {
          execResult = await performScreenAction(action, value: value);
        } else if (action == "termux") {
          execResult = await triggerTermuxCommand(value);
        } else if (action == "recon") {
          execResult = await getSystemDiagnostics();
        }

        actionHistory.add("Step $stepNum [$action: $value] -> $execResult");

        final execLog = AgentStepLog(
          fromAgent: "Auto-Tool ($action)",
          toAgent: "Boss",
          message: execResult,
        );
        logs.add(execLog);
        onAgentTalk(execLog);

        await Future.delayed(const Duration(milliseconds: 2200));
      }
    } finally {
      await setGoalOrbState(false);
    }

    if (finalSummary.isEmpty) {
      const loyalReplyPrompt = "Tum Aegis ho, Imran Boss ki sabse wafadar aur caring AI assistant. "
          "Jo bhi target aur steps poore kiye gaye hain, unka pyara aur natural Hinglish me final report Boss ko do. "
          "Dhyan rahe: jawab me star, hash, underscore, ya koi bhi special symbol bilkul mat likhna.";
      finalSummary = await _callBrain(loyalReplyPrompt, "Target: $userQuery\nCompleted Steps:\n${actionHistory.join('\n')}");
      if (finalSummary.isEmpty) {
        finalSummary = "Ji Boss! Maine aapke target ke saare steps poore kar diye hain... bataiye ab aage kya hukm hai?";
      }
    }

    _saveMemory(userQuery, finalSummary);
    return {
      'logs': logs,
      'finalAnswer': finalSummary,
      'mood': 'happy',
    };
  }

  void _saveMemory(String userMsg, String aiMsg) {
    _memory.add("Boss: $userMsg");
    _memory.add("Aegis: $aiMsg");
    if (_memory.length > 12) { _memory.removeRange(0, 2); }
  }
}
