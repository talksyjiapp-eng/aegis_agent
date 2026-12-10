import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class AegisToolKit {
  final Battery _battery = Battery();
  static const MethodChannel _nativeChannel = MethodChannel('com.aegis.agent/tools');

  Future<String> getSystemDiagnostics() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final connectivity = await Connectivity().checkConnectivity();
    final netStatus = connectivity.contains(ConnectivityResult.none) ? "Offline" : "Online";
    return "System Status -> Battery: $level% (${state.name}) | Network: $netStatus";
  }

  Future<String> inspectServerHeaders(String targetUrl) async {
    try {
      final uri = Uri.parse(targetUrl.startsWith('http') ? targetUrl : 'https://$targetUrl');
      // FIX: HEAD ki jagah GET use kiya taaki 405 error na aaye
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      final headers = response.headers;
      List<String> missing = [];
      if (!headers.containsKey('x-content-type-options')) missing.add('X-Content-Type-Options');
      if (!headers.containsKey('x-frame-options')) missing.add('X-Frame-Options');
      if (!headers.containsKey('strict-transport-security')) missing.add('HSTS');
      String report = "Status: ${response.statusCode}\n";
      report += missing.isEmpty ? "All basic security headers present!" : "Missing Headers: ${missing.join(', ')}";
      return report;
    } catch (e) {
      return "Server check failed: $e";
    }
  }

  Future<String> triggerTermuxCommand(String command) async {
    try {
      await _nativeChannel.invokeMethod('runTermux', {'cmd': command});
      return "Termux command triggered: $command";
    } catch (e) {
      return "Termux error: $e";
    }
  }

  Future<String> askHybridBrain(String userMessage, {String? toolContext}) async {
    final connectivity = await Connectivity().checkConnectivity();
    if (connectivity.contains(ConnectivityResult.none)) {
      return "Offline Mode: Internet band hai, lekin local tools kaam kar rahe hain.";
    }
    const systemPrompt = """
Tum Aegis ho—ek Next-Gen Autonomous Agent. Hinglish me short aur smart jawab do.
Agar koi tool chalana ho to sirf raw JSON do (bina markdown backticks ke): {"tool": "tool_name", "arg": "value"}
Tools: "diagnostics", "audit_headers", "termux", "none".
""";
    final fullInput = toolContext != null
        ? "Tool Result: $toolContext\nUser Request: $userMessage\nAb is result ko samjhakar jawab do."
        : userMessage;

    try {
      final res = await http.post(
        Uri.parse('https://text.pollinations.ai/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': fullInput},
          ],
          'private': true,
        }),
      ).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200) return res.body.trim();
      return "AI Gateway busy (${res.statusCode}).";
    } catch (e) {
      return "Connection timeout: Dobara koshish karein.";
    }
  }
}
