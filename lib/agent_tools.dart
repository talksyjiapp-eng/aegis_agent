import 'dart:convert';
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
  final List _memory = [];

  Future openAccessibilitySettings() async {
    await _nativeChannel.invokeMethod('openAccessibilitySettings');
  }

  Future isAccessibilityActive() async {
    final res = await _nativeChannel.invokeMethod('isAccessibilityActive');
    return res == true;
  }

  Future readCurrentScreen() async {
    final res = await _nativeChannel.invokeMethod('readScreen');
    return res.toString();
  }

  Future performScreenAction(String action, {String value = ''}) async {
    final res = await _nativeChannel.invokeMethod('screenAction', {'action': action, 'value': value});
    return res.toString();
  }

  Future getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future inspectServerHeaders(String targetUrl) async {
    try {
      final cleanUrl = targetUrl.isEmpty ? "http://127.0.0.1:3000" : targetUrl;
      final uri = Uri.parse(cleanUrl.startsWith('http') ? cleanUrl : 'https://$cleanUrl');
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      final headers = response.headers;
      final List missing = [];
      if (!headers.containsKey('x-content-type-options')) missing.add('X-Content-Type-Options');
      if (!headers.containsKey('x-frame-options')) missing.add('X-Frame-Options');
      if (!headers.containsKey('strict-transport-security')) missing.add('HSTS');
      return "URL: $uri | Status: ${response.statusCode} | Missing: ${missing.isEmpty ? 'None' : missing.join(', ')}";
    } catch (e) {
      return "Server unreachable: $e";
    }
  }

  Future triggerTermuxCommand(String command) async {
    try {
      final cmdToRun = command.isEmpty ? "uname -a && date" : command;
      await _nativeChannel.invokeMethod('runTermux', {'cmd': cmdToRun});
      return "Termux me command start kar diya: $cmdToRun";
    } catch (e) {
      return "Termux bridge error: $e";
    }
  }

  Future launchAppOrUrl(String target) async {
    try {
      final res = await _nativeChannel.invokeMethod('launchApp', {'target': target});
      return res.toString();
    } catch (e) {
      return "App open error: $e";
    }
  }

  String _detectUserMood(String text) {
    final t = text.toLowerCase();
    if (t.contains('thak') || t.contains('sad') || t.contains('udas') || t.contains('pareshan') || t.contains('tension') || t.contains('dimag kharab') || t.contains('akela')) {
      return 'empathetic';
    }
    if (t.contains('mast') || t.contains('badhiya') || t.contains('awesome') || t.contains('wah') || t.contains('maza') || t.contains('khush')) {
      return 'happy';
    }
    if (t.contains('gussa') || t.contains('bakwas') || t.contains('bekar')) {
      return 'calm';
    }
    return 'friendly';
  }

  Future _callBrain(String systemRole, String prompt) async {
    final historyText = _memory.isEmpty ? "" : "Pichhli Baatein:\n${_memory.join('\n')}\n\n";
    final combined = Uri.encodeComponent("$systemRole\n$historyText$prompt");
    try {
      final res = await http.get(
        Uri.parse('https://text.pollinations.ai/$combined?model=openai&seed=77'),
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
      return "Arre yaar... abhi net thoda slow hai, ek second baad phir bolna.";
    } catch (e) {
      return "Bhai connection cut gaya lagta hai... ek baar net check kar le.";
    }
  }

  Future runMultiAgentSwarm(
    String userQuery,
    void Function(AgentStepLog step) onAgentTalk,
  ) async {
    final List logs = [];
    final q = userQuery.toLowerCase();
    final mood = _detectUserMood(userQuery);

    final List assignedAgents = [];
    String targetArg = '';
    String screenActionType = '';

    if (q.contains('screen') || q.contains('dekho') || q.contains('kya likha') || q.contains('scroll') || q.contains('click') || q.contains('tap') || q.contains('back') || q.contains('type')) {
      assignedAgents.add('vision');
      if (q.contains('scroll down') || q.contains('neeche scroll') || q.contains('niche scroll')) {
        screenActionType = 'scroll_down';
      } else if (q.contains('scroll up') || q.contains('upar scroll')) {
        screenActionType = 'scroll_up';
      } else if (q.contains('back')) {
        screenActionType = 'back';
      } else if (q.contains('home')) {
        screenActionType = 'home';
      } else if (q.contains('click') || q.contains('tap')) {
        screenActionType = 'click';
        targetArg = userQuery.replaceAll(RegExp(r'click|tap|par|karo|kro', caseSensitive: false), '').trim();
      } else if (q.contains('type') || q.contains('likho')) {
        screenActionType = 'type';
        targetArg = userQuery.replaceAll(RegExp(r'type|likho|karo|kro', caseSensitive: false), '').trim();
      } else {
        screenActionType = 'read';
      }
    }

    if (q.contains('open') || q.contains('khol') || q.contains('insta') || q.contains('whatsapp') || q.contains('youtube')) {
      assignedAgents.add('launcher');
      if (q.contains('insta')) targetArg = 'instagram';
      else if (q.contains('whatsapp')) targetArg = 'whatsapp';
      else if (q.contains('youtube')) targetArg = 'youtube';
      else if (q.contains('termux')) targetArg = 'termux';
    }

    if (q.contains('termux') || q.contains('gitleaks') || q.contains('nuclei') || q.contains('nmap') || q.contains('chalao')) {
      assignedAgents.add('termux');
      if (q.contains('gitleaks')) targetArg = 'gitleaks detect --source . -v';
      else if (q.contains('nuclei')) targetArg = 'nuclei -u http://127.0.0.1:3000';
      else if (targetArg.isEmpty) targetArg = userQuery.replaceAll(RegExp(r'termux|me|chalao', caseSensitive: false), '').trim();
    }

    if (q.contains('battery') || q.contains('status') || q.contains('network') || q.contains('server') || q.contains('header')) {
      assignedAgents.add('recon');
      final urlMatch = RegExp(r'https?://[^\s]+').firstMatch(userQuery);
      if (urlMatch != null) targetArg = urlMatch.group(0) ?? '';
    }

    assignedAgents.add('coder');

    final step1 = AgentStepLog(
      fromAgent: "Commander (${mood.toUpperCase()})",
      toAgent: assignedAgents.join(" + ").toUpperCase(),
      message: "Samajh gaya bhai! Team ko kaam baant raha hun...",
    );
    logs.add(step1);
    onAgentTalk(step1);

    String sharedIntel = "User Emotion: $mood\nImran ne kaha: $userQuery\n";

    if (assignedAgents.contains('vision')) {
      final screenContent = await readCurrentScreen();
      if (screenContent == "ACCESSIBILITY_OFF") {
        const offMsg = "Bhai pehle upar 'Enable Corner Orb' dabakar Accessibility me Aegis ko ON kar do, tabhi main screen dekh aur control kar paunga!";
        return {'logs': logs, 'finalAnswer': offMsg, 'mood': 'empathetic'};
      }
      sharedIntel += "Live Screen Text: $screenContent\n";

      if (screenActionType == 'read') {
        final stepV = AgentStepLog(
          fromAgent: "Vision Agent",
          toAgent: "Aegis Dil Se",
          message: "Maine screen padh li hai: $screenContent",
        );
        logs.add(stepV);
        onAgentTalk(stepV);
      } else {
        final actRes = await performScreenAction(screenActionType, value: targetArg);
        sharedIntel += "Screen Action Result: $actRes\n";
        final stepV = AgentStepLog(
          fromAgent: "Control Agent",
          toAgent: "Commander",
          message: actRes,
        );
        logs.add(stepV);
        onAgentTalk(stepV);
      }
    }

    if (assignedAgents.contains('launcher')) {
      final launchRes = await launchAppOrUrl(targetArg);
      sharedIntel += "Launcher Action: $launchRes\n";
      final stepL = AgentStepLog(
        fromAgent: "Launcher Agent",
        toAgent: "Commander",
        message: launchRes,
      );
      logs.add(stepL);
      onAgentTalk(stepL);
    }

    if (assignedAgents.contains('recon')) {
      final diag = await getSystemDiagnostics();
      String serverReport = "";
      if (targetArg.contains('http') || q.contains('server') || q.contains('header')) {
        serverReport = " | ${await inspectServerHeaders(targetArg)}";
      }
      final reconData = "$diag$serverReport";
      sharedIntel += "Recon Report: $reconData\n";
      final stepR = AgentStepLog(
        fromAgent: "Recon Agent",
        toAgent: "Coder Agent",
        message: reconData,
      );
      logs.add(stepR);
      onAgentTalk(stepR);
    }

    if (assignedAgents.contains('termux')) {
      final termuxRes = await triggerTermuxCommand(targetArg);
      sharedIntel += "Termux Agent: $termuxRes\n";
      final stepT = AgentStepLog(
        fromAgent: "Termux Agent",
        toAgent: "Coder Agent",
        message: termuxRes,
      );
      logs.add(stepT);
      onAgentTalk(stepT);
    }

    const humanPersonaPrompt = """
Tum 'Aegis' ho—Imran ke sabse kareebi AI dost jo uski phone screen dekh aur control kar sakta hai.
- Agar Live Screen Text diya gaya hai to uske aadhar par Imran ko batao ki screen par kya chal raha hai ya uski madad karo.
- Bilkul asli insaan aur dost ki tarah natural Hinglish me '...' aur '!' ke saath emotion me baat karo.
""";

    final finalAnswer = await _callBrain(humanPersonaPrompt, sharedIntel);
    _saveMemory(userQuery, finalAnswer);

    return {
      'logs': logs,
      'finalAnswer': finalAnswer,
      'mood': mood,
    };
  }

  void _saveMemory(String userMsg, String aiMsg) {
    _memory.add("Imran: $userMsg");
    _memory.add("Aegis: $aiMsg");
    if (_memory.length > 10) _memory.removeRange(0, 2);
  }
}
