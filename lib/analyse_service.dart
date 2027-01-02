import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// The analysis chain runs on a server, not on the phone: it needs numpy and it
/// takes about a minute. The app's job is to send the five files that describe
/// the building and to show what comes back.
///
/// The five files are built by lib/plan_inputs.dart from the drawing the user
/// picked. Nothing is designed here and nothing is defaulted: a server that
/// cannot run the chain says so, and the app reports it rather than drawing a
/// plausible sheet for the wrong building.
class AnalyseRun {
  const AnalyseRun({
    required this.runId,
    required this.seconds,
    required this.headlines,
    required this.sheets,
    required this.sheetUrls,
  });

  final String runId;
  final double seconds;
  final Map<String, dynamic> headlines;
  final List<String> sheets;
  final Map<String, String> sheetUrls;

  static AnalyseRun fromJson(Map<String, dynamic> j) => AnalyseRun(
        runId: j['run_id'] as String,
        seconds: (j['seconds'] as num).toDouble(),
        headlines: (j['headlines'] as Map).cast<String, dynamic>(),
        sheets: [for (final s in (j['sheets'] as List)) s as String],
        sheetUrls: {
          for (final e in (j['sheet_urls'] as Map).entries)
            e.key as String: e.value as String
        },
      );
}

/// The five field names the endpoint takes, in its own order, with the file each
/// carries. Kept here so a rename on either side breaks in one place.
const analyseFields = <String, String>{
  'plan_geometry': 'plan_geometry.json',
  'continuity_list': 'continuity_list.json',
  'raft_columns': 'raft_columns.json',
  'loads_design': 'loads_design.json',
  'column_bars_table': 'column_bars_table.json',
};

class AnalyseServiceError implements Exception {
  final String message;
  AnalyseServiceError(this.message);
  @override
  String toString() => message;
}

/// POST the five files and return what the chain made.
///
/// [files] must hold every entry of [analyseFields]; a missing one is an error
/// before the request, because the endpoint would reject it anyway and the user
/// deserves the reason in words they can act on.
Future<AnalyseRun> analyseOnServer({
  required Uri base,
  required Map<String, String> files,
  Duration timeout = const Duration(minutes: 5),
  http.Client? client,
}) async {
  final missing = [
    for (final e in analyseFields.entries)
      if (!files.containsKey(e.value)) e.value
  ];
  if (missing.isNotEmpty) {
    throw AnalyseServiceError('missing inputs: ${missing.join(', ')}');
  }
  final req = http.MultipartRequest('POST', _join(base, '/api/analyse-dxf'));
  for (final e in analyseFields.entries) {
    final body = utf8.encode(files[e.value]!);
    req.files.add(http.MultipartFile.fromBytes(e.key, body,
        filename: e.value, contentType: _json));
  }
  final c = client ?? http.Client();
  try {
    final streamed = await c.send(req).timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) {
      throw AnalyseServiceError(_reason(res));
    }
    return AnalyseRun.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  } on TimeoutException {
    throw AnalyseServiceError(
        'the server did not answer within ${timeout.inMinutes} minutes');
  } finally {
    if (client == null) c.close();
  }
}

/// Start the chain and return at once with the run id. The chain takes a minute
/// or more on a real drawing, so the app asks about the run instead of holding a
/// socket open and showing nothing.
Future<String> startOnServer({
  required Uri base,
  required Map<String, String> files,
  Duration timeout = const Duration(seconds: 60),
  http.Client? client,
}) async {
  final missing = [
    for (final e in analyseFields.entries)
      if (!files.containsKey(e.value)) e.value
  ];
  if (missing.isNotEmpty) {
    throw AnalyseServiceError('missing inputs: ${missing.join(', ')}');
  }
  final req = http.MultipartRequest('POST', _join(base, '/api/analyse-dxf/start'));
  for (final e in analyseFields.entries) {
    req.files.add(http.MultipartFile.fromBytes(e.key, utf8.encode(files[e.value]!),
        filename: e.value, contentType: _json));
  }
  final c = client ?? http.Client();
  try {
    final streamed = await c.send(req).timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) throw AnalyseServiceError(_reason(res));
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final id = j['run_id'];
    if (id is! String || id.isEmpty) {
      throw AnalyseServiceError('the server did not name the run');
    }
    return id;
  } on TimeoutException {
    throw AnalyseServiceError('the server did not answer within ${timeout.inSeconds} s');
  } finally {
    if (client == null) c.close();
  }
}

/// What the server says about a run: its state, how long it has been going, and
/// on success the sheets it can fetch. On failure, the chain's own words.
Future<Map<String, dynamic>> statusOnServer({
  required Uri base,
  required String runId,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(_join(base, '/api/analyse-dxf/$runId/status'))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw AnalyseServiceError(_reason(res));
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } on TimeoutException {
    throw AnalyseServiceError('the server did not answer the status request');
  } finally {
    if (client == null) c.close();
  }
}

/// Fetch one rendered sheet by the path the run returned.
Future<Uint8List> fetchSheet(Uri base, String path,
    {Duration timeout = const Duration(minutes: 2), http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final res = await c.get(_join(base, path)).timeout(timeout);
    if (res.statusCode != 200) {
      throw AnalyseServiceError('sheet $path: HTTP ${res.statusCode}');
    }
    return res.bodyBytes;
  } on TimeoutException {
    throw AnalyseServiceError('sheet $path: the server did not answer');
  } finally {
    if (client == null) c.close();
  }
}

Uri _join(Uri base, String path) =>
    base.replace(path: '${base.path.replaceAll(RegExp(r'/$'), '')}$path');

String _reason(http.Response res) {
  try {
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (j is Map && j['detail'] != null) return 'HTTP ${res.statusCode}: ${j['detail']}';
  } catch (_) {
    // not JSON: fall through to the status alone
  }
  return 'HTTP ${res.statusCode}';
}

final _json = http.MediaType('application', 'json');
