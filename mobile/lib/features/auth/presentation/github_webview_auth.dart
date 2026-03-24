import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// WebView screen for GitHub device flow authentication
/// Auto-fills the user code using JavaScript injection
class GitHubWebViewAuth extends StatefulWidget {
  final String verificationUri;
  final String userCode;
  final VoidCallback onClose;

  const GitHubWebViewAuth({
    super.key,
    required this.verificationUri,
    required this.userCode,
    required this.onClose,
  });

  @override
  State<GitHubWebViewAuth> createState() => _GitHubWebViewAuthState();
}

class _GitHubWebViewAuthState extends State<GitHubWebViewAuth> {
  late final WebViewController _controller;
  bool _isLoading = true;
  String _currentUrl = '';

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            setState(() {
              _isLoading = true;
              _currentUrl = url;
            });
          },
          onPageFinished: (String url) {
            setState(() {
              _isLoading = false;
              _currentUrl = url;
            });
            // Auto-fill the code when on the device code entry page
            _tryAutoFillCode(url);
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('WebView error: ${error.description}');
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.verificationUri));
  }

  Future<void> _tryAutoFillCode(String url) async {
    // Only auto-fill on the device code entry page
    if (!url.contains('github.com/login/device')) return;

    // Split the code (e.g., "ABCD-1234" -> ["A", "B", "C", "D", "1", "2", "3", "4"])
    final codeChars = widget.userCode.replaceAll('-', '').split('');

    if (codeChars.length != 8) {
      debugPrint('Invalid code length: ${codeChars.length}');
      return;
    }

    // JavaScript to auto-fill the code inputs
    // GitHub uses input fields with specific selectors
    final js = '''
      (function() {
        // Wait a bit for the page to fully render
        setTimeout(function() {
          // Find all single-character input fields
          var inputs = document.querySelectorAll('input[maxlength="1"]');

          if (inputs.length >= 8) {
            var code = ${codeChars.map((c) => '"$c"').toList()};

            for (var i = 0; i < 8 && i < inputs.length; i++) {
              inputs[i].value = code[i];
              // Trigger input event to notify React/form handlers
              inputs[i].dispatchEvent(new Event('input', { bubbles: true }));
              inputs[i].dispatchEvent(new Event('change', { bubbles: true }));
            }

            console.log('DoubleCopy: Code auto-filled successfully');
            return true;
          } else {
            console.log('DoubleCopy: Could not find input fields, found: ' + inputs.length);
            return false;
          }
        }, 500);
      })();
    ''';

    try {
      await _controller.runJavaScript(js);
      debugPrint('Auto-fill JavaScript executed');
    } catch (e) {
      debugPrint('Failed to execute auto-fill JS: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('GitHub Authorization'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: widget.onClose,
        ),
        actions: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller.reload(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Info banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Row(
              children: [
                Icon(
                  Icons.auto_fix_high,
                  size: 16,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Code "${widget.userCode}" will be auto-filled',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // WebView
          Expanded(
            child: WebViewWidget(controller: _controller),
          ),
        ],
      ),
    );
  }
}
