import 'app_localizations.dart';

class EnglishLocalizations implements AppLocalizations {
  @override
  String deleteQueued(int count, bool permanent) => permanent
      ? '$count item(s) added to the permanent deletion queue.'
      : '$count item(s) queued to move to the Recycle Bin.';
  @override
  String get viewOperationProgress => 'View progress';

  @override
  String get cutInPlace => 'Export here';
  @override
  String get cutChooseOtherFolder => 'Choose another folder';
  @override
  String get cutInPlaceHint =>
      'Save the results beside the original video. Existing filenames are skipped automatically.';
  @override
  String cutExportSegments(int count) => 'Export $count segments';
  @override
  String get vpMute => 'Mute';
  @override
  String get vpUnmute => 'Unmute';
  @override
  String get vpEnterFullscreen => 'Enter fullscreen';
  @override
  String get vpExitFullscreen => 'Exit fullscreen';

  @override
  String get cutOutputMode => 'Output';
  @override
  String get cutFormat => 'Format';
  @override
  String get cutOptions => 'Export options';
  @override
  String get cutFileDates => 'File dates';
  @override
  String get cutExportTime => 'Export time';
  @override
  String get cutSourceTime => 'Keep source file dates';
  @override
  String get cutFileDatesHint =>
      'Keep the original modification date so exports stay together when sorted by date. Windows also keeps the creation date.';

  @override
  String get cutIncludeSubtitles => 'Copy embedded subtitles';
  @override
  String get cutSubtitleHint =>
      'Subtitle cues crossing a cut boundary may extend the exported duration.';

  @override
  String get cutTitle => 'Lossless cut';
  @override
  String get cutKeyframeHint =>
      'Original quality, no re-encoding. Cuts may start at an earlier keyframe. The source stays unchanged.';
  @override
  String get cutInvalidRange =>
      'Enter a valid range within the video (HH:MM:SS.mmm), with end after start.';
  @override
  String get cutStart => 'Start';
  @override
  String get cutEnd => 'End';
  @override
  String get cutMarkIn => 'Set start at playhead (I)';
  @override
  String get cutMarkOut => 'Set end at playhead (O)';
  @override
  String get cutAddSegment => 'Add segment';
  @override
  String get cutPreview => 'Go to start';
  @override
  String get cutRange => 'Selected cut range';
  @override
  String get cutSegments => 'Segments to export';
  @override
  String get cutRemoveSegment => 'Remove segment';
  @override
  String get cutDraftHint =>
      'Each segment is saved separately. Add another segment, or select a row to edit it. Export all at once as _1, _2, ….';
  @override
  String get cutSeparate => 'Separate files';
  @override
  String get cutMerge => 'Join segments';
  @override
  String get cutOriginalFormat => 'Source format';
  @override
  String get cutChooseFfmpeg => 'Choose FFmpeg';
  @override
  String get cutFfmpegMissing =>
      'FFmpeg is required. Select an installed FFmpeg executable to export.';
  @override
  String get cutOutputFolder => 'Choose output folder';
  @override
  String get cutExport => 'Export losslessly';
  @override
  String get cutExporting => 'Exporting';
  @override
  String get cutExportFailed =>
      'Export failed. Try the source format or MKV if tracks are incompatible with MP4.';
  @override
  String get cutSaved => 'Export complete';
  @override
  String get cutOpenOutput => 'Open output in new tab';

  @override
  String aiSubtitleCacheVersions(int entries) => '$entries saved versions';
  @override
  String get aiSubtitleCache => 'Subtitle cache';
  @override
  String get aiSubtitleCacheHint =>
      'Completed subtitles are saved in the app database and reused next time. Clear the cache to generate them again. Model downloads are kept.';
  @override
  String get aiSubtitleCacheReading => 'Checking saved subtitles';
  @override
  String get aiSubtitleCacheReused => 'Using saved subtitles';
  @override
  String get aiSubtitleCacheSaved => 'Saved for next time';
  @override
  String get aiSubtitleCacheAutomatic =>
      'Subtitles will be saved automatically';
  @override
  String get aiSubtitleCacheUnavailable =>
      'This source cannot be cached reliably';
  @override
  String get aiSubtitleCacheFailed =>
      'Subtitle cache unavailable; results may need to be generated again';
  @override
  String get aiSubtitleCacheClear => 'Clear subtitle cache';
  @override
  String get aiSubtitleRegenerate => 'Clear and regenerate';
  @override
  String aiSubtitleCacheStats(int entries, String size) =>
      '$entries saved versions · $size of subtitle text';
  @override
  String get aiSubtitleLoadingSpeech => 'Loading speech model';
  @override
  String get aiSubtitleUnloadingModels => 'Unloading previous models';
  @override
  String get aiSubtitleLoadingTranslation => 'Loading translation model';
  @override
  String get aiSubtitleRecognizing => 'Recognizing audio';
  @override
  String get aiSubtitleTranslating => 'Translating subtitles';
  @override
  String get aiSubtitleNoProcessed => 'No subtitles processed yet';
  @override
  String get aiSubtitleComplete => 'Processed to end of video';
  @override
  String get aiSubtitleProgress => 'Subtitle processing progress';
  @override
  String aiSubtitleProcessedUntil(String processed, String total) =>
      'Subtitles processed to $processed / $total';
  @override
  String aiSubtitleProcessingRange(String start, String end) =>
      'Processing $start – $end';

  @override
  String get aiModels => 'Local AI models · CB Agent';
  @override
  String get aiModelChat => 'CB Agent';
  @override
  String get aiModelSpeech => 'Speech recognition';
  @override
  String get aiModelTranslation => 'Subtitle translation';
  @override
  String get aiSubtitles => 'Local AI subtitles';
  @override
  String get aiSubtitlesHint =>
      'Generate subtitles from video audio on this desktop. Download speech and translation models below.';
  @override
  String get aiSubtitleSource => 'Audio language';
  @override
  String aiSubtitleVadScore(String falseAlarm, String miss) =>
      'False alarms $falseAlarm% · Missed speech $miss%\nFireRedTeam · FLEURS-VAD-102. Higher F1 means better speech detection. Subtitle timing may vary.';
  @override
  String get aiSubtitleVad => 'Speech detection (VAD)';
  @override
  String get aiSubtitleVadBuiltIn => 'Built into the recognizer';
  @override
  String get aiSubtitleVadBuiltInHint =>
      'Nemotron provides its own timing. Select Whisper, Cohere or Qwen3-ASR to change VAD. The previous VAD selection is retained.';
  @override
  String get aiSpeechRuntime =>
      'The shared runtime downloads automatically (up to 32 MB). Windows x64 tries GPU acceleration first. VAD supplies cue times.';
  @override
  String get aiSpeechRanking => 'Model rankings';
  @override
  String get aiSpeechAverage => '14-language average';
  @override
  String get aiSpeechJapanese => 'Japanese · CER';
  @override
  String get aiSpeechVietnamese => 'Vietnamese · WER';
  @override
  String get aiOriginalSpeechError => 'Original model error';
  @override
  String get aiSpeechComparisonHint =>
      'WER counts word errors and CER counts character errors. Lower is better. Compare only the same dataset, language and metric. Quantized results can differ.';
  @override
  String get aiShortEnglish => 'English · short clips';
  @override
  String get aiSpeechErrorHint =>
      'Cohere · FLEURS · 6 original models. Lower error is better. CER counts character errors and WER counts word errors.';
  @override
  String get aiSpeechCandidate => 'Q8 available';
  @override
  String get aiSpeechReference => 'Reference';
  @override
  String get aiSpeechAvailability =>
      'Cohere measured these six original models. The Q8 downloads include the audio encoder. VAD sets the cue times. Scores can change after quantization.';
  @override
  String get aiSubtitleTenHint =>
      'TEN VAD separates speech at long pauses. It may miss quiet words.';
  @override
  String get aiSubtitleTarget => 'Subtitle language';
  @override
  String get aiSubtitleFollowApp => 'Follow app language';
  @override
  String get aiSubtitleAuto => 'Auto detect';
  @override
  String get aiSubtitleBilingual => 'Show original text too';
  @override
  String get aiSubtitleTiming => 'Subtitle timing';
  @override
  String get aiSubtitleEarlier => 'Show 100 ms earlier';
  @override
  String get aiSubtitleLater => 'Show 100 ms later';
  @override
  String get aiSubtitleResetTiming => 'Reset timing';
  @override
  String get aiSubtitleManage => 'Manage AI models';
  @override
  String get aiSubtitleFilesSection => 'Subtitle files';
  @override
  String get aiSubtitleFileAppOnly => 'Keep in the app only';
  @override
  String get aiSubtitleFileAppOnlyHint =>
      'No file is created. Reopening the video in CB File Hub shows its subtitles instantly.';
  @override
  String get aiSubtitleFileAsk => 'Offer to save when finished';
  @override
  String get aiSubtitleFileAskHint =>
      'The whole video is processed, including parts before the playhead. When it is done, a notice lets you save an SRT file wherever you choose.';
  @override
  String get aiSubtitleFileSubs => 'Save to a Subs folder automatically';
  @override
  String get aiSubtitleFileSubsHint =>
      'The whole video is processed, then Subs/<video>.<language>.srt is written next to it. VLC finds it automatically; other players may need to be told where to look.';
  @override
  String get aiSubtitleFileHidden => 'Save next to the video, hidden';
  @override
  String get aiSubtitleFileHiddenHint =>
      'The whole video is processed, then <video>.<language>.srt is written with the hidden attribute. Explorer and Finder hide it by default; CB File Hub still lists hidden files.';
  @override
  String get aiSubtitleExportSrt => 'Export SRT…';
  @override
  String get aiSubtitleExportIncomplete =>
      'Parts of the video have no subtitles yet; the file contains what is finished.';
  @override
  String get aiSubtitleExportEmpty => 'There are no subtitles to export yet.';
  @override
  String get aiSubtitleExportReady =>
      'Subtitles for the whole video are ready.';
  @override
  String get aiSubtitleExportLocalOnly =>
      'Automatic subtitle files need a video on this computer or a network share.';
  @override
  String aiSubtitleExportSaved(String path) => 'Subtitles saved: $path';
  @override
  String aiSubtitleExportFailed(String error) =>
      'Could not save subtitles: $error';
  @override
  String get aiSubtitleModelsSection => 'Models';
  @override
  String get aiSubtitleLanguagesSection => 'Languages';
  @override
  String get aiModelTierFast => 'Fast';
  @override
  String get aiModelTierBalanced => 'Balanced';
  @override
  String get aiModelTierAccurate => 'Most accurate';
  @override
  String get aiSubtitleMissing =>
      'Download or select the required models in AI model settings.';
  @override
  String get aiSubtitleLoading => 'Loading subtitle model…';
  @override
  String get aiSubtitleProcessing => 'Generating subtitles…';
  @override
  String get aiSubtitleLag => 'Subtitles are catching up. Try a smaller model.';
  @override
  String get aiSubtitleFailed => 'Subtitle processing failed';
  @override
  String get aiSubtitleReady => 'AI subtitles ready';
  @override
  String get aiSubtitleOff => 'AI subtitles off';
  @override
  String get aiModelAll => 'All models';
  @override
  String get installAgentModels => 'Install a model for CB Agent';
  @override
  String get installSubtitleModels => 'Install models for AI subtitles';
  @override
  String get agentModelsScopeHint =>
      'Chat models that run on this device so CB Agent can talk and work with your files. One model is enough. Video subtitles use separate models.';
  @override
  String get subtitleModelsScopeHint =>
      'Only used to create video subtitles; CB Agent does not use these models. You need one speech model; a translation model is only needed for subtitles in a different language than the audio.';
  @override
  String get subtitleSpeechStep => 'Step 1 · Speech recognition';
  @override
  String get subtitleSpeechStepHint =>
      'Required. Turns speech in the video into text.';
  @override
  String get subtitleTranslateStep => 'Step 2 · Translation';
  @override
  String get subtitleTranslateStepHint =>
      'Optional. Only needed when the subtitle language differs from the audio.';
  @override
  String get localAiAgentSummary =>
      'Chat models that run on this device for CB Agent';
  @override
  String get sharedModelSettingsHint =>
      'shared by CB Agent and subtitle models';
  @override
  String get enableAiSubtitles => 'Turn on AI subtitles';
  @override
  String get aiModelSpeed => 'Speed';
  @override
  String get aiModelQuality => 'Quality';
  @override
  String get aiModelPerformanceHint =>
      'Ranked by estimated quality out of 5. Ties favor lower mean FLEURS error, then models without that result, then speed and smaller downloads.';
  @override
  String get aiModelRemoveFailed =>
      'Could not remove this model. Close apps using it and retry.';

  @override
  String get sshProxy => 'Proxy';
  @override
  String get sshProxies => 'Proxies';
  @override
  String get sshTestConnection => 'Test connection';
  @override
  String get sshTestSuccess => 'Connection successful';
  @override
  String get sshAddProxy => 'Add proxy';
  @override
  String get sshEditProxy => 'Edit proxy';
  @override
  String get sshProxyType => 'Proxy protocol';
  @override
  String get sshProxyNone => 'Direct connection';
  @override
  String get sshProxyHint =>
      'Proxy credentials stay in the OS credential vault. HTTP supports Basic authentication; SOCKS5 supports username/password; SOCKS4a supports a user ID.';
  @override
  String get sshProxyInvalid =>
      'Enter a valid proxy host, port (1–65535), and supported credentials.';
  @override
  String get sshProxyInUse =>
      'This proxy is used by a saved host. Change that host before deleting it.';
  @override
  String get sshNoProxies => 'Add a proxy or import one from another SSH app.';
  @override
  String get sshImportProxyFailed =>
      'Host skipped: its proxy is missing, invalid or unsupported. Import/configure the proxy before connecting.';
  @override
  String sshProxyImportSummary(
    int hosts,
    int keys,
    int proxies,
    int duplicates,
  ) =>
      'Imported $hosts hosts, $keys keys and $proxies proxies; skipped $duplicates duplicates.';
  @override
  String get sshImportScan => 'Scan installed apps';
  @override
  String get sshImportFileMode => 'Import a file';
  @override
  String get sshImportScanHint =>
      'Automatically reads local SSH hosts and keychains from installed apps. Select sources and items, then import. Source data is kept unchanged.';
  @override
  String get sshImportNotFound => 'Not found on this computer';
  @override
  String get sshImportVaultLocked =>
      'Cannot unlock Termius data. Open/unlock Termius with this OS account, then scan again.';
  @override
  String get sshImportScanFailed =>
      'Cannot read this source. Close the SSH client and scan again.';
  @override
  String sshImportFound(int hosts, int keys) =>
      'Found $hosts hosts and $keys keys.';
  @override
  String get sshImportFromApp => 'Import from another app';
  @override
  String get sshImportAppHint =>
      'Automatically scan installed SSH apps and import hosts and keychains. Review the selection before saving.';
  @override
  String get sshImportSource => 'Source format';
  @override
  String get sshImportAuto => 'Detect automatically';
  @override
  String get sshImportChooseFiles => 'Add export / private key files';
  @override
  String get sshImportPaste => 'Paste exported data';
  @override
  String get sshImportPreview => 'Preview';
  @override
  String get sshImportSelected => 'Import selected';
  @override
  String get sshImportTermiusHint =>
      'Termius is detected directly in Scan installed apps. For a portable export, add CSV / JSON / OpenSSH files and their private keys here. PPK v2/v3 keys are supported directly.';
  @override
  String get sshImportPassphraseHint =>
      'Optional passphrase for encrypted key files. Exported per-key passphrases take precedence.';
  @override
  String get sshImportEmpty => 'No importable hosts or private keys found.';
  @override
  String get sshImportMissingKey =>
      'Host skipped: its private key is missing or ambiguous. Add the matching key file and preview again.';
  @override
  String get sshImportUnsupported =>
      'Jump host, forwarding or conditional settings cannot be imported. Review this host before connecting.';
  @override
  String get sshImportPasswordMissing =>
      'The saved password was encrypted or omitted. Enter it in the host editor after importing.';
  @override
  String get sshImportUnknownFormat => 'Unsupported or invalid export format.';
  @override
  String get sshImportLimit =>
      'Import limit: 128 files, 8 MB per file, 32 MB total, 2,000 items per document.';
  @override
  String get sshImportReadFailed =>
      'Could not read the export. Check its format, encoding and file size.';
  @override
  String get sshImportSaveFailed =>
      'Could not save the import to the credential vault. Nothing was imported; retry when the vault is available.';
  @override
  String sshImportSummary(int hosts, int keys, int duplicates) =>
      'Imported $hosts hosts and $keys keys; skipped $duplicates duplicates.';

  @override
  String get aiProviderKind => 'Provider type';
  @override
  String get aiProviderCustom => 'Custom';
  @override
  String get deviceMediaOnDevice => 'On this device';
  @override
  String get deviceMediaLimited =>
      'Showing only the photos and videos you allowed.';
  @override
  String get deviceMediaPermission =>
      'Allow photo and video access to show your device albums.';
  @override
  String get deviceMediaManageAccess => 'Choose more photos and videos';
  @override
  String get torrentWatchClipboard =>
      'Automatically add magnet links from the clipboard';
  @override
  String get torrentWatchClipboardHint =>
      'While the app is running, add newly copied links without asking. Uses the default folder and start setting.';
  @override
  String get torrentReceiveInBackground =>
      'Add opened torrents in the background';
  @override
  String get torrentReceiveInBackgroundHint =>
      'No dialog: flashes the taskbar and notifies. Uses the default download folder.';
  @override
  String get torrentBackgroundAdded => 'Torrent received';
  @override
  String get torrentBackgroundAlreadyExists =>
      'Torrent received (already in library)';
  @override
  String get torrentBackgroundFailed => 'Could not add torrent';
  @override
  String get torrentDownloadStartFailed => 'Could not start the download';
  @override
  String get torrentOpeningOptions => 'When opening torrents';
  @override
  String get torrentShowDownloadDialog =>
      'Show download options when opening a torrent';
  @override
  String get torrentShowDownloadDialogHint =>
      'When off, the default download folder below is used.';
  @override
  String get torrentImportMenu => 'Import';
  @override
  String torrentImportFrom(String app) => 'Import from $app';
  @override
  String get torrentClientImportHint =>
      'Import saved .torrent files from a detected profile or choose another folder. The selected storage mode applies. Downloaded content is kept.';
  @override
  String get torrentClientNotFound =>
      'No profile found. Choose the folder where this app stores .torrent files.';
  @override
  String get torrentClientSourceRequired =>
      'Choose an existing folder containing .torrent files.';
  @override
  String get torrentAddLink => 'Add torrent from link';
  @override
  String get torrentLinkHint =>
      'Paste an HTTP/HTTPS torrent URL or a magnet link.';
  @override
  String get torrentRefreshImport => 'Import new torrents (F5)';
  @override
  String get torrentStartImmediately => 'Start downloading immediately';
  @override
  String get torrentDestinationRequired =>
      'Choose or enter an absolute download folder path.';
  @override
  String get torrentDestinationLocked =>
      'Stop this task before changing its download folder.';
  @override
  String shellColumn(String column) =>
      const {
        'owner': 'Owner',
        'ownerHint': 'Account that owns the item',
        'authors': 'Authors',
        'authorsHint': 'Document or media authors',
        'title': 'Title',
        'titleHint': 'Title stored in the file',
        'comments': 'Comments',
        'commentsHint': 'Comments stored in the file',
        'pageCount': 'Pages',
        'pageCountHint': 'Number of pages of a document',
        'rating': 'Rating',
        'ratingHint': 'Star rating',
        'dateTaken': 'Date taken',
        'dateTakenHint': 'When a photo was taken',
        'cameraModel': 'Camera model',
        'cameraModelHint': 'Camera that took a photo',
        'frameRate': 'Frame rate',
        'frameRateHint': 'Frames per second of a video',
        'bitRate': 'Bit rate',
        'bitRateHint': 'Bit rate of audio or video',
        'artist': 'Contributing artists',
        'artistHint': 'Artists of a song',
        'album': 'Album',
        'albumHint': 'Album of a song',
        'genre': 'Genre',
        'genreHint': 'Genre of a song or video',
        'year': 'Year',
        'yearHint': 'Release year',
        'company': 'Company',
        'companyHint': 'Company of a program or document',
        'fileDescription': 'File description',
        'fileDescriptionHint': 'Description of a program',
        'fileVersion': 'File version',
        'fileVersionHint': 'Version of a program or library',
        'productName': 'Product name',
        'productNameHint': 'Product a program belongs to',
      }[column] ??
      column;
  @override
  String torrentColumn(String column) =>
      const {
        'status': 'Download status',
        'progress': 'Progress',
        'downSpeed': 'Download speed',
        'upSpeed': 'Upload speed',
        'seeds': 'Seeds',
        'peers': 'Peers',
        'eta': 'Time remaining',
        'downloaded': 'Downloaded',
        'uploaded': 'Uploaded',
        'ratio': 'Share ratio',
        'files': 'Files',
        'group': 'Group',
        'destination': 'Download folder',
        'hash': 'Info hash',
        'remaining': 'Remaining',
        'tracker': 'Tracker',
        'trackerCount': 'Trackers',
        'torrentCreated': 'Torrent created',
        'createdBy': 'Created by',
        'comment': 'Comment',
        'private': 'Privacy',
        'privateYes': 'Private',
        'privateNo': 'Public',
        'pieceSize': 'Piece size',
        'pieceCount': 'Pieces',
        'metainfoSize': 'Torrent file size',
        'torrentFile': 'Torrent file',
        'source': 'Source',
        'error': 'Error',
        'taskId': 'Task ID',
        'filters': 'Filter torrents',
        'seedsHint': 'Number of seeders currently connected to this download.',
        'peersHint': 'Total connected peers, including seeders and web seeds.',
      }[column] ??
      column;
  @override
  String get torrentStatusLabel => 'Status';
  @override
  String get torrents => 'Torrents';
  @override
  String get torrentDuplicateTitle => 'Torrent already exists';
  @override
  String get torrentDuplicateHint =>
      'Merge trackers and sources with this torrent? The download status, destination and existing files are kept.';
  @override
  String get torrentMerge => 'Merge';
  @override
  String get torrentReveal => 'Show in list';
  @override
  String torrentSaved(String name) => 'Saved: $name';
  @override
  String get torrentCopyMagnet => 'Copy magnet link';
  @override
  String get torrentAddMagnet => 'Add magnet link';
  @override
  String get torrentDefaultApps => 'Choose Windows defaults';
  @override
  String get torrentDefaultAppsHint =>
      'Open .torrent files and magnet links with CB File Hub.';
  @override
  String get torrentOrganize => 'Organize torrent files';
  @override
  String get torrentOrganizeRun => 'Organize';
  @override
  String get torrentStorageLocation => '.torrent files';
  @override
  String get torrentStorageInPlace => 'Kept where they were found';
  @override
  String get torrentChangeFolder => 'Change folder';
  @override
  String torrentStorageMode(String mode) =>
      const {
        'index': 'Keep in place',
        'copy': 'Copy into folder',
        'move': 'Move into folder',
      }[mode] ??
      mode;
  @override
  String get torrentSubtitle => 'One library, wherever your files live.';
  @override
  String get torrentStorage => 'Torrent storage folder';
  @override
  String get torrentStorageHint =>
      'Copy and Move gather .torrent files into one folder. Move removes originals after you confirm.';
  @override
  String get torrentMoveConfirmTitle => 'Move torrents and clean sources?';
  @override
  String torrentMoveConfirmHint(int count) =>
      '$count source .torrent files are listed below. Each original is removed only after its stored copy is verified. Downloaded content and other source files are kept. Future imports will use Move mode.';
  @override
  String get torrentMoveConfirm => 'Confirm Move and cleanup';
  @override
  String get torrentImport => 'Import .torrent';
  @override
  String get qbittorrentImport => 'Import from qBittorrent';
  @override
  String get qbittorrentImportHint =>
      'Find Windows BT_backup folders automatically, or choose a portable profile. Torrent metainfo and .fastresume backups are saved to your chosen folder. Entries missing .torrent are imported as magnets; metadata is fetched when you choose to download.';
  @override
  String get qbittorrentChooseSource => 'Choose BT_backup';
  @override
  String get qbittorrentRemoveSources =>
      'Remove torrents from qBittorrent after import';
  @override
  String get qbittorrentRemoveHint =>
      'Clean the matching .torrent and .fastresume files directly. Close qBittorrent first; downloaded content is kept.';
  @override
  String get qbittorrentConfirmTitle =>
      'Remove these torrents from qBittorrent?';
  @override
  String qbittorrentConfirmHint(int count) =>
      'Clean only the $count source files below after the torrent or magnet and resume backup are stored and verified in CB File Hub. Downloaded content and other files are kept. qBittorrent must be closed.';
  @override
  String get qbittorrentConfirm => 'Confirm import and cleanup';
  @override
  String qbittorrentFound(int torrents, int files) =>
      '$torrents torrents found · $files source files';
  @override
  String qbittorrentProgress(int completed, int total) =>
      'Importing $completed / $total torrents';
  @override
  String qbittorrentResult(int stored, int cleaned, int failed) =>
      'Stored: $stored · Sources cleaned: $cleaned · Failed: $failed';
  @override
  String qbittorrentProblem(String problem) =>
      const {
        'running':
            'Close qBittorrent completely and try again. Uncheck source cleanup to copy while qBittorrent is running.',
        'sqlite':
            'This profile contains torrents.db. Cleaning BT_backup cannot remove SQLite entries, so sources were kept. Choose a Fastresume profile.',
        'changed':
            'A source changed after preview. Sources were kept; reload the list.',
        'destination':
            'Choose torrent storage outside the source BT_backup folder.',
        'missingMetainfo':
            'No .torrent file or valid indexed metainfo was found. The qBittorrent .fastresume is kept.',
        'noSources':
            'No BT_backup folder found. Choose the qBittorrent data folder.',
      }[problem] ??
      problem;
  @override
  String get torrentScanFolder => 'Scan folder';
  @override
  String get torrentScanSystem => 'Scan all local drives';
  @override
  String get torrentAutoImport =>
      'Automatically import source folders every 5 minutes';
  @override
  String get torrentSources => 'Import sources';
  @override
  String get torrentEngine => 'Choose aria2c executable';
  @override
  String get torrentDownload => 'Download to…';
  @override
  String get torrentPause => 'Pause';
  @override
  String get torrentResume => 'Resume';
  @override
  String get torrentStop => 'Stop download';
  @override
  String get torrentGroup => 'Group';
  @override
  String get torrentRemove => 'Remove from index';
  @override
  String get torrentRemoveHint =>
      'The download will stop. Torrent metainfo, originals and downloaded files will remain on disk. A future scan can import it again.';
  @override
  String get torrentEmpty =>
      'No torrents found. Import files or scan a folder to begin.';
  @override
  String get torrentScanHint =>
      'Scans .torrent files on all mounted local drives, including torrent client backups. Files are grouped by content and deduplicated. Existing client download locations and sessions are not imported.';
  @override
  String get torrentScanLog => 'Open scan error log';
  @override
  String get torrentNoStorage => 'No folder chosen';
  @override
  String get torrentOpenFolder => 'Open download folder';
  @override
  String get torrentDesktopOnly =>
      'Torrent downloads require desktop aria2. Indexing is available on accessible local folders.';
  @override
  String get torrentFiles => 'Files in torrent';
  @override
  String torrentFilesSummary(int count, String size) => '$count files · $size';
  @override
  String get torrentFilesSelectHint => 'Select one torrent to see its files.';
  @override
  String get torrentFilesLoading => 'Reading the file list…';
  @override
  String get torrentToggleFiles => 'File list';
  @override
  String get torrentMetadataMissing =>
      'The name and file list of this magnet link have not been fetched yet.';
  @override
  String get torrentFetchMetadata => 'Fetch file list';
  @override
  String get torrentFetchingMetadata =>
      'Fetching the name and file list from peers…';
  @override
  String get torrentMetadataFailed => 'Could not fetch the file list';
  @override
  String get torrentFetchMagnetMetadata =>
      'Fetch the file list of added magnet links right away';
  @override
  String get torrentFetchMagnetMetadataHint =>
      'Gets names and the file list only; no content is downloaded.';
  @override
  String torrentStatus(String status) =>
      const {
        'library': 'Library',
        'active': 'Downloading',
        'waiting': 'Queued',
        'paused': 'Paused',
        'complete': 'Completed',
        'error': 'Failed',
      }[status] ??
      status;
  @override
  String torrentCategory(String category) =>
      const {
        'video': 'Video',
        'audio': 'Audio',
        'documents': 'Documents',
        'other': 'Other',
      }[category] ??
      category;
  @override
  String torrentScanSummary(
    int visited,
    int imported,
    int duplicates,
    int failed,
  ) =>
      '$visited torrents checked · $imported imported · $duplicates duplicates · $failed errors';
  @override
  String get torrentFilesPerPage => 'Files per page';
  @override
  String torrentPageSummary(int first, int last, int total) =>
      '$first–$last of $total torrents';
  @override
  String get galleryNsfwLabel => 'NSFW content';
  @override
  String get galleryNsfwDescription =>
      'Keep this collection’s images and video previews off Home.';

  @override
  String get homeSubtitle => 'Your folders, photos and videos, close at hand.';
  @override
  String get homeRecentFolders => 'Pick up where you left off';

  @override
  String get showRecentFoldersOnHome => 'Show recent folders on Home';

  @override
  String get defaultFileManagerOnboardingTitle =>
      'Make CB File Hub your folder opener';

  @override
  String get defaultFileManagerOnboardingDescription =>
      'Open folders directly in CB File Hub. You can change this later in Settings.';

  @override
  String get defaultFileManagerOnboardingLater => 'Not now';

  @override
  String get defaultFileManager => 'Default file manager';
  @override
  String get defaultFileManagerUnavailable =>
      'Explorer redirection is available in the EXE/MSI edition. This Windows package does not support it.';

  @override
  String get defaultFileManagerDescription =>
      'Use CB File Hub when the system opens folders. System file selection dialogs and actions that explicitly open another file manager may stay unchanged.';

  @override
  String get defaultFileManagerWindowsDescription =>
      'Open folders, drives and Win+E in CB File Hub. You can restore the previous configuration. System file selection dialogs stay unchanged.';

  @override
  String get defaultFileManagerSet => 'Set as default for folders';

  @override
  String get defaultFileManagerRestore => 'Restore previous default';

  @override
  String get defaultFileManagerActive =>
      'CB File Hub is the default folder opener.';

  @override
  String get defaultFileManagerInactive =>
      'CB File Hub is not the default folder opener.';

  @override
  String get defaultFileManagerPartial =>
      'Only part of the registration is active. Restore before enabling again.';

  @override
  String get defaultFileManagerFailed =>
      'Could not update or read the default folder application.';

  @override
  String get defaultFileManagerRefresh => 'Refresh status';

  @override
  String get folderOpenFailed => 'Could not open these folders:';

  @override
  String get showRecentFoldersOnHomeDescription =>
      'Show the “Pick up where you left off” section. Turn off to hide recent folder names and paths. History is retained.';

  @override
  String get homePrivacySaveFailed =>
      'Could not save the Home privacy setting. Please try again.';
  @override
  String get homeRecentEmpty =>
      'Folders you visit will appear here. Open a folder to get started.';
  @override
  String get homeRecentUnavailable => 'Recent folders could not be loaded.';
  @override
  String get homePhotosSubtitle =>
      'A little inspiration from your photo collection.';
  @override
  String get homeVideosSubtitle => 'Your video collection, ready to explore.';
  @override
  String get homePinnedEmpty =>
      'Pin your favorite folders from the file browser for quick access.';

  @override
  String get sshDisplayName => 'Name';
  @override
  String get sshRequired => 'This field is required.';
  @override
  String get sshInvalidHost =>
      'Enter a hostname or IP address without a URL or path.';
  @override
  String get sshInvalidPort => 'Enter a port from 1 to 65535.';

