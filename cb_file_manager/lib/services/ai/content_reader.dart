import 'dart:convert';
import 'dart:io';

import '../../utils/app_logger.dart';

/// The result of reading a file's text content.
class FileContent {
  final String text;
  final int totalLength;
  final bool isTruncated;

  const FileContent({
    required this.text,
    required this.totalLength,
    required this.isTruncated,
  });

  static const empty = FileContent(
    text: '',
    totalLength: 0,
    isTruncated: false,
  );
}

/// Reads text file content with size limits, encoding fallback, and LRU caching.
///
/// Used by [FileContextBuilder] to provide file content to the AI agent.
class ContentReader {
  /// Default character limit for content reading.
  final int maxChars;

  /// File extensions considered as text files.
  static const Set<String> textExtensions = {
    '.txt',
    '.md',
    '.markdown',
    '.json',
    '.xml',
    '.yaml',
    '.yml',
    '.csv',
    '.log',
    '.ini',
    '.cfg',
    '.conf',
    '.config',
    '.toml',
    '.html',
    '.htm',
    '.css',
    '.js',
    '.mjs',
    '.cjs',
    '.ts',
    '.dart',
    '.py',
    '.java',
    '.kt',
    '.scala',
    '.groovy',
    '.swift',
    '.c',
    '.cpp',
    '.cc',
    '.cxx',
    '.h',
    '.hpp',
    '.cs',
    '.rs',
    '.go',
    '.rb',
    '.pl',
    '.pm',
    '.php',
    '.sh',
    '.bash',
    '.zsh',
    '.fish',
    '.bat',
    '.cmd',
    '.ps1',
    '.sql',
    '.jsx',
    '.tsx',
    '.vue',
    '.svelte',
    '.astro',
    '.scss',
    '.sass',
    '.less',
    '.env',
    '.gitignore',
    '.dockerignore',
    '.editorconfig',
    '.properties',
    '.gradle',
    '.cmake',
    '.makefile',
    '.proto',
    '.graphql',
    '.r',
    '.lua',
    '.lock',
    '.patch',
    '.diff',
  };

  /// Basenames (no extension) treated as text files.
  static const Set<String> textBasenames = {
    'makefile',
    'gnumakefile',
    'dockerfile',
    'gemfile',
    'rakefile',
    'procfile',
    'vagrantfile',
    'brewfile',
    'cmakelists.txt',
    'license',
    'readme',
  };

  /// Maximum file size for preview pane reads (512 KB).
  static const int previewMaxFileSize = 512 * 1024;

  /// Maximum characters shown in preview pane (128 KB).
  static const int previewMaxChars = 128 * 1024;

  ContentReader({this.maxChars = 2000});

  /// Returns `true` if the file extension indicates a text file.
  static bool isTextFile(String path) {
    final ext = _extensionOf(path);
    if (textExtensions.contains(ext)) return true;

    final basename = _basenameOf(path);
    return textBasenames.contains(basename);
  }

  /// Reads text content for the preview pane (no cache, higher limits).
  Future<FileContent> readForPreview(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return FileContent.empty;

      final stat = await file.stat();
      if (stat.size > previewMaxFileSize) {
        return FileContent(text: '', totalLength: stat.size, isTruncated: true);
      }

      final content = await _readWithEncodingFallbackStatic(file);
      final totalLength = content.length;
      final truncated = totalLength > previewMaxChars;
      final text = truncated ? content.substring(0, previewMaxChars) : content;

      return FileContent(
        text: text,
        totalLength: totalLength,
        isTruncated: truncated,
      );
    } catch (e) {
      AppLogger.debug('[ContentReader] Failed to preview $path: $e');
      return FileContent.empty;
    }
  }

  // ---------------------------------------------------------------------------
  // Internal
  // ---------------------------------------------------------------------------

  static Future<String> _readWithEncodingFallbackStatic(File file) async {
    try {
      return await file.readAsString(encoding: utf8);
    } catch (_) {
      try {
        return await file.readAsString(encoding: latin1);
      } catch (_) {
        return '';
      }
    }
  }

  static String _extensionOf(String path) {
    final lastDot = path.lastIndexOf('.');
    if (lastDot < 0) return '';
    return path.substring(lastDot).toLowerCase();
  }

  static String _basenameOf(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    return name.toLowerCase();
  }
}
