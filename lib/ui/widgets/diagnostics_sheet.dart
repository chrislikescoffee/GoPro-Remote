import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../controllers/hero5_controller.dart';
import '../../services/camera_client.dart';
import '../../theme/app_theme.dart';

Future<void> showDiagnosticsSheet(BuildContext context, Hero5Controller controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _DiagnosticsSheetBody(controller: controller),
  );
}

class _DiagnosticsSheetBody extends StatefulWidget {
  const _DiagnosticsSheetBody({required this.controller});

  final Hero5Controller controller;

  @override
  State<_DiagnosticsSheetBody> createState() => _DiagnosticsSheetBodyState();
}

class _DiagnosticsSheetBodyState extends State<_DiagnosticsSheetBody> {
  bool _running = true;
  List<DiagnosticProbeResult> _probes = const [];
  Map<String, dynamic> _previewStats = const {};

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _running = true);
    final result = await widget.controller.runCameraDiagnostics();
    if (!mounted) return;
    setState(() {
      _probes = result.httpProbes;
      _previewStats = result.previewStats;
      _running = false;
    });
  }

  String _formatPlainReport() {
    final buf = StringBuffer()
      ..writeln('=== Hero5 Remote Diagnostics ===')
      ..writeln('Camera: ${widget.controller.status.cameraName}')
      ..writeln('Preview State: ${widget.controller.previewState.name}')
      ..writeln('Media Error: ${widget.controller.mediaError ?? "none"}')
      ..writeln('\n-- HTTP Probes --');
    for (final p in _probes) {
      buf.writeln('${p.ok ? "[OK]" : "[FAIL]"} ${p.label} (${p.latencyMs}ms): ${p.summary}');
      buf.writeln('  URL: ${p.url}');
      if (p.snippet.isNotEmpty) buf.writeln('  Body: ${p.snippet}');
    }
    buf.writeln('\n-- UDP :8554 Live Preview --');
    if (_previewStats.isEmpty) {
      buf.writeln('(no native preview telemetry)');
    } else {
      _previewStats.forEach((k, v) => buf.writeln('  $k: $v'));
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, scrollController) => SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.surface3,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Camera Diagnostics',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: c.text,
                          ),
                        ),
                        Text(
                          'Live HTTP (:80 / :8080) & UDP (:8554) probes',
                          style: TextStyle(fontSize: 11.5, color: c.text2),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: c.text2),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _running
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: c.cyan),
                          const SizedBox(height: 12),
                          Text(
                            'Probing HERO5 HTTP & UDP endpoints…',
                            style: TextStyle(color: c.text2, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        _SectionTitle('HTTP ENDPOINTS', c),
                        const SizedBox(height: 6),
                        for (final p in _probes) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: c.surface2,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: p.ok
                                    ? c.green.withValues(alpha: 0.4)
                                    : c.red.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      p.label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: c.text,
                                      ),
                                    ),
                                    Text(
                                      '${p.ok ? "OK" : "FAIL"} · ${p.latencyMs}ms',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: p.ok ? c.green : c.red,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  p.summary,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    color: c.text2,
                                  ),
                                ),
                                if (p.snippet.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: c.bg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      p.snippet,
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 10.5,
                                        color: c.text2,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        _SectionTitle('LIVE PREVIEW UDP (:8554)', c),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.surface2,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _kvRow('Preview State', widget.controller.previewState.name, c),
                              for (final entry in _previewStats.entries)
                                _kvRow(entry.key, '${entry.value}', c),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _running ? null : _run,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Run Again'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.text,
                        side: BorderSide(color: c.borderStrong),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _running
                          ? null
                          : () async {
                              await Clipboard.setData(ClipboardData(text: _formatPlainReport()));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Diagnostics copied to clipboard')),
                                );
                              }
                            },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Report'),
                      style: FilledButton.styleFrom(
                        backgroundColor: c.cyan,
                        foregroundColor: const Color(0xFF04131C),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kvRow(String key, String value, AppColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              key,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.text2),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: c.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.c);

  final String text;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.9,
        color: c.text3,
      ),
    );
  }
}