  @override
  String get sshWorkspace => 'SSH workspace';
  @override
  String get pcLinkTitle => 'Computer (PC Link)';
  @override
  String get pcLinkSearching => 'Looking for a PC…';
  @override
  String get pcLinkNotFound =>
      'No computer found. On the PC, turn on Settings › PC Link in CB File Hub, then plug in the USB cable or turn on Wi‑Fi sharing.';
  @override
  String get pcLinkEnterPin => 'Enter the PIN shown on the PC';
  @override
  String get pcLinkWrongPin => 'Wrong PIN';
  @override
  String get pcLinkLocked =>
      'Too many wrong PINs. Wait 30 seconds and try again.';
  @override
  String get pcLinkConnectFailed => 'Could not connect to the PC';
  @override
  String get pcLinkSettingsTitle => 'PC Link (Quest and Android)';
  @override
  String get pcLinkDescription =>
      'Share folders with a Meta Quest or Android device, like a PC client for a VR video player. Over USB the device needs developer mode with USB debugging allowed; over Wi‑Fi it only needs the same network. Shared folders are read-only.';
  @override
  String get pcLinkEnable => 'Share folders';
  @override
  String get pcLinkSharedFolders => 'Shared folders';
  @override
  String get pcLinkNoFolders => 'No folders shared yet.';
  @override
  String get pcLinkAddFolder => 'Add folder';
  @override
  String get pcLinkPin => 'PIN';
  @override
  String get pcLinkNewPin => 'New PIN';
  @override
  String get pcLinkAdbMissing =>
      'adb was not found. Install Android SDK Platform-Tools, or add the folder that contains adb to PATH.';
  @override
  String get pcLinkDevices => 'Devices';
  @override
  String get pcLinkNoDevices =>
      'No device connected. Plug in the headset and allow USB debugging.';
  @override
  String get pcLinkDeviceLinked =>
      'Linked: open Network › Computer (PC Link) on the device';
  @override
  String get pcLinkDeviceUnauthorized => 'Allow USB debugging on the device';
  @override
  String get pcLinkViaUsb => 'USB cable';
  @override
  String pcLinkViaWifi(String address) => 'Wi‑Fi · $address';
  @override
  String get pcLinkWifi => 'Also share over Wi‑Fi';
  @override
  String get pcLinkWifiHint =>
      'Devices on the same network find this PC by themselves, without developer mode. Windows may ask to allow network access.';
  @override
  String pcLinkWifiAddresses(String addresses) => 'Reachable at $addresses';
  @override
  String get sshHosts => 'Hosts';
  @override
  String get sshKeys => 'SSH keys';
  @override
  String get sshKnownHosts => 'Trusted hosts';
  @override
  String get sshAddHost => 'Add host';
  @override
  String get sshEditHost => 'Edit host';
  @override
  String get sshGenerateKey => 'Generate Ed25519 key';
  @override
  String get sshImportKey => 'Import private key';
  @override
  String get sshOpenTerminal => 'Open terminal';
  @override
  String get sshBrowseFiles => 'Browse SFTP';
  @override
  String get sshGroup => 'Group';
  @override
  String get sshLastUsed => 'Last used';
  @override
  String get sshAuthMethod => 'Authentication';
  @override
  String get sshPasswordAuth => 'Password';
  @override
  String get sshKeyAuth => 'SSH key';
  @override
  String get sshNoHosts =>
      'Add an SSH host to open a terminal or browse its files.';
  @override
  String get sshNoKeys => 'Import a private key or generate an Ed25519 key.';
  @override
  String get sshNoTrustedHosts =>
      'Host fingerprints appear here after you approve a connection.';
  @override
  String get sshPrivateKey => 'Private key (OpenSSH / PEM)';
  @override
  String get sshPassphrase => 'Key passphrase';
  @override
  String get sshCopyPublicKey => 'Copy public key';
  @override
  String get sshTrustHost => 'Trust this SSH host?';
  @override
  String get sshHostKeyChanged => 'SSH host key changed';
  @override
  String get sshVerifyFingerprint =>
      'Verify this fingerprint with the server administrator before trusting it.';
  @override
  String get sshTrustAndConnect => 'Trust and connect';
  @override
  String get sshForgetHost => 'Forget trusted host';
  @override
  String get sshDeleteConfirm => 'Remove this saved item?';
  @override
  String get sshKeyInUse =>
      'Change the authentication of hosts using this key before deleting it.';
  @override
  String get sshConnecting => 'Connecting…';
  @override
  String get sshDisconnected => 'Session disconnected';
  @override
  String get sshReconnect => 'Reconnect';
  @override
  String get sshFileTransfer => 'File transfer';
  @override
  String get sshChooseHost => 'Choose a host';
  @override
  String get sshChooseHostHint =>
      'Choose a saved SSH host to browse its files over SFTP.';
  @override
  String get sshUploadToServer => 'Upload to server';
  @override
  String get sshDownloadToComputer => 'Download to this computer';
  @override
  String get sshTransferCancelled => 'Transfer cancelled';
  @override
  String get sshTransferConflictTitle => 'These items already exist';
  @override
  String get sshTransferReplace => 'Replace';
  @override
  String get sshTransferSkip => 'Skip';
  @override
  String get sshTransferPickFolder => 'Open a destination folder first';
  @override
  String get sshTransferInvalidName => 'Name is not allowed on this computer';
  @override
  String get sshTransferLinkSkipped => 'Linked folder skipped';
  @override
  String get sshTransferTypeConflict =>
      'A file and a folder have the same name';
  @override
  String get sshTransferCaseConflict =>
      'Another item has the same name in different letter case';
  @override
  String get sshTransferExists =>
      'An item with this name already exists in the destination';
  @override
  String get sshPasteInvalidTarget =>
      'Open a different destination folder, then paste';
  @override
  String sshClipboardHint(int count) => count == 1
      ? '1 item ready. Open the destination folder, then choose Paste.'
      : '$count items ready. Open the destination folder, then choose Paste.';
  @override
  String sshRemoteDeleteConfirm(int count) => count == 1
      ? 'Permanently delete 1 item on the server? This cannot be undone.'
      : 'Permanently delete $count items on the server? This cannot be undone.';
  @override
  String get sshInvalidFolderName => 'Enter a valid folder name';
  @override
  String sshTransferProgress(int done, int total) =>
      'Transferring $done of $total';
  @override
  String sshTransferComplete(int count) =>
      count == 1 ? '1 file transferred' : '$count files transferred';
  @override
  String sshTransferFailed(int count) => count == 1
      ? '1 item could not be transferred'
      : '$count items could not be transferred';
  @override
  String sshPaneStatus(int total, int selected) => selected == 0
      ? (total == 1 ? '1 item' : '$total items')
      : '$selected of $total selected';
  @override
  String get sshPortForwarding => 'Port forwarding';
  @override
  String get sshAddForward => 'Add forward';
  @override
  String get sshEditForward => 'Edit forward';
  @override
  String get sshNoForwards =>
      'No port forwards yet. Add one to reach a service through an SSH host.';
  @override
  String get sshForwardType => 'Forward type';
  @override
  String get sshForwardLocal => 'Local (-L)';
  @override
  String get sshForwardRemote => 'Remote (-R)';
  @override
  String get sshForwardDynamic => 'Dynamic SOCKS5 (-D)';
  @override
  String get sshForwardVia => 'SSH host';
  @override
  String get sshBindAddress => 'Listen address';
  @override
  String get sshBindPort => 'Listen port';
  @override
  String get sshTargetHost => 'Destination host';
  @override
  String get sshTargetPort => 'Destination port';
  @override
  String get sshForwardLocalHint =>
      'Listens on this computer. Each connection goes to the destination as '
      'the SSH server sees it, so "localhost" means the server itself.';
  @override
  String get sshForwardRemoteHint =>
      'The SSH server listens. Each connection comes back to the destination '
      'as this computer sees it. The server must allow TCP forwarding.';
  @override
  String get sshForwardDynamicHint =>
      'A SOCKS5 proxy on this computer. Apps that use it reach any address '
      'through the SSH server.';
  @override
  String get sshForwardExposedWarning =>
      'This address is reachable from other devices, which can then use the '
      'tunnel. Use 127.0.0.1 to keep it on this computer.';
  @override
  String get sshForwardInvalid =>
      'Choose a host, a listen address and ports from 1 to 65535.';
  @override
  String get sshForwardStart => 'Start';
  @override
  String get sshForwardStop => 'Stop';
  @override
  String get sshForwardStarting => 'Starting…';
  @override
  String get sshForwardRunning => 'Running';
  @override
  String get sshForwardStopped => 'Stopped';
  @override
  String get sshForwardRefused =>
      'The SSH server refused to listen on this address and port.';
  @override
  String sshForwardConnections(int count) =>
      count == 1 ? '1 connection' : '$count connections';
  @override
  String sshForwardViaHost(String name) => 'via $name';
  @override
  String get sshStatusNotConnected => 'Not connected';
  @override
  String get sshStatusTunneling => 'Opening tunnel…';
  @override
  String get sshStatusVerifyingHost => 'Verifying host key…';
  @override
  String get sshStatusAuthenticating => 'Authenticating…';
  @override
  String get sshStatusFailed => 'Connection failed';
  @override
  String get sshStatusAuthFailed => 'Authentication failed';
  @override
  String get sshClearTerminal => 'Clear terminal';
  @override
  String get sshCopyLink => 'Copy SSH link';
  @override
  String get sshCopyCommand => 'Copy SSH command';
  @override
  String get sshCopiedCommandWithKey =>
      'Copied command with private key. Paste only into a trusted terminal.';
  @override
  String get sshCommandProxyUnsupported =>
      'App proxies cannot yet be exported as standalone SSH commands.';
  @override
  String get sshVaultHint =>
      'Passwords and private keys are saved in secure storage on this device.';
  @override
  String get ftpSecurity => 'Connection security';
  @override
  String get ftpPlain => 'FTP (unencrypted)';
  @override
  String get ftpExplicitTls => 'FTPS — Explicit TLS (21)';
  @override
  String get ftpImplicitTls => 'FTPS — Implicit TLS (990)';

  @override
  String get appTitle => 'CB File Hub';

  // Common actions
  @override
  String get ok => 'OK';
  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String get delete => 'Delete';
  @override
  String get edit => 'Edit';
  @override
  String get close => 'Close';
  @override
  String get exit => 'Exit';
  @override
  String get search => 'Search';
  @override
  String get all => 'All';
  @override
  String get settings => 'Settings';

  @override
  String get moreOptions => 'More options';
  @override
  String get thirdPartyApps => 'Third-party apps';
  @override
  String get configureContextMenu => 'Configure context menu';
  @override
  String get contextMenuLayout => 'Context menu layout';
  @override
  String get contextMenuLayoutDescription =>
      'Reorder or hide commands shown when you right-click';
  @override
  String get contextMenuLayoutHint =>
      'Drag commands to reorder them. Hidden commands remain available here.';
  @override
  String get contextMenuForFiles => 'Files';
  @override
  String get contextMenuForFolders => 'Folders';
  @override
  String get contextMenuForMultipleItems => 'Multiple items';
  @override
  String get resetContextMenuLayout => 'Reset layout';
  @override
  String get contextMenuLayoutReset => 'Context menu layout was reset';

  // File operations
  @override
  String get copy => 'Copy';
  @override
  String get cut => 'Cut';
  @override
  String get move => 'Move';
  @override
  String get rename => 'Rename';
  @override
  String get newFolder => 'New Folder';
  @override
  String get properties => 'Properties';
  @override
  String get openWith => 'Open with';
  @override
  String get chooseDefaultApp => 'Choose default app';

  @override
  String get useSelectedAppAsVideoDefault =>
      'Use the selected app by default for videos in CB File Hub';
  @override
  String get applicationsLoadError => 'Could not load applications.';
  @override
  String get noApplicationsFound => 'No applications found for this file type.';
  @override
  String get setCoolBirdAsDefaultForVideos =>
      'Set CB File Hub as default for video files';
  @override
  String get setCoolBirdAsDefaultForVideosAndroidHint =>
      'Opening Settings. In "Open by default", enable CB File Hub for video files.';
  @override
  String get setCoolBirdAsDefaultForArchives =>
      'Set CB File Hub as default for archive files';
  @override
  String get setCoolBirdAsDefaultForArchivesSuccess =>
      'CB File Hub is now the default for archive files.';
  @override
  String get setCoolBirdAsDefaultForArchivesFailed =>
      'Could not set CB File Hub as the default for archive files.';
  @override
  String get openFolder => 'Open Folder';
  @override
  String get openFile => 'Open File';
  @override
  String get viewImage => 'View Image';
  @override
  String get open => 'Open';
  @override
  String get pasteHere => 'Paste Here';
  @override
  String get manage => 'Manage';

  @override
  String get manageTags => 'Manage Tags';
  @override
  String get moveToTrash => 'Move to Trash';

  @override
  String get errorAccessingDirectory => 'Error accessing directory';
  @override
  String errorAccessingDirectoryWithError(String error) =>
      'Error accessing directory: $error';
  @override
  String accessDeniedAdminMessage(String path) =>
      'Access denied: Administrator privileges required to access $path';
  @override
  String directoryDoesNotExist(String path) =>
      'Directory does not exist: $path';

  // Action bar tooltips
  @override
  String get searchTooltip => 'Search';

  @override
  String get sortByTooltip => 'Sort by';

  @override
  String get refreshTooltip => 'Refresh';

  @override
  String get moreOptionsTooltip => 'More options';

  @override
  String get adjustGridSizeTooltip => 'Adjust item size';

  @override
  String get columnSettingsTooltip => 'Column settings';

  @override
  String get viewModeTooltip => 'View mode';

  // Dialog titles
  @override
  String get adjustGridSizeTitle => 'Adjust Item Size';

  @override
  String get columnVisibilityTitle => 'Customize Column Display';

  // Button labels
  @override
  String get apply => 'APPLY';

  // Sort options
  @override
  String get sortNameAsc => 'Name (A → Z)';

  @override
  String get sortNameDesc => 'Name (Z → A)';

  @override
  String get sortDateModifiedOldest => 'Date Modified (Oldest First)';

  @override
  String get sortDateModifiedNewest => 'Date Modified (Newest First)';

  @override
  String get sortDateCreatedOldest => 'Date Created (Oldest First)';

  @override
  String get sortDateCreatedNewest => 'Date Created (Newest First)';

  @override
  String get sortSizeSmallest => 'Size (Smallest First)';

  @override
  String get sortSizeLargest => 'Size (Largest First)';

  @override
  String get sortTypeAsc => 'File Type (A → Z)';

  @override
  String get sortTypeDesc => 'File Type (Z → A)';

  @override
  String get sortExtensionAsc => 'Extension (A → Z)';

  @override
  String get sortExtensionDesc => 'Extension (Z → A)';

  @override
  String get sortAttributesAsc => 'Attributes (A → Z)';

  @override
  String get sortAttributesDesc => 'Attributes (Z → A)';

  @override
  String get sortDateAccessedOldest => 'Date Accessed (Oldest First)';

  @override
  String get sortDateAccessedNewest => 'Date Accessed (Newest First)';

  @override
  String get sortPathAsc => 'Path (A → Z)';

  @override
  String get sortPathDesc => 'Path (Z → A)';

  // View modes
  @override
  String get viewModeList => 'List';

  @override
  String get viewModeGrid => 'Grid';

  @override
  String get viewModeDetails => 'Details';

  @override
  String get viewModeGridPreview => 'Grid + Preview';

  @override
  String get viewModeColumns => 'Columns';

  @override
  String get viewModeTree => 'Tree';

  @override
  String get viewModeTiles => 'Tiles';

  @override
  String get defaultViewMode => 'Default view mode';

  @override
  String get folderViewModePreference => 'View mode for uncustomized folders';
  @override
  String get folderViewModePreferenceDescription =>
      'For folders without a saved view mode: use Grid for photo/video-only folders, or inherit the parent. Falls back to the default view mode.';
  @override
  String get folderViewModeMediaGrid => 'Grid for photos and videos';
  @override
  String get folderViewModeInheritParent => 'Follow parent folder';

  @override
  String get defaultViewModeDescription =>
      'Used for folders without their own saved view mode';

  @override
  String get propertiesAndTags => 'Properties & tags';
  @override
  String get showPropertiesPane => 'Show properties and tags';
  @override
  String get hidePropertiesPane => 'Collapse properties and tags';
  @override
  String get propertiesSelectFile =>
      'Select a file to view its properties and tags.';
  @override
  String get propertiesFilesOnly => 'Tags apply only to selected files.';
  @override
  String get propertiesTagFailure => 'Some files could not be updated';
  @override
  String get propertiesResize => 'Resize properties panel';
  @override
  String get propertiesTagHint => 'Tag name or parent:child';

  @override
  String get previewPaneTitle => 'Preview';

  @override
  String get dragFilePane => 'Drag to dock beside another pane';

  @override
  String get resetFilePaneLayout => 'Restore default pane layout';

  @override
  String get previewSelectFile => 'Select a file to preview';

  @override
  String get previewNotSupported => 'Preview not available for this file type';

  @override
  String get archiveSectionTitle => 'Archive';

  @override
  String get archiveBrowseTitle => 'Browse contents';

  @override
  String get archiveExtractHere => 'Extract here';

  @override
  String get archiveExtractTo => 'Extract to…';

  @override
  String get archiveExtractToTitle => 'Choose extraction folder';

  @override
  String get archiveExtractAll => 'Extract all';

  @override
  String get archiveExtracting => 'Extracting archive…';

  @override
  String get archiveExtractComplete => 'Archive extracted';

  @override
  String archiveExtractFailed(String error) => 'Extraction failed: $error';

  @override
  String get archiveEmpty => 'This archive is empty';

  @override
  String archivePreviewSummary(int count) => '$count item(s)';

  @override
  String archivePreviewMore(int count) => '… and $count more';

  @override
  String get previewUnavailable => 'Preview not available';

  @override
  String get previewTextTruncated => 'Showing partial content';

  @override
  String get previewTextTooLarge => 'File is too large to preview';

  @override
  String get showPreview => 'Show preview';

  @override
  String get hidePreview => 'Hide preview';

  // Column names
  @override
  String get columnName => 'Name';

  @override
  String get columnSize => 'Size';

  @override
  String get columnType => 'Type';

  @override
  String get columnDateModified => 'Date Modified';

  @override
  String get columnDateCreated => 'Date Created';

  @override
  String get columnAttributes => 'Attributes';

  @override
  String get columnDateAccessed => 'Date Accessed';

  @override
  String get columnExtension => 'Extension';

  @override
  String get columnPath => 'Path';

  @override
  String get columnTags => 'Tags';

  @override
  String get columnDimensions => 'Dimensions';

  @override
  String get columnDuration => 'Duration';

  @override
  String get columnItemCount => 'Item Count';

  // Column descriptions
  @override
  String get columnSizeDescription => 'Display file size';

  @override
  String get columnTypeDescription => 'Display file type (PDF, Word, etc.)';

  @override
  String get columnDateModifiedDescription =>
      'Display date and time file was modified';

  @override
  String get columnDateCreatedDescription =>
      'Display date and time file was created';

  @override
  String get columnAttributesDescription =>
      'Display file attributes (read/write permissions)';

  @override
  String get columnDateAccessedDescription =>
      'Display date and time file was last accessed';

  @override
  String get columnExtensionDescription =>
      'Display file extension (e.g. .mp4, .docx)';

  @override
  String get columnPathDescription => 'Display relative file path';

  @override
  String get columnTagsDescription => 'Display file tags';

  @override
  String get columnDimensionsDescription =>
      'Display image/video dimensions (width x height)';

  @override
  String get columnDurationDescription =>
      'Display media duration for video/audio files';

  @override
  String get columnItemCountDescription =>
      'Display number of items inside folders';

  @override
  String get columnParentFolder => 'Folder';

  @override
  String get columnPermissions => 'Permissions';

  @override
  String get columnParentFolderDescription =>
      'Show the folder that contains the item';

  @override
  String get columnPermissionsDescription =>
      'Show read/write/execute permissions (rwx)';

  @override
  String get columnResetLayout => 'Reset column order and widths';

  // Column chooser
  @override
  String get columnChooserSubtitle =>
      'Tick the columns to show. Drag shown columns to reorder them.';

  @override
  String get columnChooserSearchHint => 'Search columns';

  @override
  String get columnChooserAvailable => 'Available columns';

  @override
  String columnChooserShown(int count) => 'Shown ($count)';

  @override
  String get columnChooserBasicGroup => 'Basic';

  @override
  String get columnChooserCollectionGroup => 'This collection';

  @override
  String get columnChooserSystemGroup => 'Windows properties';

  @override
  String get columnChooserSystemNote =>
      'Shown after the basic columns; sorting by them is not supported yet.';

  @override
  String get columnChooserLoadingSystem => 'Loading Windows properties…';

  @override
  String get columnChooserNoMatch => 'No matching columns';

  @override
  String get columnChooserAlwaysShown => 'Always shown';

  @override
  String get columnChooserHide => 'Hide column';

  // Column visibility dialog
  @override
  String get columnVisibilityInstructions =>
      'Select the columns you want to display in details view. The "Name" column is always displayed and cannot be disabled. '
      'Drag a column header to move it, drag its edge to resize it, and click it to sort.';

  // List field visibility
  @override
  String get listFieldVisibilityTitle => 'Customize List Fields';

  @override
  String get listFieldVisibilityInstructions =>
      'Select the fields you want to display in list view.';

  // Metadata format strings
  @override
  String dimensionsFormat(int width, int height) => '$width \u00D7 $height';

  @override
  String itemCountFormat(int count) => '$count items';

  // Grid size dialog
  @override
  String gridSizeLabel(int count) => 'Item size level: $count';

  @override
  String get gridSizeInstructions => 'Move the slider to adjust the item size';

  // More options menu
  @override
  String get selectMultipleFiles => 'Select multiple files';

  @override
  String get selectMultipleTags => 'Select multiple tags';

  @override
  String get viewImageGallery => 'View image gallery';

  @override
  String get viewVideoGallery => 'View video gallery';

  // Navigation
  @override
  String get home => 'Home';
  @override
  String get back => 'Back';
  @override
  String get forward => 'Forward';
  @override
  String get refresh => 'Refresh';
  @override
  String get parentFolder => 'Parent Folder';
  @override
  String get local => 'Local';
  @override
  String get networks => 'Networks';

  // File types
  @override
  String get image => 'Image';
  @override
  String get video => 'Video';
  @override
  String get audio => 'Audio';
  @override
  String get document => 'Document';
  @override
  String get folder => 'Folder';
  @override
  String get file => 'File';

  // File type labels
  @override
  String get fileTypeGeneric => 'File';
  @override
  String get fileTypeJpeg => 'JPEG Image';
  @override
  String get fileTypePng => 'PNG Image';
  @override
  String get fileTypeGif => 'GIF Image';
  @override
  String get fileTypeBmp => 'BMP Image';
  @override
  String get fileTypeTiff => 'TIFF Image';
  @override
  String get fileTypeWebp => 'WebP Image';
  @override
  String get fileTypeSvg => 'SVG Image';
  @override
  String get fileTypeMp4 => 'MP4 Video';
  @override
  String get fileTypeAvi => 'AVI Video';
  @override
  String get fileTypeMov => 'MOV Video';
  @override
  String get fileTypeWmv => 'WMV Video';
  @override
  String get fileTypeFlv => 'FLV Video';
  @override
  String get fileTypeMkv => 'MKV Video';
  @override
  String get fileTypeMp3 => 'MP3 Audio';
  @override
  String get fileTypeWav => 'WAV Audio';
  @override
  String get fileTypeAac => 'AAC Audio';
  @override
  String get fileTypeFlac => 'FLAC Audio';
  @override
  String get fileTypeOgg => 'OGG Audio';
  @override
  String get fileTypePdf => 'PDF Document';
  @override
  String get fileTypeWord => 'Word Document';
  @override
  String get fileTypeExcel => 'Excel Spreadsheet';
  @override
  String get fileTypePowerPoint => 'PowerPoint Presentation';
  @override
  String get fileTypeTxt => 'Text File';
  @override
  String get fileTypeRtf => 'RTF Document';
  @override
  String get fileTypeZip => 'ZIP Archive';
  @override
  String get fileTypeRar => 'RAR Archive';
  @override
  String get fileType7z => '7Z Archive';
  @override
  String fileTypeWithExtension(String extension) => '$extension File';

  // File template type names
  @override
  String get fileTypeMarkdown => 'Markdown';
  @override
  String get fileTypeJson => 'JSON File';
  @override
  String get fileTypeHtml => 'HTML Document';
  @override
  String get fileTypeCss => 'CSS Stylesheet';
  @override
  String get fileTypeDart => 'Dart File';
  @override
  String get fileTypePython => 'Python Script';
  @override
  String get fileTypeJavaScript => 'JavaScript';
  @override
  String get fileTypeTypeScript => 'TypeScript';
  @override
  String get fileTypeJava => 'Java File';
  @override
  String get fileTypeCpp => 'C++ File';
  @override
  String get fileTypeC => 'C File';
  @override
  String get fileTypeGo => 'Go File';
  @override
  String get fileTypeRust => 'Rust File';
  @override
  String get fileTypeXml => 'XML File';
  @override
  String get fileTypeYaml => 'YAML File';
  @override
  String get fileTypeShell => 'Shell Script';
  @override
  String get fileTypeCsv => 'CSV Spreadsheet';
  @override
  String get fileTypeLibreDoc => 'LibreOffice Document';
  @override
  String get fileTypeLibreSheet => 'LibreOffice Spreadsheet';
  @override
  String get fileTypeLibrePresentation => 'LibreOffice Presentation';
  @override
  String get fileTypeLibreDraw => 'LibreOffice Drawing';
  @override
  String get fileTypeLibreChart => 'LibreOffice Chart';
  @override
  String get fileTypeLibreFormula => 'LibreOffice Formula';
  @override
  String get fileTypeWpsDoc => 'WPS Document';
  @override
  String get fileTypeWpsSheet => 'WPS Spreadsheet';
  @override
  String get fileTypeWpsPresentation => 'WPS Presentation';
  @override
  String get fileTypeGoogleDoc => 'Google Doc';
  @override
  String get fileTypeGoogleSheet => 'Google Sheet';
  @override
  String get fileTypeGoogleSlides => 'Google Slides';
  @override
  String get fileTypeTar => 'TAR Archive';
  @override
  String get fileTypeGzip => 'GZIP Archive';

  // Settings
  @override
  String get language => 'Language';
  @override
  String get theme => 'Theme';
  @override
  String get darkMode => 'Dark Mode';
  @override
  String get lightMode => 'Light Mode';
  @override
  String get systemMode => 'System Mode';
  @override
  String get selectLanguage => 'Select the language you want to use';
  @override
  String get selectTheme => 'Choose the display theme for the app';
  @override
  String get selectThumbnailPosition =>
      'Choose the video thumbnail extraction position';
  @override
  String get systemThemeDescription => 'Follow the system theme settings';
  @override
  String get lightThemeDescription => 'Light interface for all screens';
  @override
  String get darkThemeDescription => 'Dark interface for all screens';
  @override
  String get themeOnboardingTitle => 'Choose your theme';
  @override
  String get themeOnboardingDescription =>
      'Pick your default appearance before entering the app.';
  @override
  String get themeOnboardingLightLabel => 'Light';
  @override
  String get themeOnboardingDarkLabel => 'Dark';
  @override
  String get themeOnboardingMoreThemesMessage =>
      'More themes are available in Settings.';
  @override
  String get themeOnboardingContinue => 'Continue';
  @override
  String get accentColor => 'Accent color';
  @override
  String currentAccentColor(String name) => 'Current accent: $name';
  @override
  String get fontColor => 'Font color';
  @override
  String currentFontColor(String name) => 'Current font color: $name';
  @override
  String get uiFont => 'Font family';
  @override
  String currentUiFont(String name) => 'Current font: $name';
  @override
  String get uiFontUnicodeHint =>
      'Free Unicode fonts (Vietnamese + Latin Extended). Extra fonts download once and cache locally.';
  @override
  String get backdropMode => 'Backdrop mode';
  @override
  String get backdropModeDynamic => 'Dynamic';
  @override
  String get backdropModeWallpaper => 'Wallpaper';
  @override
  String get backdropModeDynamicDescription =>
      'Using system dynamic acrylic backdrop.';
  @override
  String get backdropModeWallpaperDescription =>
      'Using system wallpaper as backdrop.';
  @override
  String get noSystemWallpaperDetected => 'No system wallpaper detected';
  @override
  String get customBackdropImage => 'Custom';
  @override
  String get backdropImageNotFound => 'Image not found';
  @override
  String get backdropModeGlass => 'Glass';
  @override
  String get backdropModeGlassDescription =>
      'See the desktop and windows behind the app through macOS glass.';
  @override
  String get desktopGlassStrength => 'Glass transparency';
  @override
  String desktopGlassStrengthDescription(int percentage) =>
      'Reveal more background while keeping a protective tint behind text ($percentage%).';
  @override
  String get desktopGlassBlur => 'Glass background blur';
  @override
  String desktopGlassBlurDescription(int percentage) =>
      'Soften wallpaper and content behind glass surfaces ($percentage%).';
  @override
  String get desktopAcrylicStrength => 'Acrylic transparency';
  @override
  String desktopAcrylicStrengthDescription(int percentage) =>
      'Lower for a more opaque background; 0% is solid ($percentage%).';
  @override
  String get vietnameseLanguage => 'Vietnamese';
  @override
  String get englishLanguage => 'English';
  @override
  String get turkishLanguage => 'Turkish';
  @override
  String get chineseLanguage => 'Chinese (Simplified)';
  @override
  String get languageOnboardingTitle => 'Choose your language';
  @override
  String get languageOnboardingDescription =>
      'Pick the language CB File Hub uses. You can change it later in Settings.';

  // Messages
  @override
  String get fileDeleteConfirmation =>
      'Are you sure you want to delete this file?';
  @override
  String get folderDeleteConfirmation =>
      'Are you sure you want to delete this folder and all its contents?';
  @override
  String get fileDeleteSuccess => 'File deleted successfully';
  @override
  String get folderDeleteSuccess => 'Folder deleted successfully';
  @override
  String get operationFailed => 'Operation failed';
  @override
  String get failedToCreateAlbum => 'Failed to create album';
  @override
  String get failedToUpdateAlbum => 'Failed to update album';

  // Tags
  @override
  String get tags => 'Tags';
  @override
  String get addTag => 'Add Tag';
  @override
  String get removeTag => 'Remove Tag';
  @override
  String get tagListRefreshing => 'Refreshing tag list...';
  @override
  String get tagManagement => 'Tag Management';
  @override
  String get parentTagLabel => 'Parent';
  @override
  String get childTagInputHint => 'Type child tag…';
  @override
  String get copyTags => 'Copy tags';
  @override
  String exitTagScope(String parent) => 'Leave "$parent"';
  @override
  String childTagHint(String parent) => 'New tag inside "$parent"...';
  @override
  String addingUnderTag(String parent) =>
      'Adding children to "$parent". Esc leaves this parent.';
  @override
  String get tagInputHelp =>
      'Type a parent tag, then press ":" or → to enter a child inside its chip.';
  @override
  String get tagSuggestionsLabel => 'Suggested tags';
  @override
  String childTagCount(int count) =>
      '$count ${count == 1 ? 'child' : 'children'}';
  @override
  String deleteTagConfirmation(String tag) => 'Delete tag "$tag"?';
  @override
  String get tagDeleteConfirmationText =>
      'This will remove the tag from all files. This action cannot be undone.';
  @override
  String tagDeleted(String tag) => 'Tag "$tag" deleted successfully';
  @override
  String errorDeletingTag(String error) => 'Error deleting tag: $error';
  @override
  String chooseTagColor(String tag) => 'Choose Color for "$tag"';
  @override
  String tagColorUpdated(String tag) => 'Color for tag "$tag" has been updated';
  @override
  String get allTags => 'All Tags';
  @override
  String get filesWithTag => 'Files with tag "%s"';
  @override
  String get tagsInDirectory => 'Tags in "%s"';
  @override
  String get aboutTags => 'About Tag Management';
  @override
  String get aboutTagsTitle => 'Introduction to tag management:';
  @override
  String get aboutTagsDescription =>
      'Tags help you organize files by adding custom labels. '
      'You can add or remove tags from files, and find all files with specific tags.';
  @override
  String get aboutTagsScreenDescription =>
      '• All tags in your library\n'
      '• Files tagged with selected tag\n'
      '• Options to delete tags';
  @override
  String get deleteTag => 'Delete this tag from all files';
  @override
  String get deleteAlbum => 'Delete Album';

  // Tag Management Screen
  @override
  String get tagManagementTitle => 'Tag Management';
  @override
  String get debugTags => 'Debug Tags';
  @override
  String get searchTags => 'Search';
  @override
  String get searchTagsHint => 'Search tags...';
  @override
  String get createNewTag => 'Create New Tag';
  @override
  String get newTagTooltip => 'Create new tag';
  @override
  String get errorLoadingTags => 'Error loading tags: ';
  @override
  String get noTagsFoundMessage => 'No tags found';
  @override
  String get noTagsFoundDescription =>
      'Create new tags to start organizing files';
  @override
  String get createNewTagButton => 'Create New Tag';
  @override
  String noMatchingTagsMessage(String searchTags) =>
      'No tags match "$searchTags"';
  @override
  String get clearSearch => 'Clear Search';
  @override
  String get tagManagementHeader => 'Tag Management';
  @override
  String get tagsCreated => 'tags created';
  @override
  String get tagManagementDescription =>
      'Tap on a tag to view all files with that tag. Use the buttons on the right to change color or delete tags.';
  @override
  String get sortTags => 'Sort Tags';
  @override
  String get sortByAlphabet => 'By Alphabet';
  @override
  String get sortByPopular => 'By Popular';
  @override
  String get listViewMode => 'List Mode';
  @override
  String get gridViewMode => 'Grid Mode';
  @override
  String get treeViewMode => 'Tree Mode';
  @override
  String get previousPage => 'Previous Page';
  @override
  String get nextPage => 'Next Page';
  @override
  String get page => 'Page';
  @override
  String get firstPage => 'First Page';
  @override
  String get lastPage => 'Last Page';
  @override
  String get clickToViewFiles => 'Tap to view files';
  @override
  String get changeTagColor => 'Change Tag Color';
  @override
  String get deleteTagFromAllFiles => 'Delete this tag from all files';
  @override
  String get openInNewTab => 'Open in New Tab';
  @override
  String get viewFilesWithTag => 'View Files with Tag';
  @override
  String get setThumbnail => 'Set Thumbnail';
  @override
  String get removeThumbnail => 'Remove Thumbnail';
  @override
  String get manageHierarchy => 'Manage Hierarchy';
  @override
  String get renameTag => 'Rename Tag';
  @override
  String tagRenamed(String oldTag, String newTag) =>
      'Tag "$oldTag" renamed to "$newTag"';
  @override
  String get openInSplitView => 'Open in Split View';
  @override
  String get changeColor => 'Change Color';
  @override
  String get noFilesWithTag => 'No files found with this tag';
  @override
  String debugInfo(String tag) => 'Debug info: searching for tag "$tag"';
  @override
  String get backToAllTags => 'Back to All Tags';
  @override
  String get tryAgain => 'Try Again';
  @override
  String get filesWithTagCount => 'files';
  @override
  String get viewDetails => 'View Details';
  @override
  String get openContainingFolder => 'Open Containing Folder';
  @override
  String get editTags => 'Edit Tags';
  @override
  String get newTagTitle => 'Create New Tag';
  @override
  String get enterTagName => 'Enter tag name...';
  @override
  String get tagName => 'Tag name';
  @override
  String get enterNewTagName => 'Enter new tag name...';
  @override
  String tagAlreadyExists(String tagName) => 'Tag "$tagName" already exists';
  @override
  String tagCreatedSuccessfully(String tagName) =>
      'Tag "$tagName" created successfully';
  @override
  String get errorCreatingTag => 'Error creating tag: ';
  @override
  String get tagsSavedSuccessfully => 'Tags saved successfully';
  @override
  String get selectTagToRemove => 'Select a tag to remove:';
  @override
  String get selectFilesToRemoveTags => 'Please select files to remove tags';
  @override
  String get doubleClickToRename => 'Double-click to rename';
  @override
  String get openingFolder => 'Opening folder: ';
  @override
  String get folderNotFound => 'Folder not found: ';
  @override
  String get refreshTags => 'Refresh tags';
  @override
  String tagsRefreshed(int count) => 'Tags refreshed - $count tags loaded';
  @override
  String get tagManagementInfoTitle => 'Tag management info';
  @override
  String get tagManagementInfoDescription =>
      'This screen lets you manage tags for files and folders.\n\n'
      '• View all tags\n'
      '• Search tags\n'
      '• Sort tags by name or popularity\n'
      '• View files assigned to a tag';
  @override
  String removeTagsFromFilesTitle(int count) => 'Remove tags from $count files';
  @override
  String get loadingTags => 'Loading tags...';
  @override
  String get noCommonTagsAcrossSelectedFiles =>
      'There are no common tags across the selected files';
  @override
  String removeTagsSuccess(int removedTagCount, int fileCount) =>
      'Removed $removedTagCount tags from $fileCount files';
  @override
  String removeTagsError(String error) => 'Error removing tags: $error';
  @override
  String batchTagProcessingError(String error) =>
      'Error processing tags: $error';
  @override
  String searchError(String error) => 'Search error: $error';

