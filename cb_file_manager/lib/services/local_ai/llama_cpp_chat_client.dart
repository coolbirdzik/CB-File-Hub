import 'dart:convert';
import 'dart:io';

import '../../utils/app_logger.dart';

/// The transport completed but generation supplied no usable answer. Callers
/// doing bounded classification can retry or mark the item for manual review.
class LocalAiMissingAnswerException extends StateError {
  LocalAiMissingAnswerException(super.message);
}

/// Uses the GGUF's own chat template instead of assuming every model is ChatML.
class LlamaCppChatClient {
  final HttpClient httpClient;

  /// Yielded after the text when generation stopped at `max_tokens`
  /// (`finish_reason: length`): the reply is cut off, often right before the
  /// tool call it announced. A `[STATUS]` chunk, so consumers that only want
  /// text already skip it.
  static const lengthLimitMarker = '[STATUS]Reply length limit reached';

  LlamaCppChatClient(this.httpClient);

  Stream<String> stream({
    required Uri baseUri,
    required List<Map<String, String>> messages,
    required int maxResponseTokens,
    String catalogId = '',
    bool? enableThinking,
  }) async* {
    final response = await _openResponse(
      baseUri.resolve('/v1/chat/completions'),
      utf8.encode(
        jsonEncode({
          'messages': messages,
          'max_tokens': maxResponseTokens,
          'stream': true,
          'cache_prompt': true,
          // Keep reasoning separate so it can be displayed in a disclosure.
          'reasoning_format': 'auto',
          ..._generationParameters(catalogId, enableThinking: enableThinking),
        }),
      ),
    );
    if (response.statusCode != 200) {
      final body = await response.transform(utf8.decoder).join();
      throw StateError(
        'Local AI server returned HTTP ${response.statusCode}: $body',
      );
    }

    var hasContent = false;
    var finished = false;
    var reasoningOpen = false;
    await for (final line
        in response.transform(utf8.decoder).transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') {
        finished = true;
        break;
      }
      final event = jsonDecode(payload) as Map<String, dynamic>;
      if (event['error'] != null) {
        throw StateError('Local AI generation failed: ${event['error']}');
      }
      final choices = event['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) continue;
      final choice = choices.first as Map<String, dynamic>;
      final delta = choice['delta'] as Map<String, dynamic>?;
      final content = delta?['content'] as String?;
      final reasoning = delta?['reasoning_content'] as String?;
      // Preserve the String stream contract; the bloc splits tagged reasoning
      // into message metadata before parsing tools or displaying the answer.
      if (reasoning != null && reasoning.isNotEmpty) {
        if (!reasoningOpen) {
          yield '<think>';
          reasoningOpen = true;
        }
        yield reasoning;
      }
      if (content != null && content.isNotEmpty) {
        if (reasoningOpen) {
          yield '</think>';
          reasoningOpen = false;
        }
        hasContent = hasContent || content.trim().isNotEmpty;
        yield content;
      }
      if (choice['finish_reason'] != null) {
        if (reasoningOpen) {
          yield '</think>';
          reasoningOpen = false;
        }
        finished = true;
        if (choice['finish_reason'] == 'length') {
          if (!hasContent) {
            throw LocalAiMissingAnswerException(
              'The local model reached its response limit without an answer.',
            );
          }
          yield lengthLimitMarker;
        }
      }
    }
    if (!finished) {
      throw StateError(
        'The local model response was interrupted. Please retry.',
      );
    }
    if (!hasContent) {
      throw LocalAiMissingAnswerException(
        'The local model returned no answer. Please retry.',
      );
    }
  }

  Future<HttpClientResponse> _openResponse(Uri uri, List<int> body) async {
    for (var attempt = 0; ; attempt++) {
      HttpClientRequest? request;
      try {
        request = await httpClient.postUrl(uri);
        // SSE completion/cancellation can leave a pooled socket whose peer has
        // already closed it. Each inference round needs a fresh connection.
        request.persistentConnection = false;
        request.headers.contentType = ContentType.json;
        request.add(body);
        return await request.close();
      } on HttpException {
        request?.abort();
        if (attempt > 0) rethrow;
      } on SocketException {
        request?.abort();
        if (attempt > 0) rethrow;
      }
      // Only retry while waiting for headers. Once streaming starts, replaying
      // a request could duplicate visible output or tool calls.
      AppLogger.warning(
        '[LocalAI] Connection failed before response headers; '
        'retrying once on a fresh connection.',
      );
    }
  }

  /// Publisher sampling recommendations for the curated model families.
  /// Existing Qwen3/unknown models retain the original thinking configuration.
  static Map<String, dynamic> _generationParameters(
    String catalogId, {
    bool? enableThinking,
  }) {
    final name = catalogId.split('/').last.toLowerCase();
    final instructOnly = name.startsWith('qwen3-4b-instruct-2507');
    final qwen35 = name.startsWith('qwen3.5-');
    // Index-Translate is Qwen3.5-based: its card requires thinking off.
    final indexTranslate = name.startsWith('index-translate');
    final translation =
        name.startsWith('hy-mt') ||
        name.startsWith('translategemma') ||
        indexTranslate;
    // The 2B release defaults to non-thinking; reserve explicit reasoning for 4B.
    final direct =
        enableThinking == false ||
        instructOnly ||
        indexTranslate ||
        name.startsWith('qwen3.5-2b-');
    return {
      'chat_template_kwargs': {'enable_thinking': enableThinking ?? !direct},
      'temperature': translation ? 0.0 : (direct ? 0.7 : (qwen35 ? 1.0 : 0.6)),
      'top_k': 20,
      'top_p': direct ? 0.8 : 0.95,
      'min_p': 0.0,
      if (qwen35) 'presence_penalty': 1.5,
      if (qwen35) 'repeat_penalty': 1.0,
    };
  }
}
