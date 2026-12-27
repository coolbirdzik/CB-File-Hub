import 'package:file_picker/file_picker.dart';
import 'package:cb_file_manager/helpers/files/directory_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../config/translation_helper.dart';
import '../../../../design_system/cb_design_system.dart';
import '../../../../services/media/lossless_cut_service.dart';
import '../../../utils/video_output_folder_navigation.dart';
import 'video_cut_export_location.dart';

/// Embedded below the video: the playback surface remains mounted while editing.
class VideoCutPanel extends StatefulWidget {
  /// Keep the transport available below the panel and some playback visible
  /// above it. Small players give the editor all but the toolbar and margins.
  static BoxConstraints constraintsFor(Size player) => BoxConstraints(
    maxWidth: (player.width - 24).clamp(0.0, 1160.0),
    maxHeight: (player.height - 80).clamp(
      0.0,
      (player.height * .72).clamp(480.0, double.infinity),
    ),
  );

  final String source;
  final Duration duration;
  final Duration Function() position;
  final ValueChanged<Duration> onSeek;
  final VoidCallback? onRangeSeekStart;
  final ValueChanged<Duration>? onRangeSeek;
  final ValueChanged<Duration>? onRangeSeekEnd;
  final VoidCallback onClose;

  const VideoCutPanel({
    super.key,
    required this.source,
    required this.duration,
    required this.position,
    required this.onSeek,
    this.onRangeSeekStart,
    this.onRangeSeek,
    this.onRangeSeekEnd,
    required this.onClose,
  });

  @override
  State<VideoCutPanel> createState() => VideoCutPanelState();
}

class VideoCutPanelState extends State<VideoCutPanel> {
  final _service = LosslessCutService();
  final _startText = TextEditingController();
  final _endText = TextEditingController();
  final _segments = <VideoCutSegment>[];
  final _segmentsScrollController = ScrollController();
  final _segmentListKey = GlobalKey();
  int _selectedSegment = 0;
  Duration? _rangeSeekPosition;
  RangeValues? _previousRangeValues;
  bool _draggingRangeEnd = false;
  // The thumb last moved on the timeline (true = end); arrow keys nudge it
  // until another edit (I/O, timecode, segment change) takes over.
  bool? _nudgeEnd;
  late Duration _end = widget.duration;
  Duration _start = Duration.zero;
  String? _executable;
  String? _error;
  List<String> _outputs = [];
  bool _merge = false;
  bool _includeSubtitles = false;
  bool _showExportOptions = false;
  final _optionsKey = GlobalKey();
  VideoCutTimestampMode _timestampMode = VideoCutTimestampMode.sourceTime;
  String _container = 'source';
  bool _busy = false;
  final _progress = ValueNotifier<double>(0);
  String? _customFolder;
  bool _pickingFolder = false;

  String get _sourceFolder => p.dirname(p.absolute(widget.source));
  String get _destination => _customFolder ?? _sourceFolder;

  @override
  void initState() {
    super.initState();
    _segments.add(VideoCutSegment(_start, _end));
    _syncFields();
    LosslessCutService.findExecutable().then((value) {
      if (mounted) setState(() => _executable ??= value);
    });
  }

  @override
  void dispose() {
    _service.cancel();
    _progress.dispose();
    _startText.dispose();
    _endText.dispose();
    _segmentsScrollController.dispose();
    super.dispose();
  }

  static String timecode(Duration value) {
    final ms = value.inMilliseconds;
    return '${(ms ~/ 3600000).toString().padLeft(2, '0')}:'
        '${(ms ~/ 60000 % 60).toString().padLeft(2, '0')}:'
        '${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}.'
        '${(ms % 1000).toString().padLeft(3, '0')}';
  }

  static Duration? parseTimecode(String value) {
    final match = RegExp(
      r'^(\d{1,6}):([0-5]\d):([0-5]\d)(?:\.(\d{1,3}))?$',
    ).firstMatch(value.trim());
    if (match == null) return null;
    return Duration(
      hours: int.parse(match[1]!),
      minutes: int.parse(match[2]!),
      seconds: int.parse(match[3]!),
      milliseconds: int.parse((match[4] ?? '').padRight(3, '0')),
    );
  }

  void _syncFields() {
    _startText.text = timecode(_start);
    _endText.text = timecode(_end);
  }