  // Gallery
  @override
  String get imageGallery => 'Image Gallery';
  @override
  String get videoGallery => 'Video Gallery';

  // Additional translations for database settings
  @override
  String get databaseSettings => 'Database Settings';
  @override
  String get databaseStorage => 'Database Storage';
  @override
  String get useDatabaseStorage => 'Use SQLite Database';
  @override
  String get databaseStorageEnabled =>
      'Using SQLite for efficient local database storage';
  @override
  String get databaseDescription =>
      'Store tags and preferences in a local database';
  @override
  String get jsonStorage => 'Using JSON file for basic storage';
  @override
  String get objectBoxStorage =>
      'Using SQLite for efficient local database storage'; // Legacy

  // Cloud sync
  @override
  String get cloudSync => 'Cloud Sync';
  @override
  String get enableCloudSync => 'Enable Cloud Sync';
  @override
  String get cloudSyncDescription => 'Sync tags and preferences to the cloud';
  @override
  String get syncToCloud => 'Sync to Cloud';
  @override
  String get syncFromCloud => 'Sync from Cloud';
  @override
  String get cloudSyncEnabled =>
      'Tags and preferences will be synced to the cloud';
  @override
  String get cloudSyncDisabled => 'Cloud sync is disabled';
  @override
  String get syncToCloudSuccess => 'Synced to cloud successfully';
  @override
  String get syncToCloudFailed => 'Failed to sync to cloud';
  @override
  String get syncFromCloudSuccess => 'Synced from cloud successfully';
  @override
  String get syncFromCloudFailed => 'Failed to sync from cloud';
  @override
  String get enableDatabaseForCloud =>
      'Enable SQLite database to use cloud sync';
  @override
  String get backupAndSync => 'Backup & Sync';
  @override
  String get chooseCloudSyncFolder => 'Choose sync folder';
  @override
  String get cloudBackupNotFound => 'Cloud backup was not found';
  @override
  String get cloudProvider => 'Cloud service';
  @override
  String get cloudProviderNotConfigured =>
      'Not available in this build (no OAuth client id was compiled in)';
  @override
  String get localSyncFolder => 'Local sync folder';
  @override
  String get localSyncFolderDescription =>
      'Write the archive into a folder your desktop sync app already mirrors';
  @override
  String get openingBrowserToSignIn => 'Opening the browser to sign in...';
  @override
  String connectedAsAccount(String account) => 'Connected as $account';
  @override
  String cloudBackupsStoredIn(String folder) => 'Backups are kept in $folder';
  @override
  String get chooseBackupToRestore => 'Choose a backup to restore';
  @override
  String get noCloudBackupsYet => 'No backup on this drive yet';
  @override
  String get uploadingBackup => 'Uploading backup...';
  @override
  String get downloadingBackup => 'Downloading backup...';
  @override
  String backupUploadedTo(String provider) => 'Backup uploaded to $provider';
  @override
  String get deleteCloudBackupConfirm =>
      'Delete this backup from the cloud drive?';
  @override
  String get connectCloudFirst => 'Connect the cloud service first';
  @override
  String get syncAllClouds => 'Back up to all connected drives';
  @override
  String cloudConnectedCount(int connected, int total) =>
      '$connected of $total drives connected';
  @override
  String get cloudStatusConnected => 'Connected';
  @override
  String get cloudStatusUnavailable => 'Unavailable';
  @override
  String get cloudStatusFailed => 'Failed';
  @override
  String get waitingForSignIn => 'Waiting for sign-in in the browser...';
  @override
  String lastBackupAt(String time) => 'Last backup: $time';
  @override
  String lastBackupFailedAt(String time, String error) =>
      'Backup failed ($time): $error';
  @override
  String get neverBackedUpHere => 'Not backed up from this device yet';
  @override
  String syncAllResult(int succeeded, int total) =>
      'Backed up to $succeeded of $total drives';
  @override
  String get backUpNow => 'Back up';
  @override
  String get restoreBackup => 'Restore';

  // Database statistics
  @override
  String get databaseStatistics => 'Database Statistics';
  @override
  String get totalUniqueTags => 'Total unique tags';
  @override
  String get taggedFiles => 'Tagged files';
  @override
  String get popularTags => 'Most Popular Tags';
  @override
  String get recentTags => 'Recent Tags';
  @override
  String get selectedTags => 'Selected tags:';
  @override
  String batchAddTags(int count) => 'Add tags to $count files';
  @override
  String get applyingChanges => 'Applying changes...';
  @override
  String tagsUpdated(int count, int added, int removed) {
    var msg = 'Tags updated for $count files';
    final parts = <String>[];
    if (added > 0) parts.add('added $added');
    if (removed > 0) parts.add('removed $removed');
    if (parts.isNotEmpty) msg += ' (${parts.join(', ')})';
    return msg;
  }

  @override
  String get tagSuggestions => 'Tag Suggestions';
  @override
  String get advancedDatabaseSettings => 'Advanced Database Settings';
  @override
  String get noTagsFound => 'No tags found';
  @override
  String get refreshStatistics => 'Refresh Statistics';

  // Raw Data Viewer
  @override
  String get viewRawData => 'View Raw Data';
  @override
  String get rawDataPreferences => 'Preferences';
  @override
  String get rawDataTags => 'File Tags';
  @override
  String get rawDataDescription =>
      'View raw data stored in the database (for debugging)';
  @override
  String get noDataFound => 'No data found';

  // Import/Export
  @override
  String get importExportDatabase => 'Import/Export Database';
  @override
  String get backupRestoreDescription =>
      'Backup and restore your tags and file relationships';
  @override
  String get exportDatabase => 'Export Database';
  @override
  String get exportSettings => 'Export Settings';
  @override
  String get importDatabase => 'Import Database';
  @override
  String get importSettings => 'Import Settings';
  @override
  String get resetSettings => 'Reset Settings';
  @override
  String get exportDescription => 'Save your tags to a file';
  @override
  String get importDescription => 'Restore your tags from a file';
  @override
  String get completeBackup => 'Complete Backup';
  @override
  String get completeRestore => 'Complete Restore';
  @override
  String get exportAllData => 'Export all settings and database data';
  @override
  String get importAllData => 'Import all settings and database data';

  // Export/Import messages
  @override
  String get exportSuccess => 'Successfully exported to: ';
  @override
  String get exportFailed => 'Export failed';
  @override
  String get importSuccess => 'Successfully imported';
  @override
  String get importFailed => 'Import failed or canceled';
  @override
  String get importCancelled => 'Import cancelled';
  @override
  String get errorExporting => 'Error exporting: ';
  @override
  String get errorImporting => 'Error importing: ';
  @override
  String get backupAndRestore => 'Backup & Restore';
  @override
  String get backupRestoreHint =>
      'Backup tags and preferences to a .db file (fast, scalable), or export preferences to JSON (human-readable).';
  @override
  String get exportSqlite => 'Export SQLite';
  @override
  String get exportSqliteDesc => 'Fast backup (.db) — tags + preferences';
  @override
  String get exportJson => 'Export JSON';
  @override
  String get exportJsonDesc => 'Export preferences as readable JSON';
  @override
  String get importBackup => 'Import Backup';
  @override
  String get importBackupDesc => 'Auto-detects .db or .json file';
  @override
  String get exporting => 'Exporting...';
  @override
  String get importing => 'Importing...';
  @override
  String get sharedPreferences => 'SharedPreferences';
  @override
  String get sharedPreferencesDesc => 'View and clear app key-value settings';
  @override
  String get clearSharedPreferencesConfirm => 'Clear all SharedPreferences?';
  @override
  String get deleteKeyConfirm => 'Delete this key?';
  @override
  String get clear => 'Clear';
  @override
  String get sharedPreferencesCleared => 'SharedPreferences cleared.';
  @override
  String get deletedKey => 'Deleted: ';
  @override
  String get copied => 'Copied: ';
  @override
  String tagsImported(int count) => '$count tags imported';
  @override
  String settingsRestored(int count) => '$count settings restored';
  @override
  String get saveBackup => 'Save backup';
  @override
  String get exportPreferencesAsJson => 'Export preferences as JSON';
  @override
  String get exportBackupZip => 'Export backup as ZIP';
  @override
  String get exportBackupZipDesc => 'Choose settings and tags to include';
  @override
  String get importBackupZip => 'Import backup ZIP';
  @override
  String get importBackupZipDesc => 'Choose which parts to restore';
  @override
  String get backupSettingsPart => 'Settings';
  @override
  String get backupTagsPart => 'Tags';
  @override
  String get continueText => 'Continue';
  @override
  String get sharedPreferencesKeyRemoved =>
      'Setting removed from SharedPreferences.';
  @override
  String get jsonCopiedToClipboard => 'JSON copied to clipboard';
  @override
  String get copyValue => 'Copy value';
  @override
  String get deleteKey => 'Delete key';
  @override
  String get copyJson => 'Copy JSON';
  @override
  String get viewJson => 'View JSON';
  @override
  String get clearAll => 'Clear all';

  // Video thumbnails
  @override
  String get videoThumbnails => 'Video Thumbnails';
  @override
  String get thumbnailMode => 'Generation Mode';
  @override
  String get videoThumbnailViewportOnly => 'Load thumbnails near the viewport';
  @override
  String get videoThumbnailViewportOnlyDescription =>
      'Only generate video thumbnails for visible items and a few nearby items. Turn off to preload the entire list.';
  @override
  String get thumbnailModeFast => 'Fast';
  @override
  String get thumbnailModeCustom => 'Custom';
  @override
  String get thumbnailModeFastDescription =>
      'Uses OS built-in methods. Faster but position is fixed.';
  @override
  String get thumbnailModeCustomDescription =>
      'Uses FFmpeg to extract at specific position. Slower but more control.';
  @override
  String get thumbnailPosition => 'Thumbnail position:';
  @override
  String get generatingAtPosition => 'Extracting at';
  @override
  String get generatingFast => 'Fast mode';
  @override
  String get maxConcurrency => 'Max parallel tasks';
  @override
  String get maxConcurrencyDescription =>
      'Higher values generate thumbnails faster but use more CPU';
  @override
  String get percentOfVideo => 'percent of video';
  @override
  String get thumbnailDescription =>
      'Set the position in the video (as a percentage of total duration) where thumbnails will be extracted';
  @override
  String get useSystemDefaultForVideo => 'Use system default app for video';
  @override
  String get useSystemDefaultForVideoDescription =>
      'When on, tapping a video opens it with the system default app. When off, uses the in-app player.';
  @override
  String get useSystemDefaultForVideoEnabled =>
      'Videos will open with the system default app';
  @override
  String get useSystemDefaultForVideoDisabled =>
      'Videos will open in the in-app player';
  @override
  String get seekSpeed => 'Seek speed';
  @override
  String get videoSeekAcceleration => 'Speed up while holding';
  @override
  String get videoSeekAccelerationDescription =>
      'The longer you hold a seek key or press, the bigger each jump gets. Off: every jump uses the same step.';
  @override
  String get videoKeyboardSeekStep => 'Keyboard seek step';
  @override
  String get videoKeyboardSeekStepDescription =>
      'Time skipped per Left/Right key press. Hold the key to seek continuously.';
  @override
  String videoSeekSeconds(int seconds) => '$seconds s';
  @override
  String get seekSpeedDescription =>
      'How fast the video skips when holding the seek key or long-pressing on mobile';
  @override
  String get seekSpeedSlow => 'Slow';
  @override
  String get seekSpeedMedium => 'Medium';
  @override
  String get seekSpeedFast => 'Fast';
  @override
  String get videoWheelAction => 'Mouse wheel over video';
  @override
  String get videoWheelActionDescription =>
      'What scrolling over the player does. Middle-click the video to switch.';
  @override
  String get videoWheelVolume => 'Volume';
  @override
  String get videoWheelSeek => 'Seek';
  @override
  String videoWheelModeSwitched(String mode) => 'Mouse wheel: $mode';
  @override
  String videoWheelSwitchHint(String mode) => 'Middle-click to switch to $mode';
  @override
  String get videoDecoding => 'Video decoding';
  @override
  String get videoDecodingAuto => 'Automatic (recommended)';
  @override
  String get videoDecodingGpu => 'Always use GPU';
  @override
  String get videoDecodingCpu => 'Always use CPU';
  @override
  String get videoDecodingAutoDescription =>
      'Uses the GPU decoder built into this device for smooth playback and lower battery use. Falls back to the CPU if the GPU fails.';
  @override
  String get videoDecodingAutoDescriptionWindows =>
      'Uses the CPU for most videos and switches to the GPU for 4K, so seeking stays smooth. Falls back to the CPU if the GPU fails.';
  @override
  String get videoDecodingGpuDescription =>
      'Decodes every video on the graphics card. Lightest on the CPU, but some drivers fail; playback then switches to the CPU.';
  @override
  String get videoDecodingCpuDescription =>
      'Works on every machine, but 4K videos seek slowly and use more CPU.';
  @override
  String get videoDecodingReopenHint =>
      'Fully applies the next time a video is opened.';
  @override
  String get videoDecodingFellBackToCpu =>
      "The GPU couldn't decode this video, so playback switched to the CPU. You can change this in Video settings.";
  @override
  String get openVideoInNewWindow => 'Open videos in a separate window';
  @override
  String get openVideoInNewWindowDescription =>
      'Desktop only. Uses one separate in-app player window; opening another video replaces the current video in that window.';
  @override
  String get openVideoInNewWindowEnabled =>
      'Videos will open in a separate player window';
  @override
  String get openVideoInNewWindowDisabled =>
      'The video player will open in the current window';
  @override
  String get thumbnailCache => 'Thumbnail Cache';
  @override
  String get thumbnailCacheDescription =>
      'Video thumbnails are cached to improve performance. If thumbnails appear outdated or you want to free up space, you can clear the cache.';
  @override
  String get clearThumbnailCache => 'Clear Thumbnail Cache';
  @override
  String get clearing => 'Clearing...';
  @override
  String get thumbnailCleared => 'All video thumbnails cleared';
  @override
  String get errorClearingThumbnail => 'Error clearing thumbnails: ';

  // New tab
  @override
  String get newTab => 'New Tab';

  // Admin access
  @override
  String get adminAccess => 'Admin Access';
  @override
  String get adminAccessRequired =>
      'This drive requires administrator privileges to access';
  @override
  String get requiresAdminPrivileges => 'Requires administrator privileges';
  @override
  String driveRequiresAdmin(String path) =>
      'The drive $path requires administrator privileges to access.';
  @override
  String get trashBin => 'Trash Bin';

  // File system
  @override
  String get drives => 'Drives';
  @override
  String get system => 'System';

  // Settings data
  @override
  String get settingsData => 'Settings Data';
  @override
  String get viewManageSettings => 'View and manage settings data';

  // About app
  @override
  String get aboutApp => 'About App';
  @override
  String get appDescription => 'An advanced file management solution';
  @override
  String get version => 'Version';
  @override
  String get developer => 'Developer';

  // Empty state
  @override
  String get emptyFolder => 'Empty folder';
  @override
  String get noImagesFound => 'No images found in this folder';
  @override
  String get noVideosFound => 'No videos found in this folder';
  @override
  String get loading => 'Loading...';

  // File picker dialogs
  @override
  String get chooseBackupLocation => 'Choose backup location';
  @override
  String get chooseRestoreLocation => 'Choose Restore File';
  @override
  String get saveSettingsExport => 'Save Settings Export';
  @override
  String get saveDatabaseExport => 'Save Database Export';
  @override
  String get selectBackupFolder => 'Select Backup Folder';

  // File details
  @override
  String get fileSize => 'Size';
  @override
  String get fileLocation => 'Location';
  @override
  String get fileCreated => 'Created';
  @override
  String get fileModified => 'Modified';
  @override
  String get fileName => 'File name';
  @override
  String get filePath => 'File path';
  @override
  String get fileType => 'File type';
  @override
  String get fileLastModified => 'Last modified';
  @override
  String get fileAccessed => 'Accessed';
  @override
  String get propertiesOverview => 'Overview';
  @override
  String get propertiesDetails => 'Details';
  @override
  String get propertiesMedia => 'Media';
  @override
  String get propertiesChecksum => 'Checksum';
  @override
  String get propertiesFileSystem => 'File system';
  @override
  String get propertiesExactSize => 'Exact size';
  @override
  String get propertiesMetadataChanged => 'Metadata changed';
  @override
  String get propertiesCalculateChecksum => 'Calculate SHA-256';
  @override
  String get propertiesChecksumHint =>
      'Calculate the checksum only when needed. Large files may take some time.';
  @override
  String get propertiesChecksumChanged =>
      'The file changed during calculation. Calculate again.';
  @override
  String get propertiesChecksumCopied => 'Checksum copied to clipboard';
  @override
  String get loadingVideo => 'Loading video...';
  @override
  String get errorLoadingImage => 'Error loading image';
  @override
  String errorLoadingImageWithError(String error) =>
      'Error loading image: $error';
  @override
  String get failedToDisplayImage => 'Failed to display image';
  @override
  String get noImageDataAvailable => 'No image data available';
  @override
  String get urlLoadingNotImplemented => 'URL loading not implemented yet';
  @override
  String get duration => 'Duration';
  @override
  String get resolution => 'Resolution';
  @override
  String get createCopy => 'Create copy';
  @override
  String get deleteFile => 'Delete file';

  // Folder thumbnails
  @override
  String get folderThumbnail => 'Folder thumbnail';
  @override
  String get chooseThumbnail => 'Choose thumbnail';
  @override
  String get cropImage => 'Crop image';
  @override
  String get applyCrop => 'Apply';
  @override
  String get useOriginal => 'Use original';
  @override
  String get aspectFree => 'Free';
  @override
  String get tagGridCropRecommendation =>
      'Recommended for tag grid cards: 16:9, at least 1280 × 720 px';
  @override
  String get tagGridAspectPreset => '16:9 · Tag grid';
  @override
  String get clearThumbnail => 'Clear thumbnail';
  @override
  String get thumbnailAuto => 'Auto (first video/image)';
  @override
  String get folderThumbnailSet => 'Folder thumbnail updated';
  @override
  String get folderThumbnailCleared => 'Folder thumbnail cleared';
  @override
  String get invalidThumbnailFile => 'Please select an image or video file';
  @override
  String get noMediaFilesFound => 'No media files found in this folder';

  // Video actions
  @override
  String get share => 'Share';
  @override
  String get playVideo => 'Play video';
  @override
  String get videoInfo => 'Video info';
  @override
  String get deleteVideo => 'Delete video';
  @override
  String get loadingThumbnails => 'Loading thumbnails';
  @override
  String get deleteVideosConfirm => 'Delete videos?';
  @override
  String get deleteConfirmationMessage =>
      'Are you sure you want to delete the selected videos? This action cannot be undone.';
  @override
  String videosSelected(int count) =>
      '$count video${count == 1 ? '' : 's'} selected';
  @override
  String videosDeleted(int count) =>
      'Deleted $count video${count == 1 ? '' : 's'}';
  @override
  String searchingFor(String query) => 'Searching for: "$query"';
  @override
  String get errorDisplayingVideoInfo => 'Cannot display video information';
  @override
  String get searchVideos => 'Search videos';
  @override
  String get enterVideoName => 'Enter video name...';

  // Selection and grid
  @override
  String? get selectMultiple => 'Select multiple files';
  @override
  String? get gridSize => 'Grid size';

  @override
  String get searchOrEnterPath => 'Search or enter path';

  @override
  String get pleaseCreateTabFirst => 'Please create a tab first';

  @override
  String get viewMode => 'View mode';

  @override
  String get masonryLayout => 'Masonry layout (Pinterest)';

  // Sorting
  @override
  String get sort => 'Sort';
  @override
  String get sortByName => 'Sort by name';
  @override
  String get sortByPopularity => 'Sort by popularity';
  @override
  String get sortByRecent => 'Sort by recent';
  @override
  String get sortBySize => 'Sort by size';
  @override
  String get sortByDate => 'Sort by date';
  @override
  String get viewModeFeatureComingSoon =>
      'View mode switching will be added later';
  @override
  String get cannotCreateFileInThisLocation =>
      'Cannot create a file in this location';

  // Bulk Selection
  @override
  String get bulkSelect => 'Bulk select';
  @override
  String get selectAllTags => 'Select all';
  @override
  String selectAllOnAllPages(int totalCount) => 'Select all ($totalCount tags)';
  @override
  String get deselectAllTags => 'Deselect all';
  @override
  String tagsSelected(int count) =>
      '$count tag${count == 1 ? '' : 's'} selected';
  @override
  String bulkDeleteConfirmationTitle() => 'Delete selected tags?';
  @override
  String bulkDeleteConfirmationText(int count) =>
      'Are you sure you want to delete $count tag${count == 1 ? '' : 's'}? This action cannot be undone.';
  @override
  String bulkDeleteSuccess(int count) =>
      'Successfully deleted $count tag${count == 1 ? '' : 's'}';

  // Search errors
  @override
  String noFilesFoundTag(Map<String, String> args) =>
      'No files found with tag "${args['tag']}"';

  @override
  String noFilesFoundTagGlobal(Map<String, String> args) =>
      'No files found with tag "${args['tag']}" globally';

  @override
  String noFilesFoundTags(Map<String, String> args) =>
      'No files found with tags ${args['tags']}';

  @override
  String noFilesFoundTagsGlobal(Map<String, String> args) =>
      'No files found with tags ${args['tags']} globally';

  @override
  String noFilesFoundQuery(Map<String, String> args) =>
      'No results found for "${args['query']}"';

  @override
  String errorSearchTag(Map<String, String> args) =>
      'Error searching by tag: ${args['error']}';

  @override
  String errorSearchTagGlobal(Map<String, String> args) =>
      'Error searching by tag globally: ${args['error']}';

  @override
  String errorSearchTags(Map<String, String> args) =>
      'Error searching by multiple tags: ${args['error']}';

  @override
  String errorSearchTagsGlobal(Map<String, String> args) =>
      'Error searching by multiple tags globally: ${args['error']}';

  // Search status
  @override
  String searchingTag(Map<String, String> args) =>
      'Searching for tag "${args['tag']}"...';

  @override
  String searchingTagGlobal(Map<String, String> args) =>
      'Searching for tag "${args['tag']}" globally...';

  @override
  String searchingTags(Map<String, String> args) =>
      'Searching for tags ${args['tags']}...';

  @override
  String searchingTagsGlobal(Map<String, String> args) =>
      'Searching for tags ${args['tags']} globally...';

  // Search UI
  @override
  String get searchTips => 'Search Tips';

  @override
  String get searchTipsTitle => 'Search Tips';

  @override
  String get viewTagSuggestions => 'View tag suggestions';

  @override
  String get globalSearchModeEnabled => 'Switched to subfolder search';

  @override
  String get localSearchModeEnabled => 'Switched to current folder search';

  @override
  String get globalSearchMode => 'Searching in subfolders (tap to switch)';

  @override
  String get localSearchMode => 'Searching current folder (tap to switch)';

  @override
  String get searchByFilename => 'Search by filename';

  @override
  String get searchByTags => 'Search by tags';

  @override
  String get searchMultipleTags => 'Search multiple tags';

  @override
  String get globalSearch => 'Subfolder search';

  @override
  String get searchByNameOrTag => 'Search by name or #tag';

  @override
  String get searchInSubfolders => 'Search in subfolders';

  @override
  String get featureNotImplemented => 'This feature will be added soon';

  @override
  String get searchInAllFolders => 'Search in current folder and subfolders';

  @override
  String get searchInCurrentFolder => 'Search in current folder only';

  @override
  String get searchShortcuts => 'Shortcuts';

  @override
  String get regexMode => 'Regex mode';

  @override
  String get regexModeEnabled => 'Regex mode enabled';

  @override
  String get regexModeDisabled => 'Regex mode disabled';

  @override
  String get searchHintText => 'Search files or use # to search by tags';

  @override
  String get searchHintTextTags => 'Search by tags... (e.g. #important #work)';

  @override
  String get suggestedTags => 'Suggested tags';

  @override
  String get noMatchingTags => 'No matching tags found';

  @override
  String get results => 'results';

  @override
  String searchResultsTitle(String countText) => 'Search results$countText';

  @override
  String searchResultsTitleForQuery(String query, String countText) =>
      'Search results for "$query"$countText';

  @override
  String searchResultsTitleForTag(String tag, String countText) =>
      'Tag search results for "$tag"$countText';

  @override
  String searchResultsTitleForTagGlobal(String tag, String countText) =>
      'Global tag search results for "$tag"$countText';

  @override
  String searchResultsTitleForFilter(String filter, String countText) =>
      'Filtered results for "$filter"$countText';

  @override
  String searchResultsTitleForMedia(String mediaType, String countText) =>
      'Search results for $mediaType$countText';

  @override
  String get searchByFilenameDesc => 'Enter a filename to search.';

  @override
  String get searchByTagsDesc =>
      'Use the # symbol to search by tag. Example: #important';

  @override
  String get searchMultipleTagsDesc =>
      'Use multiple tags at once to filter results more precisely. Each tag needs a # symbol at the beginning and must be separated by spaces. Example: #work #urgent #2023';

  @override
  String get globalSearchDesc =>
      'Click on the folder/globe icon to toggle between searching only the current folder and searching including subfolders.';

  @override
  String get regexSearchDesc =>
      'Enable regex mode ({ }) to match names with regular expressions.\n'
      'Basic examples:\n'
      '• Starts with "img_": ^img_.*\n'
      '• Ends with .mp4: .*\\.mp4\$\n'
      '• Contains "invoice": .*invoice.*\n'
      '• Exactly 4 digits: ^\\d{4}\$\n'
      '• Report with year: ^report_\\d{4}\\.pdf\$';

  @override
  String get searchShortcutsDesc =>
      'Press Enter to start searching. Use arrow keys to select tags from suggestions.';

  // File operations related to networks
  @override
  String get download => 'Download';
  @override
  String get downloadFile => 'Download File';
  @override
  String get selectDownloadLocation => 'Select location to save the file:';
  @override
  String get selectFolder => 'Select folder';
  @override
  String get browse => 'Browse...';
  @override
  String get upload => 'Upload File';
  @override
  String get uploadFile => 'Upload File';
  @override
  String get selectFileToUpload => 'Select file to upload:';
  @override
  String get create => 'Create';
  @override
  String get folderName => 'Folder Name';

  // Permissions
  @override
  String get grantPermissionsToContinue => 'Grant Permissions to Continue';

  @override
  String get permissionsDescription =>
      'To use the app smoothly, please grant the following permissions. You can skip and grant them later in Settings.';

  @override
  String get storagePermissionRequiredMessage =>
      'Access to all files is required to view folder contents. Please go to Settings > Apps > CB File Hub > Permissions and enable "All files access".';

  @override
  String get storagePhotosPermission => 'Storage/Photos Permission';

  @override
  String get storagePhotosDescription =>
      'The app needs access to Photos/Files to display and play local content.';

  @override
  String get allFilesAccessPermission => 'All Files Access (Important)';

  @override
  String get allFilesAccessDescription =>
      'This permission is needed to display all files including APKs, documents and other files in the Download folder.';

  @override
  String get allFilesAccessDescriptionMacos =>
      'macOS needs Full Disk Access so the app can browse every folder and drive. Click Grant Permission, drag the CB File Hub icon into the list that opens and approve with Touch ID or your password, then choose Quit & Reopen.';

  @override
  String get fullDiskAccessHelperTitle => 'Drag CB File Hub into the list';

  @override
  String get fullDiskAccessHelperMessage =>
      'Drag this icon into the Full Disk Access list, then approve with Touch ID or your password. If CB File Hub is already listed, just switch it on.';

  @override
  String get installPackagesPermission => 'Install Packages (APK)';

  @override
  String get installPackagesDescription =>
      'This permission is needed to open and install APK files through Package Installer.';

  @override
  String get localNetworkPermission => 'Local Network';

  @override
  String get localNetworkDescription =>
      'Allows access to local network to browse SMB/NAS on the same network.';

  @override
  String get notificationsPermission => 'Notifications (Optional)';

  @override
  String get notificationsDescription =>
      'Enable notifications to receive playback updates and background tasks.';

  @override
  String get grantAllPermissions => 'Grant All Permissions';

  @override
  String get grantingPermissions => 'Granting permissions...';

  @override
  String get enterApp => 'Enter App';

  @override
  String get skipEnterApp => 'Skip, Enter App';

  @override
  String get granted => 'Granted';

  @override
  String get grantPermission => 'Grant Permission';

  // Home screen
  @override
  String get welcomeToFileManager => 'Welcome to CB File Hub';

  @override
  String get welcomeDescription => 'Your powerful file management companion';

  @override
  String get quickActions => 'Quick Actions';

  @override
  String get browseFiles => 'Browse Files';

  @override
  String get browseFilesDescription => 'Explore your local files and folders';

  @override
  String get manageMedia => 'Manage Media';

  @override
  String get manageMediaDescription => 'View images and videos in gallery';

  @override
  String get tagFiles => 'Tag Files';

  @override
  String get tagFilesDescription => 'Organize files with smart tags';

  @override
  String get networkAccess => 'Network Access';

  @override
  String get networkAccessDescription => 'Browse network drives and shares';

  @override
  String get keyFeatures => 'Key Features';

  @override
  String get fileManagement => 'File Management';

  @override
  String get fileManagementDescription =>
      'Browse and organize your files with ease';

  @override
  String get smartTagging => 'Smart Tagging';

  @override
  String get smartTaggingDescription => 'Tag files for lightning-fast search';

  @override
  String get mediaGallery => 'Media Gallery';

  @override
  String get mediaGalleryDescription =>
      'Beautiful gallery for images and videos';

  @override
  String get networkSupport => 'Network Support';

  @override
  String get networkSupportDescription => 'Seamless access to network drives';

  // Settings screen
  @override
  String get interface => 'Interface';

  @override
  String get selectInterfaceTheme => 'Select interface and favorite colors';

  @override
  String get chooseInterface => 'Choose Interface';

  @override
  String get interfaceDescription => 'Various colors and styles';

  @override
  String get showFileTags => 'Show File Tags';

  @override
  String get showFileTagsDescription =>
      'Display file tags outside file list in all view modes';

  @override
  String get showFileTagsToggle => 'Show file tags';

  @override
  String get showFileTagsToggleDescription =>
      'Enable/disable showing tags outside file list';

  @override
  String get fileThumbnailFit => 'File thumbnail display';

  @override
  String get fileThumbnailFitDescription =>
      'Choose whether file thumbnails fill the frame or show the full image';

  @override
  String get tagThumbnailFit => 'Tag thumbnail display';

  @override
  String get tagThumbnailFitDescription =>
      'Choose whether tag thumbnails show the full image or fill the frame';

  @override
  String get thumbnailFitContain => 'Show full image';

  @override
  String get thumbnailFitCover => 'Fill frame';

  @override
  String get rememberTabWorkspace => 'Remember tab workspace';

  @override
  String get rememberTabWorkspaceDescription =>
      'Restore last opened tab and keep drawer collapse state per tab.';

  @override
  String get tabInactiveThreshold => 'Tab inactive timeout';

  @override
  String get tabInactiveThresholdDescription =>
      'Auto-suspend a tab and release its caches after it has been left untouched for this duration. Set to "Off" to keep tabs always active.';

  @override
  String get tabInactiveThresholdDisabled => 'Off';

  @override
  String get tabInactiveThresholdMinutesValue => 'minutes';

  @override
  String get tabInactiveThresholdHoursValue => 'hours';

  @override
  String get cacheManagement => 'Cache Management';

  @override
  String get cacheManagementDescription => 'Clear cache data to free up memory';

  @override
  String get appDataManagement => 'App Data Management';

  @override
  String get appDataManagementDescription =>
      'Review and clear cached and stored app data';

  @override
  String get documentsData => 'Stored data';

  @override
  String get documentsDataDescription =>
      'Persistent files kept in Documents that survive cache cleanup';

  @override
  String get tagThumbnails => 'Tag thumbnails';

  @override
  String get tagThumbnailsDescription =>
      'Images you chose as tag thumbnails (extracted video frames)';

  @override
  String get clearTagThumbnails => 'Clear tag thumbnails';

