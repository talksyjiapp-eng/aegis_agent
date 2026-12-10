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

  Future<String> getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future<String> inspectServerHeaders(String targetUrl) async {
    try {
      final cleanUrl = targetUrl.isEmpty ? "http://127.0.0.1:3000" : targetUrl;
      final uri = Uri.parse(cleanUrl.startsWith('http') ? cleanUrl : 'https://$cleanUrl');
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      final headers = response.headers;
      final List<String> missing = [];
      if (!headers.containsKey('x-content-type-options')) missing.add('X-Content-Type-Options');
      if (!headers.containsKey('x-frame-options')) missing.add('X-Frame-Options');
      if (!headers.containsKey('strict-transport-security')) missing.add('HSTS');
      return "URL: $uri | Status: ${response.statusCode} | Missing: ${missing.isEmpty ? 'None' : missing.join(', ')}";
    } catch (e) {
      return "Server unreachable: $e";
    }
  }

  Future<String> triggerTermuxCommand(String command) async {
    try {
      final cmdToRun = command.isEmpty ? "uname -a && date" : command;
      await _nativeChannel.invokeMethod('runTermux', {'cmd': cmdToRun});
      return "Executed in Termux: $cmdToRun";
    } catch (e) {
      return "Termux bridge error: $e";
    }
  }

  Future<String> _callBrain(String systemRole, String prompt) async {
    try {
      final res = await http.post(
        Uri.parse('https://text.pollinations.ai/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'messages': [
            {'role': 'system', 'content': systemRole},
            {'role': 'user', 'content': prompt},
          ],
          'private': true,
        }),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200) return res.body.trim();
      return "AI Gateway busy (${res.statusCode})";
    } catch (e) {
      return "Network error: $e";
    }
  }

  Future> runMultiAgentSwarm(
    String userQuery,
    void Function(AgentStepLog step) onAgentTalk,
  ) async {
    final List<AgentStepLog> logs = [];
    final connectivity = await Connectivity().checkConnectivity();
    if (connectivity.contains(ConnectivityResult.none)) {
      return {
        'logs': logs,
        'finalAnswer': 'Offline Mode: Internet band hai. Local diagnostics: ${await getSystemDiagnostics()}'
      };
    }

    const commanderPrompt = """
Tum 'Commander Agent' ho. User ki baat dekho aur decide karo ki kaam kiska hai.
Sirf raw JSON do (bina markdown ke):
{
  "intent": "user kya chahta hai short me",
  "agents": ["recon", "termux", "coder"],
  "target": "url ya termux command agar ho warna empty"
}
Available agents:
- "recon": battery, network, ya server/website security check ke liye
- "termux": linux/termux command chalane ke liye
- "coder": coding, bug fix, ya final explanation ke liye
""";

    final planRaw = await _callBrain(commanderPrompt, userQuery);
    List<String> assignedAgents = ['coder'];
    String targetArg = '';
    String intentSummary = userQuery;

    final start = planRaw.indexOf('{');
    final end = planRaw.lastIndexOf('}');
    if (start != -1 && end != -1 && end > start) {
      try {
        final decoded = jsonDecode(planRaw.substring(start, end + 1));
        intentSummary = decoded['intent']?.toString() ?? userQuery;
        targetArg = decoded['target']?.toString() ?? '';
        if (decoded['agents'] is List) {
          assignedAgents = List<String>.from(decoded['agents'].map((e) => e.toString()));
        }
      } catch (_) {}
    }

    final step1 = AgentStepLog(
      fromAgent: "Commander",
      toAgent: assignedAgents.join(" + ").toUpperCase(),
      message: "User intent: '$intentSummary'. Kaam assign kar raha hun...",
    );
    logs.add(step1);
    onAgentTalk(step1);

    String sharedIntel = "User Request: $userQuery\n";

    if (assignedAgents.contains('recon')) {
      final diag = await getSystemDiagnostics();
      String serverReport = "";
      if (targetArg.contains('http') || targetArg.contains('.') || userQuery.toLowerCase().contains('server') || userQuery.toLowerCase().contains('header')) {
        serverReport = " | ${await inspectServerHeaders(targetArg)}";
      }
      final reconData = "$diag$serverReport";
      sharedIntel += "Recon Report: $reconData\n";

      final step2 = AgentStepLog(
        fromAgent: "Recon Agent",
        toAgent: "Commander & Coder",
        message: "Scan poora hua: $reconData",
      );
      logs.add(step2);
      onAgentTalk(step2);
    }

    if (assignedAgents.contains('termux')) {
      final termuxRes = await triggerTermuxCommand(targetArg);
      sharedIntel += "Termux Execution: $termuxRes\n";

      final step3 = AgentStepLog(
        fromAgent: "Termux Agent",
        toAgent: "Commander & Coder",
        message: termuxRes,
      );
      logs.add(step3);
      onAgentTalk(step3);
    }

    final step4 = AgentStepLog(
      fromAgent: "Coder Agent",
      toAgent: "User",
      message: "Sabhi agents ki report mil gayi hai, final solution taiyar kar raha hun...",
    );
    logs.add(step4);
    onAgentTalk(step4);

    const coderSystemPrompt = """
Tum 'Coder & Synthesizer Agent' ho. Commander, Recon aur Termux agents ki report ke aadhar par user ka kaam poora karo.
Hinglish me clear, practical aur direct jawab do. Agar code ya fix chahiye to seedha working code do.
""";
    final finalAnswer = await _callBrain(coderSystemPrompt, sharedIntel);

    return {
      'logs': logs,
      'finalAnswer': finalAnswer,
    };
  }
}