  /// Moves the last-dragged cut boundary by [delta] and previews it.
  /// Returns false when no boundary is armed, so the player seeks instead.
  bool nudgeActiveBoundary(Duration delta) {
    final nudgeEnd = _nudgeEnd;
    if (_busy || nudgeEnd == null) return false;
    const minLength = Duration(milliseconds: 1);
    final target = nudgeEnd
        ? (_end + delta).clampBetween(_start + minLength, widget.duration)
        : (_start + delta).clampBetween(Duration.zero, _end - minLength);
    setState(() {
      if (nudgeEnd) {
        _end = target;
      } else {
        _start = target;
      }
      _error = null;
      _syncFields();
      _saveSegment();
    });
    widget.onSeek(target);
    return true;
  }

  void markIn() {
    if (_busy) return;
    _nudgeEnd = null;
    setState(() {
      _start = widget.position().clampTo(widget.duration);
      if (_end <= _start) _end = widget.duration;
      _syncFields();
      _saveSegment();
    });
  }

  void markOut() {
    if (_busy) return;
    _nudgeEnd = null;
    setState(() {
      _end = widget.position().clampTo(widget.duration);
      if (_start >= _end) _start = Duration.zero;
      _syncFields();
      _saveSegment();
    });
  }

  VideoCutSegment? _readDraft() {
    final start = parseTimecode(_startText.text);
    final end = parseTimecode(_endText.text);
    if (start == null ||
        end == null ||
        !VideoCutSegment(start, end).isValidFor(widget.duration)) {
      setState(() => _error = context.tr.cutInvalidRange);
      return null;
    }
    _start = start;
    _end = end;
    _saveSegment();
    return VideoCutSegment(start, end);
  }

  void _saveSegment() {
    _segments[_selectedSegment] = VideoCutSegment(_start, _end);
  }

  void _timecodeChanged(String _) {
    final start = parseTimecode(_startText.text);
    final end = parseTimecode(_endText.text);
    if (start == null ||
        end == null ||
        !VideoCutSegment(start, end).isValidFor(widget.duration)) {
      return;
    }
    _nudgeEnd = null;
    setState(() {
      _start = start;
      _end = end;
      _error = null;
      _saveSegment();
    });
  }

  void _changeRange(RangeValues value) {
    final start = Duration(milliseconds: value.start.round());
    final end = Duration(milliseconds: value.end.round());
    // Track unrounded slider values so tiny/repeated pointer moves cannot
    // switch the active boundary after converting to milliseconds.
    final previous =
        _previousRangeValues ??
        RangeValues(
          _start.inMilliseconds.toDouble(),
          _end.inMilliseconds.toDouble(),
        );
    if (value.start != previous.start) {
      _draggingRangeEnd = false;
    } else if (value.end != previous.end) {
      _draggingRangeEnd = true;
    }
    _previousRangeValues = value;
    final target = _draggingRangeEnd ? end : start;
    setState(() {
      _start = start;
      _end = end;
      _rangeSeekPosition = target;
      _error = null;
      _syncFields();
      _saveSegment();
    });
    (widget.onRangeSeek ?? widget.onSeek)(target);
  }

  void _selectSegment(int index) {
    if (_readDraft() == null) return;
    _nudgeEnd = null;
    setState(() {
      _selectedSegment = index;
      _start = _segments[index].start;
      _end = _segments[index].end;
      _error = null;
      _syncFields();
    });
    widget.onSeek(_start);
  }

  void _removeSegment(int index) {
    if (_segments.length <= 1) return;
    _nudgeEnd = null;
    setState(() {
      _segments.removeAt(index);
      if (index < _selectedSegment || _selectedSegment == _segments.length) {
        _selectedSegment--;
      }
      _start = _segments[_selectedSegment].start;
      _end = _segments[_selectedSegment].end;
      _error = null;
      _syncFields();
    });
  }

  void _addSegment() {
    final draft = _readDraft();
    if (draft == null) return;
    _nudgeEnd = null;
    setState(() {
      _start = draft.end < widget.duration ? draft.end : Duration.zero;
      _end = widget.duration;
      _segments.add(VideoCutSegment(_start, _end));
      _selectedSegment = _segments.length - 1;
      _error = null;
      _syncFields();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _segmentsScrollController.hasClients) {
        final list = _segmentListKey.currentContext;
        if (list != null) {
          Scrollable.ensureVisible(
            list,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
          );
        }
        _segmentsScrollController.animateTo(
          _segmentsScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      }
    });
    widget.onSeek(_start);
  }