  @override
  String get tagThumbnailsCleared => 'Tag thumbnails cleared';

  @override
  String get documentsRoot => 'Documents root';

  @override
  String get cacheFolder => 'Cache folder:';

  @override
  String get networkThumbnails => 'Network thumbnails:';

  @override
  String get videoThumbnailsCache => 'Video thumbnails:';

  @override
  String get tempFiles => 'Temp files:';

  @override
  String get videoLibraryCache => 'Video gallery cache:';

  @override
  String get clearVideoLibraryCache => 'Clear video gallery cache';

  @override
  String get videoLibraryCacheCleared => 'Video gallery cache cleared';

  @override
  String get notInitialized => 'Not initialized';

  @override
  String get refreshCacheInfo => 'Refresh';

  @override
  String get cacheInfoUpdated => 'Cache info updated';

  @override
  String get clearVideoThumbnailsCache => 'Clear video thumbnails cache';

  @override
  String get clearVideoThumbnailsDescription =>
      'Clear generated video thumbnails';

  @override
  String get clearNetworkThumbnailsCache =>
      'Clear SMB/network thumbnails cache';

  @override
  String get clearNetworkThumbnailsDescription =>
      'Clear generated network thumbnails';

  @override
  String get clearTempFilesCache => 'Clear temp files';

  @override
  String get clearTempFilesDescription =>
      'Clear temp files from network shares';

  @override
  String get clearAllCache => 'Clear all cache';

  @override
  String get clearAllCacheDescription => 'Clear all cache data';

  @override
  String get videoCacheCleared => 'Video thumbnails cache cleared';

  @override
  String get networkCacheCleared => 'Network thumbnails cache cleared';

  @override
  String get tempFilesCleared => 'Temp files cleared';

  @override
  String get allCacheCleared => 'All cache data cleared';

  @override
  String get errorClearingCache => 'Error: ';

  // Clipboard actions
  @override
  String copiedToClipboard(String name) => 'Copied "$name" to clipboard';
  @override
  String cutToClipboard(String name) => 'Cut "$name" to clipboard';
  @override
  String get pasting => 'Pasting...';

  // Rename dialogs
  @override
  String get renameFileTitle => 'Rename File';
  @override
  String get renameFolderTitle => 'Rename Folder';
  @override
  String currentNameLabel(String name) => 'Current name: $name';
  @override
  String get newNameLabel => 'New name';

  @override
  String get renameShortcutHint => 'Enter to save · Esc to cancel';

  @override
  String get renameNameRequired => 'Name cannot be empty';

  @override
  String get renameInvalidCharacters =>
      'A name cannot contain \\ / : * ? " < > |';

  @override
  String renamedFileTo(String newName) => 'Renamed file to "$newName"';
  @override
  String renamedFolderTo(String newName) => 'Renamed folder to "$newName"';
  @override
  String get allowFileExtensionRename => 'Allow editing file extensions';

  // Downloads
  @override
  String downloadedTo(String location) => 'Downloaded to $location';
  @override
  String downloadFailed(String error) => 'Download failed: $error';

  // Folder / Trash
  @override
  String get items => 'items';

  @override
  String get files => 'files';

  @override
  String get deleteTitle => 'Delete';

  @override
  String get permanentDeleteTitle => 'Permanent Delete';

  @override
  String confirmDeletePermanent(String name) =>
      'Are you sure you want to permanently delete "$name"? This action cannot be undone.';

  @override
  String confirmDeletePermanentMultiple(int count) =>
      'Are you sure you want to permanently delete $count items? This action cannot be undone.';

  @override
  String movedToTrash(String name) => '$name moved to trash';
  @override
  String moveItemsToTrashConfirmation(int count, String itemType) =>
      'Move $count $itemType to trash?';
  @override
  String get moveItemsToTrashDescription =>
      'These items will be moved to the trash bin. You can restore them later if needed.';
  @override
  String get clearFilter => 'Clear Filter';
  @override
  String filteredBy(String filter) => 'Filtered by: $filter';
  @override
  String noFilesMatchFilter(String filter) =>
      'No files match the filter "$filter"';

  // Trash / Recycle Bin screen
  @override
  String get emptyTrash => 'Empty Trash';
  @override
  String get emptyingTrash => 'Emptying trash…';
  @override
  String get emptyTrashConfirm =>
      'Are you sure you want to permanently delete all items in the trash? This action cannot be undone.';
  @override
  String get emptyTrashButton => 'EMPTY TRASH';
  @override
  String permanentlyDeleteItemsTitle(int count) =>
      'Permanently Delete $count items?';
  @override
  String get confirmPermanentlyDeleteThese =>
      'This action cannot be undone. Are you sure you want to permanently delete these items?';
  @override
  String itemRestoredSuccess(String name) => '$name restored successfully';
  @override
  String failedToRestore(String name) => 'Failed to restore $name';
  @override
  String errorRestoringItemWithError(String error) =>
      'Error restoring item: $error';
  @override
  String itemPermanentlyDeleted(String name) => '$name permanently deleted';
  @override
  String failedToDelete(String name) => 'Failed to delete $name';
  @override
  String failedToDeleteFilesCount(int count) =>
      'Failed to delete $count file${count == 1 ? '' : 's'}';
  @override
  String failedToDeleteItemsCount(int count) =>
      'Failed to delete $count item${count == 1 ? '' : 's'}';
  @override
  String errorDeletingItemWithError(String error) =>
      'Error deleting item: $error';
  @override
  String get trashEmptiedSuccess => 'Trash emptied successfully';
  @override
  String get failedToEmptyTrash => 'Failed to empty trash';
  @override
  String errorEmptyingTrashWithError(String error) =>
      'Error emptying trash: $error';
  @override
  String itemsRestoredSuccess(int count) =>
      '$count items restored successfully';
  @override
  String itemsRestoredWithFailures(int success, int failed) =>
      '$success items restored successfully, $failed failed';
  @override
  String itemsPermanentlyDeletedCount(int count) =>
      '$count items permanently deleted';
  @override
  String itemsDeletedWithFailures(int success, int failed) =>
      '$success items permanently deleted, $failed failed';
  @override
  String errorRestoringItemsWithError(String error) =>
      'Error restoring items: $error';
  @override
  String errorDeletingItemsWithError(String error) =>
      'Error deleting items: $error';
  @override
  String errorDeletingFilesWithError(String error) =>
      'Error deleting files: $error';
  @override
  String errorOpeningRecycleBinWithError(String error) =>
      'Error opening Recycle Bin: $error';
  @override
  String get restoreSelected => 'Restore Selected';
  @override
  String get deleteSelected => 'Delete Selected';
  @override
  String get selectItems => 'Select Items';
  @override
  String get openRecycleBin => 'Open Recycle Bin';
  @override
  String get emptyTrashTooltip => 'Empty Trash';
  @override
  String get trashIsEmpty => 'Trash is empty';
  @override
  String get itemsDeletedWillAppearHere => 'Items you delete will appear here';
  @override
  String originalLocation(String path) => 'Original location: $path';
  @override
  String deletedAt(String date, String size) => 'Deleted: $date • $size';
  @override
  String get systemLabel => 'System';
  @override
  String errorLoadingTrashItemsWithError(String error) =>
      'Error loading trash items: $error';
  @override
  String get restoreTooltip => 'Restore';
  @override
  String get deletePermanentlyTooltip => 'Delete permanently';
  @override
  String get columnDateDeleted => 'Date Deleted';
  @override
  String get columnOriginalPath => 'Original Path';
  @override
  String get askCbAgentAboutThisFile => 'Ask CB Agent about this file';
  @override
  String get askCbAgentAboutThisFolder => 'Ask CB Agent about this folder';

  // Misc helper labels
  @override
  String get networkFile => 'Network file';
  @override
  String tagCount(int count) => '$count tags';

  // Generic errors
  @override
  String errorGettingFolderProperties(String error) =>
      'Error getting folder properties: $error';
  @override
  String errorSavingTags(String error) => 'Error saving tags: $error';
  @override
  String errorCreatingFolder(String error) => 'Error creating folder: $error';
  @override
  String get pathNotAccessible => 'Path does not exist or cannot be accessed';

  // UI labels
  @override
  String get noStorageLocationsFound => 'No storage locations found';

  @override
  String driveLocationCount(int count) =>
      '$count ${count == 1 ? 'location' : 'locations'}';

  @override
  String get searchStorageLocations => 'Search storage by name or path';
  @override
  String get driveGroupFixed => 'This PC';
  @override
  String get driveGroupRemovable => 'Removable';
  @override
  String get driveGroupNetwork => 'Network';
  @override
  String get driveGroupOther => 'Other';
  @override
  String get driveTapToBrowse => 'Tap to browse';
  @override
  String get driveRestrictedAccess => 'Restricted access';
  @override
  String get driveEject => 'Eject';
  @override
  String get driveEjectConfirmTitle => 'Eject drive?';
  @override
  String driveEjectConfirmMessage(String name) =>
      'Safely remove "$name"? Make sure no files are in use.';
  @override
  String get driveEjectSuccess => 'Drive ejected';
  @override
  String driveEjectFailed(String error) => 'Unable to eject: $error';
  @override
  String get driveRename => 'Rename';
  @override
  String get driveRenameTitle => 'Rename volume';
  @override
  String get driveRenameHint => 'Volume label';
  @override
  String get driveRenameSuccess => 'Volume renamed';
  @override
  String driveRenameFailed(String error) => 'Unable to rename: $error';
  @override
  String get driveFormatConfirmTitle => 'Format drive?';
  @override
  String driveFormatConfirmMessage(String name) =>
      'Open the system format tool for "$name"? This can erase all data on the volume.';
  @override
  String get driveOpenInCleaner => 'Open in Disk Cleaner';
  @override
  String get driveUsed => 'Used';
  @override
  String get driveFree => 'Free';
  @override
  String get driveTotal => 'Total';
  @override
  String get driveType => 'Type';
  @override
  String get driveFilesystem => 'File system';
  @override
  String get driveSerial => 'Serial';
  @override
  String get driveKindFixed => 'Local Disk';
  @override
  String get driveKindRemovable => 'Removable';
  @override
  String get driveKindNetwork => 'Network';
  @override
  String get driveKindOptical => 'Optical';
  @override
  String get driveKindRam => 'RAM Disk';
  @override
  String get driveKindInternal => 'Internal storage';
  @override
  String get driveKindUnknown => 'Storage';
  @override
  String get openInNewPane => 'Open in new pane';
  @override
  String get openInWindowsTerminal => 'Open in Windows Terminal';
  @override
  String get driveCleanup => 'Cleanup';
  @override
  String get driveFormat => 'Format';
  @override
  String get driveBitLocker => 'Turn on BitLocker';
  @override
  String get menuPinningOnlyLargeScreens =>
      'Menu pinning is only available on larger screens';

  @override
  String get pinMenu => 'Pin menu';

  @override
  String get unpinMenu => 'Unpin menu';

  @override
  String get pinnedSection => 'Pinned';
  @override
  String get favoritesSection => 'Favorites';
  @override
  String get sidebarApplications => 'Applications';
  @override
  String get sidebarDesktop => 'Desktop';
  @override
  String get sidebarPictures => 'Pictures';
  @override
  String get sidebarMusic => 'Music';
  @override
  String get sidebarMovies => 'Movies';

  @override
  String get pinToSidebar => 'Pin to Sidebar';

  @override
  String get unpinFromSidebar => 'Unpin from Sidebar';

  @override
  String get pinnedToSidebar => 'Pinned to sidebar';

  @override
  String get removedFromSidebar => 'Removed from sidebar';

  @override
  String get exitApplicationTitle => 'Exit Application?';
  @override
  String moveToTrashConfirmMessage(String name) =>
      'Are you sure you want to move "$name" to trash?';
  @override
  String get exitApplicationConfirm =>
      'Are you sure you want to exit the application?';
  @override
  String itemsSelected(int count) => '$count selected';
  @override
  String itemsCount(int count) => '$count items';
  @override
  String get noActiveTab => 'No active tab';
  @override
  String get masonryLayoutName => 'Masonry layout (Pinterest)';
  @override
  String get undo => 'Undo';
  @override
  String errorWithMessage(String message) => 'Error: $message';
  @override
  String get referencedFile => 'Referenced file';
  @override
  String referencedFiles(int count) => '$count referenced files';
  @override
  String pathsCopied(int count) => '$count path(s) copied';
  @override
  String get moveToTrashTitle => 'Move to Trash';
  @override
  String get imageMovedToTrash => 'Image moved to trash';
  @override
  String get failedToMoveImageToTrash => 'Failed to move image to trash';
  @override
  String failedToMoveImageToTrashWithError(String error) =>
      'Failed to move image to trash: $error';
  @override
  String get copyPath => 'Copy path';
  @override
  String get copiedPathToClipboard => 'Copied path to clipboard';
  @override
  String get unableToOpenWithExternalApp => 'Unable to open with external app';
  @override
  String failedToDisplayImageInformation(String error) =>
      'Failed to display image information: $error';
  @override
  String removedFromAlbum(int count) =>
      'Removed $count ${count == 1 ? 'image' : 'images'} from album';
  @override
  String get addingFilesInBackground => 'Adding files in background...';
  @override
  String addedFilesProgress(int added, int total) =>
      'Added $added out of $total files';
  @override
  String get filesAddedSuccessfully => 'Files added successfully';

  @override
  String get processing => 'Processing...';

  @override
  String get deletingFiles => 'Deleting files...';

  @override
  String get deletingItems => 'Deleting items...';

  @override
  String get movingItemsToTrash => 'Moving items to trash...';

  @override
  String get done => 'Done';

  @override
  String get regenerateThumbnailsWithNewPosition =>
      'Regenerate thumbnails with new position';

  @override
  String get thumbnailPositionUpdated =>
      'Cleared cache and will regenerate thumbnails at ';

  @override
  String get fileTagsEnabled => 'File tags display enabled';

  @override
  String get fileTagsDisabled => 'File tags display disabled';

  // System screen router
  @override
  String get unknownSystemPath => 'Unknown system path';

  @override
  String get ftpConnectionRequired => 'FTP Connection Required';

  @override
  String get ftpConnectionDescription =>
      'You need to connect to an FTP server first.';

  @override
  String get goToFtpConnections => 'Go to FTP Connections';

  @override
  String get cannotOpenNetworkPath => 'Cannot open network path';

  @override
  String get goBack => 'Go Back';

  @override
  String get tagPrefix => 'Tag';

  // Network browsing
  @override
  String get ftpConnections => 'FTP Connections';

  @override
  String get smbNetwork => 'SMB Network';

  @override
  String get refreshData => 'Refresh';

  @override
  String get addConnection => 'Add Connection';

  @override
  String get noFtpConnections => 'No FTP connections.';

  @override
  String get activeConnections => 'Active connections';

  @override
  String get savedConnections => 'Saved connections';

  @override
  String get connecting => 'Connecting';

  @override
  String get connect => 'Connect';

  @override
  String get unknown => 'Unknown';

  @override
  String get connectionError => 'Connection error';

  @override
  String get loadCredentialsError => 'Error loading saved credentials';

  @override
  String get networkScanFailed => 'Network scan failed';

  @override
  String get smbVersionUnknown => 'Unknown';

  @override
  String get connectionInfoUnavailable => 'Connection info unavailable';

  @override
  String get networkSettingsOpened => 'Network settings opened';

  @override
  String get cannotOpenNetworkSettings =>
      'Cannot open network settings, please open manually';

  @override
  String get networkDiscoveryDisabled => 'Network discovery may not be enabled';

  @override
  String get networkDiscoveryDescription =>
      'Enable network discovery in Windows settings to scan for SMB servers';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get activeConnectionsTitle => 'Active Connections';

  @override
  String get activeConnectionsDescription => 'SMB servers you are connected to';

  @override
  String get discoveredSmbServers => 'Discovered SMB Servers';

  @override
  String get discoveredSmbServersDescription =>
      'Servers discovered on your local network';

  @override
  String get noActiveSmbConnections => 'No active SMB connections';

  @override
  String get connectToSmbServer => 'Connect to an SMB server to see it here';

  @override
  String get mountSmbShareHint =>
      'Connect to an SMB share in your system file manager, then refresh here.';

  @override
  String get connected => 'Connected';

  @override
  String get openConnection => 'Open Connection';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get scanningForSmbServers => 'Scanning for SMB servers...';

  @override
  String get devicesWillAppear =>
      'Devices will appear here as they are discovered';

  @override
  String get scanningMayTakeTime => 'This may take a few moments';

  @override
  String get noSmbServersFound => 'No SMB servers found';

  @override
  String get tryScanningAgain =>
      'Try scanning again or check your network settings';

  @override
  String get scanAgain => 'Scan Again';

  @override
  String get readyToScan => 'Ready to scan';

  @override
  String get clickRefreshToScan =>
      'Click the refresh button to start scanning for SMB servers';

  @override
  String get startScan => 'Start Scan';

  @override
  String get foundDevices => 'Found';

  @override
  String get scanning => 'Scanning...';

  @override
  String get scanComplete => 'Scan Complete';

  @override
  String get smbVersion => 'SMB Version';

  @override
  String get netbios => 'NetBIOS';

  // Network - additional
  @override
  String get selectAll => 'Select All';
  @override
  String get unknownError => 'An unknown error occurred.';
  @override
  String get networkConnections => 'Network Connections';
  @override
  String get availableServices => 'Available Services';
  @override
  String get noActiveNetworkConnections => 'No active network connections';
  @override
  String get useAddButtonToAddConnection =>
      'Use the (+) button to add a new connection';
  @override
  String get unknownConnection => 'Unknown Connection';
  @override
  String serviceTypeConnection(String serviceName) => '$serviceName Connection';
  @override
  String get noServicesAvailable => 'No services available';
  @override
  String get webdavConnections => 'WebDAV Connections';
  @override
  String errorOpeningTab(String tabName, String error) =>
      'Error opening tab for $tabName: $error';
  @override
  String connectToServiceServer(String serviceName) =>
      'Connect to $serviceName Server';
  @override
  String get serviceType => 'Service Type';
  @override
  String get host => 'Host';
  @override
  String get deleteSavedConnection => 'Delete Saved Connection';
  @override
  String get username => 'Username';
  @override
  String get password => 'Password';
  @override
  String get portOptional => 'Port (optional)';
  @override
  String get useSslTls => 'Use SSL/TLS';
  @override
  String get basePathOptional => 'Base Path (optional)';
  @override
  String get basePathHint => 'e.g., /webdav';
  @override
  String get domainOptional => 'Domain (optional)';
  @override
  String get saveCredentials => 'Save credentials';
  @override
  String get saveCredentialsDescription =>
      'Store login details for future connections';
  @override
  String get deleteSavedConnectionTitle => 'Delete Saved Connection?';
  @override
  String deleteSavedConnectionConfirm(String host) =>
      'Are you sure you want to delete the saved connection for "$host"?';
  @override
  String connectionDeleted(String host) => 'Connection for "$host" deleted.';
  @override
  String connectionNotFoundToDelete(String host) =>
      'Could not find connection for "$host" to delete.';
  @override
  String get errorDeletingConnection => 'Error deleting connection';
  @override
  String connectionFailed(String error) => 'Connection failed: $error';
  @override
  String get networkConnection => 'Network Connection';
  @override
  String get notConnected => 'Not connected';
  @override
  String get refreshSmbVersionInfo => 'Refresh SMB version info';
  @override
  String shareLabel(String sharePath) => 'Share: $sharePath';
  @override
  String get rootShare => 'Root share';
  @override
  String foundDevicesCount(int count) =>
      'Found $count device${count == 1 ? '' : 's'}';
  @override
  String get noWebdavConnections => 'No WebDAV connections.';
  @override
  String get addConnectionOrSampleToStart =>
      'Add a new connection or sample to get started.';
  @override
  String get addSample => 'Add Sample';
  @override
  String get editWebdavConnection => 'Edit WebDAV Connection';
  @override
  String get update => 'Update';
  @override
  String get connectionUpdatedSuccess => 'Connection updated successfully';
  @override
  String get failedToUpdateConnection => 'Failed to update connection';
  @override
  String get deleteConnection => 'Delete Connection';
  @override
  String deleteConnectionConfirm(String host) =>
      'Are you sure you want to delete the connection to "$host"?';
  @override
  String get connectionDeletedSuccess => 'Connection deleted successfully';
  @override
  String get failedToDeleteConnection => 'Failed to delete connection';
  @override
  String get addSampleWebdavConnection => 'Add Sample WebDAV Connection';
  @override
  String get sampleConnectionAddedSuccess =>
      'Sample connection added successfully';
  @override
  String get failedToAddSampleConnection => 'Failed to add sample connection';
  @override
  String lastConnected(String dateStr) => 'Last connected: $dateStr';
  @override
  String get editConnection => 'Edit Connection';
  @override
  String get closeConnection => 'Close Connection';
  @override
  String get retry => 'Retry';
  @override
  String get networkErrorPersistsHint =>
      'If this error persists, check your network connection and the server status.';
  @override
  String get pleaseEnterHost => 'Please enter a host';
  @override
  String get pleaseEnterPort => 'Please enter a port';
  @override
  String get pleaseEnterValidPort => 'Please enter a valid port number';
  @override
  String get connectionMode => 'Connection Mode:';
  @override
  String get passive => 'Passive';
  @override
  String get active => 'Active';
  @override
  String get port => 'Port';
  @override
  String get basePath => 'Base Path';

  // Drawer menu items
  @override
  String get networksMenu => 'Networks';

  @override
  String get networkTab => 'Network';

  @override
  String get about => 'About';

  // Tab manager
  @override
  String get newTabButton => 'New Tab';

  @override
  String get openNewTabToStart => 'Open a new tab to get started';

  @override
  String get tabManager => 'Tab Manager';

  @override
  String get openTabs => 'Open Tabs';

  @override
  String get noTabsOpen => 'No tabs open';

  @override
  String get closeAllTabs => 'Close All Tabs';

  @override
  String get activeTab => 'Active';

  @override
  String get closeTab => 'Close tab';

  @override
  String get reopenClosedTab => 'Reopen closed tab';

  @override
  String get closeOtherTabs => 'Close other tabs';

  @override
  String get markTabInactive => 'Mark as inactive';

  @override
  String get restoringTab => 'Restoring tab…';

  @override
  String get keepTabAlwaysActive => 'Keep tab always active';

  @override
  String get allowTabAutoSuspend => 'Allow tab to auto-suspend';

  @override
  String get tabAlwaysActiveTooltip => 'Always active';

  @override
  String get addNewTab => 'Add new tab';

  // Desktop windows (tabbed browsing)
  @override
  String get newWindow => 'New window';

  @override
  String get moveTabToNewWindow => 'Move tab to new window';

  @override
  String get moveTabToWindow => 'Move tab to window...';

  @override
  String get mergeWindowIntoThis => 'Merge window into this...';

  @override
  String get selectWindow => 'Select window';

  @override
  String get noOtherWindows => 'No other windows';

  // Home screen
  @override
  String get welcomeTitle => 'Welcome to CB File Hub';

  @override
  String get welcomeSubtitle => 'Your powerful file management companion';

  @override
  String get quickActionsTip =>
      'Tip: Use quick actions below to get started quickly';

  @override
  String get quickActionsHome => 'Quick Actions';

  @override
  String get startHere => 'Start here';

  @override
  String get newTabAction => 'New Tab';

  @override
  String get newTabActionDesc => 'Open a new file browser tab';

  @override
  String get tagsAction => 'Tags';

  @override
  String get tagsActionDesc => 'Organize with smart tags';

  @override
  String get imageGalleryTab => 'Image Gallery';

  @override
  String get videoGalleryTab => 'Video Gallery';

  @override
  String get drivesTab => 'Drives';

  @override
  String get browseTab => 'Browse';

  @override
  String get documentsTab => 'Documents';

  @override
  String get homeTab => 'Home';

  @override
  String get internalStorage => 'Internal Storage';

  @override
  String get storagePrefix => 'Storage';

  @override
  String get rootFolder => 'Root';

  // Video Hub
  @override
  String get videoHub => 'Video Hub';

  @override
  String get manageYourVideos => 'Manage your videos';

  @override
  String get videos => 'Videos';

  @override
  String get videoActions => 'Video Actions';

  @override
  String get allVideos => 'All Videos';

  @override
  String get browseAllYourVideos => 'Browse all your videos';

  @override
  String get videosFolder => 'Videos folder';

  @override
  String get openFileManager => 'Open file manager';

  @override
  String get videoStatistics => 'Video Statistics';

  @override
  String get totalVideos => 'Total Videos';

  // Gallery Hub
  @override
  String get galleryHub => 'Gallery Hub';

  @override
  String get managePhotosAndAlbums => 'Manage your photos and albums';

  @override
  String get images => 'Images';

  @override
  String get galleryActions => 'Gallery Actions';

  @override
  String get quickAccess => 'Quick Access';

  @override
  String get thisPC => 'This PC';

  @override
  String get browseAllYourPictures => 'Browse all your pictures';

  @override
  String get browseAllYourPhotos => 'Browse all your photos';

  @override
  String get organizeInAlbums => 'Organize in albums';

  @override
  String get picturesFolder => 'Pictures folder';

  @override
  String get photosFromCamera => 'Photos from camera';

  @override
  String get downloadedFiles => 'Downloaded files';

  @override
  String get downloadedImages => 'Downloaded images';

  @override
  String get featuredAlbums => 'Featured Albums';

  @override
  String get personalized => 'Personalized';

  @override
  String get configureFeaturedAlbums => 'Configure Featured Albums';

  @override
  String get noFeaturedAlbums => 'No Featured Albums';

  @override
  String get createSomeAlbumsToSeeThemFeaturedHere =>
      'Create some albums to see them featured here';

  @override
  String get removeFromFeatured => 'Remove from Featured';

  @override
  String get galleryStatistics => 'Gallery Statistics';

  @override
  String get totalImages => 'Total Images';

  @override
  String get albums => 'Albums';

  @override
  String get allImages => 'All Images';

  @override
  String get camera => 'Camera';

  @override
  String get downloads => 'Downloads';

  @override
  String get recent => 'Recent';

  @override
  String get folders => 'Folders';

  // Video player playlist
  @override
  String get videoPlaylist => 'Playlist';

  // Video player screenshot
  @override
  String get takeScreenshot => 'Take Screenshot';

  @override
  String get screenshotSaved => 'Screenshot saved';

  @override
  String get screenshotSavedAt => 'Screenshot saved at';

  @override
  String get screenshotFailed => 'Failed to save screenshot';

  @override
  String get screenshotSavedToFolder =>
      'Screenshot saved to Screenshots folder';

  @override
  String get openScreenshotFolder => 'Open folder';

  @override
  String get viewScreenshot => 'View';

  @override
  String get screenshotNotAvailable => 'Screenshot not available';

  @override
  String get screenshotNotAvailableMessage =>
      'Could not capture this frame. Please wait for the video to load and try again.';

  @override
  String get screenshotFileNotFound => 'Image file not found';

  @override
  String get screenshotCannotOpenTab =>
      'Cannot open folder tab in this context';

  @override
  String get screenshotErrorOpeningFolder => 'Error opening folder';

  @override
  String get closeAction => 'Close';

  @override
  String get pipOverlayEnabled => 'PiP overlay enabled';

  @override
  String get pipAndroidEnableFailed => 'Unable to enable PiP on Android';

  @override
  String pipError(String error) => 'PiP error: $error';

  @override
  String get pipNoSource => 'No video source available to open PiP';

  @override
  String get pipOpenedInSeparateWindow => 'PiP opened in a separate window';

  @override
  String get pipNotSupportedOnPlatform =>
      'PiP is not supported on this platform';

  // Video library
  @override
  String get videoLibrary => 'Video Library';

  @override
  String get videoLibraries => 'Video Libraries';

  @override
  String get createVideoLibrary => 'Create Video Library';

  @override
  String get editVideoLibrary => 'Edit Video Library';

  @override
  String get deleteVideoLibrary => 'Delete Video Library';

  @override
  String get addVideoSource => 'Add Video Source';

  @override
  String get removeVideoSource => 'Remove Source';

  @override
  String get videoSources => 'Video Sources';

  @override
  String get noVideoSources => 'No video sources added yet';

  @override
  String get createImageSource => 'Create Image Source';

  @override
  String get editImageSource => 'Edit Image Source';

  @override
  String get addImageSource => 'Add Image Source';

  @override
  String get removeImageSource => 'Remove Source';

  @override
  String get imageSources => 'Image Sources';

  @override
  String get noImageSources => 'No image sources added yet';

  @override
  String get filterByTags => 'Filter by Tags';

  @override
  String get clearTagFilter => 'Clear Filter';

  @override
  String get recentVideos => 'Recent Videos';

  @override
  String get videoHubTitle => 'Video Hub';

  @override
  String get videoHubWelcome => 'Manage your video libraries';

  @override
  String get manageVideoLibraries => 'Manage Video Libraries';

  @override
  String get videoCount => 'Video Count';

  @override
  String get scanForVideos => 'Scan for Videos';

  @override
  String get rescanLibrary => 'Rescan Library';

  @override
  String deleteVideoLibraryConfirmation(String name) =>
      'Delete video library "$name"?';

  @override
  String get libraryDeletedSuccessfully => 'Library deleted successfully';

  @override
  String get sourceAdded => 'Source added successfully';

  @override
  String get sourceRemoved => 'Source removed successfully';

  @override
  String get selectVideoSource => 'Select Video Source Folder';

  @override
  String get videoLibrarySettings => 'Video Library Settings';

  @override
  String get manageVideoSources => 'Manage Video Sources';

  @override
  String get videoExtensions => 'Video Extensions';

  @override
  String get includeSubdirectories => 'Include Subdirectories';

  @override
  String get noVideosInLibrary => 'No videos in this library';

  @override
  String get libraryCreatedSuccessfully => 'Library created successfully';

  @override
  String videoLibraryCount(int count) => '$count libraries';

  @override
  String get libraryCover => 'Library Cover';

  @override
  String get changeCoverImage => 'Change Cover';

  @override
  String get removeCoverImage => 'Remove Cover';

  @override
  String get coverImageUpdated => 'Cover image updated';

  @override
  String get coverImageRemoved => 'Cover image removed';

  @override
  String get coverImageUpdateFailed => 'Failed to update cover image';

  @override
  String get lastScanLabel => 'Last scan';

  @override
  String get neverScanned => 'Never scanned';

  // Streaming and download dialogs
  @override
  String openFileTypeFile(String fileType) => 'Open $fileType File';
  @override
  String streamDownloadPrompt(String fileType) =>
      '$fileType file type is not directly supported for streaming. Do you want to download it to your device?';
  @override
  String get downloadingFile => 'Downloading file...';
  @override
  String get fileDownloadedSuccess => 'File downloaded successfully';
  @override
  String get errorDownloadingFile => 'Error downloading file';
  @override
  String get errorTitle => 'Error';
  @override
  String get mediaPlaybackError => 'Media playback error';
  @override
  String mediaPlaybackErrorSmbContent(String error) =>
      'Cannot play this SMB file:\n\n$error\n\nPlease check:\n• SMB connection\n• File path\n• File access permission';
  @override
  String mediaPlaybackErrorNativeContent(String error) =>
      'Cannot play this SMB file:\n\n$error\n\nPlease check:\n• SMB connection\n• File path\n• File access permission\n• Native SMB client availability';
  @override
  String get chooseAnotherApp => 'Choose another app...';
  @override
  String get folderProperties => 'Folder Properties';
  @override
  String get createNewFolder => 'Create New Folder';
  @override
  String get createNewFile => 'Create New File';
  @override
  String get folderPropertyPath => 'Path';
  @override
  String get folderPropertyCreated => 'Created';
  @override
  String get folderPropertyContent => 'Content';
  @override
  String get folderPropertySizeDirectChildren => 'Size (direct children)';
  @override
  String get networkServiceNotAvailable => 'Network service not available';
  @override
  String get folderNameLabel => 'Folder Name';
  @override
  String get fileNameLabel => 'File Name';
  @override
  String errorCreatingFile(String error) => 'Error creating file: $error';
  @override
  String get noFileSelectedForBenchmarking =>
      'No file selected for benchmarking';
  @override
  String benchmarkError(String error) => 'Benchmark error: $error';
  @override
  String benchmarkFailed(String error) => 'Benchmark failed: $error';
  @override
  String get saveTagToLocalDatabaseFailed =>
      'Failed to save tag to local database';
  @override
  String saveTagFailed(String error) => 'Failed to save tag: $error';
  @override
  String debugTagsSeeded(int savedCount, int requestedCount) =>
      'Successfully seeded $savedCount/$requestedCount tags';
  @override
  String debugTagsSeedFailed(String error) => 'Error seeding tags: $error';
  @override
  String get debugTagsCleared => 'All tags cleared';
  @override
  String debugTagsClearFailed(String error) => 'Error clearing tags: $error';
  @override
  String addFolderToAlbumFailed(String error) => 'Error adding folder: $error';
  @override
  String addFilesToAlbumFailed(String error) => 'Error adding files: $error';
  @override
  String loadRulesFailed(String error) => 'Error loading rules: $error';
  @override
  String openTerminalFailed(String error) => 'Unable to open terminal: $error';
  @override
  String startCleanupFailed(String error) => 'Unable to start cleanup: $error';
  @override
  String startFormatFailed(String error) => 'Unable to start format: $error';
  @override
  String foundResultsWithTag(int count, String tag) =>
      'Found $count results with tag "$tag"';

  // AI Agent
  @override
  String get aiSearchAgent => 'AI Search Agent';
  @override
  String get aiSearchAgentDescription =>
      'Configure AI providers for intelligent file search';
  @override
  String get aiProvider => 'AI Provider';
  @override
  String get aiProviders => 'AI Providers';
  @override
  String get addProvider => 'Add Provider';
  @override
  String get editProvider => 'Edit Provider';
  @override
  String get deleteProvider => 'Delete Provider';
  @override
  String get providerPreset => 'Provider Preset';
  @override
  String get selectProviderPreset => 'Select a provider preset';
  @override
  String get providerName => 'Provider Name';
  @override
  String get apiType => 'API Type';
  @override
  String get authMode => 'Authentication';
  @override
  String get defaultModel => 'Default Model';
  @override
  String get apiKey => 'API Key';
  @override
  String get codexOauth => 'Codex OAuth';
  @override
  String get endpointUrl => 'Endpoint URL';
  @override
  String get modelName => 'Model Name';
  @override
  String get openAiCompatible => 'OpenAI Compatible';
  @override
  String get anthropic => 'Anthropic';
  @override
  String get temperature => 'Temperature';
  @override
  String get maxTokens => 'Max Tokens';
  @override
  String get systemPrompt => 'System Prompt';
  @override
  String get timeout => 'Timeout (seconds)';
  @override
  String get maxRetries => 'Max Retries';
  @override
  String get testConnection => 'Test Connection';
  @override
  String get connectionSuccess => 'Connection successful';
  @override
  String get aiConnectionFailed => 'Connection failed';
  @override
  String get enableAiSearch => 'Enable AI Search';
  @override
  String get defaultSearchScope => 'Default Search Scope';
  @override
  String get maxContentReadSize => 'Max Content Read Size';
  @override
  String get providerEnabled => 'Provider enabled';
  @override
  String get providerDisabled => 'Provider disabled';
  @override
  String get providerPriority => 'Priority';
  @override
  String get advancedSettings => 'Advanced Settings';
  @override
  String get testingConnection => 'Testing connection...';
  @override
  String get codexOauthDescription =>
      'Use the local Codex/ChatGPT sign-in instead of a raw API key.';
  @override
  String get codexCredentialUnavailable =>
      'Codex credential path is not available on this device.';
  @override
  String get codexCredentialMissing =>
      'Codex OAuth credentials were not found. Run codex login first.';
  @override
  String get launchCodexLogin => 'Launch Codex Login';
  @override
  String get codexLoginLaunched =>
      'Codex login was launched in a separate terminal window.';
  @override
  String get checkCredentials => 'Check Credentials';
  @override
  String deleteProviderConfirmation(String name) =>
      'Are you sure you want to delete the provider "$name"?';
  @override
  String get noProviders => 'No AI providers configured';

  // AI Chat
  @override
  String get aiChat => 'AI Chat';
  @override
  String get askAiToFindFiles => 'Ask AI to find files...';
  @override
  String get sendMessage => 'Send';
  @override
  String get clearChat => 'Clear Chat';
  @override
  String get searchScope => 'Search Scope';
  @override
  String get currentFolder => 'Current Folder';
  @override
  String get recursiveSearch => 'Recursive Search';
  @override
  String get aiTaggedFiles => 'Tagged Files';
  @override
  String get allDrives => 'All Drives';
  @override
  String get findingFiles => 'Finding files...';
  @override
  String get noResultsFound => 'No results found';
  @override
  String get aiSearchResults => 'AI Search Results';
  @override
  String get retryMessage => 'Retry';
  @override
  String get providerFallback => 'Trying next provider...';
  @override
  String get allProvidersFailed => 'All AI providers failed';
  @override
  String get setupAiProvider => 'Set up an AI provider in Settings';
  @override
  String get noProviderConfigured => 'No AI provider configured';
  @override
  String get aiProviderSettings => 'AI provider settings';
  @override
  String get localModelGuideTitle => 'Run AI on your own device';
  @override
  String get localModelGuideIntro =>
      'Cloud providers need an API key and can limit or bill each request. A local model runs right here: free, unlimited, and your files never leave this device.';
  @override
  String get localModelGuideStep1 =>
      'Open Local AI settings with the button below. The list of models opens right away.';
  @override
  String localModelGuideStep2(String installLabel) =>
      'Pick a model and click "$installLabel". It downloads in the background, then works offline.';
  @override
  String get localModelGuideStep3 =>
      'Come back here and pick it in the model menu next to the Send button.';
  @override
  String get localModelGuideNote =>
      'Smaller models need less RAM and answer faster. A Hugging Face token is only needed for gated models.';
  @override
  String get localModelGuideOpenSettings => 'Open Local AI settings';
  @override
  String get localModelGuideLater => 'Later';
  @override
  String get localModelGuideLink => 'Use a free local model';
  @override
  String get installLocalModel => 'Install a model';
  @override
  String get localModelRecommended => 'Recommended';
  @override
  String get localModelInstalledBadge => 'Installed';
  @override
  String get localModelBackgroundHint =>
      'Downloads keep running in the background, so you can close this window.';
  @override
  String localModelDownloading(String modelName) => 'Downloading $modelName';
  @override
  String localModelReady(String modelName) =>
      '$modelName is installed and ready';
  @override
  String get relevanceScore => 'Relevance';
  @override
  String get aiExplanation => 'AI Explanation';
  @override
  String get aiSearchMode => 'AI Search';
  @override
  String get switchToAiSearch => 'Switch to AI search';
  @override
  String get switchToNormalSearch => 'Switch to normal search';
  @override
  String get aiChatTab => 'AI Chat';
  @override
  String get suggestRecentPhotos => 'Find recent photos';
  @override
  String get suggestLargeVideos => 'Show large videos';
  @override
  String get suggestTaggedFiles => 'Files tagged as...';
  @override
  String get fetchModels => 'Fetch Models';
  @override
  String get fetchingModels => 'Fetching models...';
  @override
  String get loadingModels => 'Loading models...';
  @override
  String get noModelsFound => 'No models found';
  @override
  String get noModelConfigured => 'No model';
  @override
  String get selectModel => 'Select a model';
  @override
  String get modelSearchHint => 'Search models...';
  @override
  String fetchModelsError(String error) => 'Failed to fetch models: $error';
  @override
  String get newConversation => 'New Chat';
  @override
  String get conversations => 'Conversations';
  @override
  String get deleteConversation => 'Delete conversation';
  @override
  String get noConversations => 'No conversations yet';

  // CB Agent rebrand
  @override
  String get cbAgent => 'CB Agent';
  @override
  String get cbAgentTitle => 'CB Agent';
  @override
  String get cbAgentSubtitle => 'Built-in AI assistant for CB File Hub';

  // Disk Cleaner (CB Agent skill)
  @override
  String get cbAgentCleanerTitle => 'Cleaner';
  @override
  String get diskCleanerNotAvailable =>
      'Disk Cleaner is available on Windows and macOS';
  @override
  String get diskCleanerScanTitle => 'Scan for junk files';
  @override
  String get diskCleanerScanRunning => 'Scanning...';
  @override
  String get diskCleanerScanDone => 'Scan complete';
  @override
  String get diskCleanerCleanTitle => 'Clean junk files';
  @override
  String get diskCleanerCleanDone => 'Cleanup complete';
  @override
  String get diskCleanerAskAgent => 'Ask CB Agent';

  @override
  String get diskCleanerSuggestAndSelect => 'Quick review';
  @override
  String get diskCleanerQuickReviewHint =>
      'Explains every group from scan metadata; AI checks only the few unclear ones.';
  @override
  String get diskCleanerFullAiReview => 'Full AI review';
  @override
  String get diskCleanerFullAiReviewHint =>
      'AI assesses every group, largest first. Slow on a local model; stop and resume any time.';
  @override
  String get diskCleanerFullAiReviewRequest =>
      'Review every group of the scan results with AI, largest first: what the data is and '
      'whether to keep it or consider removing it. Do not read file contents, select files '
      'or delete anything. Answer in English.';
  @override
  String get diskCleanerStopAiReview => 'Stop AI review';
  @override
  String get diskCleanerAiReviewOptions => 'AI review options';
  @override
  String get diskCleanerSelectionMenu => 'Select';
  @override
  String get diskCleanerAiNeedsFreshScan =>
      'Showing saved results. Scan again so AI reviews the current disk.';
  @override
  String get diskCleanerAiWaitForScan =>
      'Wait for the scan to finish to review with AI.';
  @override
  String get diskCleanerAiWaitForCleanup =>
      'Finish the current cleanup review before asking AI.';
  @override
  String diskCleanerAiReviewProgress(int percent) => 'AI $percent%';
  @override
  String get diskCleanerDashboardTitle => 'Overview';
  @override
  String get diskCleanerDashboardHint =>
      'Pick a card to see details and filter them.';
  @override
  String get diskCleanerDashboardHeavyFolders => 'Heavy folders';
  @override
  String get diskCleanerDashboardLargeFiles => 'Large files';
  @override
  String get diskCleanerDashboardOldUnused => 'Old & unused';
  @override
  String get diskCleanerDashboardKnownCauses => 'Known space hogs';
  @override
  String get diskCleanerDashboardFileTypes => 'By file type';
  @override
  String get diskCleanerDashboardAllTypes => 'All types';
  @override
  String get diskCleanerDashboardNoMatches =>
      'Nothing matches these conditions.';
  @override
  String diskCleanerDashboardCount(int count) =>
      count == 1 ? '1 item' : '$count items';
  @override
  String diskCleanerDashboardAtLeast(String size) => 'At least $size';
  @override
  String diskCleanerDashboardUnusedFor(String age) => 'Unused $age+';
  @override
  String diskCleanerDashboardMonths(int months) => '$months months';
  @override
  String diskCleanerDashboardYears(int years) =>
      years == 1 ? '1 year' : '$years years';
  @override
  String diskCleanerDashboardOfDisk(String percent) => '$percent of disk';
  @override
  String diskCleanerFileTypeLabel(String group) => switch (group) {
    'video' => 'Videos',
    'disk_image' => 'Disk images (ISO, VHD…)',
    'archive' => 'Archives',
    'installer' => 'Installers',
    'ai_model' => 'AI models',
    'database_mail' => 'Databases & mail',
    'audio' => 'Audio',
    'image_raw' => 'RAW & design images',
    'dump_log' => 'Dumps & logs',
    'game_data' => 'Game data',
    'other' => 'Other files',
    _ => group,
  };
  @override
  String get diskCleanerAdviceFromScan => 'Based on scan metadata';
  @override
  String get diskCleanerAdviceFromAi => 'AI recommendation';

  @override
  String get diskCleanerAiSelectRecommendationsRequest =>
      'Give a quick overview from scan metadata: what the data is and whether '
      'to keep it or consider removing it. Use short group explanations; '
      'review only a small number of unclear groups with AI. '
      'Do not read file contents, select files or delete anything. Answer in English.';
  @override
  String get diskCleanerAgentAnalysisTitle => 'CB Agent analysis';
  @override
  String diskCleanerAgentGroupCount(int count) =>
      '$count entries assessed together';
  @override
  String get diskCleanerAgentInspecting => 'CB Agent is examining this item';
  @override
  String get diskCleanerAgentCanClean => 'Can clean';
  @override
  String get diskCleanerAgentNeedsReview => 'Review first';
  @override
  String get diskCleanerAgentKeep => 'Keep';
  @override
  String get diskCleanerAiInspectItemRequest =>
      'Read get_current_cleaner_scan, then inspect this exact path using '
      'inspect_cleaner_scan_item and show your assessment on the scan screen '
      'using set_cleaner_scan_item_analysis with select:false. Explain whether '
      'to clean, review or keep it. Answer in English.';
  @override
  String get diskCleanerMoveToRecycleBin => 'Move to Recycle Bin';
  @override
  String get diskCleanerPermanentDelete => 'Permanent delete';
  @override
  String get diskCleanerSelectCategories => 'Select categories';
  @override
  String get diskCleanerSelectDrives => 'Select drives';
  @override
  String get diskCleanerScanAgain => 'Scan again';
  @override
  String get diskCleanerCachedResultStatus =>
      'Showing the previous scan (cached result). Scan again to refresh.';

  // Disk Cleaner — extended UI strings
  @override
  String get diskCleanerCancel => 'Cancel';
  @override
  String get diskCleanerShowCleanableOnly => 'Show cleanable only';
  @override
  String diskCleanerCleanableOnlyChip(int count) => 'Cleanable only ($count)';
  @override
  String get diskCleanerCheckAllCleanable => 'Check all cleanable';
  @override
  String get diskCleanerUncheckAll => 'Uncheck all';

  @override
  String get diskCleanerColumnName => 'Name';
  @override
  String get diskCleanerColumnSize => 'Size';
  @override
  String get diskCleanerColumnPercentOfParent => '% of Parent';
  @override
  String get diskCleanerColumnFiles => 'Files';
  @override
  String get diskCleanerBuildingTree => 'Building disk tree...';
  @override
  String get diskCleanerNoFilesFound => 'No files found';
  @override
  String get diskCleanerAnalyzingDisk => 'Analyzing disk usage...';
  @override
  String get diskCleanerPieChartPending =>
      'Pie chart will appear after scan completes.';
  @override
  String get diskCleanerPieEmpty => 'Empty';
  @override
  String get diskCleanerPreparingFiles => 'Preparing files...';
  @override
  String get diskCleanerCleaning => 'Cleaning...';
  @override
  String diskCleanerQueuedCleanups(int count) => '$count cleanup(s) queued';
  @override
  String diskCleanerPreparingProgress(int count) =>
      'Preparing files · $count found';
  @override
  String get diskCleanerScanningSelectedDirs =>
      'Scanning selected directories...';
  @override
  String get diskCleanerDeletingJunkHint =>
      'Deleting selected items. If a file fails, you can skip it or try again.';
  @override
  String get diskCleanerPermanentDeleteLabel => 'Permanent delete';
  @override
  String get diskCleanerRecycleBinLabel => 'Recycle Bin';
  @override
  String get diskCleanerDeletingItems => 'Deleting items...';
  @override
  String get diskCleanerReviewMode => 'Review mode';
  @override
  String get diskCleanerBackToResults => 'Back to results';
  @override
  String get diskCleanerReviewByAgent => 'Review by CB Agent';
  @override
  String get diskCleanerPermanentlyDeleting => 'Permanently deleting...';
  @override
  String get diskCleanerMovingToRecycleBin => 'Moving to Recycle Bin...';
  @override
  String get diskCleanerUpdatingResults => 'Updating results...';
  @override
  String get diskCleanerWaitingDecision => 'Waiting for your decision...';
  @override
  String get diskCleanerFileInUse =>
      'This file appears to be in use by another application.';
  @override
  String get diskCleanerRetryInUseHint =>
      'Retrying now will usually fail again until the app or process using this file is closed.';
  @override
  String get diskCleanerBlockedBy => 'Blocked by:';
  @override
  String get diskCleanerSkipAllRemaining => 'Skip all remaining items';
  @override
  String get diskCleanerSkip => 'Skip';
  @override
  String get diskCleanerTryAgain => 'Try again';
  @override
  String get diskCleanerProtectedLabel => 'Cannot delete';
  @override
  String get diskCleanerProtectedReason =>
      'This item contains or belongs to essential system data. CB Cleaner keeps it protected, including when using administrator access. You can still inspect its disk usage.';
  @override
  String get diskCleanerPermanentDeleteConfirmTitle => 'Permanent delete?';
  @override
  String diskCleanerPermanentDeleteFromBinContent(int count, String size) =>
      'This will permanently delete $count items ($size) from your Recycle Bin. They cannot be restored after this.';
  @override
  String diskCleanerPermanentDeleteSelectedContent(int count, String size) =>
      'This will permanently delete $count selected items ($size). They cannot be restored after this.';
  @override
  String get diskCleanerColumnFileName => 'File name';
  @override
  String get diskCleanerColumnPath => 'Path';
  @override
  String get diskCleanerColumnCategory => 'Category';
  @override
  String get diskCleanerRecycleBinEmpty =>
      'No items are currently in the Recycle Bin.';
  @override
  String diskCleanerItemsInRecycleBin(int count, String size) =>
      '$count items in Recycle Bin ($size)';
  @override
  String diskCleanerSkippedInUseSnack(int count) =>
      'Skipped $count file(s) currently in use. Details were logged.';
  @override
  String diskCleanerSkippedAfterFailureSnack(int count) =>
      'Skipped $count file(s) after delete failed.';
  @override
  String diskCleanerFreedBadge(String size, int count) =>
      'Freed $size  •  $count items';
  @override
  String diskCleanerFailedBadge(int count) => '$count failed';
  @override
  String diskCleanerInUseBadge(int count) => '$count in use';
  @override
  String diskCleanerSkippedBadge(int count) => '$count skipped';
  @override
  String diskCleanerSkippedInUseBanner(int count) =>
      'Skipped $count file(s) currently in use. See logs for the full path list.';
  @override
  String diskCleanerSkippedByUserBanner(int count) =>
      'Skipped $count file(s) after delete failed because you chose Skip.';
  @override
  String diskCleanerDeletedPermanentlyBody(int count) =>
      'Deleted $count items permanently.';
  @override
  String diskCleanerFreedSpace(String size) => 'Freed $size';
  @override
  String diskCleanerPermanentDeleteFinished(int count) =>
      'Permanent delete finished for $count items.';
  @override
  String diskCleanerPermanentDeletingProgress(int done, int total) =>
      'Permanently deleting... $done / $total';
  @override
  String get diskCleanerDeletingLabel => 'Deleting...';
  @override
  String get diskCleanerRemaining => 'remaining';
  @override
  String diskCleanerDriveFree(String label, String size) =>
      '$label  $size free';
  @override
  String diskCleanerFilesCount(int count) => '$count files';
  @override
  String diskCleanerDirsCount(int count) => '$count dirs';
  @override
  String get diskCleanerStarting => 'Starting...';
  @override
  String diskCleanerDriveSummary(String path, String size, int count) =>
      '$path  $size  •  $count files';
  @override
  String get diskCleanerGrowthTitle => 'Recently increased folders';
  @override
  String diskCleanerGrowthFilter(int count) => 'Recently increased ($count)';
  @override
  String diskCleanerGrowthIncrease(String size) => '+$size';
  @override
  String diskCleanerGrowthCurrentSize(String size) => 'Current size: $size';
  @override
  String diskCleanerAgentPath(String path) => 'CB Agent: $path';
  @override
  String diskCleanerItemsBytes(int count, String size) =>
      '$count items • $size';
  @override
  String diskCleanerSizeFiles(String size, int files) => '$size • $files files';

  @override
  String diskCleanerRolledUpItems(int items) => '$items smaller items';
  @override
  String diskCleanerScannedProgress(String size, int files) =>
      '$size scanned • $files files';
  @override
  String get diskCleanerPieChartPendingScan =>
      'Pie chart will appear as soon as scan completes';
  @override
  String get diskCleanerIncrementalScanTitle => 'Incremental scan';
  @override
  String diskCleanerIncrementalScanProgress(int count) =>
      'Updated $count changed folder(s)';
  @override
  String get diskCleanerFullScanFallback =>
      'Incremental scan unavailable — full scan completed';
  @override
  String get diskCleanerOldLargeTitle => 'Old and large items';
  @override
  String get diskCleanerOldLargeSubtitle =>
      'Review hints only. Filesystem timestamps do not prove an item is unused.';
  @override
  String get diskCleanerOldLargeAll => 'All';
  @override
  String get diskCleanerOldLargeFiles => 'Files';
  @override
  String get diskCleanerOldLargeFolders => 'Folders';
  @override
  String diskCleanerOldLargeLastActivity(String date) =>
      'Last activity hint: $date';
  @override
  String get diskCleanerOldLargeReviewOnly => 'Review only';
  @override
  String get diskCleanerOldLargeEmpty =>
      'No old, large files or folders were found.';
  @override
  String diskCleanerScanningPath(String path) => 'Scanning $path';
  @override
  String diskCleanerProcessedCount(int done, int total) =>
      '$done / $total processed';
  @override
  String diskCleanerJunkSummary(String size) => 'Junk: $size';
  @override
  String get diskCleanerContinue => 'Continue';
  @override
  String get diskCleanerAiPanelUnavailable =>
      'AI panel not available in this context';
  @override
  String get diskCleanerAskAgentAboutThis => 'Ask CB Agent about this';
  @override
  String get diskCleanerAiDeleteAnalysisIntro =>
      'Please analyze whether I should delete this file or folder:';
  @override
  String get diskCleanerAiLabelPath => 'Path';
  @override
  String get diskCleanerAiLabelType => 'Type';
  @override
  String get diskCleanerAiLabelName => 'Name';
  @override
  String get diskCleanerAiLabelSize => 'Size';
  @override
  String get diskCleanerAiLabelFiles => 'Files';
  @override
  String get diskCleanerAiTypeFile => 'File';
  @override
  String get diskCleanerAiTypeFolder => 'Folder';
  @override
  String diskCleanerAiCategoryMarkedJunk(String category) =>
      'Category: $category (marked as junk)';
  @override
  String get diskCleanerAiNotMarkedAsJunk => 'Not marked as junk by rules.';
  @override
  String get diskCleanerAiDeleteAnalysisQuestion =>
      'Explain what this file or folder is likely used for, whether it is safe to delete, what risks I should consider, and give a clear recommendation: delete, keep, or review manually.';
  @override
  String diskCleanerScanFailedMsg(String error) => 'Scan failed: $error';
  @override
  String diskCleanerCleanupFailedMsg(String error) => 'Cleanup failed: $error';
  @override
  String diskCleanerPermanentDeleteFailedMsg(String error) =>
      'Permanent delete failed: $error';
  @override
  String diskCleanerAgentFoundJunk(int count, String size) =>
      'CB Agent found $count junk items ($size)';
  @override
  String diskCleanerAndMoreItems(int count) => '... and $count more items';
  @override
  String diskCleanerSelectedBytes(String size, String total) =>
      'Selected: $size / $total';
  @override
  String diskCleanerReviewModeSelected(String size) =>
      'Review mode • Selected: $size';
  @override
  String diskCleanerDeletePermanentlyButton(String size) =>
      'Delete $size permanently';
  @override
  String diskCleanerMoveToRecycleBinButton(String size) =>
      'Move $size to Recycle Bin';
  @override
  String diskCleanerReviewAndClean(String size) => 'Review $size & clean';
  @override
  String diskCleanerPermanentDeletedSuccess(int count, String size) =>
      'Permanently deleted $count items ($size)';
  @override
  String diskCleanerPermanentDeletedWithInUse(
    int count,
    String size,
    int skipped,
  ) =>
      'Permanently deleted $count items ($size). Skipped $skipped in-use file(s); details were logged.';
  @override
  String diskCleanerPermanentDeletedWithSkipped(
    int count,
    String size,
    int skipped,
  ) =>
      'Permanently deleted $count items ($size). Skipped $skipped file(s) after delete failed.';

  // Cleaner - drive picker, quick clean, junk reasons
  @override
  String get diskCleanerDriveLowSpace => 'Low space';
  @override
  String diskCleanerDriveCapacity(String used, String total, String free) =>
      '$used of $total used · $free free';
  @override
  String diskCleanerLastScanFound(String when, String junk) =>
      'Last scan $when · found $junk of junk';
  @override
  String get diskCleanerTimeJustNow => 'just now';
  @override
  String get diskCleanerTimeToday => 'today';
  @override
  String get diskCleanerTimeYesterday => 'yesterday';
  @override
  String diskCleanerTimeDaysAgo(int days) => '$days days ago';
  @override
  String diskCleanerTimeWeeksAgo(int weeks) =>
      weeks == 1 ? 'a week ago' : '$weeks weeks ago';
  @override
  String diskCleanerTimeMonthsAgo(int months) =>
      months <= 1 ? 'a month ago' : '$months months ago';
  @override
  String get diskCleanerQuickCleanHint =>
      'Old temporary files, browser and app caches, crash reports. Apps rebuild these on demand.';
  @override
  String get diskCleanerQuickCleanButton => 'Quick clean';
  @override
  String get diskCleanerQuickCleanNothing => 'Nothing safe to clean right now';
  @override
  String get diskCleanerQuickCleanRecycleNote =>
      'Everything goes to the Recycle Bin, so you can restore it from there.';
  @override
  String get diskCleanerQuickCleanSafetyNote =>
      'Only files unchanged for a day are included; temporary files, shader and package caches need a week. Close apps and finish installs/builds before cleaning. Locked files are skipped.';
  @override
  String get cleanerSmartCleanTitle => 'Smart Clean';
  @override
  String get cleanerSmartCleanUtilityDescription => 'Safe junk in one click';
  @override
  String get cleanerSmartCleanIntro =>
      'Finds old temporary files, system and Electron caches, package downloads and crash reports. Shows what must be rebuilt or downloaded again. Documents, settings and installed libraries are kept.';
  @override
  String get cleanerSmartCleanScan => 'Scan';
  @override
  String cleanerSmartCleanScanningCategory(String category) =>
      'Checking $category...';
  @override
  String get cleanerSmartCleanPreparing => 'Getting ready...';
  @override
  String cleanerSmartCleanItemCount(int count) => '$count items';
  @override
  String cleanerSmartCleanCleanButton(String size) => 'Clean $size';
  @override
  String get cleanerSmartCleanAllCleanTitle => 'Your device is tidy';
  @override
  String get cleanerSmartCleanPermanentBadge => 'Permanent';
  @override
  String get cleanerSmartCleanRecycleBinWarning =>
      'Not selected by default. Items in the Recycle Bin are deleted permanently and cannot be restored.';
  @override
  String cleanerSmartCleanMoreItems(int count) => 'and $count more';
  @override
  String get cleanerSmartCleanDoneTitle => 'Clean complete';
  @override
  String cleanerSmartCleanDoneMoved(String size, String destination) =>
      'Moved $size to the $destination';
  @override
  String cleanerSmartCleanDonePermanent(String size) =>
      'Permanently deleted $size from the Recycle Bin';
  @override
  String cleanerSmartCleanDoneSkipped(int count) =>
      '$count items were skipped because they are in use or could not be removed.';
  @override
  String cleanerSmartCleanDoneHint(String destination) =>
      'Disk space is fully freed once you empty the $destination.';
  @override
  String get cleanerSmartCleanBusy =>
      'Another scan is running. Try again when it finishes.';
  @override
  String get cleanerSmartCleanPermanentConfirmTitle => 'Empty the Recycle Bin?';
  @override
  String cleanerSmartCleanPermanentConfirmBody(String size) =>
      '$size in the Recycle Bin will be deleted permanently. The other selected items go to the Recycle Bin as usual.';
  @override
  String get cleanerSmartCleanConfirmClean => 'Clean';
  @override
  String cleanerSmartCleanReclaimable(String size) =>
      'Found $size of safe junk';
  @override
  String cleanerSmartCleanSelected(String size, int count) =>
      'Selected $size ($count items)';
  @override
  String get cleanerSmartCleanChecksLabel => 'What gets checked';
  @override
  String cleanerSmartCleanMostlyFrom(String apps) => 'Mostly from $apps';
  @override
  String get cleanerSmartCleanAskAgentTempTooltip =>
      'Ask CB Agent which temp files are safe to clean and which apps may '
      'still use them';
  @override
  String cleanerSmartCleanAgentTempIntro(int count, String size, int days) =>
      'Smart Clean listed $count items ($size) in my temp folders. It picks '
      'items whose recorded last change is at least $days days old; for a '
      'folder that time can miss changes to files inside it.';
  @override
  String get cleanerSmartCleanAgentTempLargest => 'Largest items:';
  @override
  String get cleanerSmartCleanAgentTempRequest =>
      'Call get_tool_guide {"topic":"temp"}, then analyze_temp_folder. For '
      'these items, tell me what is safe to clean, what needs a closer look, '
      'and which apps may still be using them. Report what you observed '
      '(last change, open files, running apps); do not claim anything is '
      'unused.';
  @override
  String get cleanerSmartCleanUnknownApp => 'Unknown app';
  @override
  String cleanerSmartCleanFolderSource(String folder) => 'Folder "$folder"';
  @override
  String cleanerSmartCleanOtherSources(int count) => '$count other sources';
  @override
  String cleanerSmartCleanShowMoreSources(int count, int remaining) =>
      'Show $count more ($remaining left)';
  @override
  String get cleanerSmartCleanKindWebCache => 'Web cache';
  @override
  String get cleanerSmartCleanKindCodeCache => 'Compiled script cache';
  @override
  String get cleanerSmartCleanKindGpuCache => 'GPU shader cache';
  @override
  String get cleanerSmartCleanKindAppCache => 'App cache';
  @override
  String get cleanerSmartCleanKindThumbnailCache => 'Thumbnail database';
  @override
  String get cleanerSmartCleanKindTempFile => 'Temporary files';
  @override
  String get cleanerSmartCleanKindInstaller => 'Installer leftovers';
  @override
  String get cleanerSmartCleanKindLog => 'Logs';
  @override
  String get cleanerSmartCleanKindCrashReport => 'Crash reports';
  @override
  String get cleanerSmartCleanKindDeletedFile => 'Deleted files';
  @override
  String get cleanerSmartCleanKindOther => 'Other files';
  @override
  String get cleanerSmartCleanKindWebCacheInfo =>
      'Pages, images and media already downloaded. They are downloaded again when needed, so sites may load a little slower at first.';
  @override
  String get cleanerSmartCleanKindCodeCacheInfo =>
      'Scripts the app compiled ahead of time. They are compiled again the next time the app opens.';
  @override
  String get cleanerSmartCleanKindGpuCacheInfo =>
      'Graphics shaders compiled for your GPU. Rebuilt on the next launch.';
  @override
  String get cleanerSmartCleanKindAppCacheInfo =>
      'Data the app keeps to start or load faster. The app downloads or rebuilds it when needed.';
  @override
  String get cleanerSmartCleanKindThumbnailCacheInfo =>
      'Previews File Explorer shows for pictures and videos. Windows recreates them as you open folders.';
  @override
  String get cleanerSmartCleanKindTempFileInfo =>
      'Scratch files the app left behind after it finished. Nothing reads them again.';
  @override
  String get cleanerSmartCleanKindInstallerInfo =>
      'Setup packages unpacked during an install or update. Reinstalling downloads them again.';
  @override
  String get cleanerSmartCleanKindLogInfo =>
      'Records of what the app did. Only useful while troubleshooting a problem.';
  @override
  String get cleanerSmartCleanKindCrashReportInfo =>
      'Saved when the app crashed or froze. Keep them only if you plan to send them to the developer.';
  @override
  String get cleanerSmartCleanKindDeletedFileInfo =>
      'Files you deleted earlier. Emptying the Recycle Bin removes them for good.';
  @override
  String get cleanerSmartCleanKindOtherInfo =>
      'Small amounts from several apps, each too small to list on its own.';
  @override
  String get cleanerSmartCleanImpactRebuilt => 'Rebuilt automatically';
  @override
  String get cleanerSmartCleanImpactDiagnostic => 'Only for troubleshooting';
  @override
  String get cleanerSmartCleanImpactPermanent => 'Cannot be restored';
  @override
  String get cleanerSmartCleanInstalledBadge => 'Installed';
  @override
  String get diskCleanerCategoryWindowsTemp => 'Windows temporary files';
  @override
  String get diskCleanerCategoryBrowserCache => 'Browser caches';
  @override
  String get diskCleanerCategoryRecycleBin => 'Recycle Bin';
  @override
  String get diskCleanerCategoryThumbnailCache => 'Thumbnail cache';
  @override
  String get diskCleanerCategoryAppCache => 'App caches';
  @override
  String get diskCleanerCategoryCrashLogs => 'Crash dumps and logs';
  @override
  String get diskCleanerCategoryWindowsUpdate => 'Windows Update cache';
  @override
  String get diskCleanerCategoryPrefetch => 'Prefetch data';
  @override
  String get diskCleanerCategoryDeliveryOptimization =>
      'Delivery Optimization files';
  @override
  String get diskCleanerCategoryDevCache => 'Developer caches';
  @override
  String get diskCleanerCategorySystemCache => 'Windows shader cache';
  @override
  String get diskCleanerCategoryPackageDownloads => 'Package download caches';
  @override
  String get diskCleanerCategoryElectronCache => 'Electron app caches';
  @override
  String get diskCleanerReasonSystemCache =>
      'DirectX shader cache older than a week. Games may take longer or stutter while shaders compile again. Close games before cleaning.';
  @override
  String get diskCleanerReasonPackageDownloads =>
      'npm, pip, Cargo, NuGet HTTP and Composer download caches older than a week. Future installs may download or build packages again and need internet. Installed libraries are kept. Finish package installs and builds before cleaning.';
  @override
  String get diskCleanerReasonElectronCache =>
      'Web, JavaScript and GPU caches in supported Electron apps. Close the apps before cleaning. Caches rebuild; passwords, settings, IndexedDB and offline service-worker data are kept.';
  @override
  String get cleanerSmartCleanImpactRedownload => 'May download again';
  @override
  String get diskCleanerCategoryXcodeBuild => 'Old Xcode build files';
  @override
  String get diskCleanerReasonXcodeBuild =>
      'Generated build products, intermediates, indexes and module caches unchanged for at least 7 days. Close Xcode and stop builds first. Sources, package checkouts, archives and dSYMs are kept. The next build and indexing may take longer.';
  @override
  String get diskCleanerCategoryXcodeJunk =>
      'Old Xcode caches and device symbols';
  @override
  String get diskCleanerReasonXcodeJunk =>
      "Xcode's download cache and Simulator caches and logs unchanged for at least 7 days, plus device debug symbols (DeviceSupport) unchanged for 90 days; the newest symbol set of each platform is kept. Close Xcode and Simulator first. Projects, archives, simulators and their apps are kept.";
  @override
  String get diskCleanerCategoryXcodeSimulatorData =>
      'Old caches and logs inside simulators';
  @override
  String get diskCleanerReasonXcodeSimulatorData =>
      'iOS system logs and caches inside simulators that are shut down, unchanged for at least 7 days. Close Simulator first. The simulators, their installed apps and app data are kept; iOS rebuilds the caches when needed.';
  @override
  String get cleanerSmartCleanKindDeviceSymbols => 'Device debug symbols';
  @override
  String get cleanerSmartCleanKindDeviceSymbolsInfo =>
      'Symbols Xcode copied from an iPhone, iPad, Apple Watch, Apple TV or Vision Pro to debug it. A whole OS version is removed or kept; Xcode copies it again, which takes a few minutes, the next time that device is used for debugging.';
  @override
  String get cleanerOldFilesTitle => 'Old downloads — review only';
  @override
  String get cleanerOldFilesDescription =>
      'Up to 200 of the largest files in the default Downloads folder unchanged for at least 90 days. Last modified is not last opened and does not prove a file is unused. These files are never selected for cleanup. Open their folder to inspect them.';
  @override
  String cleanerOldFilesCount(int count) => '$count files to inspect';
  @override
  String cleanerOldFilesModified(String date) => 'Last modified: $date';
  @override
  String cleanerNewestFileInside(String date) => 'Newest file inside: $date';
  @override
  String get cleanerOldFilesShowMore => 'Show more files';
  @override
  String get diskCleanerReasonWindowsTemp =>
      'Left behind by apps. Safe to remove; nothing depends on it.';
  @override
  String get diskCleanerReasonBrowserCache =>
      'Your browser rebuilds this on demand. Pages may load slightly slower once.';
  @override
  String get diskCleanerReasonRecycleBin =>
      'Already deleted files waiting to be emptied.';
  @override
  String get diskCleanerReasonThumbnailCache =>
      'Windows regenerates thumbnails the next time you open a folder.';
  @override
  String get diskCleanerReasonAppCache =>
      'Temporary app data. Apps recreate it; you stay signed in.';
  @override
  String get diskCleanerReasonCrashLogs =>
      'Diagnostic files from past crashes. Only useful for troubleshooting.';
  @override
  String get diskCleanerReasonWindowsUpdate =>
      'Installers for updates that are already applied.';
  @override
  String get diskCleanerReasonPrefetch =>
      'App launch hints. Windows rebuilds them over the next few launches.';
  @override
  String get diskCleanerReasonDeliveryOptimization =>
      'Update files cached for sharing with other PCs on your network.';
  @override
  String get diskCleanerReasonDevCache =>
      'Build and package caches. Your tools re-download or rebuild them.';
  @override
  String get diskCleanerReasonGeneric =>
      'Matched a known junk location and is safe to remove.';