  Future<void> _chooseExecutable() async {
    try {
      final selection = await FilePicker.pickFiles(
        dialogTitle: context.tr.cutChooseFfmpeg,
      );
      if (!mounted) return;
      final path = selection.isEmpty ? null : selection.single.path;
      if (path != null) setState(() => _executable = path);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _chooseFolder() async {
    final source = widget.source;
    setState(() => _pickingFolder = true);
    try {
      final folder = await pickDirectoryPath(
        dialogTitle: context.tr.cutOutputFolder,
        initialDirectory: _destination,
      );
      if (!mounted ||
          widget.source != source ||
          folder == null ||
          folder.isEmpty) {
        return;
      }
      setState(() {
        _customFolder = p.equals(folder, _sourceFolder) ? null : folder;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _pickingFolder = false);
    }
  }

  @override
  void didUpdateWidget(VideoCutPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _customFolder = null;
  }

  Future<void> _export() async {
    if (_readDraft() == null) return;
    final segments = List<VideoCutSegment>.of(_segments);
    if (segments.any((segment) => !segment.isValidFor(widget.duration))) {
      setState(() => _error = context.tr.cutInvalidRange);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _outputs = [];
      _progress.value = 0;
    });
    try {
      final outputs = await _service.export(
        executable: _executable!,
        input: widget.source,
        destination: _destination,
        createSubfolder: _customFolder != null,
        duration: widget.duration,
        segments: segments,
        merge: _merge,
        includeSubtitles: _includeSubtitles,
        timestampMode: _timestampMode,
        container: _container == 'source' ? null : _container,
        onProgress: (value) {
          if (mounted) _progress.value = value;
        },
      );
      if (mounted) setState(() => _outputs = outputs);
    } on LosslessCutCancelled {
      // Cancellation removes this export's partial files in the service.
    } catch (error) {
      if (mounted) {
        setState(() => _error = '${context.tr.cutExportFailed}\n$error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openOutput() async {
    try {
      await openVideoOutputFolderInApp(
        context,
        p.dirname(_outputs.first),
        highlightedFileName: p.basename(_outputs.first),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Widget _rangeEditor(BuildContext context, {bool compactTimecodes = false}) {
    final tr = context.tr;
    final colors = context.cb.colors;
    final markInControl = CbButton(
      label: 'I',
      tooltip: tr.cutMarkIn,
      size: CbButtonSize.xs,
      variant: CbButtonVariant.ghost,
      onPressed: _busy ? null : markIn,
    );
    final markOutControl = CbButton(
      label: 'O',
      tooltip: tr.cutMarkOut,
      size: CbButtonSize.xs,
      variant: CbButtonVariant.ghost,
      onPressed: _busy ? null : markOut,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr.cutRange,
                style: CbTypography.headingSm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (compactTimecodes) ...[
              markInControl,
              markOutControl,
            ] else
              Text(
                timecode(_end - _start),
                style: CbTypography.mono.copyWith(color: colors.accent.text),
              ),
            const SizedBox(width: 8),
            CbButton.icon(
              icon: PhosphorIconsLight.play,
              tooltip: tr.cutPreview,
              variant: CbButtonVariant.subtle,
              size: CbButtonSize.sm,
              onPressed: _busy
                  ? null
                  : () {
                      final draft = _readDraft();
                      if (draft != null) widget.onSeek(draft.start);
                    },
            ),
          ],
        ),
        SizedBox(height: compactTimecodes ? 8 : 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: CbTextField(
                controller: _startText,
                mono: true,
                label: tr.cutStart,
                enabled: !_busy,
                onChanged: _timecodeChanged,
                suffix: compactTimecodes ? null : markInControl,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CbTextField(
                controller: _endText,
                mono: true,
                label: tr.cutEnd,
                enabled: !_busy,
                onChanged: _timecodeChanged,
                suffix: compactTimecodes ? null : markOutControl,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Keep the timeline aligned with the editor and its entire width draggable.
  Widget _rangeSlider(BuildContext context, {required bool compact}) {
    final tr = context.tr;
    final maxMs = widget.duration.inMilliseconds.toDouble();
    if (maxMs <= 0) return const SizedBox.shrink();
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: compact ? 3 : 5,
        // An explicit padding drops the default overlay-radius inset, so the
        // track runs to the panel edges with just room for a thumb.
        padding: const EdgeInsets.symmetric(horizontal: 12),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        rangeThumbShape: RoundRangeSliderThumbShape(
          enabledThumbRadius: compact ? 6 : 8,
        ),
      ),
      child: Semantics(
        container: true,
        label: tr.cutRange,
        // A dragged thumb would otherwise keep focus and turn Left/Right into
        // 5%-of-duration jumps, shadowing the player's 1s arrow seek.
        child: Overlay.wrap(
          alwaysSizeToContent: true,
          child: ExcludeFocus(
            // Explicit padding also drops the vertical inset; keep a tall
            // hit area so the thin track stays easy to grab.
            child: SizedBox(
              height: compact ? 32 : 44,
              child: RangeSlider(
                values: RangeValues(
                  _start.inMilliseconds.toDouble().clamp(0, maxMs),
                  _end.inMilliseconds.toDouble().clamp(0, maxMs),
                ),
                max: maxMs,
                semanticFormatterCallback: (value) =>
                    timecode(Duration(milliseconds: value.round())),
                onChangeStart: _busy
                    ? null
                    : (value) {
                        _rangeSeekPosition = null;
                        _previousRangeValues = value;
                        _draggingRangeEnd = false;
                        widget.onRangeSeekStart?.call();
                      },
                onChanged: _busy ? null : _changeRange,
                onChangeEnd: _busy
                    ? null
                    : (_) {
                        _previousRangeValues = null;
                        if (_rangeSeekPosition != null) {
                          _nudgeEnd = _draggingRangeEnd;
                        }
                        (widget.onRangeSeekEnd ?? widget.onSeek)(
                          _rangeSeekPosition ??
                              widget.position().clampTo(widget.duration),
                        );
                      },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _segmentList(BuildContext context, {required bool compact}) {
    final tr = context.tr;
    final colors = context.cb.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${tr.cutSegments} (${_segments.length})',
                style: CbTypography.headingSm,
              ),
            ),
            CbButton(
              label: tr.cutAddSegment,
              icon: PhosphorIconsLight.plus,
              size: CbButtonSize.sm,
              onPressed: _busy ? null : _addSegment,
            ),
          ],
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          key: _segmentListKey,
          constraints: BoxConstraints(maxHeight: compact ? 132 : 198),
          child: ListView.builder(
            controller: _segmentsScrollController,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: _segments.length,
            itemBuilder: (context, i) {
              final segment = _segments[i];
              final filename = LosslessCutService.segmentFileName(
                widget.source,
                i + 1,
                container: _container == 'source' ? null : _container,
              );
              final range =
                  '${timecode(segment.start)} – ${timecode(segment.end)}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        selected: i == _selectedSegment,
                        child: CbPressable(
                          key: ValueKey('cut-segment-$i'),
                          semanticLabel: '$filename, $range',
                          onPressed: _busy ? null : () => _selectSegment(i),
                          enabled: !_busy,
                          builder: (context, interaction) => AnimatedContainer(
                            duration: const Duration(milliseconds: 100),
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 8 : 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: interaction.pressed
                                  ? colors.surfacePressed
                                  : interaction.hovered
                                  ? colors.surfaceHover
                                  : i == _selectedSegment
                                  ? colors.accent.tint
                                  : colors.fillSubtle,
                              borderRadius: BorderRadius.circular(CbRadii.md),
                              border: Border.all(
                                color: interaction.focused
                                    ? colors.focusRing
                                    : i == _selectedSegment
                                    ? colors.accent.border
                                    : Colors.transparent,
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '${i + 1}'.padLeft(2, '0'),
                                  style: CbTypography.mono.copyWith(
                                    color: i == _selectedSegment
                                        ? colors.accent.text
                                        : colors.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        filename,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CbTypography.label,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        range,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            (compact
                                                    ? CbTypography.monoSm
                                                    : CbTypography.mono)
                                                .copyWith(
                                                  color: colors.textSecondary,
                                                ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    CbButton.icon(
                      icon: PhosphorIconsLight.x,
                      tooltip: tr.cutRemoveSegment,
                      size: CbButtonSize.sm,
                      onPressed: _busy || _segments.length <= 1
                          ? null
                          : () => _removeSegment(i),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _toggleExportOptions() {
    setState(() => _showExportOptions = !_showExportOptions);
    if (_showExportOptions) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final optionsContext = _optionsKey.currentContext;
        if (mounted && optionsContext != null) {
          Scrollable.ensureVisible(
            optionsContext,
            duration: const Duration(milliseconds: 160),
            alignment: 1,
          );
        }
      });
    }
  }

  Widget _exportOptions(BuildContext context) {
    final tr = context.tr;
    return Padding(
      key: _optionsKey,
      padding: const EdgeInsets.only(top: 20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 700
              ? 3
              : constraints.maxWidth >= 450
              ? 2
              : 1;
          final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 14,
            children: [
              SizedBox(
                width: width,
                child: CbSelect<bool>(
                  expand: true,
                  label: tr.cutOutputMode,
                  value: _merge,
                  enabled: !_busy,
                  items: [
                    CbSelectItem(value: false, label: tr.cutSeparate),
                    CbSelectItem(value: true, label: tr.cutMerge),
                  ],
                  onChanged: (value) => setState(() => _merge = value),
                ),
              ),
              SizedBox(
                width: width,
                child: CbSelect<String>(
                  expand: true,
                  label: tr.cutFormat,
                  value: _container,
                  enabled: !_busy,
                  items: [
                    CbSelectItem(value: 'source', label: tr.cutOriginalFormat),
                    const CbSelectItem(value: 'mkv', label: 'MKV'),
                    const CbSelectItem(value: 'mp4', label: 'MP4'),
                  ],
                  onChanged: (value) => setState(() => _container = value),
                ),
              ),
              SizedBox(
                width: width,
                child: Tooltip(
                  message: tr.cutFileDatesHint,
                  child: CbSelect<VideoCutTimestampMode>(
                    expand: true,
                    label: tr.cutFileDates,
                    value: _timestampMode,
                    enabled: !_busy,
                    items: [
                      CbSelectItem(
                        value: VideoCutTimestampMode.exportTime,
                        label: tr.cutExportTime,
                      ),
                      CbSelectItem(
                        value: VideoCutTimestampMode.sourceTime,
                        label: tr.cutSourceTime,
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _timestampMode = value),
                  ),
                ),
              ),
              CbButton(
                label: tr.cutIncludeSubtitles,
                tooltip: tr.cutSubtitleHint,
                size: CbButtonSize.sm,
                variant: CbButtonVariant.ghost,
                icon: _includeSubtitles
                    ? PhosphorIconsLight.checkSquare
                    : PhosphorIconsLight.square,
                onPressed: _busy
                    ? null
                    : () => setState(
                        () => _includeSubtitles = !_includeSubtitles,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _footer(BuildContext context, {required bool compact}) {
    final tr = context.tr;
    final colors = context.cb.colors;
    final format = _container == 'source'
        ? p.extension(widget.source).replaceFirst('.', '')
        : _container;
    final summary = [
      _merge ? tr.cutMerge : tr.cutSeparate,
      format.isEmpty ? tr.cutOriginalFormat : format.toUpperCase(),
      if (_timestampMode == VideoCutTimestampMode.sourceTime) tr.cutSourceTime,
      if (_includeSubtitles) tr.cutIncludeSubtitles,
    ].join(' · ');
    final options = CbButton(
      label: tr.cutOptions,
      icon: compact ? null : PhosphorIconsLight.slidersHorizontal,
      trailingIcon: _showExportOptions
          ? PhosphorIconsLight.caretUp
          : PhosphorIconsLight.caretDown,
      variant: CbButtonVariant.subtle,
      size: compact ? CbButtonSize.sm : CbButtonSize.md,
      tooltip: summary,
      onPressed: _toggleExportOptions,
    );
    final action = _busy
        ? CbButton(label: tr.cancel, onPressed: _service.cancel)
        : CbButton(
            label: !_merge && _segments.length > 1
                ? tr.cutExportSegments(_segments.length)
                : tr.cutExport,
            icon: PhosphorIconsLight.export,
            size: compact ? CbButtonSize.sm : CbButtonSize.lg,
            variant: CbButtonVariant.primary,
            onPressed: _executable == null || _pickingFolder ? null : _export,
          );
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        border: Border(top: BorderSide(color: colors.stroke)),
      ),
      padding: compact
          ? const EdgeInsets.fromLTRB(12, 8, 12, 10)
          : const EdgeInsets.fromLTRB(24, 18, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy)
            ValueListenableBuilder<double>(
              valueListenable: _progress,
              builder: (context, value, _) => Row(
                children: [
                  Expanded(child: LinearProgressIndicator(value: value)),
                  const SizedBox(width: 12),
                  Text(
                    '${tr.cutExporting} ${(value * 100).round()}%',
                    style: CbTypography.label,
                  ),
                ],
              ),
            )
          else
            VideoCutFolderField(
              folder: _destination,
              onChoose: _pickingFolder ? null : _chooseFolder,
              onReset: _customFolder == null || _pickingFolder
                  ? null
                  : () => setState(() {
                      _customFolder = null;
                      _error = null;
                    }),
            ),
          SizedBox(height: compact ? 8 : 16),
          if (compact)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              runSpacing: 6,
              children: [options, action],
            )
          else
            Row(
              children: [
                options,
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    _showExportOptions ? '' : summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CbTypography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                action,
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: CbThemeBuilder.build(
        brightness: Brightness.dark,
        accent: Theme.of(context).colorScheme.primary,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final tr = context.tr;
          final colors = context.cb.colors;
          final compact = bounds.maxWidth < 640 || bounds.maxHeight < 320;
          return Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(CbRadii.lg),
              side: BorderSide(color: colors.stroke),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(16, 8, 8, 2)
                      : const EdgeInsets.fromLTRB(24, 20, 16, 4),
                  child: Row(
                    children: [
                      Icon(
                        PhosphorIconsLight.scissors,
                        size: compact ? 18 : 24,
                        color: colors.accent.text,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: widget.source,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tr.cutTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: compact
                                    ? CbTypography.headingMd
                                    : CbTypography.headingLg,
                              ),
                              if (bounds.maxHeight >= 320) ...[
                                const SizedBox(height: 2),
                                Text(
                                  p.basename(widget.source),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: CbTypography.body.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      CbButton.icon(
                        icon: PhosphorIconsLight.info,
                        tooltip: tr.cutKeyframeHint,
                        size: CbButtonSize.sm,
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (dialogContext) => CbDialog(
                            title: tr.cutTitle,
                            content: Text(tr.cutKeyframeHint),
                            actions: [
                              CbButton(
                                label: tr.close,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                              ),
                            ],
                          ),
                        ),
                      ),
                      CbButton.icon(
                        icon: PhosphorIconsLight.x,
                        tooltip: tr.close,
                        onPressed: _busy ? null : widget.onClose,
                      ),
                    ],
                  ),
                ),
                _rangeSlider(context, compact: compact),
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: compact
                          ? const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            )
                          : const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth >= 608) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _rangeEditor(
                                        context,
                                        compactTimecodes:
                                            (constraints.maxWidth - 40) / 2 <
                                            320,
                                      ),
                                    ),
                                    const SizedBox(width: 40),
                                    Expanded(
                                      child: _segmentList(
                                        context,
                                        compact: bounds.maxHeight < 520,
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _rangeEditor(
                                    context,
                                    compactTimecodes:
                                        constraints.maxWidth < 320,
                                  ),
                                  const SizedBox(height: 20),
                                  _segmentList(context, compact: true),
                                ],
                              );
                            },
                          ),
                          if (_showExportOptions) _exportOptions(context),
                          if (_executable == null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr.cutFfmpegMissing,
                                    style: CbTypography.bodySm,
                                  ),
                                  CbButton(
                                    label: tr.cutChooseFfmpeg,
                                    size: CbButtonSize.sm,
                                    onPressed: _busy ? null : _chooseExecutable,
                                  ),
                                ],
                              ),
                            ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: SelectableText(
                                _error!,
                                style: CbTypography.bodySm.copyWith(
                                  color: colors.status.warning,
                                ),
                              ),
                            ),
                          if (_outputs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          tr.cutSaved,
                                          style: CbTypography.labelSm.copyWith(
                                            color: colors.status.success,
                                          ),
                                        ),
                                      ),
                                      CbButton(
                                        label: tr.cutOpenOutput,
                                        icon: PhosphorIconsLight.folderOpen,
                                        size: CbButtonSize.sm,
                                        onPressed: _openOutput,
                                      ),
                                    ],
                                  ),
                                  for (final output in _outputs)
                                    CbButton(
                                      label: p.basename(output),
                                      icon: PhosphorIconsLight.fileVideo,
                                      tooltip: output,
                                      size: CbButtonSize.sm,
                                      variant: CbButtonVariant.ghost,
                                      onPressed: () async {
                                        try {
                                          await openVideoOutputFolderInApp(
                                            context,
                                            p.dirname(output),
                                            highlightedFileName: p.basename(
                                              output,
                                            ),
                                          );
                                        } catch (error) {
                                          if (mounted) {
                                            setState(
                                              () => _error = error.toString(),
                                            );
                                          }
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                _footer(context, compact: compact),
              ],
            ),
          );
        },
      ),
    );
  }
}

extension on Duration {
  Duration clampTo(Duration max) =>
      this < Duration.zero ? Duration.zero : (this > max ? max : this);

  Duration clampBetween(Duration min, Duration max) =>
      this < min ? min : (this > max ? max : this);
}