  // Cleaner - tree preset views
  @override
  String get diskCleanerPresetTooltip => 'Filter the tree';
  @override
  String get diskCleanerPresetAll => 'Everything';
  @override
  String get diskCleanerPresetLargeFiles => 'Files over 1 GB';
  @override
  String get diskCleanerPresetLogsCaches => 'Logs and caches';
  @override
  String get diskCleanerPresetInstallers => 'Installers and archives';

  // Cleaner - cleaned screen outcome
  @override
  String diskCleanerFreeSpaceBeforeAfter(String before, String after) =>
      'Free space: $before → $after';
  @override
  String get diskCleanerGrowthWatchTitle => 'Growing since your last scan';
  @override
  String diskCleanerGrowthWatchLine(String path, String size) =>
      '$path  +$size';

  // Cleaner App Insights
  @override
  String get cleanerUtilitiesTitle => 'CB Agent Cleaner';
  @override
  String get cleanerUtilitiesSubtitle =>
      'Utilities that help keep this PC fast and organized';
  @override
  String get cleanerUtilitiesStorageGroup => 'Storage';
  @override
  String get cleanerDiskUsageTitle => 'Disk usage';
  @override
  String get cleanerDiskUtilityDescription =>
      'Inspect folders and safely clean confirmed junk';
  @override
  String get cleanerAppsTitle => 'Apps';
  @override
  String get cleanerAppsUtilityDescription =>
      'Find large or rarely used apps and review their data';

  // Cleaner - space usage causes (Disk usage dashboard)
  @override
  String cleanerSuggestionTitle(String id) => switch (id) {
    'downloads_leftovers' => 'Old installers and archives in Downloads',
    'old_large_files' => 'Large files not used for a long time',
    'node_modules' => 'node_modules folders',
    'hibernation_file' => 'Hibernation file',
    'previous_windows' => 'Previous Windows installation',
    'wsl_disk' => 'WSL Linux disk',
    'docker_data' => 'Docker Desktop data',
    'virtual_machine_disk' => 'Virtual machine disks',
    'game_library' => 'Installed games',
    'phone_backup' => 'iPhone / iPad backups',
    'android_dev' => 'Android SDK and emulators',
    'ai_models' => 'Downloaded AI models',
    _ => id,
  };
  @override
  String cleanerSuggestionDetail(String id) => switch (id) {
    'downloads_leftovers' =>
      'Installers, disk images and archives not touched for 30+ days. They '
          'are usually only needed once.',
    'old_large_files' =>
      'Your own large files with no recent activity. Old does not mean '
          'unneeded: move them to another drive if unsure.',
    'node_modules' =>
      'JavaScript dependencies. Remove them from projects you no longer work '
          'on; "npm install" restores them.',
    'hibernation_file' =>
      'Stores memory for hibernate and Fast Startup. Run "powercfg /h off" '
          'in an admin terminal to remove it if you do not use hibernate.',
    'previous_windows' =>
      'Kept after a Windows upgrade so you can roll back. Remove it under '
          'Storage > Temporary files once the upgrade is stable.',
    'wsl_disk' =>
      'Linux virtual disk that does not shrink by itself. Delete files '
          'inside Linux, run "wsl --shutdown", then compact the disk.',
    'docker_data' =>
      'Images, containers and build cache. Check with "docker system df" '
          'and prune what you no longer need.',
    'virtual_machine_disk' =>
      'Virtual machine disks. Remove unused VMs from their VM manager.',
    'game_library' =>
      'Uninstall games you no longer play from their launcher; they can be '
          'downloaded again.',
    'phone_backup' =>
      'Device backups from Apple Devices / iTunes. Delete old backups from '
          'the app.',
    'android_dev' =>
      'Remove unused system images and emulators from Android Studio.',
    'ai_models' =>
      'Model files from tools like Ollama or LM Studio. Remove models you no '
          'longer use from the tool.',
    _ => '',
  };
  @override
  String get cleanerAppsLoading => 'Analyzing installed apps...';
  @override
  String get cleanerAppsUnavailable =>
      'App insights will be available after the disk scan completes.';
  @override
  String cleanerAppsLoadFailed(String error) =>
      'Could not analyze installed apps: $error';
  @override
  String get cleanerAppsPartialBanner =>
      'Some app information is unavailable. Refresh to try again.';
  @override
  String get cleanerAppsQuickScanHint =>
      'Loads installed apps without scanning the drive. Sizes use Windows estimates unless Disk usage has already measured them.';
  @override
  String get cleanerAppsSearchHint => 'Search apps';
  @override
  String get cleanerAppsFilterAll => 'All';
  @override
  String get cleanerAppsFilterAttention => 'Review';
  @override
  String get cleanerAppsFilterLarge => 'Large';
  @override
  String get cleanerAppsFilterStale => 'Rarely used';
  @override
  String get cleanerAppsFilterCleanable => 'Cleanable';
  @override
  String get cleanerAppsSortLabel => 'Sort';
  @override
  String get cleanerAppsSortSize => 'Largest first';
  @override
  String get cleanerAppsSortName => 'Name';
  @override
  String get cleanerAppsSortLastOpened => 'Oldest activity';

  @override
  String get cleanerAppsSortInstalledNewest => 'Newest install/update';

  @override
  String get cleanerAppsLargeThresholdLabel => 'Large app';
  @override
  String get cleanerAppsStaleThresholdLabel => 'Not seen';
  @override
  String cleanerAppsDays(int days) => '$days days';
  @override
  String get cleanerAppsSummaryFootprint => 'Confirmed footprint';
  @override
  String get cleanerAppsSummaryAttention => 'Worth reviewing';
  @override
  String get cleanerAppsSummaryLarge => 'Large apps';
  @override
  String get cleanerAppsSummaryStale => 'Not seen recently';
  @override
  String get cleanerAppsSummaryCleanable => 'Cleanable cache';
  @override
  String cleanerAppsThresholdAtLeast(String size) => '$size or larger';
  @override
  String cleanerAppsNotSeenForDays(int days) =>
      'No recorded launch for $days days';
  @override
  String get cleanerAppsReviewableCache => 'Available for safe review';
  @override
  String cleanerAppsShowingCount(int count) => 'Showing $count apps';
  @override
  String get cleanerAppsNoResults => 'No apps match these filters.';
  @override
  String get cleanerAppsUnknown => 'Unknown';
  @override
  String cleanerAppsLastOpened(String date) => 'Last seen: $date';
  @override
  String cleanerAppsNotOpenedForDays(int days) => 'Not opened for $days days';
  @override
  String get cleanerAppsUsageUnknownCompact => 'No recent activity data';
  @override
  String get cleanerAppsAttentionBadge => 'Review';
  @override
  String get cleanerAppsViewOptions => 'View options';
  @override
  String cleanerAppsUsageEvidence(String source, String confidence) =>
      '$source • $confidence';
  @override
  String cleanerAppsPossibleSize(String size) => 'Possible: $size';
  @override
  String cleanerAppsCleanableAmount(String size) => 'Cleanable: $size';
  @override
  String get cleanerAppsDetails => 'App details';
  @override
  String get cleanerAppsUsageEvidenceLabel => 'Usage evidence';
  @override
  String get cleanerAppsSelectApp => 'Select an app to view its storage.';
  @override
  String get cleanerAppsConfirmedFootprint => 'Confirmed';
  @override
  String get cleanerAppsPossibleFootprint => 'Possible';
  @override
  String get cleanerAppsStorageBreakdown => 'Storage breakdown';
  @override
  String get cleanerAppsNoStorageDetails =>
      'No measured storage locations are available for this app.';
  @override
  String get cleanerAppsSharedFolders => 'Shared / unattributed large folders';
  @override
  String get cleanerAppsSharedFoldersDescription =>
      'These folders are not assigned to one app and are never selected for cleanup.';
  @override
  String get cleanerAppsOpenFolder => 'Open folder';
  @override
  String get cleanerAppsViewFiles => 'View files';
  @override
  String get cleanerAppsFilesDescription =>
      'Inspect files in locations linked to this app. App data can include settings and personal files.';
  @override
  String get cleanerAppsCleanableFilesHint =>
      'This location matches a Cleaner junk rule. Review opens the cleanup preview for this whole location.';
  @override
  String get cleanerAppsDataFilesHint =>
      'These files are not identified as cleanable junk. Open the folder to manage them manually.';
  @override
  String cleanerAppsFilesLoadFailed(String error) =>
      'Could not read this folder: $error';
  @override
  String get cleanerAppsManageInWindows => 'Manage in Windows';
  @override
  String get cleanerUninstallApp => 'Uninstall app';
  @override
  String get cleanerUninstallConfirm =>
      'The app’s uninstaller will open. After removal, Cleaner will scan for related folders for you to review.';
  @override
  String get cleanerUninstallReview =>
      'App removed. Select any remaining folders you want to move to the Recycle Bin.';
  @override
  String get cleanerUninstallDataWarning =>
      'These folders can contain settings, accounts and personal data. Review the paths before choosing what to delete.';
  @override
  String get cleanerUninstallRunning =>
      'Waiting for the app’s uninstaller. Complete or cancel it in its window.';
  @override
  String get cleanerUninstallScanning => 'Scanning related folders…';
  @override
  String get cleanerUninstallNoFiles =>
      'No related folders remain in the locations scanned.';
  @override
  String get cleanerUninstallPartial =>
      'Some locations could not be read. Results may be incomplete:';
  @override
  String get cleanerUninstallFilesChanged =>
      'The app or its folders have changed. Close this dialog and scan again before deleting.';
  @override
  String get cleanerUninstallCleanupFailed =>
      'Some folders could not be moved to the Recycle Bin. The remaining paths are still listed.';
  @override
  String get cleanerAppsReviewCleanable => 'Review cleanable data';
  @override
  String get cleanerAppsAskAgent => 'Ask CB Agent';
  @override
  String cleanerAppsVersion(String version) => 'Version $version';
  @override
  String cleanerAppsInstalledOrUpdated(String date) =>
      'Installed or updated: $date';
  @override
  String get cleanerAppsSourceWin32 => 'Win32 app';
  @override
  String get cleanerAppsSourceStore => 'Microsoft Store app';
  @override
  String get cleanerAppsMeasurementMeasured => 'Measured';
  @override
  String get cleanerAppsMeasurementEstimated => 'Windows estimate';
  @override
  String get cleanerAppsMeasurementPartial => 'Partial';
  @override
  String get cleanerAppsMeasurementUnknown => 'Unknown size';
  @override
  String get cleanerAppsAttributionConfirmed => 'Confirmed';
  @override
  String get cleanerAppsAttributionPossible => 'Possible';
  @override
  String get cleanerAppsAttributionShared => 'Shared';
  @override
  String get cleanerAppsUsageUserAssist => 'Windows launch history';
  @override
  String get cleanerAppsUsagePrefetch => 'Windows Prefetch';
  @override
  String get cleanerAppsConfidenceHigh => 'High confidence';
  @override
  String get cleanerAppsConfidenceMedium => 'Medium confidence';
  @override
  String get cleanerAppsStorageInstall => 'Installation';
  @override
  String get cleanerAppsStorageLocalData => 'Local app data';
  @override
  String get cleanerAppsStorageRoamingData => 'Roaming app data';
  @override
  String get cleanerAppsStoragePackageData => 'Package data';
  @override
  String get cleanerAppsStorageProgramData => 'Shared program data';
  @override
  String get cleanerAppsStorageCache => 'Cache';
  @override
  String get cleanerAppsStorageLogs => 'Logs';
  @override
  String get cleanerAppsStorageShared => 'Shared storage';
  @override
  String get cleanerAppsStorageUnknown => 'Other storage';
  @override
  String get cleanerAppsCleanableBadge => 'Cleanable';

  // Cleaner - leftover app data
  @override
  String get cleanerLeftoversTitle => 'Leftover app data';
  @override
  String get cleanerLeftoversUtilityDescription =>
      'Find folders left behind by uninstalled or outdated apps';
  @override
  String get cleanerLeftoversLoading =>
      'Reading installed apps and app data folders...';
  @override
  String get cleanerLeftoversIntro =>
      'These folders match no installed app. Portable apps and command-line tools may not show up as installed, so check each folder before deleting it.';
  @override
  String get cleanerLeftoversInventoryUnavailable =>
      'The installed app list could not be read, so leftovers cannot be identified.';
  @override
  String get cleanerLeftoversPartialBanner =>
      'The app list or disk scan is incomplete. Some folders may still be in use.';
  @override
  String get cleanerLeftoversSearchHint => 'Search folders';
  @override
  String get cleanerLeftoversInactiveLabel => 'Not modified for';
  @override
  String get cleanerLeftoversInactiveAny => 'Any time';
  @override
  String cleanerLeftoversInactiveDays(int days) => '$days+ days';
  @override
  String cleanerLeftoversHiddenRecent(int count) =>
      '$count recently used ${count == 1 ? 'folder' : 'folders'} hidden';
  @override
  String get cleanerLeftoversEmpty => 'No leftover folders found.';
  @override
  String cleanerLeftoversReasonOlderVersion(String app) =>
      'Older version of $app';
  @override
  String cleanerLeftoversLastModified(String date) => 'Last changed $date';
  @override
  String get cleanerLeftoversActivityUnknown => 'Last change unknown';
  @override
  String get cleanerLeftoversPartialSize => 'Partly measured';
  @override
  String get cleanerLeftoversLocationLocal => 'Local AppData';
  @override
  String get cleanerLeftoversLocationRoaming => 'Roaming AppData';
  @override
  String get cleanerLeftoversLocationLocalLow => 'LocalLow';
  @override
  String get cleanerLeftoversLocationProgramData => 'ProgramData';
  @override
  String get cleanerLeftoversLocationUserPrograms => 'User programs';
  @override
  String get cleanerLeftoversLocationProgramFiles => 'Program Files';
  @override
  String cleanerLeftoversScanProgress(int done, int total) =>
      'Checked $done of $total ${total == 1 ? 'folder' : 'folders'}';
  @override
  String get cleanerLeftoversConfirmWarning =>
      'These folders may hold settings, saves or logins of apps that are no longer installed. Apps that still use them will start fresh.';
  @override
  String get cleanerLeftoversScan => 'Find leftovers';
  @override
  String get cleanerLeftoversNormalScan => 'Normal scan';
  @override
  String get cleanerLeftoversDeepScan => 'Deep scan';
  @override
  String get cleanerLeftoversDeepScanHint =>
      'Checks more locations for app files, including portable apps. This can take longer.';
  @override
  String get cleanerLeftoversDeepScanLoading =>
      'Checking for app files and portable apps in additional locations...';
  @override
  String get cleanerLeftoversDeepScanResult =>
      'These are possible leftovers after checking more locations for installed and portable apps. Review each folder before cleaning.';
  @override
  String get cleanerLeftoversDeepScanPartial =>
      'Deep scan could not verify every location. Review remaining folders before cleaning.';
  @override
  String get cleanerLeftoversDeepScanNoMatch => 'No app match found';
  @override
  String get cleanerLeftoversDeepScanNoMatchHint =>
      'No matching installed or portable app was found in the locations checked.';
  @override
  String cleanerLeftoversPossibleSize(String size) =>
      'Possible leftovers: $size';
  @override
  String get cleanerLeftoversMeasuring => 'Measuring leftover folders...';
  @override
  String get cleanerLeftoversStageReadingApps =>
      'Reading the list of installed apps...';
  @override
  String get cleanerLeftoversStageListing => 'Listing app data folders...';
  @override
  String get cleanerLeftoversStageCandidates =>
      'Checking leftover folders for programs...';
  @override
  String get cleanerLeftoversStagePath =>
      'Checking PATH folders for command-line tools...';
  @override
  String cleanerLeftoversStageDrive(String drive) =>
      'Searching $drive for portable apps...';
  @override
  String cleanerLeftoversStageDriveDetail(
    int finished,
    int drives,
    int entries,
  ) =>
      '$finished of $drives drives done · $entries ${entries == 1 ? 'item' : 'items'} checked';
  @override
  String cleanerLeftoversReclaimable(String size) => 'Up to $size can be freed';
  @override
  String cleanerLeftoversFound(String size) => 'Found $size so far';
  @override
  String cleanerLeftoversSelected(String size, int count) =>
      '$size selected ($count ${count == 1 ? 'folder' : 'folders'})';
  @override
  String get cleanerLeftoversTierNoApp => 'Apps no longer installed';
  @override
  String get cleanerLeftoversTierNoAppHint =>
      'No installed app or publisher matches these folders.';
  @override
  String get cleanerLeftoversTierOlder => 'Older versions';
  @override
  String get cleanerLeftoversTierOlderHint =>
      'A newer version of the same app is installed.';
  @override
  String cleanerLeftoversFolderCount(int count) =>
      '$count ${count == 1 ? 'folder' : 'folders'}';
  @override
  String cleanerLeftoversMoveTo(int count, String size, String destination) =>
      'Move $count ${count == 1 ? 'folder' : 'folders'} to $destination ($size)';
  @override
  String cleanerLeftoversConfirmTitle(String destination) =>
      'Move to $destination?';
  @override
  String cleanerLeftoversConfirmBody(
    int count,
    String size,
    String destination,
  ) =>
      '$count ${count == 1 ? 'folder' : 'folders'} ($size) will be moved to $destination. You can restore them from there.';
  @override
  String cleanerLeftoversCleaned(String size, String destination) =>
      'Moved $size to $destination. It still uses space until you empty it.';
  @override
  String get cleanerLeftoversSelectAll => 'Select all';
  @override
  String get cleanerLeftoversColumnFolder => 'Folder';
  @override
  String get cleanerLeftoversColumnChanged => 'Last changed';
  @override
  String get cleanerLeftoversColumnSize => 'Size';
  @override
  String cleanerLeftoversDaysAgo(int days) => '$days days ago';
  @override
  String cleanerLeftoversNewestFile(String path) => 'Newest file inside: $path';
  @override
  String get cleanerLeftoversChangedInFolder =>
      'Changed in the folder itself, for example a file was deleted or renamed';

  @override
  String get aiThinking0 => 'Thinking...';
  @override
  String get aiThinking1 => 'Analyzing...';
  @override
  String get aiThinking2 => 'Searching...';
  @override
  String get aiThinking3 => 'Generating response...';
  @override
  String get aiWaitingApproval => 'Waiting for your approval...';
  @override
  String aiRunningTool(String toolName) => 'Running $toolName...';

  // Local AI Advisor
  @override
  String get localAiAdvisor => 'Local AI Advisor';
  @override
  String get localAiAdvisorDescription =>
      'On-device cleanup suggestions with your own Gemma 4 model';
  @override
  String get huggingFaceToken => 'Hugging Face Token';
  @override
  String get huggingFaceTokenHint =>
      'Optional: For private models or extended catalog access';
  @override
  String get pasteToken => 'Paste Token';
  @override
  String get tokenSaved => 'Token saved securely';
  @override
  String get clearToken => 'Clear Token';
  @override
  String get browseModels => 'Browse Models';
  @override
  String get installedModels => 'Installed Models';
  @override
  String get noModelsInstalled => 'No models installed yet';
  @override
  String get installModel => 'Install';
  @override
  String get uninstallModel => 'Uninstall';
  @override
  String get selectActiveModel => 'Set Active';
  @override
  String get modelInstalling => 'Installing model...';
  @override
  String get modelInstalled => 'Model installed successfully';
  @override
  String get modelUninstalled => 'Model uninstalled';
  @override
  String get downloadProgress => 'Download progress';
  @override
  String get noTokenSet => 'No token set';
  @override
  String get setTokenFirst => 'Set your Hugging Face token first';
  @override
  String get openLocation => 'Open Location';
  @override
  String get localAiIncompatibleArtifact =>
      'This model file is not compatible with on-device chat. Reinstall the LiteRT-LM version to enable local chat.';
  @override
  String get localAiReinstallCompatible => 'Reinstall compatible model';
  @override
  String get localAiContextWindow => 'Context window';
  @override
  String get localAiContextWindowHint =>
      'Maximum tokens per chat (prompt + reply). Higher values handle larger files and longer conversations but use more memory.';
  @override
  String get localAiTokensSuffix => 'tokens';
  @override
  String get localAiInvalidTokenCount => 'Please enter a valid number';
  @override
  String get localAiModelStorage => 'Model storage location';
  @override
  String get localAiModelStorageHint =>
      'Downloaded models are saved in this folder. Changing it moves installed models there.';
  @override
  String get localAiModelStorageReset => 'Use default location';
  @override
  String get localAiModelStorageNotWritable =>
      'Cannot save models to this folder';
  @override
  String get localAiMovingModels => 'Moving models';
  @override
  String get localAiModelsMoved => 'Models moved';
  @override
  String get localAiMoveModelsFailed => 'Could not move models';
  @override
  String get aiReasoning => 'Thinking';

  @override
  String get sshLocalConfig => 'From ~/.ssh/config';
  @override
  String get sshLocalConfigHint =>
      'Choose a local host to fill in the connection details.';
  @override
  String get sshNoLocalConfig =>
      'No hosts found in ~/.ssh/config. Enter a host below.';
  @override
  String get sshLocalKeys => 'Keys on this computer';
  @override
  String get sshLocalKeysHint =>
      'Detected in ~/.ssh. Choose a key to import it into the secure vault.';
  @override
  String get sshChooseKeyFile => 'Choose key file';
  @override
  String get sshPasteKey => 'Paste private key';
  @override
  String get sshPassphraseHint =>
      'Only required if the private key is encrypted.';
  @override
  String get sshImportHint =>
      'Use a local file or paste an OpenSSH / PEM private key.';
  @override
  String get sshGenerateHint =>
      'Create an Ed25519 key. Copy its public key to your server after saving.';
  @override
  String get sshKeyImportFailed =>
      'Could not save the key. Check the file, format and passphrase, then try again.';
  @override
  String get sshConnectionDetails => 'Connection details';
  @override
  String get sshLocalKeyPending =>
      'This local key will be imported when you save or connect.';
  @override
  String get sshConfigUnsupported =>
      'This host uses a proxy or SSH certificate that is not supported here. Check its settings before connecting.';
  @override
  String get sshDiscoveryIncomplete =>
      'Some local SSH settings could not be loaded (unreadable files or conditional Match rules). Check the filled details.';

  // App updates
  @override
  String get checkForUpdates => 'Check for updates';
  @override
  String get updateChecking => 'Checking for updates…';
  @override
  String get updateUpToDate => "You're on the latest version";
  @override
  String get updateAvailableTitle => 'Update available';
  @override
  String get updateAvailableGeneric => 'A new version is available';
  @override
  String get updateDownload => 'Download';
  @override
  String get updateDownloading => 'Downloading update…';
  @override
  String get updateStoreDownloading => 'The store is downloading the update…';
  @override
  String get updateReadyTitle => 'Update ready to install';
  @override
  String get updateReadyMessage =>
      'The app will close to install the update, then reopen. Save your work before continuing.';
  @override
  String get updateAdminHint =>
      'Windows will ask for administrator permission.';
  @override
  String get updateInstallNow => 'Install and restart';
  @override
  String get updateLater => 'Later';
  @override
  String get updateInstalling => 'Installing update…';
  @override
  String get updateFailed => 'Update failed';
  @override
  String get updateRetry => 'Try again';
  @override
  String get updateReleaseNotes => "What's new";
  @override
  String get updateAction => 'Update';
  @override
  String updateAvailableVersion(String version) =>
      'Version $version is available';
  @override
  String updateCurrentVersion(String version) => 'Current version: $version';
  @override
  String get updateStatusSection => 'App update';
  @override
  String get updateSectionFeatures => 'New features';
  @override
  String get updateSectionFixes => 'Fixes';
  @override
  String get updateSectionImprovements => 'Improvements';
  @override
  String get updateMinorChanges => 'Minor fixes and stability improvements.';
  @override
  String get updateBackgroundHint =>
      'The update downloads in the background. You can close this window and follow it from the notification bell.';

  // Hardcoded-string cleanup
  @override
  String get chooseLocation => 'Choose location';
  @override
  String get navigationHistoryLabel => 'Navigation history';
  @override
  String get selectCommonTagsToRemove => 'Select shared tags to remove:';
  @override
  String get streamCreateFailed =>
      'Could not stream this file. Check your network connection and try again.';
  @override
  String errorOpeningVideo(String error) => 'Error opening video: $error';
  @override
  String unexpectedFileOpenError(String error) =>
      'Unexpected error while opening the file: $error';
  @override
  String get enterPath => 'Enter path...';
  @override
  String get clearCompleted => 'Clear completed';
  @override
  String get running => 'Running';
  @override
  String get notifications => 'Notifications';
  @override
  String get dismiss => 'Dismiss';
  @override
  String get openFileLocation => 'Open file location';
  @override
  String get minimize => 'Minimize';
  @override
  String get maximize => 'Maximize';
  @override
  String get tabInactiveTooltip => 'Inactive (auto-suspended after 60 minutes)';
  @override
  String get closeSplitView => 'Close split view';
  @override
  String get nothingToShow => 'Nothing to show';
  @override
  String get albumNotFound => 'Album not found';
  @override
  String get invalidAlbumId => 'Invalid album ID';
  @override
  String get videoLibraryNotFound => 'Video library not found';
  @override
  String get invalidVideoLibraryId => 'Invalid video library ID';
  @override
  String get vpAdvancedControls => 'Advanced Controls';
  @override
  String get vpAudioTracks => 'Audio Tracks';
  @override
  String get vpAudioTracksStub =>
      'Audio track selection will be implemented here.';
  @override
  String get vpSubtitles => 'Subtitles';
  @override
  String get vpPlaybackSpeed => 'Playback Speed';
  @override
  String vpPlaybackSpeedValue(String speed) => 'Playback Speed (${speed}x)';
  @override
  String get vpPictureInPicture => 'Picture in Picture';
  @override
  String get vpExitPip => 'Exit PiP';
  @override
  String get vpVideoFilters => 'Video Filters';
  @override
  String get vpVrMode => 'VR Mode';
  @override
  String get vpVrModeActive => 'VR Mode (Active)';
  @override
  String get vpVrResetView => 'Reset VR View';
  @override
  String get vpVrDragHint => 'Drag to look around · Scroll to zoom FOV';
  @override
  String get questPlayInVr => 'Play in VR';
  @override
  String get questOpenInHeadset => 'Open in headset';
  @override
  String get questVrLayout => 'Video layout';
  @override
  String get questVrFlat2d => 'Flat screen (2D)';
  @override
  String get questVrFlatSbs => '3D screen, side-by-side (SBS)';
  @override
  String get questVrFlatTb => '3D screen, over-under (OU)';
  @override
  String get questVrControlsHint =>
      'A/X play/pause · Thumbstick seeks · Thumbstick click changes the 3D mode · B/Y returns here';
  @override
  String get questVrUnsupportedSource =>
      'VR playback works with files stored on this headset';
  @override
  String get questVrLaunchFailed => 'Couldn\'t open the VR player';
  @override
  String get linkVrHint =>
      'Quest Link / Air Link · Grip opens VR settings · Drag the lower handle with the trigger · CC cycles subtitles · A/X play or pause · Stick ←/→ seek, ↑/↓ volume · B goes back · Y stop';
  @override
  String get linkVrWaiting =>
      'Waiting for the headset. Put on your Quest and start Quest Link or Air Link.';
  @override
  String get linkVrPlaying =>
      'Trigger for controls · Grip opens VR settings · A/X play or pause · B goes back · Y stop. PC keys Space, ←/→, Esc.';
  @override
  String get linkVrNoRuntime =>
      'No PC VR runtime found. Install Meta Horizon Link and set it as the OpenXR runtime.';
  @override
  String get linkVrNoHeadset =>
      'The headset didn\'t connect. Start Quest Link or Air Link, then try again.';
  @override
  String get linkVrVideoFailed => 'Couldn\'t open this video in VR';
  @override
  String get linkVrStartFailed => 'Couldn\'t start VR mode';
  @override
  String get linkVrMode => 'Show CB File Hub in the VR headset (Quest Link)';
  @override
  String get linkVrModeStop => 'Leave VR mode';
  @override
  String get linkVrSettings => 'VR settings';
  @override
  String get linkVrEnvironment => 'Surroundings';
  @override
  String get linkVrSurroundingsPicker => 'Choose surroundings';
  @override
  String get linkVrEnvNone => 'Black';
  @override
  String get linkVrEnvCinema => 'Cinema';
  @override
  String get linkVrEnvSpace => 'Starry night';
  @override
  String get linkVrEnvSunset => 'Sunset lake';
  @override
  String get linkVrEnvStudio => 'Loft';
  @override
  String get linkVrEnvAurora => 'Snowy lake';
  @override
  String get linkVrEnvCity => 'Night city';
  @override
  String get linkVrEnvBeach => 'Beach';
  @override
  String get linkVrEnvLight => 'Light';
  @override
  String get linkVrEnvPassthrough => 'Passthrough';
  @override
  String get linkVrPassthroughUnavailable =>
      'Passthrough is not available, so the background stays black. With Quest Link, turn on passthrough in the Meta Horizon Link app on this PC (Settings > Developer), then start VR mode again.';
  @override
  String get linkVrRecenter => 'Recenter';
  @override
  String get linkVrMenu => 'VR menu';
  @override
  String get linkVrMenuHint =>
      'Left menu button: open or close this menu · hold it: recenter';
  @override
  String get linkVrMenuOpenInHeadset => 'Menu in the headset';
  @override
  String get linkVrBrowseScreen => 'File browser screen';
  @override
  String get linkVrVideoScreen => 'Video screen';
  @override
  String get linkVrScreenSize => 'Size';
  @override
  String get linkVrScreenDistance => 'Distance';
  @override
  String get linkVrScreenHeight => 'Height';
  @override
  String get linkVrScreenCurved => 'Curved screen';
  @override
  String get linkVrScreenReset => 'Reset';
  @override
  String get linkVrScreenHint =>
      'In the headset, hold the trigger on the bar under the screen, then pull the controller in or push it out to bring the screen nearer or send it away; point up or down to raise or lower it. Drag a corner to resize. The other hand\'s thumbstick also resizes (left/right) and moves it (up/down). The menu button (☰) recenters. A/X opens what you point at.';
  @override
  String get linkVrShape => 'Shape';
  @override
  String get linkVrShapeFlat => 'Flat';
  @override
  String get linkVr3d => '3D';
  @override
  String get linkVr3dOff => 'Off';
  @override
  String get linkVr3dSideBySide => 'Side by side';
  @override
  String get linkVr3dTopBottom => 'Top / bottom';
  @override
  String get linkVrSwapEyes => 'Swap eyes';
  @override
  String get linkVr3dFrame => '3D frame';
  @override
  String get linkVrAuto => 'Auto';
  @override
  String get linkVr3dHalf => 'Half';
  @override
  String get linkVr3dFull => 'Full';
  @override
  String get linkVrAspect => 'Aspect ratio';
  @override
  String get linkVrBackToFiles => 'Back to files';
  @override
  String get linkVrRemoteTitle => 'Playing in the headset';
  @override
  String get linkVrRemoteHint =>
      'Grip or VR settings opens this panel · Drag the lower handle with the trigger · Point here and use the stick to scroll · B goes back · Y stops video';
  @override
  String get linkVrFollowCaptions => 'Subtitles follow your view';
  @override
  String get vpSleepTimer => 'Sleep Timer';
  @override
  String get vpSleepTimerActive => 'Sleep Timer (Active)';
  @override
  String get vpVideoSettings => 'Video Settings';
  @override
  String get vpPerformanceOverlay => 'Performance overlay';
  @override
  String get vpAsrModel => 'Speech';
  @override
  String get vpMtModel => 'Translation';
  @override
  String get vpOnGpu => 'Loaded on GPU';
  @override
  String get vpLayerCount => 'layers';
  @override
  String get vpEncoder => 'Encoder';
  @override
  String get vpCpuFallback => 'CPU fallback';
  @override
  String get vpWarmingGpu => 'CPU · GPU warming up';
  @override
  String get vpNotLoaded => 'Not loaded';
  @override
  String get vpLoadingModel => 'Loading…';
  @override
  String get vpDeviceUnknown => 'Loaded · device unknown';
  @override
  String get vpPerformanceHint =>
      'Show FPS, CPU, RAM and which subtitle models are loaded on the GPU.';
  @override
  String get vpReset => 'Reset';
  @override
  String get vpResetToDefault => 'Reset to Default';
  @override
  String get vpOff => 'Off';
  @override
  String vpHoursOption(int hours) => '$hours hour(s)';
  @override
  String vpMinutesOption(int minutes) => '$minutes minutes';
  @override
  String get vpBrightness => 'Brightness';
  @override
  String get vpContrast => 'Contrast';
  @override
  String get vpSaturation => 'Saturation';
  @override
  String get vpStreamSpeed => 'Stream Speed';
  @override
  String get vpBufferInfo => 'Buffer Info';
  @override
  String get vpRewind10 => 'Rewind 10s';
  @override
  String get vpForward10 => 'Forward 10s';
  @override
  String get vpCodec => 'Codec:';
  @override
  String get vpAuto => 'Auto';
  @override
  String get vpScaleMode => 'Video Scale Mode:';
  @override
  String get vpScaleContain => 'Fit to Window (Keep Ratio, No Crop)';
  @override
  String get vpScaleCover => 'Cover (Fill & Crop)';
  @override
  String get vpScaleFill => 'Fill (Stretch)';
  @override
  String get vpScaleFitWidth => 'Fit Width';
  @override
  String get vpScaleFitHeight => 'Fit Height';
  @override
  String get vpScaleNone => 'None (Original Size)';
  @override
  String get vpScaleDown => 'Scale Down';
  @override
  String get vpAudioDecoder => 'Audio Decoder:';
  @override
  String get vpSoftware => 'Software';
  @override
  String get vpHardware => 'Hardware';
  @override
  String vpBufferSize(int mb) => 'Buffer Size: ${mb}MB';
  @override
  String vpNetworkTimeout(int seconds) => 'Network Timeout: ${seconds}s';
  @override
  String get vpSubtitleEncoding => 'Subtitle Encoding:';
  @override
  String get vpOutputFormat => 'Video Output Format:';
  @override
  String get remove => 'Remove';
  @override
  String get cancelSelection => 'Cancel selection';
  @override
  String get deselectAll => 'Deselect all';
  @override
  String albumRemoveImagesTitle(int count) => 'Remove $count image(s)?';
  @override
  String get albumRemoveImagesBody =>
      'Remove selected images from this album? The original files will not be deleted.';
  @override
  String get albumNever => 'Never';
  @override
  String albumSmartStatus(int rules, int sources, String last) =>
      '$rules rules • $sources sources • Last: $last';
  @override
  String get albumScanningFiles => 'Scanning files...';
  @override
  String albumAddingFiles(int current, int total) =>
      'Adding files... ($current/$total)';
  @override
  String get albumCompleted => 'Completed!';
  @override
  String get albumScanning => 'Scanning...';
  @override
  String get albumNoScanLocations => 'No scan locations configured';
  @override
  String albumScanningFound(int count) => 'Scanning... found $count';
  @override
  String albumCompletedFound(int count) => 'Completed! Found $count files';
  @override
  String get albumCanceled => 'Canceled';
  @override
  String get albumScanLocations => 'Scan Locations';
  @override
  String get albumNoLocationsSelected =>
      'No locations selected. Add folders to scan for this album.';
  @override
  String get albumAddFolder => 'Add folder';
  @override
  String get albumEditAlbum => 'Edit Album';
  @override
  String get albumManageRules => 'Manage Rules';
  @override
  String get albumShuffle => 'Shuffle';
  @override
  String get albumUnshuffle => 'Unshuffle';
  @override
  String get albumAddImagesTooltip => 'Add images';
  @override
  String get albumRemoveFromAlbum => 'Remove from album';
  @override
  String get albumMoveSelectedToTrash => 'Move selected files to Trash Bin';
  @override
  String albumSearchImagesIn(String name) => 'Search images in $name';
  @override
  String get albumSmartLabel => 'Smart Album (dynamic by rules)';
  @override
  String get albumSources => 'Sources';
  @override
  String get albumRescan => 'Rescan';
  @override
  String get albumRules => 'Rules';
  @override
  String get albumNoImages => 'No images in this album';
  @override
  String get albumNoImagesMatch => 'No images match your search';
  @override
  String get albumAddImagesHint => 'Add images to start building your album';
  @override
  String get albumAddImages => 'Add Images';
  @override
  String albumDeleteOneConfirm(String name) =>
      'Are you sure you want to delete the album "$name"? This action cannot be undone.';
  @override
  String albumDeleteManyConfirm(int count) =>
      'Are you sure you want to delete $count albums? This action cannot be undone.';
  @override
  String get albumDeletedOne => 'Album deleted successfully';
  @override
  String albumDeletedMany(int count) => '$count albums deleted successfully';
  @override
  String albumDeleteFailedCount(int count) =>
      'Failed to delete $count album(s)';
  @override
  String albumImageCount(int count) => '$count images';
  @override
  String get albumColumnPrivacy => 'Privacy';
  @override
  String get albumPublic => 'Public';
  @override
  String albumSourceCount(int count) => '$count source(s)';
  @override
  String get albumSourceSettings => 'Source settings';
  @override
  String get albumEditAlbumLower => 'Edit album';
  @override
  String get albumSetCover => 'Set Cover…';
  @override
  String get albumRandomCover => 'Random Cover';
  @override
  String get albumOptions => 'Album options';
  @override
  String get albumSearchSources => 'Search image sources';
  @override
  String get albumSearchAlbums => 'Search albums';
  @override
  String get albumNoMatchingResults => 'No matching results';
  @override
  String get albumNoSourcesYet => 'No image sources yet';
  @override
  String get albumNoAlbumsYet => 'No albums yet';
  @override
  String get albumAddSourceHint =>
      'Add a source to browse images from its folders';
  @override
  String get albumCreateFirstHint =>
      'Create your first album to organize your images';
  @override
  String get albumCreateImageSource => 'Create Image Source';
  @override
  String get albumCreateAlbum => 'Create Album';
  @override
  String get albumBadgeSource => 'Source';
  @override
  String get albumNoImagesForCover => 'No images to pick as cover';
  @override
  String get albumChooseCover => 'Choose Cover Image';
  @override
  String get ruleDeleteTitle => 'Delete Rule';
  @override
  String ruleDeleteConfirm(String name) =>
      'Are you sure you want to delete the rule "$name"?';
  @override
  String get ruleCreateNew => 'Create New Rule';
  @override
  String get ruleEmptyTitle => 'Auto Album Rules';
  @override
  String get ruleEmptyBody =>
      'Automatically organize your photos by creating rules\nthat match filename patterns';
  @override
  String get ruleCreateFirst => 'Create Your First Rule';
  @override
  String get ruleExScreenshots => 'Screenshots';
  @override
  String get ruleExScreenshotsDesc =>
      'Files containing "screenshot" → Screenshots album';
  @override
  String get ruleExCamera => 'Camera Photos';
  @override
  String get ruleExCameraDesc => 'Files starting with "IMG_" → Camera album';
  @override
  String get ruleExEdited => 'Edited Photos';
  @override
  String get ruleExEditedDesc => 'Files ending with "_edited" → Edited album';
  @override
  String get rulePopularExamples => 'Popular Rule Examples';
  @override
  String ruleAlbumLabel(String name) => 'Album: $name';
  @override
  String ruleConditionLabel(String name) => 'Condition: $name';
  @override
  String rulePatternLabel(String pattern) => 'Pattern: "$pattern"';
  @override
  String get ruleMatches => 'Matches';
  @override
  String get ruleLastTriggered => 'Last triggered';
  @override
  String ruleDaysAgo(int n) => '${n}d ago';
  @override
  String ruleHoursAgo(int n) => '${n}h ago';
  @override
  String ruleMinutesAgo(int n) => '${n}m ago';
  @override
  String get ruleJustNow => 'Just now';
  @override
  String get ruleCreateAutoRule => 'Create Auto Rule';
  @override
  String get ruleCreate => 'Create Rule';
  @override
  String get ruleQuickTemplates => 'Quick Templates';
  @override
  String get ruleQuickTemplatesHint =>
      'Choose a pre-made template to get started quickly';
  @override
  String get ruleExamples => 'Examples:';
  @override
  String get ruleCustom => 'Custom Rule';
  @override
  String get ruleName => 'Rule Name';
  @override
  String get ruleNameHint => 'e.g., Screenshots to Screenshots Album';
  @override
  String get ruleTargetAlbum => 'Target Album';
  @override
  String get ruleCondition => 'Condition';
  @override
  String get rulePattern => 'Pattern';
  @override
  String get rulePreview => 'Preview';
  @override
  String get rulePreviewHint => 'See which files would match your rule';
  @override
  String get rulePreviewUpdatedHint =>
      'See which files would match your updated rule';
  @override
  String get ruleTestResults => 'Test Results:';
  @override
  String get ruleCondContains => 'Contains';
  @override
  String get ruleCondStartsWith => 'Starts with';
  @override
  String get ruleCondEndsWith => 'Ends with';
  @override
  String get ruleCondEquals => 'Equals';
  @override
  String get ruleCondRegex => 'Regex pattern';
  @override
  String get ruleHintContains => 'e.g., screenshot';
  @override
  String get ruleHintStartsWith => 'e.g., IMG_';
  @override
  String get ruleHintEndsWith => 'e.g., _edited';
  @override
  String get ruleHintEquals => 'e.g., photo';
  @override
  String get ruleHintRegex => r'e.g., ^IMG_\d{4}$';
  @override
  String get ruleEditAutoRule => 'Edit Auto Rule';
  @override
  String get ruleSaveChanges => 'Save Changes';
  @override
  String get ruleDetails => 'Rule Details';
  @override
  String errorWithDetail(String error) => 'Error: $error';
  @override
  String get albumSelectingFiles => 'Selecting files...';
  @override
  String get albumAddingSelectedFiles => 'Adding selected files...';
  @override
  String get albumAddTo => 'Add to Album';
  @override
  String get albumAddFromFolder => 'Add from a folder';
  @override
  String get albumAddFromFolderDesc => 'Add all images from a selected folder';
  @override
  String get albumAddSelectedPhotos => 'Add selected photos';
  @override
  String get albumAddSelectedPhotosDesc => 'Choose specific image files to add';
  @override
  String get albumColorOptional => 'Album Color (Optional)';
  @override
  String get albumEditTitle => 'Edit Album';
  @override
  String get albumCreateTitle => 'Create New Album';
  @override
  String get albumNameRequiredLabel => 'Album Name *';
  @override
  String get albumNameHint => 'Enter album name';
  @override
  String get albumNameRequired => 'Album name is required';
  @override
  String get albumNameTooLong => 'Album name must be 50 characters or less';
  @override
  String get albumDescriptionLabel => 'Description (Optional)';
  @override
  String get albumDescriptionHint => 'Enter album description';
  @override
  String get albumDescriptionTooLong =>
      'Description must be 200 characters or less';
  @override
  String get albumDynamicSmart => 'Dynamic (Smart) Album';
  @override
  String get albumDynamicSmartDesc =>
      'Content is defined by Auto Rules. No files are stored explicitly.';
  @override
  String get albumAddingFilesToAlbum => 'Adding files to album...';
  @override
  String get albumSearchAndSelect => 'Search and Select Images';
  @override
  String get albumSearchForImages => 'Search for images...';
  @override
  String albumSelectedOfTotal(int selected, int total) =>
      '$selected of $total selected';
  @override
  String get albumDeselectAllCaps => 'Deselect All';
  @override
  String get albumLoadingImages => 'Loading images...';
  @override
  String get albumNoImagesFound => 'No images found';
  @override
  String get albumTryDifferentSearch => 'Try a different search term';
  @override
  String albumAddNImages(int count) => 'Add $count image(s)';
  @override
  String get albumAddFolderToAlbum => 'Add Folder to Album';
  @override
  String get albumAddAllFromFolder =>
      'Add all images from this folder to the album?';
  @override
  String albumFolderName(String name) => 'Folder: $name';
  @override
  String get albumIncludeSubfolders => 'Include images from subfolders';
  @override
  String get albumAddFolderButton => 'Add Folder';
  @override
  String get albumAddingFolder => 'Adding folder to album...';
  @override
  String albumImagesCountShort(int count) => '$count image(s)';
  @override
  String get albumNoImagesShort => 'No images';
  @override
  String get albumCounting => 'Counting...';
  @override
  String get albumGoUp => 'Go up';
  @override
  String get albumSelectFolderTitle => 'Select Folder';
  @override
  String get albumNoFoldersFound => 'No folders found';
  @override
  String albumCurrentFolder(String name) => 'Current: $name';
  @override
  String get albumAddThisFolder => 'Add This Folder';
  @override
  String ivShareFailed(String error) => 'Unable to share image: $error';
  @override
  String get ivPrintSent => 'Image sent to the printer';
  @override
  String get ivPrintFailed => 'Unable to start printing for this image';
  @override
  String get ivDisplayFailed => 'Failed to display image';
  @override
  String get ivNoImages => 'No images to display';
  @override
  String get previous => 'Previous';
  @override
  String get next => 'Next';
  @override
  String get ivInfo => 'Info (I)';
  @override
  String get ivMore => 'More';
  @override
  String get ivZoomOut => 'Zoom out';
  @override
  String get ivZoomIn => 'Zoom in';
  @override
  String get ivRotateLeft => 'Rotate left';
  @override
  String get ivRotateRight => 'Rotate right';
  @override
  String get ivEditImage => 'Edit image';
  @override
  String get ivPauseSlideshow => 'Pause slideshow';
  @override
  String get ivPlaySlideshow => 'Play slideshow';
  @override
  String get ivExitFullscreen => 'Exit fullscreen';
  @override
  String get ivFullscreen => 'Fullscreen';
  @override
  String get ivPrint => 'Print (Ctrl+P)';
  @override
  String get ivResetZoom => 'Reset zoom (0)';
  @override
  String get ivCopyPath => 'Copy file path';
  @override
  String get ivHideThumbnails => 'Hide thumbnails';
  @override
  String get ivShowThumbnails => 'Show thumbnails';
  @override
  String get edDiscardTitle => 'Discard changes?';
  @override
  String get edDiscardBody => 'Your edits have not been saved.';
  @override
  String get edDiscard => 'Discard';
  @override
  String get edSaveDialogTitle => 'Save edited copy';
  @override
  String get edSavedCopy => 'Saved edited copy';
  @override
  String edSaveFailed(String error) => 'Unable to save image: $error';
  @override
  String edEraseFailed(String error) => 'Unable to erase: $error';
  @override
  String get edAddText => 'Add text';
  @override
  String get edTypeSomething => 'Type something';
  @override
  String get add => 'Add';
  @override
  String get edCloseEditor => 'Close editor (Esc)';
  @override
  String get edTitle => 'Edit';
  @override
  String get edUndo => 'Undo (Ctrl+Z)';
  @override
  String get edRedo => 'Redo (Ctrl+Y)';
  @override
  String get edHoldToCompare => 'Hold to compare';
  @override
  String get edSaving => 'Saving...';
  @override
  String get edSaveCopy => 'Save copy';
  @override
  String get edToolCrop => 'Crop';
  @override
  String get edToolAdjust => 'Adjust';
  @override
  String get edToolFilters => 'Filters';
  @override
  String get edToolMarkup => 'Markup';
  @override
  String get edToolErase => 'Erase';
  @override
  String get edAspectRatio => 'Aspect ratio';
  @override
  String get edAspectFree => 'Free';
  @override
  String get edAspectOriginal => 'Original';
  @override
  String get edRotateFlip => 'Rotate & flip';
  @override
  String get edFlipHorizontal => 'Flip horizontal';
  @override
  String get edFlipVertical => 'Flip vertical';
  @override
  String get edLightColour => 'Light & colour';
  @override
  String get edExposure => 'Exposure';
  @override
  String get edWarmth => 'Warmth';
  @override
  String get edTint => 'Tint';
  @override
  String get edVignette => 'Vignette';
  @override
  String get edStrength => 'Strength';
  @override
  String get edFilterVivid => 'Vivid';
  @override
  String get edFilterWarm => 'Warm';
  @override
  String get edFilterCool => 'Cool';
  @override
  String get edFilterFade => 'Fade';
  @override
  String get edFilterDramatic => 'Dramatic';
  @override
  String get edFilterMono => 'Mono';
  @override
  String get edFilterNoir => 'Noir';
  @override
  String get edFilterSepia => 'Sepia';
  @override
  String get edTool => 'Tool';
  @override
  String get edPen => 'Pen';
  @override
  String get edHighlighter => 'Highlighter';
  @override
  String get edArrow => 'Arrow';
  @override
  String get edLine => 'Line';
  @override
  String get edRectangle => 'Rectangle';
  @override
  String get edEllipse => 'Ellipse';
  @override
  String get edText => 'Text';
  @override
  String get edEraseMarkup => 'Erase markup';
  @override
  String get edColour => 'Colour';
  @override
  String get edTextSize => 'Text size';
  @override
  String get edSize => 'Size';
  @override
  String get edTextHint => 'Click on the picture where the text should go.';
  @override
  String get edEraseTitle => 'Erase';
  @override
  String get edEraseHint =>
      'Paint over what you want to remove. It is filled in from its surroundings. Works best on small objects and blemishes.';
  @override
  String get edBrush => 'Brush';
  @override
  String edOpenFailed(String error) =>
      'Unable to open this image for editing.\n$error';
  @override
  String get edErasing => 'Erasing...';
  @override
  String get edOriginal => 'Original';
  @override
  String get edDoubleClickReset => 'Double-click to reset';
  @override
  String get cachePhotoThumbs => 'Photo thumbnails';
  @override
  String get cachePhotoThumbsDesc =>
      'Generated JPEG previews for image grids and viewers';
  @override
  String get cacheVideoThumbs => 'Video thumbnails';
  @override
  String get cacheVideoThumbsDesc => 'Cached frame previews for videos';
  @override
  String get cacheNetworkThumbs => 'Network thumbnails';
  @override
  String get cacheNetworkThumbsDesc => 'SMB / FTP / WebDAV thumbnail cache';
  @override
  String get cacheLibrary => 'Video library cache';
  @override
  String get cacheLibraryDesc => 'Video library metadata and cached artifacts';
  @override
  String get cacheTempFiles => 'Temporary files';
  @override
  String get cacheTempFilesDesc => 'Transient downloads and working files';
  @override
  String cacheLoadFailed(String error) => 'Failed to load cache info: $error';
  @override
  String get cacheOpenFolderFailed =>
      'Could not open folder in system explorer';
  @override
  String cacheEntryCleared(String name) => '$name cleared';
  @override
  String cacheEntryClearFailed(String name, String error) =>
      'Failed to clear $name: $error';
  @override
  String get cacheAllCleared => 'All cache cleared';
  @override
  String cacheClearFailed(String error) => 'Failed to clear cache: $error';
  @override
  String get cacheTotalSize => 'Total size';
  @override
  String get cacheFilesLabel => 'Files';
  @override
  String get cacheBuckets => 'Buckets';
  @override
  String cacheFilesCount(int count) => '$count files';
  @override
  String cachePercentOfTotal(String percent) => '$percent% of total cache';
  @override
  String dbLoadPrefsFailed(String error) =>
      'Error loading database preferences: $error';
  @override
  String get dbClearAllWarning =>
      'This will delete all app settings including theme, language, and view preferences. The app may restart.';
  @override
  String get dbNoPrefs => 'No preferences stored.';
  @override
  String dbRowsCount(int count) => '$count rows';
  @override
  String dbRangeOfTotal(int start, int end, int total) =>
      '$start-$end of $total';
  @override
  String get dbRowsPerPage => 'Rows per page';
  @override
  String dbPageOf(int page, int total) => 'Page $page / $total';
  @override
  String get faNoData => 'No data available';
  @override
  String get faShowInHub => 'Show Featured Albums in Gallery Hub';
  @override
  String get faAutoSelect => 'Auto-select recent albums';
  @override
  String get faAutoSelectDesc =>
      'Automatically feature your most recent albums';
  @override
  String get faMax => 'Max featured albums';
  @override
  String get faManual => 'Manually select featured albums';
  @override
  String get laNoTokenInClipboard => 'No token found in clipboard';
  @override
  String get laRemoveModelConfirm => 'Remove this model from your device?';
  @override
  String laOpenLocationFailed(String error) =>
      'Failed to open location: $error';
  @override
  String get laRuntimePending => 'Runtime pending';
  @override
  String get laRequiresGguf => 'Requires GGUF';
  @override
  String get laInstallFailed => 'Installation Failed';
  @override
  String get laDownloading => 'Downloading...';
  @override
  String tagTabName(String tag) => 'Tag: $tag';
  @override
  String tagThumbnailSet(String tag) => 'Thumbnail set for "$tag"';
  @override
  String get tagThumbnailSetFailed => 'Failed to set thumbnail';
  @override
  String tagThumbnailRemoved(String tag) => 'Thumbnail removed for "$tag"';
  @override
  String get tagThumbnailRemoveFailed => 'Failed to remove thumbnail';
  @override
  String tagHasChildren(int count, String children) =>
      'This tag has $count child tag(s): $children';
  @override
  String get tagWhatToDo => 'What would you like to do?';
  @override
  String get tagDeleteParentOnly => 'Delete parent only';
  @override
  String get tagDeleteParentAndChildren => 'Delete parent and children';
  @override
  String tagsDeletedList(int count, String tags) =>
      'Deleted $count tags: $tags';
  @override
  String tagCannotAddChild(String name) =>
      'Cannot add "$name" - circular reference or error';
  @override
  String tagCannotSetParent(String name) =>
      'Cannot set "$name" as parent - circular reference or error';
  @override
  String tagHierarchyTitle(String tag) => 'Hierarchy: "$tag"';
  @override
  String get tagNoParents => 'No parent tags';
  @override
  String get tagNoChildren => 'No child tags';
  @override
  String get tagAddParentHint => 'Add parent...';
  @override
  String get tagAddChildHint => 'Add child... (comma-separated)';
  @override
  String get tagQuickPicks => 'Quick Picks';
  @override
  String get tagQuickPicksDesc => 'Choose from popular and recently used tags';
  @override
  String get tagBrowseTreeDesc =>
      'Browse the tag tree — expand a parent to pick its children.';
  @override
  String get tagSearchTitle => 'Search by tag';
  @override
  String get tagSearchInputLabel => 'Enter a tag to search';
  @override
  String get tagSearchInputHint => 'Example: important, work, personal';
  @override
  String get tagSearchGlobal => 'Global search';
  @override
  String get tagSearchGlobalDesc => 'Search anywhere on your device';
  @override
  String get tagSearchNoTags => 'No tags available';
  @override
  String get newMenu => 'New';
  @override
  String get customizeMenu => 'Customize...';
  @override
  String get fileCreateFailedDetail =>
      'File may already exist or the destination is not writable';
  @override
  String get customizeNewMenuTitle => 'Customize New Menu';
  @override
  String folderFilesFolders(int files, int folders) =>
      '$files files, $folders folders';
  @override
  String dndMoved(int count) => 'Moved $count item(s)';
  @override
  String get dndFolderIntoItself => 'Cannot move a folder into itself';
  @override
  String get dndLocalOnly => 'Drag and drop supports local paths only';
  @override
  String get dndDestinationMissing => 'Destination folder is not available';
  @override
  String get dndMoveFailed => 'Move failed';
  @override
  String get toggleView => 'Toggle view';
  @override
  String get folderNameLabelShort => 'Folder name';
  @override
  String get vfPickFrame => 'Pick frame from video';
  @override
  String get vfExtractFailed =>
      'Failed to extract frame. Try a different position.';
  @override
  String get pause => 'Pause';
  @override
  String get play => 'Play';
  @override
  String vfPreviewAt(String time) => 'Preview at $time';
  @override
  String get preview => 'Preview';
  @override
  String get vfUseFrame => 'Use this frame';
  @override
  String get cfCsvSpreadsheet => 'CSV Spreadsheet';
  @override
  String get cfNoTemplates => 'No templates available';
  @override
  String cfNoResultsFor(String query) => 'No results for "$query"';
  @override
  String cfExtension(String ext) => 'Extension: $ext';
  @override
  String cfCreatesFile(String ext) => 'Creates a$ext file';
  @override
  String mpDriveSystem(String letter) => '$letter (System)';
  @override
  String mpDriveOther(String letter) => '$letter (Drive)';
  @override
  String get tagManageHierarchy => 'Manage Hierarchy';
  @override
  String get tagFilterParent => 'Parent tags';
  @override
  String get tagFilterChild => 'Child tags';
  @override
  String get tagFilterStandalone => 'Standalone';
  @override
  String get tagFilterHasThumb => 'Has thumbnail';
  @override
  String get tagFilterNoThumb => 'No thumbnail';
  @override
  String get tagFilterAll => 'All';
  @override
  String get tagFilterTitle => 'Filter tags';
  @override
  String get tagManageHierarchyTooltip => 'Manage hierarchy (parent/child)';
  @override
  String get tagDoubleClickChildren => 'Double click to open child tags';
  @override
  String get tagDoubleClickFiles => 'Double click to open files';
  @override
  String get tagHierarchyFormatHelp =>
      'Use parent:child format for hierarchy\ne.g. Actress:Hung or Actress:Hung,Van';
  @override
  String get tagInvalidFormat =>
      'Invalid format. Use parent:child or parent:child1,child2';
  @override
  String get tagNoChildSpecified => 'No child tags specified';
  @override
  String tagRelationFailed(String parent, String child) =>
      'Could not create relationship: $parent -> $child (circular reference?)';
  @override
  String tagHierarchyCreated(String parent, String children, int count) =>
      'Created hierarchy: $parent -> $children ($count relationships)';
  @override
  String get tagCircularHierarchy => 'Cannot create circular tag hierarchy';
  @override
  String tagMovedUnder(String child, String parent) =>
      'Moved "$child" under "$parent"';
  @override
  String get aiViewRawPayload => 'View raw payload';
  @override
  String get aiViewPayload => 'View payload';
  @override
  String get aiProviderError => 'Provider error';
  @override
  String get aiToolActivity => 'Tool activity';
  @override
  String aiContextInfo(int messages, String chars) =>
      '$messages messages · $chars chars\nContext trimming starts at ~24K chars';
  @override
  String get aiAllDrives => 'All Drives';
  @override
  String aiLocalContextFull(int tokens) =>
      'The local model\'s context window ($tokens tokens) is full. Raise Context window in Settings > Local AI Advisor, or start a new conversation.';
  @override
  String get aiContextWorkingIn => 'Working in';
  @override
  String get aiContextCleanerScan => 'Disk Cleaner scan';
  @override
  String get aiContextNetwork => 'Network folder';
  @override
  String get aiContextAppScreen => 'App screen';
  @override
  String aiContextDefaultFolder(String folder) => 'default folder: $folder';
  @override
  String aiContextFolderHint(String path) =>
      'CB Agent searches, reads and changes files in this folder and its subfolders; relative paths start here.\n$path';
  @override
  String aiContextDrivesHint(String path) =>
      'CB Agent can see every drive. Unless your message names a folder, it works in:\n$path';
  @override
  String aiContextCleanerHint(String path) =>
      'CB Agent reads the Disk Cleaner scan open in this tab. For other files it works in:\n$path';
  @override
  String aiContextScreenHint(String path) =>
      'This screen is not a folder, so CB Agent works in:\n$path\nName a folder in your message to work somewhere else.';
  @override
  String aiContextNetworkHint(String path) =>
      'CB Agent cannot read network folders (SMB, FTP...) yet, so it works in:\n$path';
  @override
  String get aiThinking => 'Thinking...';
  @override
  String get aiDropToMention => 'Drop to mention';
  @override
  String aiFilesAttached(int count) => '$count file(s) attached';
  @override
  String get aiStopGeneration => 'Stop generation';
  @override
  String aiLinkCopied(String href) => 'Link copied: $href';
  @override
  String get aiJustNow => 'Just now';
  @override
  String aiMinutesAgo(int n) => '${n}m ago';
  @override
  String aiHoursAgo(int n) => '${n}h ago';
  @override
  String aiDaysAgo(int n) => '${n}d ago';
  @override
  String get aiFileNotFound => 'File not found';
  @override
  String get aiOpenFolderTooltip => 'Open folder';
  @override
  String get aiOpenFileTooltip => 'Open file';
  @override
  String get aiNoPayload =>
      'No payload captured yet. Send a message first to see the request.';
  @override
  String get aiRawApiPayload => 'Raw API payload';
  @override
  String get aiCopiedToClipboard => 'Copied to clipboard';
  @override
  String get aiStreaming => 'streaming';
  @override
  String get aiNonStreaming => 'non-streaming';
  @override
  String get aiLoadingContent => 'Loading content...';
  @override
  String aiMoreLines(int count) => '... ($count more lines)';
  @override
  String get aiToolOk => 'OK';
  @override
  String get aiToolFailed => 'FAILED';
  @override
  String foErrorCopying(String error) => 'Error copying: $error';
  @override
  String foErrorCutting(String error) => 'Error cutting: $error';
  @override
  String foErrorPasting(String error) => 'Error pasting: $error';
  @override
  String foErrorRenaming(String error) => 'Error renaming: $error';
  @override
  String get foNothingToPaste => 'Nothing to paste — clipboard is empty';
  @override
  String foMovingOne(String name) => 'Moving "$name"';
  @override
  String foCopyingOne(String name) => 'Copying "$name"';
  @override
  String foMovingMany(int count) => 'Moving $count items';
  @override
  String foCopyingMany(int count) => 'Copying $count items';
  @override
  String foMoveProgress(int done, int total, String dest) =>
      'Moving item $done of $total to $dest';
  @override
  String foCopyProgress(int done, int total, String dest) =>
      'Copying item $done of $total to $dest';
  @override
  String foMovedItems(int count, String dest) =>
      'Moved $count item${count > 1 ? "s" : ""} to $dest';
  @override
  String foCopiedItems(int count, String dest) =>
      'Copied $count item${count > 1 ? "s" : ""} to $dest';
  @override
  String get foMovingVerb => 'Moving';
  @override
  String get foCopyingVerb => 'Copying';
  @override
  String foPasteDetailNoSource(String action, int count, String dest) =>
      '$action $count item${count > 1 ? "s" : ""} to $dest';
  @override
  String foPasteDetail(
    String action,
    String source,
    String from,
    String dest,
  ) => '$action $source from $from to $dest';
  @override
  String foAndMore(String name, int more) => '$name and $more more';
  @override
  String foDeleteDetail(String action, String item, String parent) =>
      '$action: $item from $parent';
  @override
  String get foActionPermanentDelete => 'Permanent delete';
  @override
  String get foActionMoveToTrash => 'Move to Trash Bin';
  @override
  String foDeletingOnePerm(String name) => 'Deleting "$name" permanently';
  @override
  String foDeletingOneTrash(String name) => 'Deleting "$name" to Trash Bin';
  @override
  String foDeletingFilesPerm(int count) => 'Deleting $count files permanently';
  @override
  String foDeletingFilesTrash(int count) =>
      'Deleting $count files to Trash Bin';
  @override
  String foDeletingItemsPerm(int count) => 'Deleting $count items permanently';
  @override
  String foMovingOneTrash(String name) => 'Moving "$name" to Trash Bin';
  @override
  String foMovingItemsTrash(int count) => 'Moving $count items to Trash Bin';
  @override
  String foPermDeletedProgress(int done, int total) =>
      'Permanently deleted $done of $total';
  @override
  String foTrashedProgress(int done, int total) =>
      'Moved to Trash Bin $done of $total';
  @override
  String foPermDeletedFiles(int count) =>
      'Permanently deleted $count file${count > 1 ? "s" : ""}';
  @override
  String foTrashedFiles(int count) =>
      'Moved to Trash Bin $count file${count > 1 ? "s" : ""}';
  @override
  String foPermDeletedItems(int count) =>
      'Permanently deleted $count item${count > 1 ? "s" : ""}';
  @override
  String foTrashedItems(int count) =>
      'Moved to Trash Bin $count item${count > 1 ? "s" : ""}';
  @override
  String foAdminDeletingOne(String name) => 'Deleting "$name" as administrator';
  @override
  String foAdminDeletingMany(int count) =>
      'Deleting $count items as administrator';
  @override
  String get foAdminWaiting => 'Waiting for Windows administrator approval';
  @override
  String foAdminDeletedOne(String path) => 'Deleted "$path" as administrator.';
  @override
  String foAdminDeletedMany(int count) =>
      'Deleted $count items as administrator.';
  @override
  String foAdminFailedOne(String path) =>
      'Administrator delete was cancelled or failed for "$path".';
  @override
  String foAdminFailedMany(int count) =>
      'Administrator delete was cancelled or failed for $count items.';
  @override
  String get foDeleteFailed => 'Delete failed';
  @override
  String foFirstFailureItems(int count, String path) =>
      '$count items; first failure: "$path"';
  @override
  String foCouldNotDeleteAccessDenied(String item) =>
      'Could not delete $item: Access denied. Check folder permissions or run the app as administrator.';
  @override
  String foCouldNotDeleteReason(String item, String reason) =>
      'Could not delete $item: $reason.';
  @override
  String foCouldNotDelete(String item) => 'Could not delete $item.';
  @override
  String get fnDirNotExist => 'Directory does not exist';
  @override
  String get fnStoragePermission => 'Storage permission required';
  @override
  String fnErrorSorting(String error) => 'Error sorting: $error';
  @override
  String fnInvalidRegex(String error) => 'Invalid regex: $error';
  @override
  String folderAccessDenied(String path) =>
      'Access to this folder was denied: $path';
  @override
  String get openInAdministratorWindow => 'Open in administrator window';
  @override
  String tsErrorLoadingTags(String error) => 'Error loading tags: $error';
  @override
  String tsErrorAddingTag(String error) => 'Error adding tag: $error';
  @override
  String tsErrorRemovingTag(String error) => 'Error removing tag: $error';
  @override
  String tsErrorBatchAdding(String error) => 'Error batch adding tag: $error';
  @override
  String tsTagSearchError(String error) => 'Tag search error: $error';
  @override
  String tsGlobalTagSearchError(String error) =>
      'Global tag search error: $error';
  @override
  String tsMultiTagSearchError(String error) =>
      'Multi-tag search error: $error';
  @override
  String tsGlobalMultiTagSearchError(String error) =>
      'Global multi-tag search error: $error';
  @override
  String get jlTemp => 'TEMP';
  @override
  String get jlBrowser => 'BROWSER';
  @override
  String get jlRecycle => 'RECYCLE';
  @override
  String get jlThumbs => 'THUMBS';
  @override
  String get jlAppCache => 'APP CACHE';
  @override
  String get jlCrashLog => 'CRASH/LOG';
  @override
  String get jlWinUpdate => 'WIN UPDATE';
  @override
  String get jlPrefetch => 'PREFETCH';
  @override
  String get jlDelivery => 'DELIVERY';
  @override
  String get jlDevCache => 'DEV CACHE';
  @override
  String get jlJunk => 'JUNK';
  @override
  String get treeLoadFailedRetry => 'Failed to load. Tap to retry.';
  @override
  String cleanerRefreshFailed(String error) => 'Refresh failed: $error';
  @override
  String cleanerLoadPropsFailed(String error) =>
      'Failed to load properties: $error';
  @override
  String get aiProviderNameHint => 'My OpenAI';
  @override
  String get aiSystemPromptHint => 'Optional custom system prompt...';
  @override
  String get vlNameHint => 'My Movies';
  @override
  String get vlDescriptionHint => 'Personal movie collection';

  @override
  String get cleanerReviewSectionsTitle => 'Review before cleaning';
  @override
  String cleanerScanWarnings(int count) => 'Scan warnings ($count)';
  @override
  String cleanerReviewTitle(String name) => '$name (review only)';
  @override
  String cleanerReviewSummary(int count, String size) => '$count items · $size';
  @override
  String get cleanerDeveloperAnalysisTitle =>
      'Developer analysis and build caches';
  @override
  String get cleanerDeveloperAnalysisReason =>
      'Dart analysis, C/C++ precompiled headers, Go and Gradle build caches unchanged for at least 7 days. Close editors, language servers and builds first. The next analysis or build may take longer.';
  @override
  String get cleanerDeveloperDownloadsTitle => 'Developer tool downloads';
  @override
  String get cleanerDeveloperDownloadsReason =>
      'Cached developer tool downloads unchanged for at least 7 days. Finish installs, updates and builds first. Later installs may need internet; installed extensions, environments and models are kept.';
  @override
  String get cleanerDeveloperLogsTitle => 'Developer tool logs';
  @override
  String get cleanerDeveloperLogsReason =>
      'Editor session logs (VS Code, Cursor and similar), npm debug logs and Gradle/Kotlin daemon logs unchanged for at least 7 days. Keep logs still needed for troubleshooting. Settings, extensions and projects are kept.';
  @override
  String get cleanerElectronCrashTitle => 'Electron crash reports';
  @override
  String get cleanerElectronCrashReason =>
      'Crashpad minidumps unchanged for at least 7 days. Keep reports needed for troubleshooting and close the affected apps first.';
  @override
  String get cleanerCppDatabaseReason =>
      'C/C++ code databases. Review only; rebuilding them can take time. These files are never selected for cleanup.';
  @override
  String get cleanerVcpkgReason =>
      'vcpkg build files, downloads and packages. Review only; they may be needed by current builds or offline installs. Never selected for cleanup.';
  @override
  String get cleanerNvidiaReason =>
      'NVIDIA shader caches. Review only; rebuilding shaders can cause stutter. Never selected for cleanup.';
  @override
  String get cleanerUnrealReason =>
      'Unreal Zen and derived data caches. Review only; rebuilding project data can take time. Never selected for cleanup.';
  @override
  String get cleanerPikPakReason =>
      'PikPak player cache. Review only; it may contain media needed for playback. Never selected for cleanup.';
  @override
  String get cleanerInstallerReason =>
      'Visual Studio and Windows installer packages. Review only; they may be needed to repair, update or uninstall software. Never selected for cleanup.';

  // Command palette (Ctrl+K)
  @override
  String get commandPaletteTitle => 'Command palette';
  @override
  String get commandPaletteHint => 'Search tabs, places and commands…';
  @override
  String get commandPaletteGoTo => 'Go to';
  @override
  String get commandPalettePlaces => 'Places';
  @override
  String get commandPaletteCommands => 'Commands';
  @override
  String get commandPaletteNavigate => 'Navigate';
  @override
  String get commandPaletteTabLabel => 'Tab';
  @override
  String get commandPaletteFolderLabel => 'Folder';
  @override
  String get commandPaletteToggleTheme => 'Toggle light / dark theme';
  @override
  String get commandPaletteToggleSplit => 'Toggle split view';
  @override
  String get commandPaletteOpenPath => 'Open this path';

  // Keyboard shortcuts reference and the Home keyboard tip
  @override
  String get shortcutsTitle => 'Keyboard shortcuts';
  @override
  String get shortcutsSubtitle => 'See every shortcut in the app';
  @override
  String get shortcutsSearchHint => 'Search shortcuts…';
  @override
  String get shortcutsGroupTabs => 'Tabs & windows';
  @override
  String get shortcutsGroupFiles => 'In the file list';
  @override
  String get shortcutsGroupImageViewer => 'Image viewer';
  @override
  String get shortcutsGroupVideoPlayer => 'Video player';
  @override
  String get shortcutsGroupImageEditor => 'Image editor';
  @override
  String get shortcutNextTab => 'Next tab';
  @override
  String get shortcutPreviousTab => 'Previous tab';
  @override
  String get shortcutSwitchToTab => 'Go to tab 1–9';
  @override
  String get shortcutPaste => 'Paste';
  @override
  String get shortcutRedo => 'Redo';
  @override
  String get shortcutDeletePermanently => 'Delete permanently';
  @override
  String get shortcutOpenSelected => 'Open the selected item';
  @override
  String get shortcutOpenInNewWindow => 'Open in a new window';
  @override
  String get shortcutMoveSelection => 'Move the selection';
  @override
  String get shortcutTypeToFind => 'Jump to an item by typing its name';
  @override
  String get shortcutPreviousNext => 'Previous / next';
  @override
  String get shortcutFirstLast => 'First / last';
  @override
  String get shortcutZoomIn => 'Zoom in';
  @override
  String get shortcutZoomOut => 'Zoom out';
  @override
  String get shortcutZoomReset => 'Reset zoom';
  @override
  String get shortcutRotate => 'Rotate right / left';
  @override
  String get shortcutInfo => 'Show info';
  @override
  String get shortcutFullscreen => 'Full screen';
  @override
  String get shortcutExitFullscreen => 'Exit full screen';
  @override
  String get shortcutSlideshow => 'Slideshow';
  @override
  String get shortcutPrint => 'Print';
  @override
  String get shortcutPlayPause => 'Play / pause';
  @override
  String get shortcutSeek => 'Seek back / forward';
  @override
  String get shortcutSeekFar => 'Seek 30 seconds';
  @override
  String get shortcutVolume => 'Volume up / down';
  @override
  String get shortcutMute => 'Mute';
  @override
  String get shortcutRunSelected => 'Run the selected item';
  @override
  String get homeTipTitle => 'Work faster with the keyboard';
  @override
  String get homeTipPalette => 'Jump to any tab, folder or command';
  @override
  String get homeTipOpenPalette => 'Open command palette';
  @override
  String get homeTipShowOnHome => 'Show keyboard tips on Home';

  // Cleaner - code editors
  @override
  @override
  @override
  @override
  String get cleanerEditorsScan => 'Analyze';
  @override
  @override
  @override
  String cleanerEditorsRunning(String editor) =>
      '$editor is running, so its caches are kept. Quit it and analyze again to clean them.';
  @override
  String cleanerEditorsTotal(String size) => '$size on disk';
  @override
  String get cleanerEditorsCleanableSection => 'Safe to clean';
  @override
  String get cleanerEditorsExtensionsSection => 'Extensions by size';
  @override
  String get cleanerEditorsReviewSection => 'Review only';
  @override
  String cleanerEditorsObsoleteExtensions(int count) =>
      'Old extension versions ($count)';
  @override
  String get cleanerEditorsObsoleteExtensionsHint =>
      'Uninstalled or replaced versions the editor deletes on its next start.';
  @override
  String get cleanerEditorsKindCache => 'Web, script and GPU caches';
  @override
  String get cleanerEditorsKindCacheHint => 'Rebuilt on the next launch.';
  @override
  String get cleanerEditorsKindDownloads =>
      'Downloaded extension installers (VSIX)';
  @override
  String get cleanerEditorsKindDownloadsHint =>
      'Older than a day; downloaded again when needed.';
  @override
  String get cleanerEditorsKindLogs => 'Old session logs';
  @override
  String get cleanerEditorsKindLogsHint =>
      'Every session except the current one.';
  @override
  String get cleanerEditorsKindCrash => 'Crash reports';
  @override
  String get cleanerEditorsKindCrashHint =>
      'Crashpad minidumps older than a day.';
  @override
  String cleanerEditorsMissingWorkspaces(int count) =>
      'Data of deleted workspaces ($count)';
  @override
  String get cleanerEditorsMissingWorkspacesHint =>
      'The folder no longer exists. This can include chat history and editor state for that folder, so check before cleaning.';
  @override
  String get cleanerEditorsKindWebStorage => 'Web storage of extension views';
  @override
  String get cleanerEditorsKindHistory =>
      'Local History (backups of your files)';
  @override
  String get cleanerEditorsKindSettings => 'Settings and editor state';
  @override
  String get cleanerEditorsKindOther => 'Other editor data';
  @override
  String cleanerEditorsOrphanData(int count) =>
      'Data of built-in or removed extensions ($count)';
  @override
  String cleanerEditorsActiveWorkspaces(int count) =>
      'Data of existing workspaces ($count)';
  @override
  String cleanerEditorsOtherWorkspaces(int count) =>
      'Remote workspaces or on disconnected drives ($count)';
  @override
  String get cleanerEditorsInstallColumn => 'Install';
  @override
  String get cleanerEditorsDataColumn => 'Data';
  @override
  String get cleanerEditorsObsoleteBadge => 'Old version';
  @override
  String get cleanerEditorsUnregisteredBadge => 'Not registered';
  @override
  String cleanerEditorsShowAll(int count) => 'Show all $count';
  @override
  String cleanerEditorsSelected(String size) => '$size selected';
  @override
  String cleanerEditorsClean(String size) => 'Clean $size';
  @override
  String cleanerEditorsConfirmTitle(String destination) =>
      'Move to $destination?';
  @override
  @override
  String get cleanerEditorsStatExtensions => 'Extensions';
  @override
  @override
  @override
  String get cleanerEditorsStatCleanable => 'Can be freed';
  @override
  String get cleanerEditorsRunningBadge => 'Running';

  // Cleaner - app storage
  @override
  String get cleanerAppStorageTitle => 'App storage';
  @override
  String get cleanerAppStorageUtilityDescription =>
      'What each app keeps on disk and what is safe to remove';
  @override
  String get cleanerAppStorageIntro =>
      'Measures what every installed app keeps on disk: the app itself, caches, logs, crash reports, web storage and its own data. Code editors also list each extension. Only what an app can rebuild is offered for cleaning, and nothing changes until you clean.';
  @override
  String cleanerAppStorageMeasuring(int done, int total) =>
      'Measuring app folders... $done of $total';
  @override
  String get cleanerAppStorageMeasuringApps =>
      'Measuring the apps themselves; their sizes appear when done.';
  @override
  String get cleanerAppStorageStatApps => 'Apps';
  @override
  String get cleanerAppStorageStatTotal => 'On disk';
  @override
  String cleanerAppStorageSafe(String size) => '$size safe';
  @override
  String get cleanerAppStorageKindInstall => 'The app itself';
  @override
  String get cleanerAppStorageKindUserData => 'Documents and app data';
  @override
  String get cleanerAppStorageKindShared =>
      'Shared with apps of the same vendor';
  @override
  String get cleanerXcodeDeviceSupport => 'Device Support';
  @override
  String get cleanerXcodeDeviceSupportHint =>
      'Debug symbols copied from your devices. Xcode copies them again the next time you debug on that device.';
  @override
  String get cleanerXcodeArchives => 'Archives';
  @override
  String get cleanerXcodeArchivesHint =>
      'Archived builds and their debug symbols, needed to read crash reports from released versions. Xcode cannot recreate them.';
  @override
  String get cleanerXcodeDerivedData => 'Derived Data';
  @override
  String get cleanerXcodeDerivedDataHint =>
      'Build products, indexes and package checkouts. The next build will take longer.';
  @override
  String get cleanerXcodeDocumentationCache => 'Documentation Cache';
  @override
  String get cleanerXcodeDocumentationCacheHint =>
      'Downloaded documentation pages. Xcode fetches them again when needed.';
  @override
  String get cleanerXcodeOldLogs => 'Old Logs';
  @override
  String get cleanerXcodeOldLogsHint =>
      'Logs and crash reports copied from your devices.';
  @override
  String get cleanerXcodeOldDocumentationDownloads =>
      'Old Documentation Downloads';
  @override
  String get cleanerXcodeOldDocumentationDownloadsHint =>
      'Documentation sets downloaded by older Xcode versions.';
  @override
  String get cleanerAppStorageCacheOptionalHint =>
      'The whole cache folder. The app rebuilds or downloads it again, so it may start slower.';
  @override
  String get cleanerAppStorageLogsOptionalHint =>
      'The whole log folder. Keep it if you are troubleshooting this app.';
  @override
  String get cleanerAppStorageLeftoversHint =>
      'Folders that belong to no installed app are listed on Leftover app data.';
  @override
  String get cleanerAppStorageNoneFound => 'No app data was found.';
  @override
  String cleanerAppStorageUnreadable(int count) =>
      '$count folders could not be read, so some sizes are missing. Give CB File Hub Full Disk Access to measure them.';
  @override
  String cleanerAppStorageConfirmBody(
    int count,
    String size,
    String destination,
  ) =>
      '$count items ($size) will be moved to $destination. Quit these apps first so they do not hold or recreate them.';
  @override
  String cleanerAppStorageShowAll(int count) => 'Show all $count apps';
  @override
  String get cleanerAppStorageCleanableOnly =>
      'Only apps with something to clean';
  @override
  String get cleanerAppStorageAppsNotMeasured =>
      'The apps themselves were not measured. Scan again to include their size.';
  @override
  String cleanerAppStorageUnreadableGeneric(int count) =>
      '$count folders could not be read, so some sizes are missing.';
  @override
  String get cleanerAppsShowInFinder => 'Show in Finder';
  @override
  String cleanerAppsMacUninstallTitle(String app) => 'Move $app to the Trash?';
  @override
  String get cleanerAppsMacUninstallBody =>
      'The app goes to the Trash, so you can put it back. Its caches and data stay; afterwards they are listed under Leftover app data, where you can review and clean them.';
  @override
  String cleanerAppsMacUninstallRunning(String app) =>
      '$app is running. Quit it first.';
  @override
  String get cleanerAppsMacUninstallProtected =>
      'This app is part of macOS or is CB File Hub itself, so it is not removed here.';
  @override
  String cleanerAppsMacUninstallDone(String app) =>
      '$app was moved to the Trash. Its leftover data is listed under Leftover app data.';
  @override
  String cleanerAppsMacUninstallFailed(String app) =>
      '$app could not be moved to the Trash. It may need an administrator: drag it to the Trash in Finder.';
  @override
  String get cleanerAppsOpenLeftovers => 'Show leftovers';
  @override
  String get cleanerAppsPosixScanHint =>
      'Sizes come from App storage: each app, its caches and its data in your user folders. Commands without an app of their own are not listed.';

  // Cleaner - Docker
  @override
  String get cleanerDockerTitle => 'Docker';
  @override
  String get cleanerDockerNotRunning =>
      'Docker is not running. Start Docker Desktop (or the Docker service) and scan again to see its images, containers, volumes and build cache.';
  @override
  String cleanerDockerFailed(String error) => 'Docker did not answer: $error';
  @override
  String get cleanerDockerImages => 'Images';
  @override
  String get cleanerDockerContainers => 'Containers';
  @override
  String get cleanerDockerVolumes => 'Volumes';
  @override
  String get cleanerDockerBuildCache => 'Build cache';
  @override
  String cleanerDockerStoppedContainers(int count) =>
      'Stopped containers ($count)';
  @override
  String get cleanerDockerStoppedContainersHint =>
      'Containers that are not running, with files written inside them. Create them again from their image when needed.';
  @override
  String cleanerDockerDanglingImages(int count) => 'Untagged images ($count)';
  @override
  String get cleanerDockerDanglingImagesHint =>
      'Leftovers of images that were rebuilt. Nothing uses them.';
  @override
  String cleanerDockerUnusedImages(int count) => 'Unused images ($count)';
  @override
  String get cleanerDockerUnusedImagesHint =>
      'Images no container uses. Docker downloads or builds them again when needed.';
  @override
  String get cleanerDockerBuildCacheHint =>
      'Layers kept to speed up builds. The next build of each project takes longer.';
  @override
  String cleanerDockerUnusedVolumes(int count) => 'Unused volumes ($count)';
  @override
  String get cleanerDockerUnusedVolumesHint =>
      'Volumes no container uses. Their data (databases, uploads) is deleted for good.';
  @override
  String cleanerDockerClean(String size) => 'Clean Docker ($size)';
  @override
  String get cleanerDockerConfirmTitle => 'Remove from Docker?';
  @override
  String get cleanerSimulatorsTitle => 'Simulators';
  @override
  String get cleanerSimulatorsUnusableRuntimes => 'Unusable runtimes';
  @override
  String get cleanerSimulatorsUnsupportedRuntimes =>
      'Runtimes this Xcode does not use';
  @override
  String get cleanerSimulatorsInstalledRuntimes =>
      'Runtimes in use · downloaded again when needed';
  @override
  String get cleanerSimulatorsOrphanDevices =>
      'Simulators whose runtime is gone';
  @override
  String get cleanerSimulatorsUnsupportedDevices =>
      'Simulators this Xcode cannot run';
  @override
  String cleanerSimulatorsClean(String size) => 'Delete ($size)';
  @override
  String get cleanerSimulatorsConfirmTitle => 'Delete with simctl?';
  @override
  String get cleanerSimulatorsConfirmBody =>
      'Deleted for good, as in Xcode\'s Components settings. Apps and data in these simulators are lost.';
  @override
  String get cleanerSimulatorsRunning => 'Deleting with simctl…';
  @override
  String cleanerSimulatorsFreed(String size) => 'Freed about $size';
  @override
  String cleanerSimulatorsFailed(String error) =>
      'simctl could not delete: $error';
  @override
  String get cleanerDockerConfirmBody =>
      'Docker deletes these for good; they do not go to the Trash. Images and build cache can be downloaded or rebuilt, but volume data cannot.';
  @override
  String cleanerDockerRunning(String command) => 'Running $command...';
  @override
  String cleanerDockerFreed(String size) =>
      'Docker freed $size. Docker Desktop gives the space back to your disk shortly after.';

  // AI subtitle queue
  @override
  String get subtitleQueueTitle => 'AI Subtitle Queue';
  @override
  String get subtitleQueueDesktopOnly =>
      'The subtitle queue is available in the desktop app.';
  @override
  String get subtitleQueueTabQueue => 'Queue';
  @override
  String get subtitleQueueTabRules => 'Rules';
  @override
  String get subtitleQueueStart => 'Start';
  @override
  String get subtitleQueuePause => 'Pause';
  @override
  String get subtitleQueueStatePaused => 'Paused';
  @override
  String get subtitleQueueStateIdle => 'Running · waiting for videos';
  @override
  String get subtitleQueueStateRunning => 'Generating subtitles';
  @override
  String get subtitleQueueStateWatching =>
      'Waiting while a video with AI subtitles plays';
  @override
  String subtitleQueueStateBlocked(String model) =>
      'Model not installed: $model';
  @override
  String get subtitleQueueStateOtherWindow => 'Running in another window';
  @override
  String get subtitleQueuePauseWhileWatching => 'Pause while watching videos';
  @override
  String get subtitleQueuePauseWhileWatchingHint =>
      'Frees the GPU for the player; the interrupted video resumes where it stopped.';
  @override
  String get subtitleQueueScanAll => 'Scan all rules';
  @override
  String get subtitleQueueAddVideos => 'Add videos';
  @override
  String get subtitleQueueRetryFailed => 'Retry failed';
  @override
  String get subtitleQueueClearFinished => 'Clear finished';
  @override
  String get subtitleQueueClearAll => 'Clear entire queue';
  @override
  String subtitleQueueClearAllConfirm(int count) =>
      'Stop running jobs and remove all $count jobs across all rules, including hidden jobs? Videos, SRT files, model metadata, cache and rules will be kept.';
  @override
  String get subtitleQueueNoMatchingModels =>
      'No matching model metadata was found for this SRT.';
  @override
  String get subtitleQueueCleanGenerated => 'Clean generated subtitles';
  @override
  String get subtitleQueueCleanPause =>
      'Pause the queue and wait for running jobs to stop before cleaning.';
  @override
  String subtitleQueueCleanConfirm(String scope) =>
      'Remove generated subtitles and their known cache for $scope? Cleaned jobs return to the waiting queue. Original videos and unverified or edited subtitles are kept.';
  @override
  String subtitleQueueCleanResult(int cleaned, int retained, int failed) =>
      'Cleaned $cleaned · Kept $retained · Failed $failed';
  @override
  String get subtitleQueueGeneratedModels => 'Generation model metadata';
  @override
  String get subtitleQueueLegacyModels =>
      'Historical job settings; no verified generation metadata.';
  @override
  String get subtitleQueueEmpty =>
      'The queue is empty. Create a rule and scan it, or add videos directly.';
  @override
  String get subtitleQueueStatusPending => 'Waiting';
  @override
  String get subtitleQueueStatusRunning => 'Processing';
  @override
  String get subtitleQueueStatusDone => 'Done';
  @override
  String get subtitleQueueStatusSkipped => 'Skipped';
  @override
  String get subtitleQueueStatusFailed => 'Failed';
  @override
  String get subtitleQueueStatusCancelled => 'Cancelled';
  @override
  String get subtitleQueueAll => 'All';
  @override
  String subtitleQueueScanResult(int added, int queued, int skipped) =>
      'Queued $added videos · $queued already in this rule\'s queue · $skipped already have subtitles';
  @override
  String get subtitleQueueChooseRule => 'Use the settings of rule';
  @override
  String get subtitleQueueNeedRule =>
      'Create a rule first: added videos use its subtitle settings.';
  @override
  String get subtitleRuleNew => 'New rule';
  @override
  String get subtitleRuleEdit => 'Edit rule';
  @override
  String get subtitleRuleName => 'Rule name';
  @override
  String get subtitleRuleDefaultName => 'Subtitle rule';
  @override
  String get subtitleRuleEnabled => 'Included in “Scan all rules”';
  @override
  String get subtitleRuleSources => 'Sources';
  @override
  String get subtitleRuleAddFolder => 'Add folder';
  @override
  String get subtitleRuleAddLibrary => 'Add video library';
  @override
  String get subtitleRuleNoSources =>
      'Add at least one folder or video library.';
  @override
  String get subtitleRuleIncludeSubfolders => 'Include subfolders';
  @override
  String get subtitleRuleFilters => 'Filters';
  @override
  String get subtitleRuleExtensions => 'File types';
  @override
  String get subtitleRuleExtensionsHint =>
      'e.g. mp4, mkv. Leave empty for every video type.';
  @override
  String get subtitleRuleNamePattern => 'File name';
  @override
  String get subtitleRuleNamePatternHint =>
      'Text the name contains, or a pattern with *, e.g. *S01E*';
  @override
  String get subtitleRuleSkipExisting =>
      'Skip videos that already have a subtitle in the target language';
  @override
  String get subtitleRuleScanNow => 'Scan now';
  @override
  String subtitleRuleDeleteConfirm(String name) =>
      'Delete “$name” and its videos in the queue? Subtitle files already created are kept.';
  @override
  String get subtitleRuleEmpty =>
      'No rules yet. A rule chooses folders or video libraries and the subtitle settings to generate with.';
  @override
  String subtitleRuleSourceCount(int count) => '$count sources';
  @override
  String get subtitleRuleModelMissing =>
      'Not installed. Download it in AI subtitle settings before starting the queue.';
  @override
  String get subtitleRuleAutoDetect => 'Auto detect';
  @override
  String get subtitleRuleFollowApp => 'Follow app language';
  @override
  String get subtitleRuleGlobalModels => 'Use global model settings';
  @override
  String subtitleQueueWaitingCount(int count) => '$count videos waiting';
  @override
  String get subtitleQueueAllDone =>
      'Nothing waiting. Scan a rule or add videos to continue.';
  @override
  String get subtitleQueueGuideTitle =>
      'Generate subtitles for many videos at once';
  @override
  String get subtitleQueueGuideStep1 =>
      'Create a rule: choose folders or video libraries, the languages and where to save the subtitles.';
  @override
  String get subtitleQueueGuideStep2 =>
      'Matching videos are queued right away. Scan the rule again later to pick up new videos.';
  @override
  String get subtitleQueueGuideStep3 =>
      'Press Start. Videos are processed one by one in the background, even when this tab is closed.';
  @override
  String get subtitleRuleSourcesHint =>
      'Videos in these folders or video libraries are added to the queue.';
  @override
  String get subtitleRuleSaveAndScan => 'Save and scan';
  @override
  String get subtitleQueueSortQueue => 'Queue order';
  @override
  String get subtitleQueueColumnStatus => 'Status';
  @override
  String get subtitleQueueColumnProgress => 'Progress';
  @override
  String get subtitleQueueColumnAdded => 'Added';
  @override
  String get subtitleQueueColumnUpdated => 'Updated';
  @override
  String get subtitleQueueColumnRule => 'Rule';
  @override
  String get subtitleQueueSearchHint => 'Search videos in the queue';
  @override
  String get subtitleQueueAllRules => 'All rules';
  @override
  String subtitleRuleVideoCount(int count) => '$count videos';
  @override
  String subtitleQueueStartRule(String name) => 'Run “$name”';
  @override
  String subtitleQueueRunScope(String name) => 'Running: $name';
  @override
  String get subtitleQueueProcessingOrder => 'Processing order';
  @override
  String get subtitleQueueProcessingOrderHint =>
      'Source video modification date';
  @override
  String get subtitleQueueOldestFirst => 'Oldest first';
  @override
  String get subtitleQueueNewestFirst => 'Newest first';
  @override
  String get subtitleQueueParallelJobs => 'Videos at once';
  @override
  String get subtitleQueueParallelHint =>
      'Each video loads its own models: more RAM and VRAM';
  @override
  String subtitleQueueParallelOption(int count) =>
      count == 1 ? '1 video' : '$count videos';
  @override
  String subtitleQueueRunningCount(int count) => '$count videos in progress';
  @override
  String get subtitleQueueParallelAuto => 'Automatic (recommended)';
  @override
  String get subtitleQueueErrorDetails => 'Error details';
  @override
  String get subtitleQueueTechnicalDetails => 'Technical details';
  @override
  String get subtitleQueueResources =>
      'Subtitle Queue resources (ASR + translation)';
  @override
  String get subtitleQueueDisk => 'Disk';
  @override
  String subtitleQueueAutoLimit(int count) => 'Auto: $count at once';
  @override
  String get subtitleQueueSpeed => 'Speed';
  @override
  String get subtitleQueueSpeedTooltip =>
      'Video time processed per second of real time, over the last minute. '
      '10× finishes a 10-minute video in about a minute.';
  @override
  String subtitleQueueRetrying(int attempt, int max) =>
      'Retrying ($attempt/$max)';
  @override
  String subtitleBatchFailureTitle(String kind) => switch (kind) {
    'slowRead' => 'File reads too slow',
    'fileMissing' => 'File not found',
    'unreadable' => 'Cannot read the audio',
    'noAudio' => 'No audio track',
    'language' => 'Language not recognized',
    'speechModel' => 'Speech model failed to load',
    'translation' => 'Translation failed',
    'runtimeMissing' => 'Subtitle runtime missing',
    'runtimeCrashed' => 'Subtitle worker stopped',
    'stalledIdle' => 'Stuck before the end',
    'stalledSlow' => 'No progress for 10 minutes',
    'unknown' => 'Unknown error',
    _ => 'Unknown error',
  };
  @override
  String subtitleBatchFailureHint(String kind) => switch (kind) {
    'slowRead' =>
      'Reading this part of the file took too long: a busy drive, or a large file that is slow to seek. New failures are retried automatically; press Retry.',
    'fileMissing' =>
      'The file was moved, renamed or deleted, or its drive is not connected.',
    'unreadable' =>
      'The file is damaged or uses an audio format that is not supported.',
    'noAudio' => 'This video has no audio track to recognize.',
    'language' =>
      'Pick the spoken language in the rule instead of Detect automatically.',
    'speechModel' =>
      'The model file may be damaged, or RAM/VRAM ran out. Re-download it in AI subtitle settings.',
    'translation' =>
      'The translation model could not run, usually for lack of RAM or VRAM. Free some memory and retry.',
    'runtimeMissing' => 'Reinstall or rebuild the app.',
    'runtimeCrashed' =>
      'Usually RAM or VRAM ran out, or the GPU was overloaded. It was retried automatically; run fewer videos at once.',
    'stalledIdle' =>
      'The rest of the video was never scheduled. Retry: the finished part is kept.',
    'stalledSlow' =>
      'The computer is overloaded (a game or another app is using the GPU). Retry when it is less busy.',
    'unknown' => 'See the technical details below.',
    _ => 'See the technical details below.',
  };
  @override
  String subtitleQueueAutoReason(String reason) => switch (reason) {
    'measuring' => 'measuring speed',
    'probing' => 'trying one more',
    'faster' => 'more was faster',
    'noGain' => 'more was not faster',
    'lowMemory' => 'not enough free RAM/VRAM',
    'failures' => 'reads failed, running fewer',
    _ => '',
  };

  @override
  String get fileBrowserSettings => 'File browser';
  @override
  String get showFileExtensions => 'Show file extensions';
  @override
  String get showFileExtensionsDescription =>
      'Display the full filename, including its extension.';
  @override
  String get showHiddenItems => 'Show hidden items';
  @override
  String get showHiddenItemsDescription =>
      'Show items marked hidden by the system or named with a leading dot on Unix.';
  @override
  String get showSystemItems => 'Show Windows system items';
  @override
  String get showSystemItemsDescription =>
      'Include items with the Windows system attribute.';
  @override
  String get fileSelectionCheckboxes => 'Item selection checkboxes';
  @override
  String get fileSelectionCheckboxesDescription =>
      'Add or remove items from the selection without holding Ctrl or Command.';
  @override
  String get singleClickToOpen => 'Single-click to open';
  @override
  String get singleClickToOpenDescription =>
      'Open items with one click instead of two; modifier keys still select.';
  @override
  String get fileBrowserSaveFailed =>
      'Could not save file browser preferences.';
  @override
  String get fileBrowserRenameExtensionDescription =>
      'Allow the extension to change when renaming; otherwise keep it locked.';

  // Cleaner - memory (RAM)
  @override
  String get cleanerMemoryGroup => 'Performance';
  @override
  String get cleanerMemoryTitle => 'Memory (RAM)';
  @override
  String get cleanerMemoryDescription => 'What is using memory right now';
  @override
  String get cleanerMemoryReading => 'Reading memory use…';
  @override
  String cleanerMemoryFailed(String error) =>
      'Could not read memory use: $error';
  @override
  String cleanerMemoryUsed(String used, String total) =>
      '$used of $total in use';
  @override
  String get cleanerMemoryApps => 'Apps';
  @override
  String get cleanerMemoryWired => 'System (wired)';
  @override
  String get cleanerMemoryCompressed => 'Compressed';
  @override
  String get cleanerMemoryCached => 'File cache';
  @override
  String get cleanerMemoryFree => 'Free';
  @override
  String cleanerMemorySwap(String used, String total) =>
      'Swap on disk: $used of $total';
  @override
  String get cleanerMemoryPressureNormal => 'Normal';
  @override
  String get cleanerMemoryPressureWarning => 'Running low';
  @override
  String get cleanerMemoryPressureCritical => 'Critical';
  @override
  String cleanerMemorySwapNote(String size) =>
      '$size of memory has been moved to the disk because the open apps do not fit in RAM. This slows the computer down. Quit the largest apps you are not using.';
  @override
  String get cleanerMemoryPressureNote =>
      'Little memory is left. Quit the largest apps you are not using.';
  @override
  String get cleanerMemoryAppsTitle => 'Largest apps';
  @override
  String get cleanerMemoryAppsHint =>
      'Compressed and swapped memory counts too, so the total can exceed the RAM.';
  @override
  String get cleanerMemorySystem => 'Operating system';
  @override
  String cleanerMemoryProcesses(int count) =>
      count == 1 ? '1 process' : '$count processes';
  @override
  String cleanerMemoryMoreProcesses(int count) => 'and $count more';
  @override
  String cleanerMemoryShowAll(int count) => 'Show all $count';
}
