import 'app_localizations.dart';

class VietnameseLocalizations implements AppLocalizations {
  @override
  String deleteQueued(int count, bool permanent) => permanent
      ? 'Đã thêm $count mục vào hàng đợi xóa vĩnh viễn.'
      : 'Đã thêm $count mục vào hàng đợi chuyển vào Thùng rác.';
  @override
  String get viewOperationProgress => 'Xem tiến trình';

  @override
  String get cutInPlace => 'Xuất tại chỗ';
  @override
  String get cutChooseOtherFolder => 'Chọn thư mục khác';
  @override
  String get cutInPlaceHint =>
      'Lưu kết quả ngay cạnh video gốc. Nếu trùng tên, app tự chọn số tiếp theo.';
  @override
  String cutExportSegments(int count) => 'Xuất $count đoạn';
  @override
  String get vpMute => 'Tắt tiếng';
  @override
  String get vpUnmute => 'Bật tiếng';
  @override
  String get vpEnterFullscreen => 'Toàn màn hình';
  @override
  String get vpExitFullscreen => 'Thoát toàn màn hình';

  @override
  String get cutOutputMode => 'Xuất thành';
  @override
  String get cutFormat => 'Định dạng';
  @override
  String get cutOptions => 'Tùy chọn xuất';
  @override
  String get cutFileDates => 'Thời gian file';
  @override
  String get cutExportTime => 'Thời gian export';
  @override
  String get cutSourceTime => 'Giữ thời gian file gốc';
  @override
  String get cutFileDatesHint =>
      'Giữ ngày sửa của file gốc để các đoạn nằm gần nhau khi sắp xếp theo ngày. Windows giữ cả ngày tạo.';

  @override
  String get cutIncludeSubtitles => 'Giữ phụ đề nhúng';
  @override
  String get cutSubtitleHint =>
      'Cue phụ đề vượt qua mốc cắt có thể làm file xuất dài hơn đoạn đã chọn.';

  @override
  String get cutTitle => 'Cắt video lossless';
  @override
  String get cutKeyframeHint =>
      'Giữ nguyên chất lượng, không mã hóa lại. Điểm đầu có thể lùi về keyframe trước đó. File gốc được giữ nguyên.';
  @override
  String get cutInvalidRange =>
      'Nhập đoạn hợp lệ trong video (HH:MM:SS.mmm), mốc cuối phải sau mốc đầu.';
  @override
  String get cutStart => 'Bắt đầu';
  @override
  String get cutEnd => 'Kết thúc';
  @override
  String get cutMarkIn => 'Đặt mốc đầu tại vị trí đang xem (I)';
  @override
  String get cutMarkOut => 'Đặt mốc cuối tại vị trí đang xem (O)';
  @override
  String get cutAddSegment => 'Thêm đoạn';
  @override
  String get cutPreview => 'Đến mốc đầu';
  @override
  String get cutRange => 'Khoảng cắt đã chọn';
  @override
  String get cutSegments => 'Các đoạn sẽ xuất';
  @override
  String get cutRemoveSegment => 'Bỏ đoạn';
  @override
  String get cutDraftHint =>
      'Mỗi đoạn được lưu riêng. Thêm đoạn tiếp theo hoặc chọn một dòng để sửa. Xuất tất cả một lần thành _1, _2, ….';
  @override
  String get cutSeparate => 'Xuất từng đoạn';
  @override
  String get cutMerge => 'Nối các đoạn';
  @override
  String get cutOriginalFormat => 'Định dạng gốc';
  @override
  String get cutChooseFfmpeg => 'Chọn FFmpeg';
  @override
  String get cutFfmpegMissing =>
      'Cần FFmpeg để xuất. Hãy chọn file thực thi FFmpeg đã cài trên máy.';
  @override
  String get cutOutputFolder => 'Chọn thư mục xuất';
  @override
  String get cutExport => 'Xuất lossless';
  @override
  String get cutExporting => 'Đang xuất';
  @override
  String get cutExportFailed =>
      'Xuất thất bại. Thử định dạng gốc hoặc MKV nếu track không tương thích với MP4.';
  @override
  String get cutSaved => 'Đã xuất video';
  @override
  String get cutOpenOutput => 'Mở kết quả trong tab mới';

  @override
  String aiSubtitleCacheVersions(int entries) => '$entries bản phụ đề';
  @override
  String get aiSubtitleCache => 'Cache phụ đề';
  @override
  String get aiSubtitleCacheHint =>
      'Phụ đề đã xử lý được lưu trong database của app để dùng lại lần sau. Xóa cache để tạo lại phụ đề. Model đã tải vẫn được giữ.';
  @override
  String get aiSubtitleCacheReading => 'Đang kiểm tra phụ đề đã lưu';
  @override
  String get aiSubtitleCacheReused => 'Đang dùng phụ đề đã lưu';
  @override
  String get aiSubtitleCacheSaved => 'Đã lưu để dùng lại lần sau';
  @override
  String get aiSubtitleCacheAutomatic => 'Phụ đề sẽ được tự động lưu';
  @override
  String get aiSubtitleCacheUnavailable =>
      'Nguồn này chưa hỗ trợ cache đáng tin cậy';
  @override
  String get aiSubtitleCacheFailed =>
      'Cache phụ đề không khả dụng; có thể cần xử lý lại';
  @override
  String get aiSubtitleCacheClear => 'Xóa cache phụ đề';
  @override
  String get aiSubtitleRegenerate => 'Xóa và tạo lại';
  @override
  String aiSubtitleCacheStats(int entries, String size) =>
      '$entries bản phụ đề · $size dữ liệu văn bản';
  @override
  String get aiSubtitleLoadingSpeech => 'Đang nạp model nhận dạng';
  @override
  String get aiSubtitleUnloadingModels => 'Đang giải phóng model cũ';
  @override
  String get aiSubtitleLoadingTranslation => 'Đang nạp model dịch';
  @override
  String get aiSubtitleRecognizing => 'Đang nhận dạng audio';
  @override
  String get aiSubtitleTranslating => 'Đang dịch phụ đề';
  @override
  String get aiSubtitleNoProcessed => 'Chưa xử lý xong đoạn phụ đề nào';
  @override
  String get aiSubtitleComplete => 'Đã xử lý đến cuối video';
  @override
  String get aiSubtitleProgress => 'Tiến độ xử lý phụ đề';
  @override
  String aiSubtitleProcessedUntil(String processed, String total) =>
      'Phụ đề đã xử lý đến $processed / $total';
  @override
  String aiSubtitleProcessingRange(String start, String end) =>
      'Đang xử lý $start – $end';

  @override
  String get aiModels => 'Model AI local · CB Agent';
  @override
  String get aiModelChat => 'CB Agent';
  @override
  String get aiModelSpeech => 'Nhận dạng giọng nói';
  @override
  String get aiModelTranslation => 'Dịch phụ đề';
  @override
  String get aiSubtitles => 'Phụ đề AI local';
  @override
  String get aiSubtitlesHint =>
      'Tạo phụ đề từ audio video trên máy này. Tải model nhận dạng và dịch bên dưới.';
  @override
  String get aiSubtitleSource => 'Ngôn ngữ audio';
  @override
  String aiSubtitleVadScore(String falseAlarm, String miss) =>
      'Báo nhầm $falseAlarm% · Bỏ sót lời nói $miss%\nFireRedTeam · FLEURS-VAD-102. F1 càng cao, khả năng phát hiện lời nói càng tốt. Độ khớp thời gian phụ đề có thể khác.';
  @override
  String get aiSubtitleVad => 'Phát hiện giọng nói (VAD)';
  @override
  String get aiSubtitleVadBuiltIn => 'Tích hợp trong model';
  @override
  String get aiSubtitleVadBuiltInHint =>
      'Nemotron tự xác định thời gian lời thoại. Chọn Whisper, Cohere hoặc Qwen3-ASR để đổi VAD. Ứng dụng vẫn giữ lựa chọn VAD trước đó.';
  @override
  String get aiSpeechRuntime =>
      'Ứng dụng tự tải bộ xử lý dùng chung (tối đa 32 MB). Windows x64 ưu tiên GPU. VAD xác định thời gian phụ đề.';
  @override
  String get aiSpeechRanking => 'Xếp hạng model';
  @override
  String get aiSpeechAverage => 'Trung bình 14 ngôn ngữ';
  @override
  String get aiSpeechJapanese => 'Tiếng Nhật · CER';
  @override
  String get aiSpeechVietnamese => 'Tiếng Việt · WER';
  @override
  String get aiOriginalSpeechError => 'Tỷ lệ lỗi bản gốc';
  @override
  String get aiSpeechComparisonHint =>
      'WER tính theo từ, CER tính theo ký tự. Tỷ lệ càng thấp càng tốt. Chỉ so cùng bộ dữ liệu, ngôn ngữ và cách đo. Bản nén có thể cho kết quả khác.';
  @override
  String get aiShortEnglish => 'Tiếng Anh · đoạn ngắn';
  @override
  String get aiSpeechErrorHint =>
      'Cohere · FLEURS · 6 model gốc. Tỷ lệ lỗi càng thấp càng tốt. CER tính lỗi theo ký tự, WER tính lỗi theo từ.';
  @override
  String get aiSpeechCandidate => 'Có bản Q8';
  @override
  String get aiSpeechReference => 'Tham khảo';
  @override
  String get aiSpeechAvailability =>
      'Cohere đo 6 model gốc. Bản Q8 gồm cả bộ mã hóa âm thanh và dùng VAD để căn thời gian. Tỷ lệ lỗi có thể thay đổi sau khi nén model.';
  @override
  String get aiSubtitleTenHint =>
      'TEN VAD tách lời thoại ở những khoảng nghỉ dài. Có thể bỏ sót lời nói nhỏ.';
  @override
  String get aiSubtitleTarget => 'Ngôn ngữ phụ đề';
  @override
  String get aiSubtitleFollowApp => 'Theo ngôn ngữ ứng dụng';
  @override
  String get aiSubtitleAuto => 'Tự nhận diện';
  @override
  String get aiSubtitleBilingual => 'Hiện cả nội dung gốc';
  @override
  String get aiSubtitleTiming => 'Đồng bộ phụ đề';
  @override
  String get aiSubtitleEarlier => 'Hiện sớm hơn 100 ms';
  @override
  String get aiSubtitleLater => 'Hiện muộn hơn 100 ms';
  @override
  String get aiSubtitleResetTiming => 'Đặt lại thời gian phụ đề';
  @override
  String get aiSubtitleManage => 'Quản lý model AI';
  @override
  String get aiSubtitleFilesSection => 'File phụ đề';
  @override
  String get aiSubtitleFileAppOnly => 'Chỉ lưu trong app';
  @override
  String get aiSubtitleFileAppOnlyHint =>
      'Không tạo file nào. Mở lại video trong CB File Hub là có phụ đề ngay.';
  @override
  String get aiSubtitleFileAsk => 'Hỏi lưu khi tạo xong';
  @override
  String get aiSubtitleFileAskHint =>
      'Xử lý cả video, kể cả phần trước vị trí đang xem. Khi xong sẽ có thông báo để bạn chọn nơi lưu file SRT.';
  @override
  String get aiSubtitleFileSubs => 'Tự lưu vào thư mục Subs';
  @override
  String get aiSubtitleFileSubsHint =>
      'Xử lý cả video rồi ghi Subs/<tên video>.<ngôn ngữ>.srt cạnh video. VLC tự nhận; player khác có thể phải chỉ đường dẫn.';
  @override
  String get aiSubtitleFileHidden => 'Tự lưu cạnh video, ẩn file';
  @override
  String get aiSubtitleFileHiddenHint =>
      'Xử lý cả video rồi ghi <tên video>.<ngôn ngữ>.srt với thuộc tính ẩn. Explorer và Finder mặc định không hiện; CB File Hub vẫn liệt kê file ẩn.';
  @override
  String get aiSubtitleExportSrt => 'Xuất SRT…';
  @override
  String get aiSubtitleExportIncomplete =>
      'Một số đoạn của video chưa có phụ đề; file chỉ gồm phần đã xong.';
  @override
  String get aiSubtitleExportEmpty => 'Chưa có phụ đề để xuất.';
  @override
  String get aiSubtitleExportReady => 'Đã tạo xong phụ đề cho cả video.';
  @override
  String get aiSubtitleExportLocalOnly =>
      'Tự lưu file phụ đề chỉ hỗ trợ video trên máy hoặc thư mục chia sẻ mạng.';
  @override
  String aiSubtitleExportSaved(String path) => 'Đã lưu phụ đề: $path';
  @override
  String aiSubtitleExportFailed(String error) =>
      'Không lưu được phụ đề: $error';
  @override
  String get aiSubtitleModelsSection => 'Model';
  @override
  String get aiSubtitleLanguagesSection => 'Ngôn ngữ';
  @override
  String get aiModelTierFast => 'Nhanh';
  @override
  String get aiModelTierBalanced => 'Cân bằng';
  @override
  String get aiModelTierAccurate => 'Chính xác nhất';
  @override
  String get aiSubtitleMissing =>
      'Tải hoặc chọn model cần dùng trong phần quản lý model AI.';
  @override
  String get aiSubtitleLoading => 'Đang nạp model phụ đề…';
  @override
  String get aiSubtitleProcessing => 'Đang tạo phụ đề…';
  @override
  String get aiSubtitleLag =>
      'Phụ đề đang xử lý chậm hơn video. Thử model nhỏ hơn.';
  @override
  String get aiSubtitleFailed => 'Không thể xử lý phụ đề';
  @override
  String get aiSubtitleReady => 'Phụ đề AI đã sẵn sàng';
  @override
  String get aiSubtitleOff => 'Phụ đề AI đang tắt';
  @override
  String get aiModelAll => 'Tất cả model';
  @override
  String get installAgentModels => 'Cài model cho CB Agent';
  @override
  String get installSubtitleModels => 'Cài model cho phụ đề AI';
  @override
  String get agentModelsScopeHint =>
      'Model chat chạy ngay trên máy để CB Agent trò chuyện và thao tác với file. Chỉ cần một model. Phụ đề video dùng model riêng, không cài ở đây.';
  @override
  String get subtitleModelsScopeHint =>
      'Chỉ dùng khi tạo phụ đề cho video, CB Agent không dùng các model này. Cần một model nhận dạng giọng nói; model dịch chỉ cần khi muốn phụ đề khác ngôn ngữ audio.';
  @override
  String get subtitleSpeechStep => 'Bước 1 · Nhận dạng giọng nói';
  @override
  String get subtitleSpeechStepHint =>
      'Bắt buộc. Chuyển lời nói trong video thành chữ.';
  @override
  String get subtitleTranslateStep => 'Bước 2 · Dịch';
  @override
  String get subtitleTranslateStepHint =>
      'Tùy chọn. Chỉ cần khi ngôn ngữ phụ đề khác ngôn ngữ audio.';
  @override
  String get localAiAgentSummary => 'Model chat chạy trên máy cho CB Agent';
  @override
  String get sharedModelSettingsHint =>
      'dùng chung cho model CB Agent và phụ đề';
  @override
  String get enableAiSubtitles => 'Bật phụ đề AI';
  @override
  String get aiModelSpeed => 'Tốc độ';
  @override
  String get aiModelQuality => 'Chất lượng';
  @override
  String get aiModelPerformanceHint =>
      'Xếp theo chất lượng ước tính trên thang 5. Khi bằng điểm, ưu tiên model có số liệu FLEURS và ít lỗi hơn, sau đó ưu tiên bản nhanh và nhẹ hơn.';
  @override
  String get aiModelRemoveFailed =>
      'Không xóa được model. Đóng ứng dụng đang dùng model rồi thử lại.';

  @override
  String get sshProxy => 'Proxy';
  @override
  String get sshProxies => 'Proxy';
  @override
  String get sshTestConnection => 'Kiểm tra kết nối';
  @override
  String get sshTestSuccess => 'Kết nối thành công';
  @override
  String get sshAddProxy => 'Thêm proxy';
  @override
  String get sshEditProxy => 'Sửa proxy';
  @override
  String get sshProxyType => 'Giao thức proxy';
  @override
  String get sshProxyNone => 'Kết nối trực tiếp';
  @override
  String get sshProxyHint =>
      'Thông tin proxy được lưu trong kho xác thực của hệ điều hành. HTTP hỗ trợ Basic; SOCKS5 hỗ trợ tài khoản/mật khẩu; SOCKS4a hỗ trợ user ID.';
  @override
  String get sshProxyInvalid =>
      'Nhập địa chỉ proxy, cổng (1–65535) và thông tin xác thực hợp lệ.';
  @override
  String get sshProxyInUse =>
      'Proxy đang được máy chủ đã lưu sử dụng. Đổi proxy của máy chủ đó trước khi xóa.';
  @override
  String get sshNoProxies => 'Thêm proxy hoặc nhập từ ứng dụng SSH khác.';
  @override
  String get sshImportProxyFailed =>
      'Bỏ qua máy chủ: proxy bị thiếu, không hợp lệ hoặc chưa hỗ trợ. Nhập/cấu hình proxy trước khi kết nối.';
  @override
  String sshProxyImportSummary(
    int hosts,
    int keys,
    int proxies,
    int duplicates,
  ) =>
      'Đã nhập $hosts máy chủ, $keys key và $proxies proxy; bỏ qua $duplicates mục trùng.';
  @override
  String get sshImportScan => 'Quét ứng dụng đã cài';
  @override
  String get sshImportFileMode => 'Nhập từ file';
  @override
  String get sshImportScanHint =>
      'Tự đọc máy chủ SSH và keychain từ các ứng dụng trên máy. Chọn nguồn và các mục rồi nhập. Giữ nguyên dữ liệu nguồn.';
  @override
  String get sshImportNotFound => 'Không tìm thấy trên máy này';
  @override
  String get sshImportVaultLocked =>
      'Không mở khóa được dữ liệu Termius. Mở/mở khóa Termius bằng tài khoản hệ điều hành này rồi quét lại.';
  @override
  String get sshImportScanFailed =>
      'Không đọc được nguồn này. Đóng ứng dụng SSH rồi quét lại.';
  @override
  String sshImportFound(int hosts, int keys) =>
      'Tìm thấy $hosts máy chủ và $keys key.';
  @override
  String get aiProviderKind => 'Loại nhà cung cấp';
  @override
  String get aiProviderCustom => 'Tùy chỉnh';
  @override
  String get deviceMediaOnDevice => 'Trên thiết bị';
  @override
  String get deviceMediaLimited =>
      'Chỉ hiển thị ảnh và video bạn đã cho phép truy cập.';
  @override
  String get deviceMediaPermission =>
      'Cho phép truy cập ảnh và video để hiển thị album trên máy.';
  @override
  String get deviceMediaManageAccess => 'Chọn thêm ảnh và video';
  @override
  String get torrentWatchClipboard => 'Tự thêm liên kết magnet từ bộ nhớ tạm';
  @override
  String get torrentWatchClipboardHint =>
      'Khi ứng dụng đang chạy, tự thêm liên kết vừa sao chép mà không hỏi lại. Dùng thư mục mặc định và tùy chọn tải ngay đã lưu.';
  @override
  String get torrentReceiveInBackground => 'Thêm torrent ngầm khi mở';
  @override
  String get torrentReceiveInBackgroundHint =>
      'Không hiện hộp thoại; nháy taskbar và gửi thông báo. Dùng thư mục tải mặc định.';
  @override
  String get torrentBackgroundAdded => 'Đã nhận torrent';
  @override
  String get torrentBackgroundAlreadyExists =>
      'Đã nhận torrent (đã tồn tại trong thư viện)';
  @override
  String get torrentBackgroundFailed => 'Không thể thêm torrent';
  @override
  String get torrentDownloadStartFailed => 'Chưa thể bắt đầu tải';
  @override
  String get torrentOpeningOptions => 'Khi mở torrent';
  @override
  String get torrentShowDownloadDialog =>
      'Hiện hộp thoại tùy chọn tải khi mở torrent';
  @override
  String get torrentShowDownloadDialogHint =>
      'Khi tắt, dùng thư mục tải mặc định bên dưới.';
  @override
  String get torrentImportMenu => 'Nhập';
  @override
  String torrentImportFrom(String app) => 'Nhập từ $app';
  @override
  String get torrentClientImportHint =>
      'Nhập các file .torrent từ hồ sơ tìm được hoặc chọn thư mục khác. Áp dụng chế độ lưu trữ đang chọn, giữ nguyên nội dung đã tải.';
  @override
  String get torrentClientNotFound =>
      'Chưa tìm thấy hồ sơ. Chọn thư mục ứng dụng này lưu các file .torrent.';
  @override
  String get torrentClientSourceRequired =>
      'Chọn thư mục có sẵn chứa các file .torrent.';
  @override
  String get torrentAddLink => 'Thêm torrent bằng link';
  @override
  String get torrentLinkHint =>
      'Dán URL torrent HTTP/HTTPS hoặc liên kết magnet.';
  @override
  String get torrentRefreshImport => 'Import torrent mới (F5)';
  @override
  String get torrentStartImmediately => 'Bắt đầu tải ngay';
  @override
  String get torrentDestinationRequired =>
      'Chọn hoặc nhập đường dẫn đầy đủ đến thư mục tải.';
  @override
  String get torrentDestinationLocked =>
      'Dừng tác vụ trước khi đổi thư mục tải.';
  @override
  String shellColumn(String column) =>
      const {
        'owner': 'Chủ sở hữu',
        'ownerHint': 'Tài khoản sở hữu mục',
        'authors': 'Tác giả',
        'authorsHint': 'Tác giả của tài liệu hoặc media',
        'title': 'Tiêu đề',
        'titleHint': 'Tiêu đề lưu trong file',
        'comments': 'Ghi chú',
        'commentsHint': 'Ghi chú lưu trong file',
        'pageCount': 'Số trang',
        'pageCountHint': 'Số trang của tài liệu',
        'rating': 'Đánh giá',
        'ratingHint': 'Số sao đánh giá',
        'dateTaken': 'Ngày chụp',
        'dateTakenHint': 'Thời điểm chụp ảnh',
        'cameraModel': 'Máy ảnh',
        'cameraModelHint': 'Máy ảnh đã chụp',
        'frameRate': 'Tốc độ khung hình',
        'frameRateHint': 'Số khung hình mỗi giây của video',
        'bitRate': 'Tốc độ bit',
        'bitRateHint': 'Tốc độ bit của âm thanh hoặc video',
        'artist': 'Nghệ sĩ',
        'artistHint': 'Nghệ sĩ của bài hát',
        'album': 'Album',
        'albumHint': 'Album của bài hát',
        'genre': 'Thể loại',
        'genreHint': 'Thể loại bài hát hoặc video',
        'year': 'Năm',
        'yearHint': 'Năm phát hành',
        'company': 'Công ty',
        'companyHint': 'Công ty của chương trình hoặc tài liệu',
        'fileDescription': 'Mô tả file',
        'fileDescriptionHint': 'Mô tả của chương trình',
        'fileVersion': 'Phiên bản file',
        'fileVersionHint': 'Phiên bản của chương trình hoặc thư viện',
        'productName': 'Tên sản phẩm',
        'productNameHint': 'Sản phẩm mà chương trình thuộc về',
      }[column] ??
      column;
  @override
  String torrentColumn(String column) =>
      const {
        'status': 'Trạng thái tải',
        'progress': 'Tiến độ',
        'downSpeed': 'Tốc độ tải',
        'upSpeed': 'Tốc độ tải lên',
        'seeds': 'Seed',
        'peers': 'Peer',
        'eta': 'Thời gian còn lại',
        'downloaded': 'Đã tải',
        'uploaded': 'Đã tải lên',
        'ratio': 'Tỷ lệ chia sẻ',
        'files': 'Số file',
        'group': 'Nhóm',
        'destination': 'Thư mục tải',
        'hash': 'Info hash',
        'remaining': 'Còn lại',
        'tracker': 'Tracker',
        'trackerCount': 'Số tracker',
        'torrentCreated': 'Ngày tạo torrent',
        'createdBy': 'Tạo bằng',
        'comment': 'Ghi chú',
        'private': 'Quyền riêng tư',
        'privateYes': 'Riêng tư',
        'privateNo': 'Công khai',
        'pieceSize': 'Kích thước mảnh',
        'pieceCount': 'Số mảnh',
        'metainfoSize': 'Dung lượng file torrent',
        'torrentFile': 'File torrent',
        'source': 'Nguồn',
        'error': 'Lỗi',
        'taskId': 'ID tác vụ',
        'filters': 'Lọc torrent',
        'seedsHint': 'Số seed đang kết nối với lượt tải này.',
        'peersHint': 'Tổng số peer đang kết nối, gồm cả seed và web seed.',
      }[column] ??
      column;
  @override
  String get torrentStatusLabel => 'Trạng thái';
  @override
  String get torrents => 'Torrent';
  @override
  String get torrentDuplicateTitle => 'Torrent đã tồn tại';
  @override
  String get torrentDuplicateHint =>
      'Hợp nhất tracker và nguồn với torrent này? Giữ nguyên trạng thái tải, thư mục tải và các file đang có.';
  @override
  String get torrentMerge => 'Hợp nhất';
  @override
  String get torrentReveal => 'Hiện trong danh sách';
  @override
  String torrentSaved(String name) => 'Đã lưu: $name';
  @override
  String get torrentCopyMagnet => 'Sao chép liên kết magnet';
  @override
  String get torrentAddMagnet => 'Thêm link magnet';
  @override
  String get torrentDefaultApps => 'Chọn mặc định trên Windows';
  @override
  String get torrentDefaultAppsHint =>
      'Mở file .torrent và liên kết magnet bằng CB File Hub.';
  @override
  String get torrentOrganize => 'Sắp xếp file torrent';
  @override
  String get torrentOrganizeRun => 'Sắp xếp';
  @override
  String get torrentStorageLocation => 'File .torrent';
  @override
  String get torrentStorageInPlace => 'Để nguyên tại nơi tìm thấy';
  @override
  String get torrentChangeFolder => 'Đổi thư mục';
  @override
  String torrentStorageMode(String mode) =>
      const {
        'index': 'Giữ tại chỗ',
        'copy': 'Sao chép vào thư mục',
        'move': 'Chuyển vào thư mục',
      }[mode] ??
      mode;
  @override
  String get torrentSubtitle => 'Một thư viện chung, file lưu ở nơi bạn chọn.';
  @override
  String get torrentStorage => 'Thư mục lưu file torrent';
  @override
  String get torrentStorageHint =>
      'Sao chép/Di chuyển gom file .torrent vào một thư mục. Di chuyển xóa bản gốc sau khi bạn xác nhận.';
  @override
  String get torrentMoveConfirmTitle => 'Di chuyển torrent và dọn nguồn?';
  @override
  String torrentMoveConfirmHint(int count) =>
      'Có $count file .torrent nguồn trong danh sách bên dưới. Chỉ xóa bản gốc sau khi xác minh bản lưu hợp lệ. Giữ nguyên nội dung đã tải và các file khác trong nguồn. Các lần nhập sau sẽ dùng chế độ Di chuyển.';
  @override
  String get torrentMoveConfirm => 'Xác nhận dọn nguồn';
  @override
  String get torrentImport => 'Nhập .torrent';
  @override
  String get qbittorrentImport => 'Nhập từ qBittorrent';
  @override
  String get qbittorrentImportHint =>
      'Tự tìm thư mục BT_backup trên Windows hoặc chọn thư mục của bản portable. Bản torrent và .fastresume được sao lưu vào nơi bạn chọn. Mục thiếu .torrent được nhập bằng magnet; metadata sẽ được lấy khi bạn chọn tải.';
  @override
  String get qbittorrentChooseSource => 'Chọn BT_backup';
  @override
  String get qbittorrentRemoveSources =>
      'Xóa torrent khỏi qBittorrent sau khi nhập';
  @override
  String get qbittorrentRemoveHint =>
      'Dọn trực tiếp .torrent và .fastresume tương ứng. Cần tắt qBittorrent trước khi dọn; giữ nguyên dữ liệu tải về.';
  @override
  String get qbittorrentConfirmTitle => 'Dọn các torrent này khỏi qBittorrent?';
  @override
  String qbittorrentConfirmHint(int count) =>
      'Chỉ dọn $count file nguồn bên dưới sau khi torrent hoặc magnet cùng bản sao .fastresume đã được lưu và xác minh trong CB File Hub. Giữ nguyên nội dung đã tải và các file khác. qBittorrent cần được tắt.';
  @override
  String get qbittorrentConfirm => 'Xác nhận nhập và dọn';
  @override
  String qbittorrentFound(int torrents, int files) =>
      'Tìm thấy $torrents torrent · $files file nguồn';
  @override
  String qbittorrentProgress(int completed, int total) =>
      'Đang nhập $completed / $total torrent';
  @override
  String qbittorrentResult(int stored, int cleaned, int failed) =>
      'Đã lưu: $stored · Đã dọn nguồn: $cleaned · Lỗi: $failed';
  @override
  String qbittorrentProblem(String problem) =>
      const {
        'running':
            'Hãy tắt qBittorrent hoàn toàn rồi thử lại. Có thể bỏ chọn dọn nguồn để chỉ sao chép khi qBittorrent đang chạy.',
        'sqlite':
            'Profile này có torrents.db. Dọn file BT_backup không gỡ được dữ liệu trong SQLite; app giữ nguyên nguồn. Hãy chọn profile dùng Fastresume.',
        'changed':
            'File nguồn đã thay đổi từ lúc xem danh sách; giữ nguyên nguồn và tải lại danh sách.',
        'destination':
            'Chọn nơi lưu torrent bên ngoài thư mục BT_backup nguồn.',
        'missingMetainfo':
            'Không tìm thấy file .torrent hoặc bản torrent hợp lệ trong index. Giữ nguyên .fastresume của qBittorrent.',
        'noSources':
            'Chưa tìm thấy BT_backup. Hãy chọn thư mục dữ liệu của qBittorrent.',
      }[problem] ??
      problem;
  @override
  String get torrentScanFolder => 'Quét thư mục';
  @override
  String get torrentScanSystem => 'Quét tất cả ổ đĩa cục bộ';
  @override
  String get torrentAutoImport => 'Tự nhập thư mục nguồn mỗi 5 phút';
  @override
  String get torrentSources => 'Thư mục nguồn';
  @override
  String get torrentEngine => 'Chọn chương trình aria2c';
  @override
  String get torrentDownload => 'Tải về…';
  @override
  String get torrentPause => 'Tạm dừng';
  @override
  String get torrentResume => 'Tiếp tục';
  @override
  String get torrentStop => 'Dừng tải';
  @override
  String get torrentGroup => 'Nhóm';
  @override
  String get torrentRemove => 'Gỡ khỏi index';
  @override
  String get torrentRemoveHint =>
      'Lượt tải sẽ dừng. File torrent, bản gốc và nội dung đã tải vẫn được giữ trên ổ đĩa. Lần quét sau có thể nhập lại torrent này.';
  @override
  String get torrentEmpty =>
      'Chưa có torrent. Nhập file hoặc quét thư mục để bắt đầu.';
  @override
  String get torrentScanHint =>
      'Tìm file .torrent trên tất cả ổ đĩa cục bộ, bao gồm bản lưu của các ứng dụng torrent. Tự phân loại và gộp bản trùng. Không nhập phiên tải và vị trí nội dung từ ứng dụng khác.';
  @override
  String get torrentScanLog => 'Mở nhật ký lỗi quét';
  @override
  String get torrentNoStorage => 'Chưa chọn thư mục';
  @override
  String get torrentOpenFolder => 'Mở thư mục tải';
  @override
  String get torrentDesktopOnly =>
      'Tải torrent cần aria2 trên máy tính. Có thể index các thư mục cục bộ được phép truy cập.';
  @override
  String get torrentFiles => 'Tệp trong torrent';
  @override
  String torrentFilesSummary(int count, String size) => '$count tệp · $size';
  @override
  String get torrentFilesSelectHint => 'Chọn một torrent để xem danh sách tệp.';
  @override
  String get torrentFilesLoading => 'Đang đọc danh sách tệp…';
  @override
  String get torrentToggleFiles => 'Danh sách tệp';
  @override
  String get torrentMetadataMissing =>
      'Chưa lấy tên và danh sách tệp của liên kết magnet này.';
  @override
  String get torrentFetchMetadata => 'Lấy danh sách tệp';
  @override
  String get torrentFetchingMetadata =>
      'Đang lấy tên và danh sách tệp từ peer…';
  @override
  String get torrentMetadataFailed => 'Không lấy được danh sách tệp';
  @override
  String get torrentFetchMagnetMetadata =>
      'Lấy danh sách tệp của magnet ngay khi thêm';
  @override
  String get torrentFetchMagnetMetadataHint =>
      'Chỉ lấy tên và danh sách tệp, chưa tải nội dung.';
  @override
  String torrentStatus(String status) =>
      const {
        'library': 'Thư viện',
        'active': 'Đang tải',
        'waiting': 'Chờ tải',
        'paused': 'Tạm dừng',
        'complete': 'Hoàn tất',
        'error': 'Lỗi',
      }[status] ??
      status;
  @override
  String torrentCategory(String category) =>
      const {
        'video': 'Video',
        'audio': 'Âm thanh',
        'documents': 'Tài liệu',
        'other': 'Khác',
      }[category] ??
      category;
  @override
  String torrentScanSummary(
    int visited,
    int imported,
    int duplicates,
    int failed,
  ) =>
      'Đã kiểm tra $visited torrent · Nhập $imported · Trùng $duplicates · Lỗi $failed';
  @override
  String get torrentFilesPerPage => 'Số file mỗi trang';
  @override
  String torrentPageSummary(int first, int last, int total) =>
      '$first–$last / $total torrent';
  @override
  String get galleryNsfwLabel => 'Nội dung NSFW';
  @override
  String get galleryNsfwDescription =>
      'Không hiển thị ảnh và thumbnail video của bộ sưu tập này trên Home.';

  @override
  String get homeSubtitle =>
      'Thư mục, ảnh và video của bạn, luôn trong tầm tay.';
  @override
  String get homeRecentFolders => 'Tiếp tục từ lần trước';

  @override
  String get showRecentFoldersOnHome => 'Hiện thư mục gần đây trên trang chủ';

  @override
  String get defaultFileManagerOnboardingTitle => 'Mở thư mục bằng CB File Hub';

  @override
  String get defaultFileManagerOnboardingDescription =>
      'Mở thư mục trực tiếp trong CB File Hub. Bạn có thể thay đổi lựa chọn này bất cứ lúc nào trong Cài đặt.';

  @override
  String get defaultFileManagerOnboardingLater => 'Để sau';

  @override
  String get defaultFileManager => 'Trình quản lý file mặc định';
  @override
  String get defaultFileManagerUnavailable =>
      'Chuyển hướng Explorer dùng được ở bản EXE/MSI. Gói Windows này không hỗ trợ tính năng đó.';

  @override
  String get defaultFileManagerDescription =>
      'Dùng CB File Hub khi hệ thống mở thư mục. Hộp thoại chọn file và thao tác gọi trực tiếp trình quản lý khác có thể vẫn giữ nguyên.';

  @override
  String get defaultFileManagerWindowsDescription =>
      'Mở thư mục, ổ đĩa và Win+E bằng CB File Hub. Bạn có thể khôi phục cấu hình trước đó. Hộp thoại chọn file hệ thống vẫn giữ nguyên.';

  @override
  String get defaultFileManagerSet => 'Đặt làm mặc định cho thư mục';

  @override
  String get defaultFileManagerRestore => 'Khôi phục mặc định trước đó';

  @override
  String get defaultFileManagerActive =>
      'CB File Hub đang là ứng dụng mở thư mục mặc định.';

  @override
  String get defaultFileManagerInactive =>
      'CB File Hub chưa là ứng dụng mở thư mục mặc định.';

  @override
  String get defaultFileManagerPartial =>
      'Chỉ một phần cấu hình còn hiệu lực. Hãy khôi phục trước khi bật lại.';

  @override
  String get defaultFileManagerFailed =>
      'Không đọc hoặc thay đổi được ứng dụng mở thư mục mặc định.';

  @override
  String get defaultFileManagerRefresh => 'Kiểm tra lại';

  @override
  String get folderOpenFailed => 'Không mở được các thư mục sau:';

  @override
  String get showRecentFoldersOnHomeDescription =>
      'Hiện mục “Tiếp tục từ lần trước”. Tắt để ẩn tên và đường dẫn thư mục gần đây. Lịch sử vẫn được giữ lại.';

  @override
  String get homePrivacySaveFailed =>
      'Không lưu được cài đặt riêng tư trang chủ. Vui lòng thử lại.';
  @override
  String get homeRecentEmpty =>
      'Thư mục bạn truy cập sẽ xuất hiện ở đây. Mở một thư mục để bắt đầu.';
  @override
  String get homeRecentUnavailable => 'Chưa tải được thư mục gần đây.';
  @override
  String get homePhotosSubtitle =>
      'Một góc cảm hứng từ bộ sưu tập ảnh của bạn.';
  @override
  String get homeVideosSubtitle =>
      'Bộ sưu tập video của bạn, sẵn sàng khám phá.';
  @override
  String get homePinnedEmpty =>
      'Ghim thư mục yêu thích khi duyệt file để truy cập nhanh tại đây.';

  @override
  String get sshDisplayName => 'Tên';
  @override
  String get sshRequired => 'Vui lòng nhập thông tin.';
  @override
  String get sshInvalidHost =>
      'Nhập tên máy chủ hoặc địa chỉ IP, không kèm URL hoặc đường dẫn.';
  @override
  String get sshInvalidPort => 'Nhập cổng từ 1 đến 65535.';

  @override
  String get sshWorkspace => 'Không gian SSH';
  @override
  String get pcLinkTitle => 'Máy tính (PC Link)';
  @override
  String get pcLinkSearching => 'Đang tìm máy tính…';
  @override
  String get pcLinkNotFound =>
      'Chưa thấy máy tính. Trên PC, bật Cài đặt › PC Link trong CB File Hub, rồi cắm cáp USB hoặc bật chia sẻ qua Wi‑Fi.';
  @override
  String get pcLinkEnterPin => 'Nhập mã PIN hiển thị trên máy tính';
  @override
  String get pcLinkWrongPin => 'Sai mã PIN';
  @override
  String get pcLinkLocked =>
      'Nhập sai PIN quá nhiều lần. Đợi 30 giây rồi thử lại.';
  @override
  String get pcLinkConnectFailed => 'Không kết nối được với máy tính';
  @override
  String get pcLinkSettingsTitle => 'PC Link (Quest và Android)';
  @override
  String get pcLinkDescription =>
      'Chia sẻ thư mục với Meta Quest hoặc thiết bị Android, giống PC client của các app xem video VR. Qua USB, thiết bị cần bật chế độ nhà phát triển và cho phép gỡ lỗi USB; qua Wi‑Fi chỉ cần chung mạng. Thư mục chia sẻ chỉ đọc.';
  @override
  String get pcLinkEnable => 'Chia sẻ thư mục';
  @override
  String get pcLinkSharedFolders => 'Thư mục chia sẻ';
  @override
  String get pcLinkNoFolders => 'Chưa chia sẻ thư mục nào.';
  @override
  String get pcLinkAddFolder => 'Thêm thư mục';
  @override
  String get pcLinkPin => 'Mã PIN';
  @override
  String get pcLinkNewPin => 'PIN mới';
  @override
  String get pcLinkAdbMissing =>
      'Không tìm thấy adb. Cài Android SDK Platform-Tools, hoặc thêm thư mục chứa adb vào PATH.';
  @override
  String get pcLinkDevices => 'Thiết bị';
  @override
  String get pcLinkNoDevices =>
      'Chưa có thiết bị nào. Cắm kính vào và cho phép gỡ lỗi USB.';
  @override
  String get pcLinkDeviceLinked =>
      'Đã nối: mở Mạng › Máy tính (PC Link) trên thiết bị';
  @override
  String get pcLinkDeviceUnauthorized =>
      'Hãy cho phép gỡ lỗi USB trên thiết bị';
  @override
  String get pcLinkViaUsb => 'Cáp USB';
  @override
  String pcLinkViaWifi(String address) => 'Wi‑Fi · $address';
  @override
  String get pcLinkWifi => 'Chia sẻ cả qua Wi‑Fi';
  @override
  String get pcLinkWifiHint =>
      'Thiết bị cùng mạng tự tìm thấy máy tính này, không cần chế độ nhà phát triển. Windows có thể hỏi cho phép truy cập mạng.';
  @override
  String pcLinkWifiAddresses(String addresses) => 'Địa chỉ: $addresses';
  @override
  String get sshHosts => 'Máy chủ';
  @override
  String get sshKeys => 'SSH key';
  @override
  String get sshKnownHosts => 'Máy chủ đã tin cậy';
  @override
  String get sshAddHost => 'Thêm máy chủ';
  @override
  String get sshEditHost => 'Sửa máy chủ';
  @override
  String get sshGenerateKey => 'Tạo key Ed25519';
  @override
  String get sshImportKey => 'Nhập private key';
  @override
  String get sshImportFromApp => 'Nhập từ ứng dụng khác';
  @override
  String get sshImportAppHint =>
      'Tự quét ứng dụng SSH trên máy để nhập máy chủ và keychain. Xem lại lựa chọn trước khi lưu.';
  @override
  String get sshImportSource => 'Định dạng nguồn';
  @override
  String get sshImportAuto => 'Tự nhận diện';
  @override
  String get sshImportChooseFiles => 'Thêm file xuất / private key';
  @override
  String get sshImportPaste => 'Dán dữ liệu đã xuất';
  @override
  String get sshImportPreview => 'Xem trước';
  @override
  String get sshImportSelected => 'Nhập mục đã chọn';
  @override
  String get sshImportTermiusHint =>
      'Termius được đọc trực tiếp khi Quét ứng dụng đã cài. Nếu có bản xuất, thêm CSV / JSON / OpenSSH cùng các file private key tại đây. Hỗ trợ đọc trực tiếp key PPK v2/v3.';
  @override
  String get sshImportPassphraseHint =>
      'Mật khẩu cho file key mã hóa (nếu có). Ưu tiên mật khẩu riêng của từng key trong bản xuất.';
  @override
  String get sshImportEmpty =>
      'Không tìm thấy máy chủ hoặc private key có thể nhập.';
  @override
  String get sshImportMissingKey =>
      'Bỏ qua máy chủ: thiếu private key hoặc trùng tên key. Thêm đúng file key rồi xem trước lại.';
  @override
  String get sshImportUnsupported =>
      'Chưa nhập được jump host, chuyển tiếp cổng hoặc thiết lập có điều kiện. Kiểm tra máy chủ trước khi kết nối.';
  @override
  String get sshImportPasswordMissing =>
      'Mật khẩu đã lưu bị mã hóa hoặc không có trong bản xuất. Điền lại trong phần sửa máy chủ sau khi nhập.';
  @override
  String get sshImportUnknownFormat =>
      'Định dạng bản xuất không hỗ trợ hoặc không hợp lệ.';
  @override
  String get sshImportLimit =>
      'Giới hạn: 128 file, 8 MB mỗi file, tổng 32 MB, 2.000 mục mỗi bản xuất.';
  @override
  String get sshImportReadFailed =>
      'Không đọc được bản xuất. Kiểm tra định dạng, bảng mã và dung lượng file.';
  @override
  String get sshImportSaveFailed =>
      'Không lưu được vào kho thông tin xác thực. Chưa nhập mục nào; thử lại khi kho hoạt động.';
  @override
  String sshImportSummary(int hosts, int keys, int duplicates) =>
      'Đã nhập $hosts máy chủ và $keys key; bỏ qua $duplicates mục trùng.';
  @override
  String get sshOpenTerminal => 'Mở terminal';
  @override
  String get sshBrowseFiles => 'Duyệt SFTP';
  @override
  String get sshGroup => 'Nhóm';
  @override
  String get sshLastUsed => 'Dùng gần nhất';
  @override
  String get sshAuthMethod => 'Xác thực';
  @override
  String get sshPasswordAuth => 'Mật khẩu';
  @override
  String get sshKeyAuth => 'SSH key';
  @override
  String get sshNoHosts => 'Thêm máy chủ SSH để mở terminal hoặc duyệt file.';
  @override
  String get sshNoKeys => 'Nhập private key hoặc tạo key Ed25519.';
  @override
  String get sshNoTrustedHosts =>
      'Fingerprint xuất hiện ở đây sau khi bạn chấp nhận kết nối.';
  @override
  String get sshPrivateKey => 'Private key (OpenSSH / PEM)';
  @override
  String get sshPassphrase => 'Mật khẩu của key';
  @override
  String get sshCopyPublicKey => 'Sao chép public key';
  @override
  String get sshTrustHost => 'Tin cậy máy chủ SSH này?';
  @override
  String get sshHostKeyChanged => 'SSH host key đã thay đổi';
  @override
  String get sshVerifyFingerprint =>
      'Đối chiếu fingerprint với quản trị viên máy chủ trước khi tin cậy.';
  @override
  String get sshTrustAndConnect => 'Tin cậy và kết nối';
  @override
  String get sshForgetHost => 'Bỏ tin cậy máy chủ';
  @override
  String get sshDeleteConfirm => 'Xóa mục đã lưu này?';
  @override
  String get sshKeyInUse =>
      'Đổi xác thực của các máy chủ đang dùng key này trước khi xóa.';
  @override
  String get sshConnecting => 'Đang kết nối…';
  @override
  String get sshDisconnected => 'Phiên đã ngắt kết nối';
  @override
  String get sshReconnect => 'Kết nối lại';
  @override
  String get sshFileTransfer => 'Truyền file';
  @override
  String get sshChooseHost => 'Chọn máy chủ';
  @override
  String get sshChooseHostHint =>
      'Chọn một máy chủ SSH đã lưu để duyệt file qua SFTP.';
  @override
  String get sshUploadToServer => 'Tải lên máy chủ';
  @override
  String get sshDownloadToComputer => 'Tải về máy này';
  @override
  String get sshTransferCancelled => 'Đã hủy truyền file';
  @override
  String get sshTransferConflictTitle => 'Các mục này đã tồn tại';
  @override
  String get sshTransferReplace => 'Thay thế';
  @override
  String get sshTransferSkip => 'Bỏ qua';
  @override
  String get sshTransferPickFolder => 'Hãy mở thư mục đích trước';
  @override
  String get sshTransferInvalidName => 'Tên không hợp lệ trên máy này';
  @override
  String get sshTransferLinkSkipped => 'Đã bỏ qua thư mục liên kết';
  @override
  String get sshTransferTypeConflict => 'Một file và một thư mục trùng tên';
  @override
  String get sshTransferCaseConflict =>
      'Trùng tên với một mục khác, chỉ khác chữ hoa/thường';
  @override
  String get sshTransferExists => 'Thư mục đích đã có mục cùng tên';
  @override
  String get sshPasteInvalidTarget => 'Hãy mở một thư mục đích khác rồi dán';
  @override
  String sshClipboardHint(int count) =>
      'Đã chọn $count mục. Mở thư mục đích rồi chọn Dán.';
  @override
  String sshRemoteDeleteConfirm(int count) =>
      'Xóa vĩnh viễn $count mục trên máy chủ? Không thể hoàn tác.';
  @override
  String get sshInvalidFolderName => 'Nhập tên thư mục hợp lệ';
  @override
  String sshTransferProgress(int done, int total) => 'Đang truyền $done/$total';
  @override
  String sshTransferComplete(int count) => 'Đã truyền $count file';
  @override
  String sshTransferFailed(int count) => 'Không truyền được $count mục';
  @override
  String sshPaneStatus(int total, int selected) =>
      selected == 0 ? '$total mục' : 'Đã chọn $selected/$total';
  @override
  String get sshPortForwarding => 'Chuyển tiếp cổng';
  @override
  String get sshAddForward => 'Thêm chuyển tiếp';
  @override
  String get sshEditForward => 'Sửa chuyển tiếp';
  @override
  String get sshNoForwards =>
      'Chưa có chuyển tiếp cổng nào. Thêm một mục để truy cập dịch vụ qua máy chủ SSH.';
  @override
  String get sshForwardType => 'Kiểu chuyển tiếp';
  @override
  String get sshForwardLocal => 'Cục bộ (-L)';
  @override
  String get sshForwardRemote => 'Từ xa (-R)';
  @override
  String get sshForwardDynamic => 'SOCKS5 động (-D)';
  @override
  String get sshForwardVia => 'Máy chủ SSH';
  @override
  String get sshBindAddress => 'Địa chỉ lắng nghe';
  @override
  String get sshBindPort => 'Cổng lắng nghe';
  @override
  String get sshTargetHost => 'Máy đích';
  @override
  String get sshTargetPort => 'Cổng đích';
  @override
  String get sshForwardLocalHint =>
      'Lắng nghe trên máy này. Mỗi kết nối đi tới máy đích theo góc nhìn của '
      'máy chủ SSH, nên "localhost" là chính máy chủ.';
  @override
  String get sshForwardRemoteHint =>
      'Máy chủ SSH lắng nghe. Mỗi kết nối quay về máy đích theo góc nhìn của '
      'máy này. Máy chủ phải cho phép chuyển tiếp TCP.';
  @override
  String get sshForwardDynamicHint =>
      'Proxy SOCKS5 trên máy này. Ứng dụng dùng proxy sẽ truy cập mọi địa chỉ '
      'thông qua máy chủ SSH.';
  @override
  String get sshForwardExposedWarning =>
      'Địa chỉ này cho phép thiết bị khác trong mạng dùng tunnel. Dùng '
      '127.0.0.1 để chỉ máy này truy cập được.';
  @override
  String get sshForwardInvalid =>
      'Chọn máy chủ, địa chỉ lắng nghe và cổng từ 1 đến 65535.';
  @override
  String get sshForwardStart => 'Bật';
  @override
  String get sshForwardStop => 'Tắt';
  @override
  String get sshForwardStarting => 'Đang bật…';
  @override
  String get sshForwardRunning => 'Đang chạy';
  @override
  String get sshForwardStopped => 'Đã tắt';
  @override
  String get sshForwardRefused =>
      'Máy chủ SSH từ chối lắng nghe trên địa chỉ và cổng này.';
  @override
  String sshForwardConnections(int count) => '$count kết nối';
  @override
  String sshForwardViaHost(String name) => 'qua $name';
  @override
  String get sshStatusNotConnected => 'Chưa kết nối';
  @override
  String get sshStatusTunneling => 'Đang mở đường hầm…';
  @override
  String get sshStatusVerifyingHost => 'Đang xác minh khóa máy chủ…';
  @override
  String get sshStatusAuthenticating => 'Đang xác thực…';
  @override
  String get sshStatusFailed => 'Kết nối thất bại';
  @override
  String get sshStatusAuthFailed => 'Xác thực thất bại';
  @override
  String get sshClearTerminal => 'Xóa màn hình terminal';
  @override
  String get sshCopyLink => 'Sao chép link SSH';
  @override
  String get sshCopyCommand => 'Sao chép lệnh SSH';
  @override
  String get sshCopiedCommandWithKey =>
      'Đã sao chép lệnh kèm private key. Chỉ dán vào terminal tin cậy.';
  @override
  String get sshCommandProxyUnsupported =>
      'Chưa thể xuất proxy của app thành lệnh SSH độc lập.';
  @override
  String get sshVaultHint =>
      'Mật khẩu và private key được lưu trong kho bảo mật trên thiết bị này.';
  @override
  String get ftpSecurity => 'Bảo mật kết nối';
  @override
  String get ftpPlain => 'FTP (không mã hóa)';
  @override
  String get ftpExplicitTls => 'FTPS — Explicit TLS (21)';
  @override
  String get ftpImplicitTls => 'FTPS — Implicit TLS (990)';

  @override
  String get appTitle => 'CB File Hub';

  // Common actions
  @override
  String get ok => 'Đồng ý';
  @override
  String get cancel => 'Hủy bỏ';
  @override
  String get save => 'Lưu lại';
  @override
  String get delete => 'Xóa';
  @override
  String get edit => 'Chỉnh sửa';
  @override
  String get close => 'Đóng';
  @override
  String get exit => 'Thoát';
  @override
  String get search => 'Tìm kiếm';
  @override
  String get all => 'Tất cả';
  @override
  String get settings => 'Cài đặt';

  @override
  String get moreOptions => 'Tùy chọn khác';
  @override
  String get thirdPartyApps => 'Ứng dụng bên thứ ba';
  @override
  String get configureContextMenu => 'Tùy chỉnh menu ngữ cảnh';
  @override
  String get contextMenuLayout => 'Bố cục menu ngữ cảnh';
  @override
  String get contextMenuLayoutDescription =>
      'Sắp xếp hoặc ẩn các lệnh hiện khi nhấp chuột phải';
  @override
  String get contextMenuLayoutHint =>
      'Kéo các lệnh để đổi thứ tự. Lệnh đã ẩn vẫn có thể bật lại tại đây.';
  @override
  String get contextMenuForFiles => 'Tệp';
  @override
  String get contextMenuForFolders => 'Thư mục';
  @override
  String get contextMenuForMultipleItems => 'Nhiều mục';
  @override
  String get resetContextMenuLayout => 'Đặt lại bố cục';
  @override
  String get contextMenuLayoutReset => 'Đã đặt lại bố cục menu ngữ cảnh';

  // File operations
  @override
  String get copy => 'Sao chép';
  @override
  String get cut => 'Cắt';
  @override
  String get move => 'Di chuyển';
  @override
  String get rename => 'Đổi tên';
  @override
  String get newFolder => 'Thư mục mới';
  @override
  String get properties => 'Thuộc tính';
  @override
  String get openWith => 'Mở bằng';
  @override
  String get chooseDefaultApp => 'Chọn ứng dụng mặc định';

  @override
  String get useSelectedAppAsVideoDefault =>
      'Dùng ứng dụng được chọn làm mặc định cho video trong CB File Hub';
  @override
  String get applicationsLoadError => 'Không thể tải danh sách ứng dụng.';
  @override
  String get noApplicationsFound => 'Không tìm thấy ứng dụng cho loại tệp này.';
  @override
  String get setCoolBirdAsDefaultForVideos =>
      'Đặt CB File Hub làm mặc định cho file video';
  @override
  String get setCoolBirdAsDefaultForVideosAndroidHint =>
      'Đang mở Cài đặt. Trong "Mở theo mặc định", bật CB File Hub cho file video.';
  @override
  String get setCoolBirdAsDefaultForArchives =>
      'Đặt CB File Hub làm mặc định cho tệp nén';
  @override
  String get setCoolBirdAsDefaultForArchivesSuccess =>
      'CB File Hub đã là ứng dụng mặc định cho tệp nén.';
  @override
  String get setCoolBirdAsDefaultForArchivesFailed =>
      'Không thể đặt CB File Hub làm mặc định cho tệp nén.';
  @override
  String get openFolder => 'Mở thư mục';
  @override
  String get openFile => 'Mở tệp';
  @override
  String get viewImage => 'Xem hình';
  @override
  String get open => 'Mở';
  @override
  String get pasteHere => 'Dán vào đây';
  @override
  String get manage => 'Quản lý';
  @override
  String get manageTags => 'Quản lý thẻ';
  @override
  String get moveToTrash => 'Chuyển vào thùng rác';

  @override
  String get errorAccessingDirectory => 'Lỗi khi truy cập thư mục';
  @override
  String errorAccessingDirectoryWithError(String error) =>
      'Lỗi khi truy cập thư mục: $error';
  @override
  String accessDeniedAdminMessage(String path) =>
      'Truy cập bị từ chối: Cần quyền quản trị viên để truy cập $path';
  @override
  String directoryDoesNotExist(String path) => 'Thư mục không tồn tại: $path';

  // Action bar tooltips
  @override
  String get searchTooltip => 'Tìm kiếm';

  @override
  String get sortByTooltip => 'Sắp xếp theo';

  @override
  String get refreshTooltip => 'Làm mới';

  @override
  String get moreOptionsTooltip => 'Thêm tùy chọn';

  @override
  String get adjustGridSizeTooltip => 'Điều chỉnh kích thước item';

  @override
  String get columnSettingsTooltip => 'Thiết lập hiển thị cột';

  @override
  String get viewModeTooltip => 'Chế độ xem';

  // Dialog titles
  @override
  String get adjustGridSizeTitle => 'Điều chỉnh kích thước item';

  @override
  String get columnVisibilityTitle => 'Tùy chỉnh hiển thị cột';

  // Button labels
  @override
  String get apply => 'ÁP DỤNG';

  // Sort options
  @override
  String get sortNameAsc => 'Tên (A → Z)';

  @override
  String get sortNameDesc => 'Tên (Z → A)';

  @override
  String get sortDateModifiedOldest => 'Ngày sửa (Cũ nhất trước)';

  @override
  String get sortDateModifiedNewest => 'Ngày sửa (Mới nhất trước)';

  @override
  String get sortDateCreatedOldest => 'Ngày tạo (Cũ nhất trước)';

  @override
  String get sortDateCreatedNewest => 'Ngày tạo (Mới nhất trước)';

  @override
  String get sortSizeSmallest => 'Kích thước (Nhỏ nhất trước)';

  @override
  String get sortSizeLargest => 'Kích thước (Lớn nhất trước)';

  @override
  String get sortTypeAsc => 'Loại tệp (A → Z)';

  @override
  String get sortTypeDesc => 'Loại tệp (Z → A)';

  @override
  String get sortExtensionAsc => 'Đuôi tệp (A → Z)';

  @override
  String get sortExtensionDesc => 'Đuôi tệp (Z → A)';

  @override
  String get sortAttributesAsc => 'Thuộc tính (A → Z)';

  @override
  String get sortAttributesDesc => 'Thuộc tính (Z → A)';

  @override
  String get sortDateAccessedOldest => 'Ngày truy cập (Cũ nhất trước)';

  @override
  String get sortDateAccessedNewest => 'Ngày truy cập (Mới nhất trước)';

  @override
  String get sortPathAsc => 'Đường dẫn (A → Z)';

  @override
  String get sortPathDesc => 'Đường dẫn (Z → A)';

  // View modes
  @override
  String get viewModeList => 'Danh sách';

  @override
  String get viewModeGrid => 'Lưới';

  @override
  String get viewModeDetails => 'Chi tiết';

  @override
  String get viewModeGridPreview => 'Lưới + Xem trước';

  @override
  String get viewModeColumns => 'Cột';

  @override
  String get viewModeTree => 'Cây';

  @override
  String get viewModeTiles => 'Thẻ';

  @override
  String get defaultViewMode => 'Chế độ xem mặc định';

  @override
  String get folderViewModePreference =>
      'Chế độ xem cho thư mục chưa tùy chỉnh';
  @override
  String get folderViewModePreferenceDescription =>
      'Khi chưa lưu chế độ xem riêng: ưu tiên Lưới nếu chỉ có ảnh/video, hoặc theo thư mục cha. Nếu không phù hợp thì dùng chế độ xem mặc định.';
  @override
  String get folderViewModeMediaGrid => 'Lưới cho ảnh và video';
  @override
  String get folderViewModeInheritParent => 'Theo thư mục cha';

  @override
  String get defaultViewModeDescription =>
      'Áp dụng cho thư mục chưa lưu chế độ xem riêng';

  @override
  String get propertiesAndTags => 'Thuộc tính và thẻ';
  @override
  String get showPropertiesPane => 'Hiện thuộc tính và thẻ';
  @override
  String get hidePropertiesPane => 'Thu gọn thuộc tính và thẻ';
  @override
  String get propertiesSelectFile => 'Chọn file để xem thuộc tính và thẻ.';
  @override
  String get propertiesFilesOnly => 'Thẻ chỉ áp dụng cho các file đang chọn.';
  @override
  String get propertiesTagFailure => 'Một số file chưa cập nhật được';
  @override
  String get propertiesResize => 'Đổi chiều cao khung thuộc tính';
  @override
  String get propertiesTagHint => 'Tên thẻ hoặc cha:con';

  @override
  String get previewPaneTitle => 'Xem trước';

  @override
  String get dragFilePane => 'Kéo để đặt cạnh một khung khác';

  @override
  String get resetFilePaneLayout => 'Khôi phục bố cục khung mặc định';

  @override
  String get previewSelectFile => 'Chọn tệp để xem trước';

  @override
  String get previewNotSupported => 'Chưa hỗ trợ xem trước loại tệp này';

  @override
  String get archiveSectionTitle => 'Tệp nén';

  @override
  String get archiveBrowseTitle => 'Xem nội dung';

  @override
  String get archiveExtractHere => 'Giải nén tại đây';

  @override
  String get archiveExtractTo => 'Giải nén vào…';

  @override
  String get archiveExtractToTitle => 'Chọn thư mục giải nén';

  @override
  String get archiveExtractAll => 'Giải nén tất cả';

  @override
  String get archiveExtracting => 'Đang giải nén…';

  @override
  String get archiveExtractComplete => 'Giải nén xong';

  @override
  String archiveExtractFailed(String error) => 'Giải nén thất bại: $error';

  @override
  String get archiveEmpty => 'Tệp nén trống';

  @override
  String archivePreviewSummary(int count) => '$count mục';

  @override
  String archivePreviewMore(int count) => '… và $count mục nữa';

  @override
  String get previewUnavailable => 'Không thể xem trước';

  @override
  String get previewTextTruncated => 'Hiển thị một phần nội dung';

  @override
  String get previewTextTooLarge => 'Tệp quá lớn để xem trước';

  @override
  String get showPreview => 'Hiện xem trước';

  @override
  String get hidePreview => 'Ẩn xem trước';

  // Column names
  @override
  String get columnName => 'Tên';

  @override
  String get columnSize => 'Kích thước';

  @override
  String get columnType => 'Loại';

  @override
  String get columnDateModified => 'Ngày sửa đổi';

  @override
  String get columnDateCreated => 'Ngày tạo';

  @override
  String get columnAttributes => 'Thuộc tính';

  @override
  String get columnDateAccessed => 'Ngày truy cập';

  @override
  String get columnExtension => 'Phần mở rộng';

  @override
  String get columnPath => 'Đường dẫn';

  @override
  String get columnTags => 'Nhãn';

  @override
  String get columnDimensions => 'Kích thước ảnh';

  @override
  String get columnDuration => 'Thời lượng';

  @override
  String get columnItemCount => 'Số mục';

  // Column descriptions
  @override
  String get columnSizeDescription => 'Hiển thị kích thước của file';

  @override
  String get columnTypeDescription => 'Hiển thị loại tệp tin (PDF, Word, v.v.)';

  @override
  String get columnDateModifiedDescription =>
      'Hiển thị ngày giờ tệp được sửa đổi';

  @override
  String get columnDateCreatedDescription =>
      'Hiển thị ngày giờ tệp được tạo ra';

  @override
  String get columnAttributesDescription =>
      'Hiển thị thuộc tính tệp (quyền đọc/ghi)';

  @override
  String get columnDateAccessedDescription =>
      'Hiển thị ngày giờ truy cập tệp lần cuối';

  @override
  String get columnExtensionDescription =>
      'Hiển thị phần mở rộng tệp (ví dụ: .mp4, .docx)';

  @override
  String get columnPathDescription => 'Hiển thị đường dẫn tương đối của tệp';

  @override
  String get columnTagsDescription => 'Hiển thị nhãn của tệp';

  @override
  String get columnDimensionsDescription =>
      'Hiển thị kích thước ảnh/video (rộng x cao)';

  @override
  String get columnDurationDescription =>
      'Hiển thị thời lượng cho tệp video/âm thanh';

  @override
  String get columnItemCountDescription =>
      'Hiển thị số lượng mục trong thư mục';

  @override
  String get columnParentFolder => 'Thư mục chứa';

  @override
  String get columnPermissions => 'Quyền';

  @override
  String get columnParentFolderDescription => 'Hiển thị thư mục chứa mục';

  @override
  String get columnPermissionsDescription =>
      'Hiển thị quyền đọc/ghi/thực thi (rwx)';

  @override
  String get columnResetLayout => 'Đặt lại thứ tự và độ rộng cột';

  // Column chooser
  @override
  String get columnChooserSubtitle =>
      'Đánh dấu các cột muốn hiển thị. Kéo các cột đang hiển thị để đổi thứ tự.';

  @override
  String get columnChooserSearchHint => 'Tìm cột';

  @override
  String get columnChooserAvailable => 'Các cột có sẵn';

  @override
  String columnChooserShown(int count) => 'Đang hiển thị ($count)';

  @override
  String get columnChooserBasicGroup => 'Cơ bản';

  @override
  String get columnChooserCollectionGroup => 'Bộ sưu tập này';

  @override
  String get columnChooserSystemGroup => 'Thuộc tính Windows';

  @override
  String get columnChooserSystemNote =>
      'Hiển thị sau các cột cơ bản, chưa hỗ trợ sắp xếp theo các cột này.';

  @override
  String get columnChooserLoadingSystem => 'Đang tải thuộc tính Windows…';

  @override
  String get columnChooserNoMatch => 'Không có cột phù hợp';

  @override
  String get columnChooserAlwaysShown => 'Luôn hiển thị';

  @override
  String get columnChooserHide => 'Ẩn cột';

  // Column visibility dialog
  @override
  String get columnVisibilityInstructions =>
      'Chọn các cột bạn muốn hiển thị trong chế độ xem chi tiết. Cột "Tên" luôn được hiển thị và không thể tắt. '
      'Kéo tiêu đề cột để đổi vị trí, kéo mép cột để đổi độ rộng, nhấn vào tiêu đề để sắp xếp.';

  // List field visibility
  @override
  String get listFieldVisibilityTitle => 'Tùy chỉnh trường hiển thị';

  @override
  String get listFieldVisibilityInstructions =>
      'Chọn các trường bạn muốn hiển thị trong chế độ xem danh sách.';

  // Metadata format strings
  @override
  String dimensionsFormat(int width, int height) => '$width \u00D7 $height';

  @override
  String itemCountFormat(int count) => '$count mục';

  // Grid size dialog
  @override
  String gridSizeLabel(int count) => 'Mức kích thước item: $count';

  @override
  String get gridSizeInstructions =>
      'Di chuyển thanh trượt để điều chỉnh kích thước item';

  // More options menu
  @override
  String get selectMultipleFiles => 'Chọn nhiều file';

  @override
  String get selectMultipleTags => 'Chọn nhiều thẻ';

  @override
  String get viewImageGallery => 'Xem thư viện ảnh';

  @override
  String get viewVideoGallery => 'Xem thư viện video';

  // Navigation
  @override
  String get home => 'Trang chủ';
  @override
  String get back => 'Quay lại';
  @override
  String get forward => 'Tiến tới';
  @override
  String get refresh => 'Làm mới';
  @override
  String get parentFolder => 'Thư mục chứa';

  // File types
  @override
  String get image => 'Hình ảnh';
  @override
  String get video => 'Video';
  @override
  String get audio => 'Âm thanh';
  @override
  String get document => 'Tài liệu';
  @override
  String get folder => 'Thư mục';
  @override
  String get file => 'Tệp tin';

  // File type labels
  @override
  String get fileTypeGeneric => 'Tệp tin';
  @override
  String get fileTypeJpeg => 'Ảnh JPEG';
  @override
  String get fileTypePng => 'Ảnh PNG';
  @override
  String get fileTypeGif => 'Ảnh GIF';
  @override
  String get fileTypeBmp => 'Ảnh BMP';
  @override
  String get fileTypeTiff => 'Ảnh TIFF';
  @override
  String get fileTypeWebp => 'Ảnh WebP';
  @override
  String get fileTypeSvg => 'Ảnh SVG';
  @override
  String get fileTypeMp4 => 'Video MP4';
  @override
  String get fileTypeAvi => 'Video AVI';
  @override
  String get fileTypeMov => 'Video MOV';
  @override
  String get fileTypeWmv => 'Video WMV';
  @override
  String get fileTypeFlv => 'Video FLV';
  @override
  String get fileTypeMkv => 'Video MKV';
  @override
  String get fileTypeMp3 => 'Âm thanh MP3';
  @override
  String get fileTypeWav => 'Âm thanh WAV';
  @override
  String get fileTypeAac => 'Âm thanh AAC';
  @override
  String get fileTypeFlac => 'Âm thanh FLAC';
  @override
  String get fileTypeOgg => 'Âm thanh OGG';
  @override
  String get fileTypePdf => 'Tài liệu PDF';
  @override
  String get fileTypeWord => 'Tài liệu Word';
  @override
  String get fileTypeExcel => 'Bảng tính Excel';
  @override
  String get fileTypePowerPoint => 'Bài thuyết trình PowerPoint';
  @override
  String get fileTypeTxt => 'Tệp văn bản';
  @override
  String get fileTypeRtf => 'Tài liệu RTF';
  @override
  String get fileTypeZip => 'Tệp nén ZIP';
  @override
  String get fileTypeRar => 'Tệp nén RAR';
  @override
  String get fileType7z => 'Tệp nén 7Z';
  @override
  String fileTypeWithExtension(String extension) => 'Tệp $extension';

  // File template type names
  @override
  String get fileTypeMarkdown => 'Markdown';
  @override
  String get fileTypeJson => 'Tệp JSON';
  @override
  String get fileTypeHtml => 'Tài liệu HTML';
  @override
  String get fileTypeCss => 'Trang định kiểu CSS';
  @override
  String get fileTypeDart => 'Tệp Dart';
  @override
  String get fileTypePython => 'Script Python';
  @override
  String get fileTypeJavaScript => 'JavaScript';
  @override
  String get fileTypeTypeScript => 'TypeScript';
  @override
  String get fileTypeJava => 'Tệp Java';
  @override
  String get fileTypeCpp => 'Tệp C++';
  @override
  String get fileTypeC => 'Tệp C';
  @override
  String get fileTypeGo => 'Tệp Go';
  @override
  String get fileTypeRust => 'Tệp Rust';
  @override
  String get fileTypeXml => 'Tệp XML';
  @override
  String get fileTypeYaml => 'Tệp YAML';
  @override
  String get fileTypeShell => 'Script Shell';
  @override
  String get fileTypeCsv => 'Bảng tính CSV';
  @override
  String get fileTypeLibreDoc => 'Tài liệu LibreOffice';
  @override
  String get fileTypeLibreSheet => 'Bảng tính LibreOffice';
  @override
  String get fileTypeLibrePresentation => 'Bài thuyết trình LibreOffice';
  @override
  String get fileTypeLibreDraw => 'Bản vẽ LibreOffice';
  @override
  String get fileTypeLibreChart => 'Biểu đồ LibreOffice';
  @override
  String get fileTypeLibreFormula => 'Công thức LibreOffice';
  @override
  String get fileTypeWpsDoc => 'Tài liệu WPS';
  @override
  String get fileTypeWpsSheet => 'Bảng tính WPS';
  @override
  String get fileTypeWpsPresentation => 'Bài thuyết trình WPS';
  @override
  String get fileTypeGoogleDoc => 'Google Doc';
  @override
  String get fileTypeGoogleSheet => 'Google Sheet';
  @override
  String get fileTypeGoogleSlides => 'Google Slides';
  @override
  String get fileTypeTar => 'Tệp nén TAR';
  @override
  String get fileTypeGzip => 'Tệp nén GZIP';

  // Settings
  @override
  String get language => 'Ngôn ngữ';
  @override
  String get theme => 'Giao diện';
  @override
  String get darkMode => 'Chế độ tối';
  @override
  String get lightMode => 'Chế độ sáng';
  @override
  String get systemMode => 'Theo hệ thống';
  @override
  String get selectLanguage => 'Chọn ngôn ngữ bạn muốn sử dụng';
  @override
  String get selectTheme => 'Chọn giao diện hiển thị cho ứng dụng';
  @override
  String get selectThumbnailPosition =>
      'Chọn vị trí trích xuất hình thu nhỏ video';
  @override
  String get systemThemeDescription => 'Theo cài đặt giao diện của hệ thống';
  @override
  String get lightThemeDescription => 'Giao diện sáng cho tất cả màn hình';
  @override
  String get darkThemeDescription => 'Giao diện tối cho tất cả màn hình';
  @override
  String get themeOnboardingTitle => 'Chọn giao diện';
  @override
  String get themeOnboardingDescription =>
      'Chọn giao diện mặc định trước khi vào ứng dụng.';
  @override
  String get themeOnboardingLightLabel => 'Sáng';
  @override
  String get themeOnboardingDarkLabel => 'Tối';
  @override
  String get themeOnboardingMoreThemesMessage =>
      'Bạn có thể chọn thêm nhiều giao diện khác trong Cài đặt.';
  @override
  String get themeOnboardingContinue => 'Tiếp tục';
  @override
  String get accentColor => 'Màu nhấn';
  @override
  String currentAccentColor(String name) => 'Màu nhấn hiện tại: $name';
  @override
  String get fontColor => 'Màu chữ';
  @override
  String currentFontColor(String name) => 'Màu chữ hiện tại: $name';
  @override
  String get uiFont => 'Phông chữ';
  @override
  String currentUiFont(String name) => 'Phông chữ hiện tại: $name';
  @override
  String get uiFontUnicodeHint =>
      'Font miễn phí, hỗ trợ Unicode (tiếng Việt + Latin mở rộng). Font bổ sung tải một lần rồi lưu máy.';
  @override
  String get backdropMode => 'Chế độ nền';
  @override
  String get backdropModeDynamic => 'Động';
  @override
  String get backdropModeWallpaper => 'Hình nền';
  @override
  String get backdropModeDynamicDescription =>
      'Dùng nền acrylic động của hệ thống.';
  @override
  String get backdropModeWallpaperDescription =>
      'Dùng hình nền máy tính làm nền ứng dụng.';
  @override
  String get noSystemWallpaperDetected => 'Không tìm thấy hình nền hệ thống';
  @override
  String get customBackdropImage => 'Tùy chọn';
  @override
  String get backdropImageNotFound => 'Không tìm thấy ảnh';
  @override
  String get backdropModeGlass => 'Glass';
  @override
  String get backdropModeGlassDescription =>
      'Nhìn xuyên qua lớp kính để thấy màn hình nền và cửa sổ phía sau ứng dụng.';
  @override
  String get desktopGlassStrength => 'Độ trong Glass';
  @override
  String desktopGlassStrengthDescription(int percentage) =>
      'Hiện nền phía sau nhưng luôn giữ lớp màu bảo vệ chữ ($percentage%).';
  @override
  String get desktopGlassBlur => 'Độ mờ nền Glass';
  @override
  String desktopGlassBlurDescription(int percentage) =>
      'Làm mờ ảnh nền và nội dung phía sau bề mặt kính ($percentage%).';
  @override
  String get desktopAcrylicStrength => 'Độ trong suốt acrylic';
  @override
  String desktopAcrylicStrengthDescription(int percentage) =>
      'Giảm để nền đậm hơn; 0% là nền đặc ($percentage%).';
  @override
  String get vietnameseLanguage => 'Tiếng Việt';
  @override
  String get englishLanguage => 'Tiếng Anh';
  @override
  String get turkishLanguage => 'Tiếng Thổ Nhĩ Kỳ';
  @override
  String get chineseLanguage => 'Tiếng Trung (Giản thể)';
  @override
  String get languageOnboardingTitle => 'Chọn ngôn ngữ của bạn';
  @override
  String get languageOnboardingDescription =>
      'Chọn ngôn ngữ CB File Hub sẽ sử dụng. Bạn có thể đổi lại trong Cài đặt.';

  // Messages
  @override
  String get fileDeleteConfirmation =>
      'Bạn có chắc chắn muốn xóa tệp tin này không?';
  @override
  String get folderDeleteConfirmation =>
      'Bạn có chắc chắn muốn xóa thư mục này và tất cả nội dung bên trong không?';
  @override
  String get fileDeleteSuccess => 'Đã xóa tệp tin thành công';
  @override
  String get folderDeleteSuccess => 'Đã xóa thư mục thành công';
  @override
  String get operationFailed => 'Thao tác không thành công';
  @override
  String get failedToCreateAlbum => 'Không thể tạo album';
  @override
  String get failedToUpdateAlbum => 'Không thể cập nhật album';

  // Tags
  @override
  String get tags => 'Thẻ';
  @override
  String get addTag => 'Thêm thẻ';
  @override
  String get removeTag => 'Xóa thẻ';
  @override
  String get tagListRefreshing => 'Đang làm mới danh sách thẻ...';
  @override
  String get tagManagement => 'Quản lý thẻ đánh dấu';
  @override
  String get parentTagLabel => 'Thẻ cha';
  @override
  String get childTagInputHint => 'Nhập thẻ con…';
  @override
  String get copyTags => 'Sao chép thẻ';
  @override
  String exitTagScope(String parent) => 'Thoát "$parent"';
  @override
  String childTagHint(String parent) => 'Thẻ con mới trong "$parent"...';
  @override
  String addingUnderTag(String parent) =>
      'Thêm thẻ con vào "$parent". Esc để thoát thẻ cha.';
  @override
  String get tagInputHelp =>
      'Gõ thẻ cha, rồi nhấn ":" hoặc → để nhập thẻ con ngay trong chip.';
  @override
  String get tagSuggestionsLabel => 'Thẻ gợi ý';
  @override
  String childTagCount(int count) => '$count thẻ con';
  @override
  String deleteTagConfirmation(String tag) => 'Xóa thẻ "$tag"?';
  @override
  String get tagDeleteConfirmationText =>
      'Thao tác này sẽ xóa thẻ khỏi tất cả các tệp. Hành động này không thể hoàn tác.';
  @override
  String tagDeleted(String tag) => 'Thẻ "$tag" đã được xóa thành công';
  @override
  String errorDeletingTag(String error) => 'Lỗi khi xóa thẻ: $error';
  @override
  String chooseTagColor(String tag) => 'Chọn màu cho thẻ "$tag"';
  @override
  String tagColorUpdated(String tag) => 'Màu cho thẻ "$tag" đã được cập nhật';
  @override
  String get allTags => 'Tất cả thẻ';
  @override
  String get filesWithTag => 'Tệp có thẻ "%s"';
  @override
  String get tagsInDirectory => 'Thẻ trong "%s"';
  @override
  String get aboutTags => 'Về quản lý thẻ';
  @override
  String get aboutTagsTitle => 'Giới thiệu về quản lý thẻ:';
  @override
  String get aboutTagsDescription =>
      'Thẻ giúp bạn tổ chức tệp bằng cách thêm nhãn tùy chỉnh. '
      'Bạn có thể thêm hoặc xóa thẻ khỏi các tệp, và tìm tất cả các tệp có thẻ cụ thể.';
  @override
  String get aboutTagsScreenDescription =>
      '• Tất cả thẻ trong thư viện của bạn\n'
      '• Các tệp được gắn thẻ đã chọn\n'
      '• Tùy chọn để xóa thẻ';
  @override
  String get deleteTag => 'Xóa thẻ này khỏi tất cả tệp';
  @override
  String get deleteAlbum => 'Xóa Album';

  // Tag Management Screen
  @override
  String get tagManagementTitle => 'Quản lý Tags';
  @override
  String get debugTags => 'Debug Tags';
  @override
  String get searchTags => 'Tìm kiếm';
  @override
  String get searchTagsHint => 'Tìm kiếm thẻ...';
  @override
  String get createNewTag => 'Tạo thẻ mới';
  @override
  String get newTagTooltip => 'Tạo thẻ mới';
  @override
  String get errorLoadingTags => 'Lỗi khi tải thẻ: ';
  @override
  String get noTagsFoundMessage => 'Không tìm thấy thẻ nào';
  @override
  String get noTagsFoundDescription => 'Tạo thẻ mới để bắt đầu phân loại tệp';
  @override
  String get createNewTagButton => 'Tạo thẻ mới';
  @override
  String noMatchingTagsMessage(String searchTags) =>
      'Không có thẻ nào phù hợp với "$searchTags"';
  @override
  String get clearSearch => 'Xóa tìm kiếm';
  @override
  String get tagManagementHeader => 'Quản lý thẻ';
  @override
  String get tagsCreated => 'thẻ đã tạo';
  @override
  String get tagManagementDescription =>
      'Nhấn vào thẻ để xem tất cả tệp có gắn thẻ đó. Sử dụng các nút bên phải để thay đổi màu hoặc xóa thẻ.';
  @override
  String get sortTags => 'Sắp xếp thẻ';
  @override
  String get sortByAlphabet => 'Theo bảng chữ cái';
  @override
  String get sortByPopular => 'Theo phổ biến';
  @override
  String get listViewMode => 'Chế độ danh sách';
  @override
  String get gridViewMode => 'Chế độ lưới';
  @override
  String get treeViewMode => 'Chế độ cây';
  @override
  String get previousPage => 'Trang trước';
  @override
  String get nextPage => 'Trang sau';
  @override
  String get page => 'Trang';
  @override
  String get firstPage => 'Trang đầu';
  @override
  String get lastPage => 'Trang cuối';
  @override
  String get clickToViewFiles => 'Nhấn để xem tệp';
  @override
  String get changeTagColor => 'Thay đổi màu sắc';
  @override
  String get deleteTagFromAllFiles => 'Xóa thẻ này khỏi tất cả tệp';
  @override
  String get openInNewTab => 'Mở trong tab mới';
  @override
  String get viewFilesWithTag => 'Xem tệp với thẻ';
  @override
  String get setThumbnail => 'Đặt ảnh thu nhỏ';
  @override
  String get removeThumbnail => 'Xóa ảnh thu nhỏ';
  @override
  String get manageHierarchy => 'Quản lý phân cấp';
  @override
  String get renameTag => 'Đổi tên thẻ';
  @override
  String tagRenamed(String oldTag, String newTag) =>
      'Thẻ "$oldTag" đã đổi tên thành "$newTag"';
  @override
  String get openInSplitView => 'Mở ở chế độ chia đôi';
  @override
  String get changeColor => 'Thay đổi màu';
  @override
  String get noFilesWithTag => 'Không tìm thấy tệp nào có thẻ này';
  @override
  String debugInfo(String tag) => 'Thông tin gỡ lỗi: đang tìm thẻ "$tag"';
  @override
  String get backToAllTags => 'Quay về tất cả thẻ';
  @override
  String get tryAgain => 'Thử lại';
  @override
  String get filesWithTagCount => 'tệp';
  @override
  String get viewDetails => 'Xem chi tiết';
  @override
  String get openContainingFolder => 'Mở thư mục chứa';
  @override
  String get editTags => 'Chỉnh sửa thẻ';
  @override
  String get newTagTitle => 'Tạo thẻ mới';
  @override
  String get enterTagName => 'Nhập tên thẻ...';
  @override
  String get tagName => 'Tên thẻ';
  @override
  String get enterNewTagName => 'Nhập tên thẻ mới...';
  @override
  String tagAlreadyExists(String tagName) => 'Thẻ "$tagName" đã tồn tại';
  @override
  String tagCreatedSuccessfully(String tagName) =>
      'Đã tạo thẻ "$tagName" thành công';
  @override
  String get errorCreatingTag => 'Lỗi khi tạo thẻ: ';
  @override
  String get tagsSavedSuccessfully => 'Đã lưu thay đổi thẻ thành công';
  @override
  String get selectTagToRemove => 'Vui lòng chọn thẻ để xóa:';
  @override
  String get selectFilesToRemoveTags => 'Vui lòng chọn tệp để xóa thẻ';
  @override
  String get doubleClickToRename => 'Nhấn đúp để đổi tên';
  @override
  String get openingFolder => 'Opening folder: ';
  @override
  String get folderNotFound => 'Thư mục không tìm thấy: ';
  @override
  String get refreshTags => 'Làm mới tags';
  @override
  String tagsRefreshed(int count) => 'Đã làm mới tags - $count tags đã tải';
  @override
  String get tagManagementInfoTitle => 'Thông tin quản lý thẻ';
  @override
  String get tagManagementInfoDescription =>
      'Màn hình này cho phép bạn quản lý các thẻ cho tệp và thư mục.\n\n'
      '• Xem tất cả thẻ\n'
      '• Tìm kiếm thẻ\n'
      '• Sắp xếp thẻ theo tên hoặc độ phổ biến\n'
      '• Xem các tệp được gắn thẻ';
  @override
  String removeTagsFromFilesTitle(int count) => 'Xóa thẻ khỏi $count tệp';
  @override
  String get loadingTags => 'Đang tải thẻ...';
  @override
  String get noCommonTagsAcrossSelectedFiles =>
      'Không có thẻ chung nào giữa các tệp đã chọn';
  @override
  String removeTagsSuccess(int removedTagCount, int fileCount) =>
      'Đã xóa $removedTagCount thẻ khỏi $fileCount tệp';
  @override
  String removeTagsError(String error) => 'Lỗi khi xóa thẻ: $error';
  @override
  String batchTagProcessingError(String error) => 'Lỗi khi xử lý thẻ: $error';
  @override
  String searchError(String error) => 'Lỗi tìm kiếm: $error';

  // Gallery
  @override
  String get imageGallery => 'Thư viện ảnh';
  @override
  String get videoGallery => 'Thư viện video';

  // Storage locations
  @override
  String get local => 'Cục bộ';
  @override
  String get networks => 'Mạng';

  // File operations related to networks
  @override
  String get download => 'Tải xuống';
  @override
  String get downloadFile => 'Tải tệp xuống';
  @override
  String get selectDownloadLocation => 'Chọn vị trí lưu tệp:';
  @override
  String get selectFolder => 'Chọn thư mục';
  @override
  String get browse => 'Duyệt...';
  @override
  String get upload => 'Tải lên';
  @override
  String get uploadFile => 'Tải tệp lên';
  @override
  String get selectFileToUpload => 'Chọn tệp để tải lên:';
  @override
  String get create => 'Tạo';
  @override
  String get folderName => 'Tên thư mục';

  // Additional translations for database settings
  @override
  String get databaseSettings => 'Cài đặt cơ sở dữ liệu';
  @override
  String get databaseStorage => 'Lưu trữ cơ sở dữ liệu';
  @override
  String get useDatabaseStorage => 'Sử dụng cơ sở dữ liệu SQLite';
  @override
  String get databaseDescription =>
      'Lưu trữ thẻ và tùy chọn trong cơ sở dữ liệu cục bộ';
  @override
  String get jsonStorage => 'Đang sử dụng tệp JSON cho lưu trữ cơ bản';
  @override
  String get databaseStorageEnabled =>
      'Đang sử dụng SQLite cho lưu trữ cơ sở dữ liệu hiệu quả';
  @override
  String get objectBoxStorage =>
      'Đang sử dụng SQLite cho lưu trữ cơ sở dữ liệu hiệu quả'; // Legacy

  // Cloud sync
  @override
  String get cloudSync => 'Đồng bộ hóa đám mây';
  @override
  String get enableCloudSync => 'Bật đồng bộ hóa đám mây';
  @override
  String get cloudSyncDescription => 'Đồng bộ hóa thẻ và tùy chọn lên đám mây';
  @override
  String get syncToCloud => 'Đồng bộ lên đám mây';
  @override
  String get syncFromCloud => 'Đồng bộ từ đám mây';
  @override
  String get cloudSyncEnabled => 'Thẻ và tùy chọn sẽ được đồng bộ lên đám mây';
  @override
  String get cloudSyncDisabled => 'Đồng bộ hóa đám mây đang tắt';
  @override
  String get syncToCloudSuccess => 'Đã đồng bộ lên đám mây thành công';
  @override
  String get syncToCloudFailed => 'Không thể đồng bộ lên đám mây';
  @override
  String get syncFromCloudSuccess => 'Đã đồng bộ từ đám mây thành công';
  @override
  String get syncFromCloudFailed => 'Không thể đồng bộ từ đám mây';
  @override
  String get enableDatabaseForCloud =>
      'Bật cơ sở dữ liệu SQLite để sử dụng đồng bộ đám mây';
  @override
  String get backupAndSync => 'Sao lưu & Đồng bộ';
  @override
  String get chooseCloudSyncFolder => 'Chọn thư mục đồng bộ';
  @override
  String get cloudBackupNotFound => 'Không tìm thấy bản sao lưu đồng bộ';
  @override
  String get cloudProvider => 'Dịch vụ cloud';
  @override
  String get cloudProviderNotConfigured =>
      'Bản build này chưa cấu hình OAuth client ID cho dịch vụ đó';
  @override
  String get localSyncFolder => 'Thư mục đồng bộ trên máy';
  @override
  String get localSyncFolderDescription =>
      'Ghi file sao lưu vào thư mục mà ứng dụng đồng bộ trên máy đang theo dõi';
  @override
  String get openingBrowserToSignIn => 'Đang mở trình duyệt để đăng nhập...';
  @override
  String connectedAsAccount(String account) => 'Đã kết nối: $account';
  @override
  String cloudBackupsStoredIn(String folder) =>
      'Bản sao lưu được lưu trong $folder';
  @override
  String get chooseBackupToRestore => 'Chọn bản sao lưu để khôi phục';
  @override
  String get noCloudBackupsYet => 'Chưa có bản sao lưu nào trên drive này';
  @override
  String get uploadingBackup => 'Đang tải bản sao lưu lên...';
  @override
  String get downloadingBackup => 'Đang tải bản sao lưu về...';
  @override
  String backupUploadedTo(String provider) => 'Đã sao lưu lên $provider';
  @override
  String get deleteCloudBackupConfirm => 'Xoá bản sao lưu này khỏi cloud?';
  @override
  String get connectCloudFirst => 'Hãy kết nối dịch vụ cloud trước';
  @override
  String get syncAllClouds => 'Sao lưu lên tất cả cloud đã kết nối';
  @override
  String cloudConnectedCount(int connected, int total) =>
      'Đã kết nối $connected/$total dịch vụ';
  @override
  String get cloudStatusConnected => 'Đã kết nối';
  @override
  String get cloudStatusUnavailable => 'Không khả dụng';
  @override
  String get cloudStatusFailed => 'Lỗi';
  @override
  String get waitingForSignIn => 'Đang chờ đăng nhập trên trình duyệt...';
  @override
  String lastBackupAt(String time) => 'Sao lưu gần nhất: $time';
  @override
  String lastBackupFailedAt(String time, String error) =>
      'Sao lưu thất bại ($time): $error';
  @override
  String get neverBackedUpHere => 'Chưa sao lưu từ máy này';
  @override
  String syncAllResult(int succeeded, int total) =>
      'Đã sao lưu lên $succeeded/$total dịch vụ';
  @override
  String get backUpNow => 'Sao lưu';
  @override
  String get restoreBackup => 'Khôi phục';

  // Database statistics
  @override
  String get databaseStatistics => 'Thống kê cơ sở dữ liệu';
  @override
  String get totalUniqueTags => 'Tổng số thẻ duy nhất';
  @override
  String get taggedFiles => 'Tệp tin được gắn thẻ';
  @override
  String get popularTags => 'Thẻ phổ biến nhất';
  @override
  String get recentTags => 'Thẻ gần đây';
  @override
  String get selectedTags => 'Thẻ đã chọn:';
  @override
  String batchAddTags(int count) => 'Thêm thẻ cho $count tệp';
  @override
  String get applyingChanges => 'Đang áp dụng thay đổi...';
  @override
  String tagsUpdated(int count, int added, int removed) {
    var msg = 'Đã cập nhật tags cho $count tệp';
    final parts = <String>[];
    if (added > 0) parts.add('thêm $added');
    if (removed > 0) parts.add('xóa $removed');
    if (parts.isNotEmpty) msg += ' (${parts.join(', ')})';
    return msg;
  }

  @override
  String get tagSuggestions => 'Gợi ý thẻ';
  @override
  String get advancedDatabaseSettings => 'Cài đặt cơ sở dữ liệu nâng cao';
  @override
  String get noTagsFound => 'Không tìm thấy thẻ nào';
  @override
  String get refreshStatistics => 'Làm mới thống kê';

  // Raw Data Viewer
  @override
  String get viewRawData => 'Xem dữ liệu thô';
  @override
  String get rawDataPreferences => 'Cài đặt';
  @override
  String get rawDataTags => 'Thẻ file';
  @override
  String get rawDataDescription =>
      'Xem dữ liệu thô lưu trong database (để debug)';
  @override
  String get noDataFound => 'Không tìm thấy dữ liệu';

  // Import/Export
  @override
  String get importExportDatabase => 'Nhập/Xuất cơ sở dữ liệu';
  @override
  String get backupRestoreDescription =>
      'Sao lưu và khôi phục thẻ và mối quan hệ tệp tin';
  @override
  String get exportDatabase => 'Xuất cơ sở dữ liệu';
  @override
  String get exportSettings => 'Xuất cài đặt';
  @override
  String get importDatabase => 'Nhập cơ sở dữ liệu';
  @override
  String get importSettings => 'Nhập cài đặt';
  @override
  String get resetSettings => 'Đặt lại cài đặt';
  @override
  String get exportDescription => 'Lưu thẻ của bạn vào một tệp tin';
  @override
  String get importDescription => 'Khôi phục thẻ của bạn từ một tệp tin';
  @override
  String get completeBackup => 'Sao lưu toàn bộ';
  @override
  String get completeRestore => 'Khôi phục toàn bộ';
  @override
  String get exportAllData => 'Xuất tất cả cài đặt và dữ liệu cơ sở dữ liệu';
  @override
  String get importAllData => 'Nhập tất cả cài đặt và dữ liệu cơ sở dữ liệu';

  // Export/Import messages
  @override
  String get exportSuccess => 'Đã xuất thành công đến: ';
  @override
  String get exportFailed => 'Xuất không thành công';
  @override
  String get importSuccess => 'Đã nhập thành công';
  @override
  String get importFailed => 'Nhập không thành công hoặc đã hủy';
  @override
  String get importCancelled => 'Đã hủy nhập';
  @override
  String get errorExporting => 'Lỗi khi xuất: ';
  @override
  String get errorImporting => 'Lỗi khi nhập: ';
  @override
  String get backupAndRestore => 'Sao lưu & Khôi phục';
  @override
  String get backupRestoreHint =>
      'Sao lưu thẻ và cài đặt vào file .db (nhanh, mở rộng được), hoặc xuất cài đặt ra JSON (đọc được bằng văn bản).';
  @override
  String get exportSqlite => 'Xuất SQLite';
  @override
  String get exportSqliteDesc => 'Sao lưu nhanh (.db) — thẻ + cài đặt';
  @override
  String get exportJson => 'Xuất JSON';
  @override
  String get exportJsonDesc => 'Xuất cài đặt ra JSON có thể đọc được';
  @override
  String get importBackup => 'Nhập bản sao lưu';
  @override
  String get importBackupDesc => 'Tự động nhận diện file .db hoặc .json';
  @override
  String get exporting => 'Đang xuất...';
  @override
  String get importing => 'Đang nhập...';
  @override
  String get sharedPreferences => 'SharedPreferences';
  @override
  String get sharedPreferencesDesc =>
      'Xem và xóa cài đặt ứng dụng dạng key-value';
  @override
  String get clearSharedPreferencesConfirm => 'Xóa toàn bộ SharedPreferences?';
  @override
  String get deleteKeyConfirm => 'Xóa key này?';
  @override
  String get clear => 'Xóa';
  @override
  String get sharedPreferencesCleared => 'Đã xóa SharedPreferences.';
  @override
  String get deletedKey => 'Đã xóa: ';
  @override
  String get copied => 'Đã sao chép: ';
  @override
  String tagsImported(int count) => '$count thẻ đã nhập';
  @override
  String settingsRestored(int count) => '$count cài đặt đã khôi phục';
  @override
  String get saveBackup => 'Lưu bản sao lưu';
  @override
  String get exportPreferencesAsJson => 'Xuất cài đặt ra JSON';
  @override
  String get exportBackupZip => 'Xuất bản sao lưu ZIP';
  @override
  String get exportBackupZipDesc => 'Chọn cài đặt và thẻ muốn xuất';
  @override
  String get importBackupZip => 'Nhập bản sao lưu ZIP';
  @override
  String get importBackupZipDesc => 'Chọn phần muốn khôi phục';
  @override
  String get backupSettingsPart => 'Cài đặt';
  @override
  String get backupTagsPart => 'Thẻ';
  @override
  String get continueText => 'Tiếp tục';
  @override
  String get sharedPreferencesKeyRemoved =>
      'Đã xóa cài đặt khỏi SharedPreferences.';
  @override
  String get jsonCopiedToClipboard => 'Đã sao chép JSON vào bảng nhớ tạm';
  @override
  String get copyValue => 'Sao chép giá trị';
  @override
  String get deleteKey => 'Xóa key';
  @override
  String get copyJson => 'Sao chép JSON';
  @override
  String get viewJson => 'Xem JSON';
  @override
  String get clearAll => 'Xóa tất cả';

  // Video thumbnails
  @override
  String get videoThumbnails => 'Hình thu nhỏ video';
  @override
  String get thumbnailMode => 'Chế độ tạo';
  @override
  String get videoThumbnailViewportOnly =>
      'Chỉ tải thumbnail gần vùng đang xem';
  @override
  String get videoThumbnailViewportOnlyDescription =>
      'Chỉ tạo hình thu nhỏ video cho các mục đang thấy và một ít mục lân cận. Tắt để tải trước toàn bộ danh sách.';
  @override
  String get thumbnailModeFast => 'Nhanh';
  @override
  String get thumbnailModeCustom => 'Tùy chỉnh';
  @override
  String get thumbnailModeFastDescription =>
      'Dùng phương thức có sẵn của HĐH. Nhanh hơn nhưng vị trí cố định.';
  @override
  String get thumbnailModeCustomDescription =>
      'Dùng FFmpeg để trích xuất tại vị trí cụ thể. Chậm hơn nhưng kiểm soát tốt hơn.';
  @override
  String get thumbnailPosition => 'Vị trí hình thu nhỏ:';
  @override
  String get generatingAtPosition => 'Đang trích xuất tại';
  @override
  String get generatingFast => 'Chế độ nhanh';
  @override
  String get maxConcurrency => 'Số tác vụ song song';
  @override
  String get maxConcurrencyDescription =>
      'Giá trị cao tạo thumbnail nhanh hơn nhưng tốn nhiều CPU hơn';
  @override
  String get percentOfVideo => 'phần trăm của video';
  @override
  String get thumbnailDescription =>
      'Đặt vị trí trong video (tính bằng phần trăm tổng thời lượng) nơi hình thu nhỏ sẽ được trích xuất';
  @override
  String get useSystemDefaultForVideo =>
      'Dùng ứng dụng mặc định của hệ thống cho video';
  @override
  String get useSystemDefaultForVideoDescription =>
      'Bật: chạm video mở bằng app mặc định. Tắt: dùng trình phát trong app.';
  @override
  String get useSystemDefaultForVideoEnabled =>
      'Video sẽ mở bằng ứng dụng mặc định của hệ thống';
  @override
  String get useSystemDefaultForVideoDisabled =>
      'Video sẽ mở bằng trình phát trong app';
  @override
  String get seekSpeed => 'Tốc độ tua video';
  @override
  String get videoSeekAcceleration => 'Giữ lâu thì tua nhanh hơn';
  @override
  String get videoSeekAccelerationDescription =>
      'Giữ phím hoặc nhấn giữ càng lâu thì mỗi bước tua càng dài. Tắt: luôn tua đều theo cùng một bước.';
  @override
  String get videoKeyboardSeekStep => 'Bước tua bằng phím';
  @override
  String get videoKeyboardSeekStepDescription =>
      'Thời gian tua mỗi lần bấm phím trái/phải. Giữ phím để tua liên tục.';
  @override
  String videoSeekSeconds(int seconds) => '$seconds giây';
  @override
  String get seekSpeedDescription =>
      'Tốc độ nhảy video khi giữ phím tua hoặc nhấn giữ trên thiết bị di động';
  @override
  String get seekSpeedSlow => 'Chậm';
  @override
  String get seekSpeedMedium => 'Vừa';
  @override
  String get seekSpeedFast => 'Nhanh';
  @override
  String get videoWheelAction => 'Cuộn chuột trên video';
  @override
  String get videoWheelActionDescription =>
      'Chức năng khi cuộn chuột trên trình phát. Nhấn chuột giữa vào video để chuyển đổi.';
  @override
  String get videoWheelVolume => 'Âm lượng';
  @override
  String get videoWheelSeek => 'Tua video';
  @override
  String videoWheelModeSwitched(String mode) => 'Cuộn chuột: $mode';
  @override
  String videoWheelSwitchHint(String mode) =>
      'Nhấn chuột giữa để chuyển sang $mode';
  @override
  String get videoDecoding => 'Giải mã video';
  @override
  String get videoDecodingAuto => 'Tự động (khuyên dùng)';
  @override
  String get videoDecodingGpu => 'Luôn dùng GPU';
  @override
  String get videoDecodingCpu => 'Luôn dùng CPU';
  @override
  String get videoDecodingAutoDescription =>
      'Dùng bộ giải mã GPU có sẵn của thiết bị để phát mượt và tiết kiệm pin. Nếu GPU lỗi sẽ tự quay về CPU.';
  @override
  String get videoDecodingAutoDescriptionWindows =>
      'Dùng CPU cho video thường, tự chuyển sang GPU với video 4K để tua mượt hơn. Nếu GPU lỗi sẽ tự quay về CPU.';
  @override
  String get videoDecodingGpuDescription =>
      'Giải mã mọi video bằng card đồ hoạ. Nhẹ CPU nhất, nhưng một số driver có thể lỗi; khi đó sẽ tự chuyển sang CPU.';
  @override
  String get videoDecodingCpuDescription =>
      'Ổn định trên mọi máy, nhưng video 4K tua chậm và tốn CPU hơn.';
  @override
  String get videoDecodingReopenHint =>
      'Áp dụng đầy đủ từ lần mở video tiếp theo.';
  @override
  String get videoDecodingFellBackToCpu =>
      'GPU không giải mã được video này nên đã chuyển sang CPU. Bạn có thể đổi lại trong Cài đặt video.';
  @override
  String get openVideoInNewWindow => 'Mở video ở cửa sổ riêng';
  @override
  String get openVideoInNewWindowDescription =>
      'Chỉ trên desktop. Dùng một cửa sổ trình phát riêng; khi mở video khác, video trong cửa sổ đó sẽ được thay thế.';
  @override
  String get openVideoInNewWindowEnabled =>
      'Video sẽ mở trong một cửa sổ trình phát riêng';
  @override
  String get openVideoInNewWindowDisabled =>
      'Trình phát video sẽ mở trong cửa sổ hiện tại';
  @override
  String get thumbnailCache => 'Bộ nhớ đệm hình thu nhỏ';
  @override
  String get thumbnailCacheDescription =>
      'Hình thu nhỏ video được lưu trong bộ nhớ đệm để cải thiện hiệu suất. Nếu hình thu nhỏ xuất hiện lỗi thời hoặc bạn muốn giải phóng dung lượng, bạn có thể xóa bộ nhớ đệm.';
  @override
  String get clearThumbnailCache => 'Xóa bộ nhớ đệm hình thu nhỏ';
  @override
  String get clearing => 'Đang xóa...';
  @override
  String get thumbnailCleared => 'Đã xóa tất cả hình thu nhỏ video';
  @override
  String get errorClearingThumbnail => 'Lỗi khi xóa hình thu nhỏ: ';

  // New tab
  @override
  String get newTab => 'Thẻ mới';

  // Admin access
  @override
  String get adminAccess => 'Yêu cầu quyền quản trị';
  @override
  String get adminAccessRequired =>
      'Ổ đĩa này yêu cầu quyền quản trị để truy cập';
  @override
  String get requiresAdminPrivileges => 'Yêu cầu quyền quản trị';
  @override
  String driveRequiresAdmin(String path) =>
      'Ổ đĩa $path yêu cầu quyền quản trị để truy cập.';
  @override
  String get trashBin => 'Thùng rác';

  // File system
  @override
  String get drives => 'Ổ đĩa';
  @override
  String get system => 'Hệ thống';

  // Settings data
  @override
  String get settingsData => 'Dữ liệu cài đặt';
  @override
  String get viewManageSettings => 'Xem và quản lý dữ liệu cài đặt';

  // About app
  @override
  String get aboutApp => 'Thông tin ứng dụng';
  @override
  String get appDescription => 'Trình quản lý tệp mạnh mẽ với khả năng gắn thẻ';
  @override
  String get version => 'Phiên bản: 1.0.0';
  @override
  String get developer => 'Phát triển bởi CB File Hub - ngtanhung41@gmail.com';

  // Empty state
  @override
  String get emptyFolder => 'Thư mục trống';
  @override
  String get noImagesFound => 'Không tìm thấy hình ảnh trong thư mục này';
  @override
  String get noVideosFound => 'Không tìm thấy video trong thư mục này';
  @override
  String get loading => 'Đang tải thông tin...';

  // File details
  @override
  String get fileSize => 'Kích thước';
  @override
  String get fileLocation => 'Vị trí';
  @override
  String get fileCreated => 'Tạo lúc';
  @override
  String get fileModified => 'Sửa lúc';
  @override
  String get fileName => 'Tên tệp';
  @override
  String get filePath => 'Đường dẫn';
  @override
  String get fileType => 'Loại tệp';
  @override
  String get fileLastModified => 'Lần cuối sửa';
  @override
  String get fileAccessed => 'Truy cập lúc';
  @override
  String get propertiesOverview => 'Tổng quan';
  @override
  String get propertiesDetails => 'Chi tiết';
  @override
  String get propertiesMedia => 'Đa phương tiện';
  @override
  String get propertiesChecksum => 'Checksum';
  @override
  String get propertiesFileSystem => 'Hệ thống tệp';
  @override
  String get propertiesExactSize => 'Kích thước chính xác';
  @override
  String get propertiesMetadataChanged => 'Metadata thay đổi';
  @override
  String get propertiesCalculateChecksum => 'Tính SHA-256';
  @override
  String get propertiesChecksumHint =>
      'Chỉ tính checksum khi cần. Tệp lớn có thể mất một chút thời gian.';
  @override
  String get propertiesChecksumChanged =>
      'Tệp đã thay đổi trong lúc tính. Vui lòng tính lại.';
  @override
  String get propertiesChecksumCopied => 'Đã sao chép checksum';
  @override
  String get loadingVideo => 'Đang tải video...';
  @override
  String get errorLoadingImage => 'Lỗi khi tải hình ảnh';
  @override
  String errorLoadingImageWithError(String error) =>
      'Lỗi khi tải hình ảnh: $error';
  @override
  String get failedToDisplayImage => 'Không thể hiển thị hình ảnh';
  @override
  String get noImageDataAvailable => 'Không có dữ liệu hình ảnh';
  @override
  String get urlLoadingNotImplemented => 'Tải hình ảnh từ URL chưa được hỗ trợ';
  @override
  String get duration => 'Thời lượng';
  @override
  String get resolution => 'Độ phân giải';
  @override
  String get createCopy => 'Tạo bản sao';
  @override
  String get deleteFile => 'Xóa tệp';

  // Folder thumbnails
  @override
  String get folderThumbnail => 'Thumbnail thư mục';
  @override
  String get chooseThumbnail => 'Chọn thumbnail';
  @override
  String get cropImage => 'Cắt ảnh';
  @override
  String get applyCrop => 'Áp dụng';
  @override
  String get useOriginal => 'Dùng ảnh gốc';
  @override
  String get aspectFree => 'Tự do';
  @override
  String get tagGridCropRecommendation =>
      'Gợi ý cho card tag dạng grid: 16:9, tối thiểu 1280 × 720 px';
  @override
  String get tagGridAspectPreset => '16:9 · Grid tag';
  @override
  String get clearThumbnail => 'Xóa thumbnail';
  @override
  String get thumbnailAuto => 'Tự động (video/ảnh đầu tiên)';
  @override
  String get folderThumbnailSet => 'Đã cập nhật thumbnail thư mục';
  @override
  String get folderThumbnailCleared => 'Đã xóa thumbnail thư mục';
  @override
  String get invalidThumbnailFile => 'Vui lòng chọn file ảnh hoặc video';
  @override
  String get noMediaFilesFound =>
      'Không tìm thấy ảnh hoặc video trong thư mục này';

  // Video actions
  @override
  String get share => 'Chia sẻ';
  @override
  String get playVideo => 'Phát video';
  @override
  String get videoInfo => 'Thông tin video';
  @override
  String get deleteVideo => 'Xóa video';
  @override
  String get loadingThumbnails => 'Đang tải thumbnail';
  @override
  String get deleteVideosConfirm => 'Xóa video?';
  @override
  String get deleteConfirmationMessage =>
      'Bạn có chắc chắn muốn xóa các video đã chọn? Hành động này không thể hoàn tác.';
  @override
  String videosSelected(int count) => '$count video đã chọn';
  @override
  String videosDeleted(int count) => 'Đã xóa $count video';
  @override
  String searchingFor(String query) => 'Tìm kiếm: "$query"';
  @override
  String get errorDisplayingVideoInfo => 'Không thể hiển thị thông tin video';
  @override
  String get searchVideos => 'Tìm kiếm video';
  @override
  String get enterVideoName => 'Nhập tên video...';

  // Selection and grid
  @override
  String? get selectMultiple => 'Chọn nhiều file';
  @override
  String? get gridSize => 'Kích thước lưới';

  @override
  String get searchOrEnterPath => 'Tìm kiếm hoặc nhập đường dẫn';

  @override
  String get pleaseCreateTabFirst => 'Vui lòng tạo một tab trước';

  @override
  String get viewMode => 'Chế độ xem';

  @override
  String get masonryLayout => 'Bố cục Masonry (Pinterest)';

  // File picker dialogs
  @override
  String get chooseBackupLocation => 'Chọn vị trí lưu bản sao lưu';
  @override
  String get chooseRestoreLocation => 'Chọn tệp sao lưu để khôi phục';
  @override
  String get saveSettingsExport => 'Lưu xuất cài đặt';
  @override
  String get saveDatabaseExport => 'Lưu xuất cơ sở dữ liệu';
  @override
  String get selectBackupFolder => 'Chọn thư mục sao lưu để nhập';

  // Sorting
  @override
  String get sort => 'Sắp xếp';
  @override
  String get sortByName => 'Sắp xếp theo tên';
  @override
  String get sortByPopularity => 'Sắp xếp theo độ phổ biến';
  @override
  String get sortByRecent => 'Sắp xếp theo gần đây';
  @override
  String get sortBySize => 'Sắp xếp theo kích thước';
  @override
  String get sortByDate => 'Sắp xếp theo ngày';
  @override
  String get viewModeFeatureComingSoon =>
      'Chức năng chuyển chế độ xem sẽ được thêm sau';
  @override
  String get cannotCreateFileInThisLocation => 'Không thể tạo tệp ở vị trí này';

  // Bulk Selection
  @override
  String get bulkSelect => 'Chọn nhiều';
  @override
  String get selectAllTags => 'Chọn tất cả';
  @override
  String selectAllOnAllPages(int totalCount) => 'Chọn tất cả ($totalCount thẻ)';
  @override
  String get deselectAllTags => 'Bỏ chọn tất cả';
  @override
  String tagsSelected(int count) => 'Đã chọn $count thẻ';
  @override
  String bulkDeleteConfirmationTitle() => 'Xóa các thẻ đã chọn?';
  @override
  String bulkDeleteConfirmationText(int count) =>
      'Bạn có chắc muốn xóa $count thẻ? Hành động này không thể hoàn tác.';
  @override
  String bulkDeleteSuccess(int count) => 'Đã xóa thành công $count thẻ';

  // Search errors
  @override
  String noFilesFoundTag(Map<String, String> args) =>
      'Không tìm thấy tệp nào có tag "${args['tag']}"';

  @override
  String noFilesFoundTagGlobal(Map<String, String> args) =>
      'Không tìm thấy tệp nào có tag "${args['tag']}" trên toàn hệ thống';

  @override
  String noFilesFoundTags(Map<String, String> args) =>
      'Không tìm thấy tệp nào có các tag ${args['tags']}';

  @override
  String noFilesFoundTagsGlobal(Map<String, String> args) =>
      'Không tìm thấy tệp nào có các tag ${args['tags']} trên toàn hệ thống';

  @override
  String noFilesFoundQuery(Map<String, String> args) =>
      'Không tìm thấy kết quả cho "${args['query']}"';

  @override
  String errorSearchTag(Map<String, String> args) =>
      'Lỗi khi tìm kiếm theo tag: ${args['error']}';

  @override
  String errorSearchTagGlobal(Map<String, String> args) =>
      'Lỗi khi tìm kiếm theo tag trên toàn hệ thống: ${args['error']}';

  @override
  String errorSearchTags(Map<String, String> args) =>
      'Lỗi khi tìm kiếm với nhiều tag: ${args['error']}';

  @override
  String errorSearchTagsGlobal(Map<String, String> args) =>
      'Lỗi khi tìm kiếm với nhiều tag trên toàn hệ thống: ${args['error']}';

  // Search status
  @override
  String searchingTag(Map<String, String> args) =>
      'Đang tìm kiếm tag "${args['tag']}"...';

  @override
  String searchingTagGlobal(Map<String, String> args) =>
      'Đang tìm kiếm tag "${args['tag']}" trên toàn hệ thống...';

  @override
  String searchingTags(Map<String, String> args) =>
      'Đang tìm kiếm các tag ${args['tags']}...';

  @override
  String searchingTagsGlobal(Map<String, String> args) =>
      'Đang tìm kiếm các tag ${args['tags']} trên toàn hệ thống...';

  // Search UI
  @override
  String get searchTips => 'Mẹo tìm kiếm';

  @override
  String get searchTipsTitle => 'Mẹo tìm kiếm';

  @override
  String get viewTagSuggestions => 'Xem gợi ý tag';

  @override
  String get globalSearchModeEnabled => 'Đã chuyển sang tìm trong thư mục con';

  @override
  String get localSearchModeEnabled =>
      'Đã chuyển sang tìm kiếm thư mục hiện tại';

  @override
  String get globalSearchMode => 'Đang tìm trong thư mục con (nhấn để chuyển)';

  @override
  String get localSearchMode =>
      'Đang tìm kiếm thư mục hiện tại (nhấn để chuyển)';

  @override
  String get searchByFilename => 'Tìm theo tên tệp';

  @override
  String get searchByTags => 'Tìm theo tag';

  @override
  String get searchMultipleTags => 'Tìm nhiều tag';

  @override
  String get globalSearch => 'Tìm trong thư mục con';

  @override
  String get searchByNameOrTag => 'Tìm theo tên hoặc #tag';

  @override
  String get searchInSubfolders => 'Tìm trong thư mục con';

  @override
  String get featureNotImplemented => 'Tính năng sẽ được thêm sau';

  @override
  String get searchInAllFolders =>
      'Tìm trong thư mục hiện tại và các thư mục con';

  @override
  String get searchInCurrentFolder => 'Chỉ tìm trong thư mục hiện tại';

  @override
  String get searchShortcuts => 'Phím tắt';

  @override
  String get regexMode => 'Chế độ Regex';

  @override
  String get regexModeEnabled => 'Đã bật chế độ Regex';

  @override
  String get regexModeDisabled => 'Đã tắt chế độ Regex';

  @override
  String get searchHintText => 'Tìm kiếm tệp hoặc dùng # để tìm theo tag';

  @override
  String get searchHintTextTags => 'Tìm theo tag... (ví dụ: #important #work)';

  @override
  String get suggestedTags => 'Tags gợi ý';

  @override
  String get noMatchingTags => 'Không tìm thấy tag phù hợp';

  @override
  String get results => 'kết quả';

  @override
  String searchResultsTitle(String countText) => 'Kết quả tìm kiếm$countText';

  @override
  String searchResultsTitleForQuery(String query, String countText) =>
      'Kết quả tìm kiếm cho "$query"$countText';

  @override
  String searchResultsTitleForTag(String tag, String countText) =>
      'Kết quả tìm kiếm cho tag "$tag"$countText';

  @override
  String searchResultsTitleForTagGlobal(String tag, String countText) =>
      'Kết quả tìm kiếm toàn cục cho tag "$tag"$countText';

  @override
  String searchResultsTitleForFilter(String filter, String countText) =>
      'Kết quả lọc cho "$filter"$countText';

  @override
  String searchResultsTitleForMedia(String mediaType, String countText) =>
      'Kết quả tìm kiếm cho $mediaType$countText';

  @override
  String get searchByFilenameDesc => 'Nhập tên tệp để tìm kiếm.';

  @override
  String get searchByTagsDesc =>
      'Sử dụng ký hiệu # để tìm theo tag. Ví dụ: #important';

  @override
  String get searchMultipleTagsDesc =>
      'Sử dụng nhiều tag cùng lúc để lọc kết quả chính xác hơn. Mỗi tag cần có ký tự # ở đầu và phải cách nhau bởi khoảng trắng. Ví dụ: #work #urgent #2023';

  @override
  String get globalSearchDesc =>
      'Bấm vào biểu tượng thư mục/toàn cầu để chuyển giữa chỉ tìm trong thư mục hiện tại và tìm cả các thư mục con.';

  @override
  String get regexSearchDesc =>
      'Bật chế độ Regex ({ }) để khớp tên bằng biểu thức chính quy.\n'
      'Ví dụ cơ bản:\n'
      '• Bắt đầu bằng "img_": ^img_.*\n'
      '• Kết thúc bằng .mp4: .*\\.mp4\$\n'
      '• Chứa "invoice": .*invoice.*\n'
      '• Đúng 4 chữ số: ^\\d{4}\$\n'
      '• File report theo năm: ^report_\\d{4}\\.pdf\$';

  @override
  String get searchShortcutsDesc =>
      'Nhấn Enter để bắt đầu tìm kiếm. Dùng phím mũi tên để chọn tag từ gợi ý.';

  // Permissions
  @override
  String get grantPermissionsToContinue => 'Cấp quyền để tiếp tục';

  @override
  String get permissionsDescription =>
      'Để sử dụng ứng dụng mượt mà, vui lòng cấp các quyền sau đây. Bạn có thể bỏ qua và cấp sau trong Cài đặt.';

  @override
  String get storagePermissionRequiredMessage =>
      'Cần cấp quyền truy cập tất cả files để xem đầy đủ nội dung thư mục. Vui lòng vào Settings > Apps > CB File Hub > Permissions và bật "All files access".';

  @override
  String get storagePhotosPermission => 'Quyền lưu trữ/ảnh';

  @override
  String get storagePhotosDescription =>
      'Ứng dụng cần quyền truy cập Ảnh/Tệp để hiển thị và phát nội dung cục bộ.';

  @override
  String get allFilesAccessPermission => 'Truy cập tất cả files (Quan trọng)';

  @override
  String get allFilesAccessDescription =>
      'Cần quyền này để hiển thị đầy đủ tất cả files bao gồm APK, documents và các file khác trong thư mục Download.';

  @override
  String get allFilesAccessDescriptionMacos =>
      'macOS cần quyền Truy cập toàn bộ ổ đĩa (Full Disk Access) để ứng dụng duyệt được mọi thư mục và ổ đĩa. Bấm Cấp quyền, kéo biểu tượng CB File Hub vào danh sách hiện ra và xác nhận bằng Touch ID hoặc mật khẩu, rồi chọn Thoát & Mở lại.';

  @override
  String get fullDiskAccessHelperTitle => 'Kéo CB File Hub vào danh sách';

  @override
  String get fullDiskAccessHelperMessage =>
      'Kéo biểu tượng này vào danh sách Truy cập toàn bộ ổ đĩa, rồi xác nhận bằng Touch ID hoặc mật khẩu. Nếu CB File Hub đã có trong danh sách thì chỉ cần bật công tắc.';

  @override
  String get installPackagesPermission => 'Cài đặt gói (APK)';

  @override
  String get installPackagesDescription =>
      'Cần quyền này để mở và cài đặt các file APK thông qua Package Installer.';

  @override
  String get localNetworkPermission => 'Mạng cục bộ';

  @override
  String get localNetworkDescription =>
      'Cho phép truy cập mạng nội bộ để duyệt SMB/NAS trong cùng mạng.';

  @override
  String get notificationsPermission => 'Thông báo (tùy chọn)';

  @override
  String get notificationsDescription =>
      'Bật thông báo để nhận cập nhật phát và tác vụ nền.';

  @override
  String get grantAllPermissions => 'Cấp toàn bộ quyền';

  @override
  String get grantingPermissions => 'Đang cấp quyền...';

  @override
  String get enterApp => 'Vào app';

  @override
  String get skipEnterApp => 'Bỏ qua, vào app';

  @override
  String get granted => 'Đã cấp';

  @override
  String get grantPermission => 'Cấp quyền';

  // Home screen
  @override
  String get welcomeToFileManager => 'Chào mừng đến với CB File Hub';

  @override
  String get welcomeDescription => 'Trợ lý quản lý tệp mạnh mẽ của bạn';

  @override
  String get quickActions => 'Thao tác nhanh';

  @override
  String get browseFiles => 'Duyệt tệp';

  @override
  String get browseFilesDescription => 'Khám phá các tệp và thư mục cục bộ';

  @override
  String get manageMedia => 'Quản lý phương tiện';

  @override
  String get manageMediaDescription => 'Xem hình ảnh và video trong thư viện';

  @override
  String get tagFiles => 'Gắn thẻ tệp';

  @override
  String get tagFilesDescription => 'Tổ chức tệp bằng thẻ thông minh';

  @override
  String get networkAccess => 'Truy cập mạng';

  @override
  String get networkAccessDescription => 'Duyệt ổ đĩa và chia sẻ mạng';

  @override
  String get keyFeatures => 'Tính năng chính';

  @override
  String get fileManagement => 'Quản lý tệp';

  @override
  String get fileManagementDescription =>
      'Duyệt và tổ chức tệp một cách dễ dàng';

  @override
  String get smartTagging => 'Gắn thẻ thông minh';

  @override
  String get smartTaggingDescription =>
      'Gắn thẻ tệp để tìm kiếm nhanh như chớp';

  @override
  String get mediaGallery => 'Thư viện phương tiện';

  @override
  String get mediaGalleryDescription => 'Thư viện đẹp cho hình ảnh và video';

  @override
  String get networkSupport => 'Hỗ trợ mạng';

  @override
  String get networkSupportDescription => 'Truy cập liền mạch vào ổ đĩa mạng';

  // Settings screen
  @override
  String get interface => 'Giao diện';

  @override
  String get selectInterfaceTheme => 'Chọn giao diện và màu sắc yêu thích';

  @override
  String get chooseInterface => 'Chọn giao diện';

  @override
  String get interfaceDescription => 'Nhiều màu sắc và kiểu dáng khác nhau';

  @override
  String get showFileTags => 'Hiển thị tag của file';

  @override
  String get showFileTagsDescription =>
      'Hiển thị các tag của file bên ngoài danh sách file trong tất cả các chế độ xem';

  @override
  String get showFileTagsToggle => 'Hiển thị tag của file';

  @override
  String get showFileTagsToggleDescription =>
      'Bật/tắt hiển thị tag bên ngoài danh sách file';

  @override
  String get fileThumbnailFit => 'Cách hiển thị thumbnail file';

  @override
  String get fileThumbnailFitDescription =>
      'Chọn thumbnail phủ đầy khung hoặc hiển thị toàn bộ ảnh';

  @override
  String get tagThumbnailFit => 'Cách hiển thị thumbnail tag';

  @override
  String get tagThumbnailFitDescription =>
      'Chọn hiển thị toàn bộ ảnh hoặc phủ đầy khung thumbnail tag';

  @override
  String get thumbnailFitContain => 'Hiển thị toàn bộ ảnh';

  @override
  String get thumbnailFitCover => 'Phủ đầy khung';

  @override
  String get rememberTabWorkspace => 'Ghi nhớ không gian làm việc tab';

  @override
  String get rememberTabWorkspaceDescription =>
      'Khôi phục tab mở gần nhất và ghi nhớ trạng thái thu gọn của drawer theo từng tab.';

  @override
  String get tabInactiveThreshold => 'Thời gian tab không hoạt động';

  @override
  String get tabInactiveThresholdDescription =>
      'Tự động tạm dừng tab và giải phóng bộ nhớ cache sau khoảng thời gian không sử dụng. Chọn "Tắt" để giữ tab luôn hoạt động.';

  @override
  String get tabInactiveThresholdDisabled => 'Tắt';

  @override
  String get tabInactiveThresholdMinutesValue => 'phút';

  @override
  String get tabInactiveThresholdHoursValue => 'giờ';

  @override
  String get cacheManagement => 'Quản lý bộ nhớ cache';

  @override
  String get cacheManagementDescription =>
      'Xóa dữ liệu cache để giải phóng bộ nhớ';

  @override
  String get appDataManagement => 'Quản lý dữ liệu ứng dụng';

  @override
  String get appDataManagementDescription =>
      'Xem và xóa dữ liệu cache và dữ liệu đã lưu của ứng dụng';

  @override
  String get documentsData => 'Dữ liệu đã lưu';

  @override
  String get documentsDataDescription =>
      'Các tệp lưu bền trong Documents, không bị xóa khi dọn cache';

  @override
  String get tagThumbnails => 'Ảnh thu nhỏ của thẻ';

  @override
  String get tagThumbnailsDescription =>
      'Ảnh bạn chọn làm ảnh thu nhỏ cho thẻ (khung hình trích từ video)';

  @override
  String get clearTagThumbnails => 'Xóa ảnh thu nhỏ của thẻ';

  @override
  String get tagThumbnailsCleared => 'Đã xóa ảnh thu nhỏ của thẻ';

  @override
  String get documentsRoot => 'Thư mục Documents';

  @override
  String get cacheFolder => 'Thư mục cache:';

  @override
  String get networkThumbnails => 'Thumbnail mạng:';

  @override
  String get videoThumbnailsCache => 'Thumbnail video:';

  @override
  String get tempFiles => 'File tạm:';

  @override
  String get videoLibraryCache => 'Cache thư viện video:';

  @override
  String get clearVideoLibraryCache => 'Xóa cache thư viện video';

  @override
  String get videoLibraryCacheCleared => 'Đã xóa cache thư viện video';

  @override
  String get notInitialized => 'Chưa khởi tạo';

  @override
  String get refreshCacheInfo => 'Làm mới';

  @override
  String get cacheInfoUpdated => 'Đã cập nhật thông tin cache';

  @override
  String get clearVideoThumbnailsCache => 'Xóa cache video thumbnails';

  @override
  String get clearVideoThumbnailsDescription =>
      'Xóa các thumbnail video đã tạo';

  @override
  String get clearNetworkThumbnailsCache => 'Xóa cache SMB/network thumbnails';

  @override
  String get clearNetworkThumbnailsDescription =>
      'Xóa các thumbnail mạng đã tạo';

  @override
  String get clearTempFilesCache => 'Xóa các file tạm';

  @override
  String get clearTempFilesDescription => 'Xóa file tạm từ chia sẻ mạng';

  @override
  String get clearAllCache => 'Xóa tất cả cache';

  @override
  String get clearAllCacheDescription => 'Xóa tất cả dữ liệu cache';

  @override
  String get videoCacheCleared => 'Đã xóa cache thumbnails video';

  @override
  String get networkCacheCleared => 'Đã xóa cache thumbnails mạng';

  @override
  String get tempFilesCleared => 'Đã xóa các file tạm';

  @override
  String get allCacheCleared => 'Đã xóa tất cả dữ liệu cache';

  @override
  String get errorClearingCache => 'Lỗi: ';

  // Clipboard actions
  @override
  String copiedToClipboard(String name) => 'Đã sao chép "$name" vào clipboard';
  @override
  String cutToClipboard(String name) => 'Đã cắt "$name" vào clipboard';
  @override
  String get pasting => 'Đang dán...';

  // Rename dialogs
  @override
  String get renameFileTitle => 'Đổi tên tệp';
  @override
  String get renameFolderTitle => 'Đổi tên thư mục';
  @override
  String currentNameLabel(String name) => 'Tên hiện tại: $name';
  @override
  String get newNameLabel => 'Tên mới';

  @override
  String get renameShortcutHint => 'Enter để lưu · Esc để huỷ';

  @override
  String get renameNameRequired => 'Tên không được để trống';

  @override
  String get renameInvalidCharacters =>
      'Tên không được chứa \\ / : * ? " < > |';

  @override
  String renamedFileTo(String newName) => 'Đã đổi tên tệp thành "$newName"';
  @override
  String renamedFolderTo(String newName) =>
      'Đã đổi tên thư mục thành "$newName"';
  @override
  String get allowFileExtensionRename => 'Cho phép sửa phần mở rộng tệp';

  // Downloads
  @override
  String downloadedTo(String location) => 'Đã tải xuống: $location';
  @override
  String downloadFailed(String error) => 'Tải xuống thất bại: $error';

  // Folder / Trash
  @override
  String get items => 'mục';

  @override
  String get files => 'tệp';

  @override
  String get deleteTitle => 'Xóa';

  @override
  String get permanentDeleteTitle => 'Xóa vĩnh viễn';

  @override
  String confirmDeletePermanent(String name) =>
      'Bạn có chắc chắn muốn xóa vĩnh viễn "$name"? Hành động này không thể hoàn tác.';

  @override
  String confirmDeletePermanentMultiple(int count) =>
      'Bạn có chắc chắn muốn xóa vĩnh viễn $count mục? Hành động này không thể hoàn tác.';

  @override
  String movedToTrash(String name) => '$name đã được chuyển vào thùng rác';
  @override
  String moveItemsToTrashConfirmation(int count, String itemType) =>
      'Chuyển $count $itemType vào thùng rác?';
  @override
  String get moveItemsToTrashDescription =>
      'Các mục này sẽ được chuyển vào thùng rác. Bạn có thể khôi phục chúng sau nếu cần.';
  @override
  String get clearFilter => 'Xóa bộ lọc';
  @override
  String filteredBy(String filter) => 'Lọc theo: $filter';
  @override
  String noFilesMatchFilter(String filter) =>
      'Không có tệp phù hợp với bộ lọc "$filter"';

  // Trash / Recycle Bin screen
  @override
  String get emptyTrash => 'Làm trống thùng rác';
  @override
  String get emptyingTrash => 'Đang dọn thùng rác…';
  @override
  String get emptyTrashConfirm =>
      'Bạn có chắc chắn muốn xóa vĩnh viễn tất cả mục trong thùng rác? Hành động này không thể hoàn tác.';
  @override
  String get emptyTrashButton => 'LÀM TRỐNG THÙNG RÁC';
  @override
  String permanentlyDeleteItemsTitle(int count) => 'Xóa vĩnh viễn $count mục?';
  @override
  String get confirmPermanentlyDeleteThese =>
      'Hành động này không thể hoàn tác. Bạn có chắc chắn muốn xóa vĩnh viễn các mục này?';
  @override
  String itemRestoredSuccess(String name) => 'Đã khôi phục $name thành công';
  @override
  String failedToRestore(String name) => 'Không thể khôi phục $name';
  @override
  String errorRestoringItemWithError(String error) =>
      'Lỗi khi khôi phục mục: $error';
  @override
  String itemPermanentlyDeleted(String name) => 'Đã xóa vĩnh viễn $name';
  @override
  String failedToDelete(String name) => 'Không thể xóa $name';
  @override
  String failedToDeleteFilesCount(int count) => 'Không thể xóa $count tệp';
  @override
  String failedToDeleteItemsCount(int count) => 'Không thể xóa $count mục';
  @override
  String errorDeletingItemWithError(String error) => 'Lỗi khi xóa mục: $error';
  @override
  String get trashEmptiedSuccess => 'Đã làm trống thùng rác thành công';
  @override
  String get failedToEmptyTrash => 'Không thể làm trống thùng rác';
  @override
  String errorEmptyingTrashWithError(String error) =>
      'Lỗi khi làm trống thùng rác: $error';
  @override
  String itemsRestoredSuccess(int count) =>
      'Đã khôi phục thành công $count mục';
  @override
  String itemsRestoredWithFailures(int success, int failed) =>
      'Đã khôi phục $success mục, $failed thất bại';
  @override
  String itemsPermanentlyDeletedCount(int count) =>
      'Đã xóa vĩnh viễn $count mục';
  @override
  String itemsDeletedWithFailures(int success, int failed) =>
      'Đã xóa vĩnh viễn $success mục, $failed thất bại';
  @override
  String errorRestoringItemsWithError(String error) =>
      'Lỗi khi khôi phục các mục: $error';
  @override
  String errorDeletingItemsWithError(String error) =>
      'Lỗi khi xóa các mục: $error';
  @override
  String errorDeletingFilesWithError(String error) =>
      'Lỗi khi xóa các tệp: $error';
  @override
  String errorOpeningRecycleBinWithError(String error) =>
      'Lỗi khi mở Thùng rác: $error';
  @override
  String get restoreSelected => 'Khôi phục đã chọn';
  @override
  String get deleteSelected => 'Xóa đã chọn';
  @override
  String get selectItems => 'Chọn mục';
  @override
  String get openRecycleBin => 'Mở Thùng rác';
  @override
  String get emptyTrashTooltip => 'Làm trống thùng rác';
  @override
  String get trashIsEmpty => 'Thùng rác trống';
  @override
  String get itemsDeletedWillAppearHere => 'Các mục bạn xóa sẽ hiển thị ở đây';
  @override
  String originalLocation(String path) => 'Vị trí gốc: $path';
  @override
  String deletedAt(String date, String size) => 'Đã xóa: $date • $size';
  @override
  String get systemLabel => 'Hệ thống';
  @override
  String errorLoadingTrashItemsWithError(String error) =>
      'Lỗi khi tải mục trong thùng rác: $error';
  @override
  String get restoreTooltip => 'Khôi phục';
  @override
  String get deletePermanentlyTooltip => 'Xóa vĩnh viễn';
  @override
  String get columnDateDeleted => 'Ngày xóa';
  @override
  String get columnOriginalPath => 'Đường dẫn gốc';
  @override
  String get askCbAgentAboutThisFile => 'Hỏi CB Agent về tệp này';
  @override
  String get askCbAgentAboutThisFolder => 'Hỏi CB Agent về thư mục này';

  // Misc helper labels
  @override
  String get networkFile => 'Tệp mạng';
  @override
  String tagCount(int count) => '$count thẻ';

  // Generic errors
  @override
  String errorGettingFolderProperties(String error) =>
      'Lỗi lấy thuộc tính thư mục: $error';
  @override
  String errorSavingTags(String error) => 'Lỗi khi lưu thẻ: $error';
  @override
  String errorCreatingFolder(String error) => 'Lỗi khi tạo thư mục: $error';
  @override
  String get pathNotAccessible =>
      'Đường dẫn không tồn tại hoặc không thể truy cập';

  // UI labels
  @override
  String get noStorageLocationsFound => 'Không tìm thấy vị trí lưu trữ nào';

  @override
  String driveLocationCount(int count) => '$count vị trí';

  @override
  String get searchStorageLocations => 'Tìm ổ đĩa theo tên hoặc đường dẫn';
  @override
  String get driveGroupFixed => 'Máy tính này';
  @override
  String get driveGroupRemovable => 'Ổ tháo lắp';
  @override
  String get driveGroupNetwork => 'Mạng';
  @override
  String get driveGroupOther => 'Khác';
  @override
  String get driveTapToBrowse => 'Chạm để duyệt';
  @override
  String get driveRestrictedAccess => 'Truy cập bị hạn chế';
  @override
  String get driveEject => 'Đẩy ra';
  @override
  String get driveEjectConfirmTitle => 'Đẩy ổ đĩa ra?';
  @override
  String driveEjectConfirmMessage(String name) =>
      'Gỡ an toàn "$name"? Hãy đảm bảo không có tệp nào đang được dùng.';
  @override
  String get driveEjectSuccess => 'Đã đẩy ổ đĩa ra';
  @override
  String driveEjectFailed(String error) => 'Không thể đẩy ra: $error';
  @override
  String get driveRename => 'Đổi tên';
  @override
  String get driveRenameTitle => 'Đổi tên volume';
  @override
  String get driveRenameHint => 'Nhãn volume';
  @override
  String get driveRenameSuccess => 'Đã đổi tên volume';
  @override
  String driveRenameFailed(String error) => 'Không thể đổi tên: $error';
  @override
  String get driveFormatConfirmTitle => 'Định dạng ổ đĩa?';
  @override
  String driveFormatConfirmMessage(String name) =>
      'Mở công cụ định dạng hệ thống cho "$name"? Thao tác có thể xóa toàn bộ dữ liệu trên volume.';
  @override
  String get driveOpenInCleaner => 'Mở trong Disk Cleaner';
  @override
  String get driveUsed => 'Đã dùng';
  @override
  String get driveFree => 'Còn trống';
  @override
  String get driveTotal => 'Tổng';
  @override
  String get driveType => 'Loại';
  @override
  String get driveFilesystem => 'Hệ thống tệp';
  @override
  String get driveSerial => 'Serial';
  @override
  String get driveKindFixed => 'Ổ đĩa cục bộ';
  @override
  String get driveKindRemovable => 'Ổ tháo lắp';
  @override
  String get driveKindNetwork => 'Mạng';
  @override
  String get driveKindOptical => 'Ổ quang';
  @override
  String get driveKindRam => 'Ổ RAM';
  @override
  String get driveKindInternal => 'Bộ nhớ trong';
  @override
  String get driveKindUnknown => 'Lưu trữ';
  @override
  String get openInNewPane => 'Mở trong khung mới';
  @override
  String get openInWindowsTerminal => 'Mở trong Windows Terminal';
  @override
  String get driveCleanup => 'Dọn dẹp';
  @override
  String get driveFormat => 'Định dạng';
  @override
  String get driveBitLocker => 'Bật BitLocker';
  @override
  String get menuPinningOnlyLargeScreens =>
      'Ghim menu chỉ có trên màn hình lớn hơn';

  @override
  String get pinMenu => 'Ghim menu';

  @override
  String get unpinMenu => 'Bỏ ghim menu';

  @override
  String get pinnedSection => 'Đã ghim';
  @override
  String get favoritesSection => 'Yêu thích';
  @override
  String get sidebarApplications => 'Ứng dụng';
  @override
  String get sidebarDesktop => 'Màn hình nền';
  @override
  String get sidebarPictures => 'Hình ảnh';
  @override
  String get sidebarMusic => 'Nhạc';
  @override
  String get sidebarMovies => 'Phim';

  @override
  String get pinToSidebar => 'Ghim vào thanh bên';

  @override
  String get unpinFromSidebar => 'Bỏ ghim khỏi thanh bên';

  @override
  String get pinnedToSidebar => 'Đã ghim vào thanh bên';

  @override
  String get removedFromSidebar => 'Đã bỏ ghim khỏi thanh bên';

  @override
  String get exitApplicationTitle => 'Thoát ứng dụng?';
  @override
  String moveToTrashConfirmMessage(String name) =>
      'Bạn có chắc chắn muốn chuyển "$name" vào thùng rác?';
  @override
  String get exitApplicationConfirm =>
      'Bạn có chắc chắn muốn thoát ứng dụng không?';
  @override
  String itemsSelected(int count) => '$count đã được chọn';
  @override
  String itemsCount(int count) => '$count mục';
  @override
  String get noActiveTab => 'Không có tab hoạt động';
  @override
  String get masonryLayoutName => 'Bố cục Masonry (Pinterest)';
  @override
  String get undo => 'Hoàn tác';
  @override
  String errorWithMessage(String message) => 'Lỗi: $message';
  @override
  String get referencedFile => 'Tệp được tham chiếu';
  @override
  String referencedFiles(int count) => '$count tệp được tham chiếu';
  @override
  String pathsCopied(int count) => 'Đã sao chép $count đường dẫn';
  @override
  String get moveToTrashTitle => 'Chuyển vào thùng rác';
  @override
  String get imageMovedToTrash => 'Đã chuyển ảnh vào thùng rác';
  @override
  String get failedToMoveImageToTrash => 'Không thể chuyển ảnh vào thùng rác';
  @override
  String failedToMoveImageToTrashWithError(String error) =>
      'Không thể chuyển ảnh vào thùng rác: $error';
  @override
  String get copyPath => 'Sao chép đường dẫn';
  @override
  String get copiedPathToClipboard => 'Đã sao chép đường dẫn';
  @override
  String get unableToOpenWithExternalApp =>
      'Không thể mở bằng ứng dụng bên ngoài';
  @override
  String failedToDisplayImageInformation(String error) =>
      'Không thể hiển thị thông tin ảnh: $error';
  @override
  String removedFromAlbum(int count) =>
      'Đã gỡ $count ${count == 1 ? 'ảnh' : 'ảnh'} khỏi album';
  @override
  String get addingFilesInBackground => 'Đang thêm tệp ở nền...';
  @override
  String addedFilesProgress(int added, int total) =>
      'Đã thêm $added trên tổng $total tệp';
  @override
  String get filesAddedSuccessfully => 'Đã thêm tệp thành công';

  @override
  String get processing => 'Đang xử lý...';

  @override
  String get deletingFiles => 'Đang xóa tệp...';

  @override
  String get deletingItems => 'Đang xóa...';

  @override
  String get movingItemsToTrash => 'Đang chuyển vào thùng rác...';

  @override
  String get done => 'Xong';

  @override
  String get regenerateThumbnailsWithNewPosition =>
      'Tạo lại thumbnail với vị trí mới';

  @override
  String get thumbnailPositionUpdated =>
      'Đã xóa cache và sẽ tạo lại thumbnail với vị trí ';

  @override
  String get fileTagsEnabled => 'Đã bật hiển thị tag của file';

  @override
  String get fileTagsDisabled => 'Đã tắt hiển thị tag của file';

  // System screen router
  @override
  String get unknownSystemPath => 'Đường dẫn hệ thống không xác định';

  @override
  String get ftpConnectionRequired => 'Cần kết nối FTP';

  @override
  String get ftpConnectionDescription =>
      'Bạn cần kết nối đến máy chủ FTP trước.';

  @override
  String get goToFtpConnections => 'Đi đến kết nối FTP';

  @override
  String get cannotOpenNetworkPath => 'Không thể mở đường dẫn mạng';

  @override
  String get goBack => 'Quay lại';

  @override
  String get tagPrefix => 'Tag';

  // Network browsing
  @override
  String get ftpConnections => 'Kết nối FTP';

  @override
  String get smbNetwork => 'Mạng SMB';

  @override
  String get refreshData => 'Làm mới';

  @override
  String get addConnection => 'Thêm kết nối';

  @override
  String get noFtpConnections => 'Không có kết nối FTP nào.';

  @override
  String get activeConnections => 'Kết nối đang hoạt động';

  @override
  String get savedConnections => 'Kết nối đã lưu';

  @override
  String get connecting => 'Đang kết nối';

  @override
  String get connect => 'Kết nối';

  @override
  String get unknown => 'Không xác định';

  @override
  String get connectionError => 'Lỗi kết nối';

  @override
  String get loadCredentialsError => 'Lỗi khi tải thông tin đăng nhập đã lưu';

  @override
  String get networkScanFailed => 'Quét mạng thất bại';

  @override
  String get smbVersionUnknown => 'Không xác định';

  @override
  String get connectionInfoUnavailable => 'Thông tin kết nối không khả dụng';

  @override
  String get networkSettingsOpened => 'Đã mở cài đặt mạng';

  @override
  String get cannotOpenNetworkSettings =>
      'Không thể mở cài đặt mạng, vui lòng mở thủ công';

  @override
  String get networkDiscoveryDisabled => 'Khám phá mạng có thể chưa được bật';

  @override
  String get networkDiscoveryDescription =>
      'Bật khám phá mạng trong cài đặt Windows để quét máy chủ SMB';

  @override
  String get openSettings => 'Mở cài đặt';

  @override
  String get activeConnectionsTitle => 'Kết nối đang hoạt động';

  @override
  String get activeConnectionsDescription => 'Máy chủ SMB bạn đang kết nối';

  @override
  String get discoveredSmbServers => 'Máy chủ SMB đã khám phá';

  @override
  String get discoveredSmbServersDescription =>
      'Máy chủ được khám phá trên mạng cục bộ';

  @override
  String get noActiveSmbConnections => 'Không có kết nối SMB đang hoạt động';

  @override
  String get connectToSmbServer => 'Kết nối đến máy chủ SMB để xem tại đây';

  @override
  String get mountSmbShareHint =>
      'Mở thư mục chia sẻ SMB trong trình quản lý tệp của hệ điều hành, rồi làm mới tại đây.';

  @override
  String get connected => 'Đã kết nối';

  @override
  String get openConnection => 'Mở kết nối';

  @override
  String get disconnect => 'Ngắt kết nối';

  @override
  String get scanningForSmbServers => 'Đang quét máy chủ SMB...';

  @override
  String get devicesWillAppear =>
      'Thiết bị sẽ xuất hiện ở đây khi được khám phá';

  @override
  String get scanningMayTakeTime => 'Quá trình này có thể mất vài phút';

  @override
  String get noSmbServersFound => 'Không tìm thấy máy chủ SMB nào';

  @override
  String get tryScanningAgain => 'Thử quét lại hoặc kiểm tra cài đặt mạng';

  @override
  String get scanAgain => 'Quét lại';

  @override
  String get readyToScan => 'Sẵn sàng quét';

  @override
  String get clickRefreshToScan =>
      'Nhấp nút làm mới để bắt đầu quét máy chủ SMB';

  @override
  String get startScan => 'Bắt đầu quét';

  @override
  String get foundDevices => 'Tìm thấy';

  @override
  String get scanning => 'Đang quét...';

  @override
  String get scanComplete => 'Quét hoàn tất';

  @override
  String get smbVersion => 'Phiên bản SMB';

  @override
  String get netbios => 'NetBIOS';

  // Network - additional
  @override
  String get selectAll => 'Chọn tất cả';
  @override
  String get unknownError => 'Đã xảy ra lỗi không xác định.';
  @override
  String get networkConnections => 'Kết nối mạng';
  @override
  String get availableServices => 'Dịch vụ có sẵn';
  @override
  String get noActiveNetworkConnections =>
      'Không có kết nối mạng đang hoạt động';
  @override
  String get useAddButtonToAddConnection => 'Dùng nút (+) để thêm kết nối mới';
  @override
  String get unknownConnection => 'Kết nối không xác định';
  @override
  String serviceTypeConnection(String serviceName) => 'Kết nối $serviceName';
  @override
  String get noServicesAvailable => 'Không có dịch vụ nào';
  @override
  String get webdavConnections => 'Kết nối WebDAV';
  @override
  String errorOpeningTab(String tabName, String error) =>
      'Lỗi khi mở thẻ cho $tabName: $error';
  @override
  String connectToServiceServer(String serviceName) =>
      'Kết nối đến máy chủ $serviceName';
  @override
  String get serviceType => 'Loại dịch vụ';
  @override
  String get host => 'Máy chủ';
  @override
  String get deleteSavedConnection => 'Xóa kết nối đã lưu';
  @override
  String get username => 'Tên đăng nhập';
  @override
  String get password => 'Mật khẩu';
  @override
  String get portOptional => 'Cổng (tùy chọn)';
  @override
  String get useSslTls => 'Dùng SSL/TLS';
  @override
  String get basePathOptional => 'Đường dẫn gốc (tùy chọn)';
  @override
  String get basePathHint => 'vd: /webdav';
  @override
  String get domainOptional => 'Tên miền (tùy chọn)';
  @override
  String get saveCredentials => 'Lưu thông tin đăng nhập';
  @override
  String get saveCredentialsDescription =>
      'Lưu thông tin đăng nhập cho các lần kết nối sau';
  @override
  String get deleteSavedConnectionTitle => 'Xóa kết nối đã lưu?';
  @override
  String deleteSavedConnectionConfirm(String host) =>
      'Bạn có chắc muốn xóa kết nối đã lưu cho "$host"?';
  @override
  String connectionDeleted(String host) => 'Đã xóa kết nối cho "$host".';
  @override
  String connectionNotFoundToDelete(String host) =>
      'Không tìm thấy kết nối cho "$host" để xóa.';
  @override
  String get errorDeletingConnection => 'Lỗi khi xóa kết nối';
  @override
  String connectionFailed(String error) => 'Kết nối thất bại: $error';
  @override
  String get networkConnection => 'Kết nối mạng';
  @override
  String get notConnected => 'Chưa kết nối';
  @override
  String get refreshSmbVersionInfo => 'Làm mới thông tin phiên bản SMB';
  @override
  String shareLabel(String sharePath) => 'Chia sẻ: $sharePath';
  @override
  String get rootShare => 'Chia sẻ gốc';
  @override
  String foundDevicesCount(int count) => 'Tìm thấy $count thiết bị';
  @override
  String get noWebdavConnections => 'Không có kết nối WebDAV.';
  @override
  String get addConnectionOrSampleToStart =>
      'Thêm kết nối mới hoặc kết nối mẫu để bắt đầu.';
  @override
  String get addSample => 'Thêm mẫu';
  @override
  String get editWebdavConnection => 'Chỉnh sửa kết nối WebDAV';
  @override
  String get update => 'Cập nhật';
  @override
  String get connectionUpdatedSuccess => 'Đã cập nhật kết nối thành công';
  @override
  String get failedToUpdateConnection => 'Cập nhật kết nối thất bại';
  @override
  String get deleteConnection => 'Xóa kết nối';
  @override
  String deleteConnectionConfirm(String host) =>
      'Bạn có chắc muốn xóa kết nối đến "$host"?';
  @override
  String get connectionDeletedSuccess => 'Đã xóa kết nối thành công';
  @override
  String get failedToDeleteConnection => 'Xóa kết nối thất bại';
  @override
  String get addSampleWebdavConnection => 'Thêm kết nối WebDAV mẫu';
  @override
  String get sampleConnectionAddedSuccess => 'Đã thêm kết nối mẫu thành công';
  @override
  String get failedToAddSampleConnection => 'Thêm kết nối mẫu thất bại';
  @override
  String lastConnected(String dateStr) => 'Kết nối lần cuối: $dateStr';
  @override
  String get editConnection => 'Chỉnh sửa kết nối';
  @override
  String get closeConnection => 'Đóng kết nối';
  @override
  String get retry => 'Thử lại';
  @override
  String get networkErrorPersistsHint =>
      'Nếu lỗi vẫn xảy ra, hãy kiểm tra kết nối mạng và trạng thái máy chủ.';
  @override
  String get pleaseEnterHost => 'Vui lòng nhập máy chủ';
  @override
  String get pleaseEnterPort => 'Vui lòng nhập cổng';
  @override
  String get pleaseEnterValidPort => 'Vui lòng nhập số cổng hợp lệ';
  @override
  String get connectionMode => 'Chế độ kết nối:';
  @override
  String get passive => 'Thụ động';
  @override
  String get active => 'Chủ động';
  @override
  String get port => 'Cổng';
  @override
  String get basePath => 'Đường dẫn gốc';

  // Drawer menu items
  @override
  String get networksMenu => 'Mạng';

  @override
  String get networkTab => 'Mạng';

  @override
  String get about => 'Giới thiệu';

  // Tab manager
  @override
  String get newTabButton => 'Tab mới';

  @override
  String get openNewTabToStart => 'Mở tab mới để bắt đầu';

  @override
  String get tabManager => 'Quản lý Tab';

  @override
  String get openTabs => 'Tab đang mở';

  @override
  String get noTabsOpen => 'Không có tab nào';

  @override
  String get closeAllTabs => 'Đóng tất cả Tab';

  @override
  String get activeTab => 'Đang mở';

  @override
  String get closeTab => 'Đóng tab';

  @override
  String get reopenClosedTab => 'Mở lại tab đã đóng';

  @override
  String get closeOtherTabs => 'Đóng các tab khác';

  @override
  String get markTabInactive => 'Đánh dấu không hoạt động';

  @override
  String get restoringTab => 'Đang khôi phục tab…';

  @override
  String get keepTabAlwaysActive => 'Giữ tab luôn hoạt động';

  @override
  String get allowTabAutoSuspend => 'Cho phép tab tự tạm dừng';

  @override
  String get tabAlwaysActiveTooltip => 'Luôn hoạt động';

  @override
  String get addNewTab => 'Thêm tab mới';

  // Desktop windows (tabbed browsing)
  @override
  String get newWindow => 'Cửa sổ mới';

  @override
  String get moveTabToNewWindow => 'Chuyển tab sang cửa sổ mới';

  @override
  String get moveTabToWindow => 'Chuyển tab sang cửa sổ...';

  @override
  String get mergeWindowIntoThis => 'Gộp cửa sổ vào đây...';

  @override
  String get selectWindow => 'Chọn cửa sổ';

  @override
  String get noOtherWindows => 'Không có cửa sổ nào khác';

  // Home screen
  @override
  String get welcomeTitle => 'Chào mừng đến với CB File Hub';

  @override
  String get welcomeSubtitle => 'Trợ lý quản lý tệp mạnh mẽ của bạn';

  @override
  String get quickActionsTip =>
      'Mẹo: Sử dụng các hành động nhanh bên dưới để bắt đầu nhanh chóng';

  @override
  String get quickActionsHome => 'Hành động nhanh';

  @override
  String get startHere => 'Bắt đầu tại đây';

  @override
  String get newTabAction => 'Tab mới';

  @override
  String get newTabActionDesc => 'Mở tab trình duyệt tệp mới';

  @override
  String get tagsAction => 'Thẻ';

  @override
  String get tagsActionDesc => 'Tổ chức với thẻ thông minh';

  @override
  String get imageGalleryTab => 'Thư viện ảnh';

  @override
  String get videoGalleryTab => 'Thư viện video';

  @override
  String get drivesTab => 'Ổ đĩa';

  @override
  String get browseTab => 'Duyệt';

  @override
  String get documentsTab => 'Tài liệu';

  @override
  String get homeTab => 'Trang chủ';

  @override
  String get internalStorage => 'Bộ nhớ trong';

  @override
  String get storagePrefix => 'Bộ nhớ';

  @override
  String get rootFolder => 'Thư mục gốc';

  // Video Hub
  @override
  String get videoHub => 'Thư viện video';

  @override
  String get manageYourVideos => 'Quản lý video của bạn';

  @override
  String get videos => 'Video';

  @override
  String get videoActions => 'Thao tác video';

  @override
  String get allVideos => 'Tất cả video';

  @override
  String get browseAllYourVideos => 'Duyệt tất cả video của bạn';

  @override
  String get videosFolder => 'Thư mục video';

  @override
  String get openFileManager => 'Mở trình quản lý tệp';

  @override
  String get videoStatistics => 'Thống kê video';

  @override
  String get totalVideos => 'Tổng số video';

  // Gallery Hub
  @override
  String get galleryHub => 'Thư viện ảnh';

  @override
  String get managePhotosAndAlbums => 'Quản lý ảnh và album của bạn';

  @override
  String get images => 'Hình ảnh';

  @override
  String get galleryActions => 'Thao tác thư viện';

  @override
  String get quickAccess => 'Truy cập nhanh';

  @override
  String get thisPC => 'Máy tính này';

  @override
  String get browseAllYourPictures => 'Duyệt tất cả hình ảnh của bạn';

  @override
  String get browseAllYourPhotos => 'Duyệt tất cả ảnh của bạn';

  @override
  String get organizeInAlbums => 'Tổ chức trong album';

  @override
  String get picturesFolder => 'Thư mục ảnh';

  @override
  String get photosFromCamera => 'Ảnh từ máy ảnh';

  @override
  String get downloadedFiles => 'Tệp đã tải xuống';

  @override
  String get downloadedImages => 'Hình ảnh đã tải xuống';

  @override
  String get featuredAlbums => 'Album nổi bật';

  @override
  String get personalized => 'Cá nhân hóa';

  @override
  String get configureFeaturedAlbums => 'Cấu hình Album nổi bật';

  @override
  String get noFeaturedAlbums => 'Không có Album nổi bật';

  @override
  String get createSomeAlbumsToSeeThemFeaturedHere =>
      'Tạo một số album để xem chúng xuất hiện ở đây';

  @override
  String get removeFromFeatured => 'Xóa khỏi nổi bật';

  @override
  String get galleryStatistics => 'Thống kê thư viện';

  @override
  String get totalImages => 'Tổng số hình ảnh';

  @override
  String get albums => 'Album';

  @override
  String get allImages => 'Tất cả hình ảnh';

  @override
  String get camera => 'Máy ảnh';

  @override
  String get downloads => 'Tải xuống';

  @override
  String get recent => 'Gần đây';

  @override
  String get folders => 'Thư mục';

  // Video player playlist
  @override
  String get videoPlaylist => 'Danh sách phát';

  // Video player screenshot
  @override
  String get takeScreenshot => 'Chụp màn hình';

  @override
  String get screenshotSaved => 'Đã lưu ảnh chụp màn hình';

  @override
  String get screenshotSavedAt => 'Ảnh chụp màn hình đã lưu tại';

  @override
  String get screenshotFailed => 'Không thể lưu ảnh chụp màn hình';

  @override
  String get screenshotSavedToFolder =>
      'Đã lưu ảnh chụp màn hình vào thư mục Screenshots';

  @override
  String get openScreenshotFolder => 'Mở thư mục';

  @override
  String get viewScreenshot => 'Xem';

  @override
  String get screenshotNotAvailable => 'Chụp màn hình không khả dụng';

  @override
  String get screenshotNotAvailableMessage =>
      'Chưa chụp được khung hình này. Vui lòng đợi video tải xong rồi thử lại.';

  @override
  String get screenshotFileNotFound => 'Không tìm thấy file ảnh';

  @override
  String get screenshotCannotOpenTab =>
      'Không thể mở tab thư mục trong ngữ cảnh này';

  @override
  String get screenshotErrorOpeningFolder => 'Lỗi mở thư mục';

  @override
  String get closeAction => 'Đóng';

  @override
  String get pipOverlayEnabled => 'Đã bật PiP overlay trong ứng dụng';

  @override
  String get pipAndroidEnableFailed => 'Không thể bật PiP trên Android';

  @override
  String pipError(String error) => 'Lỗi PiP: $error';

  @override
  String get pipNoSource => 'Không có nguồn video để mở PiP';

  @override
  String get pipOpenedInSeparateWindow => 'Đã mở PiP ở cửa sổ riêng';

  @override
  String get pipNotSupportedOnPlatform => 'PiP chưa hỗ trợ trên nền tảng này';

  // Video library
  @override
  String get videoLibrary => 'Thư Viện Video';

  @override
  String get videoLibraries => 'Thư Viện Video';

  @override
  String get createVideoLibrary => 'Tạo Thư Viện Video';

  @override
  String get editVideoLibrary => 'Chỉnh Sửa Thư Viện';

  @override
  String get deleteVideoLibrary => 'Xóa Thư Viện Video';

  @override
  String get addVideoSource => 'Thêm Nguồn Video';

  @override
  String get removeVideoSource => 'Xóa Nguồn';

  @override
  String get videoSources => 'Nguồn Video';

  @override
  String get noVideoSources => 'Chưa có nguồn video nào';

  @override
  String get createImageSource => 'Tạo Nguồn Ảnh';

  @override
  String get editImageSource => 'Chỉnh Sửa Nguồn Ảnh';

  @override
  String get addImageSource => 'Thêm Nguồn Ảnh';

  @override
  String get removeImageSource => 'Xóa Nguồn';

  @override
  String get imageSources => 'Nguồn Ảnh';

  @override
  String get noImageSources => 'Chưa có nguồn ảnh nào';

  @override
  String get filterByTags => 'Lọc Theo Thẻ';

  @override
  String get clearTagFilter => 'Xóa Bộ Lọc';

  @override
  String get recentVideos => 'Video Gần Đây';

  @override
  String get videoHubTitle => 'Trung Tâm Video';

  @override
  String get videoHubWelcome => 'Quản lý thư viện video của bạn';

  @override
  String get manageVideoLibraries => 'Quản Lý Thư Viện Video';

  @override
  String get videoCount => 'Số Lượng Video';

  @override
  String get scanForVideos => 'Quét Video';

  @override
  String get rescanLibrary => 'Quét Lại Thư Viện';

  @override
  String deleteVideoLibraryConfirmation(String name) =>
      'Xóa thư viện video "$name"?';

  @override
  String get libraryDeletedSuccessfully => 'Đã xóa thư viện thành công';

  @override
  String get sourceAdded => 'Đã thêm nguồn thành công';

  @override
  String get sourceRemoved => 'Đã xóa nguồn thành công';

  @override
  String get selectVideoSource => 'Chọn Thư Mục Nguồn Video';

  @override
  String get videoLibrarySettings => 'Cài Đặt Thư Viện Video';

  @override
  String get manageVideoSources => 'Quản Lý Nguồn Video';

  @override
  String get videoExtensions => 'Định Dạng Video';

  @override
  String get includeSubdirectories => 'Bao Gồm Thư Mục Con';

  @override
  String get noVideosInLibrary => 'Chưa có video trong thư viện này';

  @override
  String get libraryCreatedSuccessfully => 'Đã tạo thư viện thành công';

  @override
  String videoLibraryCount(int count) => '$count thư viện';

  @override
  String get libraryCover => 'Ảnh Bìa Thư Viện';

  @override
  String get changeCoverImage => 'Đổi Ảnh Bìa';

  @override
  String get removeCoverImage => 'Xóa Ảnh Bìa';

  @override
  String get coverImageUpdated => 'Đã cập nhật ảnh bìa';

  @override
  String get coverImageRemoved => 'Đã xóa ảnh bìa';

  @override
  String get coverImageUpdateFailed => 'Không thể cập nhật ảnh bìa';

  @override
  String get lastScanLabel => 'Quét lần cuối';

  @override
  String get neverScanned => 'Chưa quét lần nào';

  // Streaming and download dialogs
  @override
  String openFileTypeFile(String fileType) => 'Mở tệp $fileType';
  @override
  String streamDownloadPrompt(String fileType) =>
      'Loại tệp $fileType không hỗ trợ phát trực tuyến. Bạn có muốn tải xuống thiết bị không?';
  @override
  String get downloadingFile => 'Đang tải tệp...';
  @override
  String get fileDownloadedSuccess => 'Đã tải tệp thành công';
  @override
  String get errorDownloadingFile => 'Lỗi khi tải tệp';
  @override
  String get errorTitle => 'Lỗi';
  @override
  String get mediaPlaybackError => 'Lỗi phát media';
  @override
  String mediaPlaybackErrorSmbContent(String error) =>
      'Không thể phát file SMB:\n\n$error\n\nVui lòng kiểm tra:\n• Kết nối SMB\n• Đường dẫn file\n• Quyền truy cập file';
  @override
  String mediaPlaybackErrorNativeContent(String error) =>
      'Không thể phát file SMB:\n\n$error\n\nVui lòng kiểm tra:\n• Kết nối SMB\n• Đường dẫn file\n• Quyền truy cập file\n• Tính khả dụng của Native SMB client';
  @override
  String get chooseAnotherApp => 'Chọn ứng dụng khác...';
  @override
  String get folderProperties => 'Thuộc tính thư mục';
  @override
  String get createNewFolder => 'Tạo thư mục mới';
  @override
  String get createNewFile => 'Tạo tệp mới';
  @override
  String get folderPropertyPath => 'Đường dẫn';
  @override
  String get folderPropertyCreated => 'Tạo lúc';
  @override
  String get folderPropertyContent => 'Nội dung';
  @override
  String get folderPropertySizeDirectChildren =>
      'Kích thước (thư mục con trực tiếp)';
  @override
  String get networkServiceNotAvailable => 'Dịch vụ mạng không khả dụng';
  @override
  String get folderNameLabel => 'Tên thư mục';
  @override
  String get fileNameLabel => 'Tên tệp';
  @override
  String errorCreatingFile(String error) => 'Lỗi tạo tệp: $error';
  @override
  String get noFileSelectedForBenchmarking => 'Chưa chọn tệp để đo hiệu năng';
  @override
  String benchmarkError(String error) => 'Lỗi benchmark: $error';
  @override
  String benchmarkFailed(String error) => 'Benchmark thất bại: $error';
  @override
  String get saveTagToLocalDatabaseFailed =>
      'Không thể lưu thẻ vào cơ sở dữ liệu cục bộ';
  @override
  String saveTagFailed(String error) => 'Không thể lưu thẻ: $error';
  @override
  String debugTagsSeeded(int savedCount, int requestedCount) =>
      'Đã tạo dữ liệu mẫu $savedCount/$requestedCount thẻ';
  @override
  String debugTagsSeedFailed(String error) => 'Lỗi tạo dữ liệu thẻ: $error';
  @override
  String get debugTagsCleared => 'Đã xóa toàn bộ thẻ';
  @override
  String debugTagsClearFailed(String error) => 'Lỗi xóa toàn bộ thẻ: $error';
  @override
  String addFolderToAlbumFailed(String error) => 'Lỗi thêm thư mục: $error';
  @override
  String addFilesToAlbumFailed(String error) => 'Lỗi thêm tệp: $error';
  @override
  String loadRulesFailed(String error) => 'Lỗi tải rule: $error';
  @override
  String openTerminalFailed(String error) => 'Không thể mở terminal: $error';
  @override
  String startCleanupFailed(String error) =>
      'Không thể khởi động dọn dẹp: $error';
  @override
  String startFormatFailed(String error) =>
      'Không thể khởi động định dạng ổ đĩa: $error';
  @override
  String foundResultsWithTag(int count, String tag) =>
      'Đã tìm thấy $count kết quả với tag "$tag"';

  // AI Agent
  @override
  String get aiSearchAgent => 'Trợ lý AI tìm kiếm';
  @override
  String get aiSearchAgentDescription =>
      'Cấu hình nhà cung cấp AI để tìm kiếm tệp thông minh';
  @override
  String get aiProvider => 'Nhà cung cấp AI';
  @override
  String get aiProviders => 'Nhà cung cấp AI';
  @override
  String get addProvider => 'Thêm nhà cung cấp';
  @override
  String get editProvider => 'Sửa nhà cung cấp';
  @override
  String get deleteProvider => 'Xóa nhà cung cấp';
  @override
  String get providerPreset => 'Mẫu nhà cung cấp';
  @override
  String get selectProviderPreset => 'Chọn mẫu nhà cung cấp';
  @override
  String get providerName => 'Tên nhà cung cấp';
  @override
  String get apiType => 'Loại API';
  @override
  String get authMode => 'Xác thực';
  @override
  String get defaultModel => 'Mô hình mặc định';
  @override
  String get apiKey => 'Khóa API';
  @override
  String get codexOauth => 'Codex OAuth';
  @override
  String get endpointUrl => 'URL Endpoint';
  @override
  String get modelName => 'Tên mô hình';
  @override
  String get openAiCompatible => 'Tương thích OpenAI';
  @override
  String get anthropic => 'Anthropic';
  @override
  String get temperature => 'Nhiệt độ';
  @override
  String get maxTokens => 'Token tối đa';
  @override
  String get systemPrompt => 'Prompt hệ thống';
  @override
  String get timeout => 'Thời gian chờ (giây)';
  @override
  String get maxRetries => 'Số lần thử lại tối đa';
  @override
  String get testConnection => 'Kiểm tra kết nối';
  @override
  String get connectionSuccess => 'Kết nối thành công';
  @override
  String get aiConnectionFailed => 'Kết nối thất bại';
  @override
  String get enableAiSearch => 'Bật tìm kiếm AI';
  @override
  String get defaultSearchScope => 'Phạm vi tìm kiếm mặc định';
  @override
  String get maxContentReadSize => 'Kích thước đọc nội dung tối đa';
  @override
  String get providerEnabled => 'Nhà cung cấp đã bật';
  @override
  String get providerDisabled => 'Nhà cung cấp đã tắt';
  @override
  String get providerPriority => 'Độ ưu tiên';
  @override
  String get advancedSettings => 'Cài đặt nâng cao';
  @override
  String get testingConnection => 'Đang kiểm tra kết nối...';
  @override
  String get codexOauthDescription =>
      'Dùng phiên đăng nhập Codex/ChatGPT trên máy thay vì khóa API thô.';
  @override
  String get codexCredentialUnavailable =>
      'Không tìm thấy đường dẫn credential Codex trên thiết bị này.';
  @override
  String get codexCredentialMissing =>
      'Không tìm thấy credential Codex OAuth. Hãy chạy codex login trước.';
  @override
  String get launchCodexLogin => 'Mở Codex Login';
  @override
  String get codexLoginLaunched =>
      'Đã mở Codex login trong một cửa sổ terminal riêng.';
  @override
  String get checkCredentials => 'Kiểm tra credential';
  @override
  String deleteProviderConfirmation(String name) =>
      'Bạn có chắc muốn xóa nhà cung cấp "$name"?';
  @override
  String get noProviders => 'Chưa cấu hình nhà cung cấp AI';

  // AI Chat
  @override
  String get aiChat => 'AI Chat';
  @override
  String get askAiToFindFiles => 'Hỏi AI để tìm tệp...';
  @override
  String get sendMessage => 'Gửi';
  @override
  String get clearChat => 'Xóa cuộc trò chuyện';
  @override
  String get searchScope => 'Phạm vi tìm kiếm';
  @override
  String get currentFolder => 'Thư mục hiện tại';
  @override
  String get recursiveSearch => 'Tìm kiếm đệ quy';
  @override
  String get aiTaggedFiles => 'Tệp có nhãn';
  @override
  String get allDrives => 'Tất cả ổ đĩa';
  @override
  String get findingFiles => 'Đang tìm tệp...';
  @override
  String get noResultsFound => 'Không tìm thấy kết quả';
  @override
  String get aiSearchResults => 'Kết quả tìm kiếm AI';
  @override
  String get retryMessage => 'Thử lại';
  @override
  String get providerFallback => 'Đang thử nhà cung cấp tiếp theo...';
  @override
  String get allProvidersFailed => 'Tất cả nhà cung cấp AI đều thất bại';
  @override
  String get setupAiProvider => 'Cài đặt nhà cung cấp AI trong Cài đặt';
  @override
  String get noProviderConfigured => 'Chưa cấu hình nhà cung cấp AI';
  @override
  String get aiProviderSettings => 'Cài đặt nhà cung cấp AI';
  @override
  String get localModelGuideTitle => 'Chạy AI ngay trên máy của bạn';
  @override
  String get localModelGuideIntro =>
      'Nhà cung cấp đám mây cần API key và có thể giới hạn hoặc tính phí từng yêu cầu. Mô hình local chạy ngay trên máy: miễn phí, không giới hạn, và tệp của bạn không rời khỏi thiết bị.';
  @override
  String get localModelGuideStep1 =>
      'Mở cài đặt AI nội bộ bằng nút bên dưới. Danh sách mô hình sẽ hiện ra ngay.';
  @override
  String localModelGuideStep2(String installLabel) =>
      'Chọn một mô hình và bấm "$installLabel". Mô hình tải ngầm, sau đó dùng được cả khi offline.';
  @override
  String get localModelGuideStep3 =>
      'Quay lại đây và chọn mô hình đó trong menu mô hình cạnh nút Gửi.';
  @override
  String get localModelGuideNote =>
      'Mô hình nhỏ cần ít RAM hơn và trả lời nhanh hơn. Token Hugging Face chỉ cần cho các mô hình bị giới hạn truy cập.';
  @override
  String get localModelGuideOpenSettings => 'Mở cài đặt AI nội bộ';
  @override
  String get localModelGuideLater => 'Để sau';
  @override
  String get localModelGuideLink => 'Dùng mô hình local miễn phí';
  @override
  String get installLocalModel => 'Cài mô hình';
  @override
  String get localModelRecommended => 'Đề xuất';
  @override
  String get localModelInstalledBadge => 'Đã cài';
  @override
  String get localModelBackgroundHint =>
      'Mô hình được tải ngầm, bạn có thể đóng cửa sổ này.';
  @override
  String localModelDownloading(String modelName) => 'Đang tải $modelName';
  @override
  String localModelReady(String modelName) =>
      'Đã cài xong $modelName, sẵn sàng sử dụng';
  @override
  String get relevanceScore => 'Độ phù hợp';
  @override
  String get aiExplanation => 'Giải thích AI';
  @override
  String get aiSearchMode => 'Tìm kiếm AI';
  @override
  String get switchToAiSearch => 'Chuyển sang tìm kiếm AI';
  @override
  String get switchToNormalSearch => 'Chuyển sang tìm kiếm thường';
  @override
  String get aiChatTab => 'AI Chat';
  @override
  String get suggestRecentPhotos => 'Tìm ảnh gần đây';
  @override
  String get suggestLargeVideos => 'Hiện video lớn';
  @override
  String get suggestTaggedFiles => 'Tệp có nhãn là...';
  @override
  String get fetchModels => 'Lấy danh sách mô hình';
  @override
  String get fetchingModels => 'Đang lấy danh sách mô hình...';
  @override
  String get loadingModels => 'Đang tải mô hình...';
  @override
  String get noModelsFound => 'Không tìm thấy mô hình nào';
  @override
  String get noModelConfigured => 'Chưa có mô hình';
  @override
  String get selectModel => 'Chọn mô hình';
  @override
  String get modelSearchHint => 'Tìm mô hình...';
  @override
  String fetchModelsError(String error) =>
      'Không thể lấy danh sách mô hình: $error';
  @override
  String get newConversation => 'Cuộc trò chuyện mới';
  @override
  String get conversations => 'Cuộc trò chuyện';
  @override
  String get deleteConversation => 'Xóa cuộc trò chuyện';
  @override
  String get noConversations => 'Chưa có cuộc trò chuyện nào';

  // CB Agent rebrand
  @override
  String get cbAgent => 'CB Agent';
  @override
  String get cbAgentTitle => 'CB Agent';
  @override
  String get cbAgentSubtitle => 'Trợ lý AI tích hợp trong CB File Hub';

  // Disk Cleaner (CB Agent skill)
  @override
  String get cbAgentCleanerTitle => 'Cleaner';
  @override
  String get diskCleanerNotAvailable =>
      'Dọn rác khả dụng trên Windows và macOS';
  @override
  String get diskCleanerScanTitle => 'Quét tệp rác';
  @override
  String get diskCleanerScanRunning => 'Đang quét...';
  @override
  String get diskCleanerScanDone => 'Quét xong';
  @override
  String get diskCleanerCleanTitle => 'Dọn tệp rác';
  @override
  String get diskCleanerCleanDone => 'Dọn xong';
  @override
  String get diskCleanerAskAgent => 'Hỏi CB Agent';

  @override
  String get diskCleanerSuggestAndSelect => 'Xem nhanh';
  @override
  String get diskCleanerQuickReviewHint =>
      'Giải thích mọi nhóm từ dữ liệu quét; AI chỉ xem vài nhóm chưa rõ.';
  @override
  String get diskCleanerFullAiReview => 'Review toàn bộ bằng AI';
  @override
  String get diskCleanerFullAiReviewHint =>
      'AI đánh giá mọi nhóm, nhóm lớn trước. Chậm với model local; có thể dừng và chạy tiếp.';
  @override
  String get diskCleanerFullAiReviewRequest =>
      'Dùng AI review toàn bộ các nhóm trong kết quả quét, nhóm lớn trước: đây là dữ liệu gì, '
      'nên giữ hay có thể cân nhắc xóa. Không đọc nội dung file, không tích chọn và không xóa. '
      'Trả lời bằng tiếng Việt.';
  @override
  String get diskCleanerStopAiReview => 'Dừng review AI';
  @override
  String get diskCleanerAiReviewOptions => 'Tuỳ chọn review AI';
  @override
  String get diskCleanerSelectionMenu => 'Chọn';
  @override
  String get diskCleanerAiNeedsFreshScan =>
      'Đang xem kết quả lưu đệm. Quét lại để AI review đúng ổ đĩa hiện tại.';
  @override
  String get diskCleanerAiWaitForScan => 'Chờ quét xong để review bằng AI.';
  @override
  String get diskCleanerAiWaitForCleanup =>
      'Hoàn tất bước dọn/xem lại hiện tại trước khi hỏi AI.';
  @override
  String diskCleanerAiReviewProgress(int percent) => 'AI $percent%';
  @override
  String get diskCleanerDashboardTitle => 'Tổng quan';
  @override
  String get diskCleanerDashboardHint => 'Bấm một thẻ để xem chi tiết và lọc.';
  @override
  String get diskCleanerDashboardHeavyFolders => 'Thư mục nặng';
  @override
  String get diskCleanerDashboardLargeFiles => 'File lớn';
  @override
  String get diskCleanerDashboardOldUnused => 'Cũ, lâu không dùng';
  @override
  String get diskCleanerDashboardKnownCauses => 'Nguyên nhân đã biết';
  @override
  String get diskCleanerDashboardFileTypes => 'Theo loại file';
  @override
  String get diskCleanerDashboardAllTypes => 'Mọi loại';
  @override
  String get diskCleanerDashboardNoMatches =>
      'Không có mục nào khớp điều kiện.';
  @override
  String diskCleanerDashboardCount(int count) => '$count mục';
  @override
  String diskCleanerDashboardAtLeast(String size) => 'Từ $size';
  @override
  String diskCleanerDashboardUnusedFor(String age) => 'Không dùng ≥ $age';
  @override
  String diskCleanerDashboardMonths(int months) => '$months tháng';
  @override
  String diskCleanerDashboardYears(int years) => '$years năm';
  @override
  String diskCleanerDashboardOfDisk(String percent) => '$percent ổ đĩa';
  @override
  String diskCleanerFileTypeLabel(String group) => switch (group) {
    'video' => 'Video',
    'disk_image' => 'Ảnh đĩa (ISO, VHD…)',
    'archive' => 'File nén',
    'installer' => 'Bộ cài',
    'ai_model' => 'Model AI',
    'database_mail' => 'CSDL & thư',
    'audio' => 'Âm thanh',
    'image_raw' => 'Ảnh RAW & thiết kế',
    'dump_log' => 'Dump & log',
    'game_data' => 'Dữ liệu game',
    'other' => 'File khác',
    _ => group,
  };
  @override
  String get diskCleanerAdviceFromScan => 'Theo dữ liệu quét';
  @override
  String get diskCleanerAdviceFromAi => 'Gợi ý từ AI';

  @override
  String get diskCleanerAiSelectRecommendationsRequest =>
      'Xem sơ qua kết quả quét: đây là dữ liệu gì, nên giữ hay có thể cân nhắc xóa. '
      'Giải thích ngắn theo nhóm; AI chỉ xem một số ít nhóm chưa rõ. '
      'Không đọc nội dung file, không tích chọn và không xóa. Trả lời bằng tiếng Việt.';
  @override
  String get diskCleanerAgentAnalysisTitle => 'Phân tích của CB Agent';
  @override
  String diskCleanerAgentGroupCount(int count) =>
      '$count mục được đánh giá theo nhóm';
  @override
  String get diskCleanerAgentInspecting => 'CB Agent đang xem mục này';
  @override
  String get diskCleanerAgentCanClean => 'Có thể dọn';
  @override
  String get diskCleanerAgentNeedsReview => 'Cần xem lại';
  @override
  String get diskCleanerAgentKeep => 'Nên giữ';
  @override
  String get diskCleanerAiInspectItemRequest =>
      'Đọc get_current_cleaner_scan, sau đó dùng inspect_cleaner_scan_item '
      'để xem đúng đường dẫn này và set_cleaner_scan_item_analysis với '
      'select:false để hiện phân tích ngay trên màn hình scan. Giải thích '
      'nên dọn, cần xem lại hay nên giữ. Trả lời bằng tiếng Việt.';
  @override
  String get diskCleanerMoveToRecycleBin => 'Chuyển vào Thùng Rác';
  @override
  String get diskCleanerPermanentDelete => 'Xóa vĩnh viễn';
  @override
  String get diskCleanerSelectCategories => 'Chọn danh mục';
  @override
  String get diskCleanerSelectDrives => 'Chọn ổ đĩa';
  @override
  String get diskCleanerScanAgain => 'Quét lại';
  @override
  String get diskCleanerCachedResultStatus =>
      'Đang hiển thị kết quả quét trước (bản lưu đệm). Nhấn Quét lại để làm mới.';

  // Disk Cleaner — extended UI strings
  @override
  String get diskCleanerCancel => 'Hủy';
  @override
  String get diskCleanerShowCleanableOnly => 'Chỉ hiển thị mục có thể dọn';
  @override
  String diskCleanerCleanableOnlyChip(int count) => 'Có thể dọn ($count)';
  @override
  String get diskCleanerCheckAllCleanable => 'Chọn tất cả có thể dọn';
  @override
  String get diskCleanerUncheckAll => 'Bỏ chọn tất cả';

  @override
  String get diskCleanerColumnName => 'Tên';
  @override
  String get diskCleanerColumnSize => 'Kích thước';
  @override
  String get diskCleanerColumnPercentOfParent => '% thư mục cha';
  @override
  String get diskCleanerColumnFiles => 'Tệp';
  @override
  String get diskCleanerBuildingTree => 'Đang xây dựng cây thư mục...';
  @override
  String get diskCleanerNoFilesFound => 'Không tìm thấy tệp nào';
  @override
  String get diskCleanerAnalyzingDisk => 'Đang phân tích dung lượng ổ đĩa...';
  @override
  String get diskCleanerPieChartPending =>
      'Biểu đồ sẽ xuất hiện sau khi quét xong.';
  @override
  String get diskCleanerPieEmpty => 'Trống';
  @override
  String get diskCleanerPreparingFiles => 'Đang chuẩn bị tệp...';
  @override
  String get diskCleanerCleaning => 'Đang dọn dẹp...';
  @override
  String diskCleanerQueuedCleanups(int count) => '$count lượt dọn đang chờ';
  @override
  String diskCleanerPreparingProgress(int count) =>
      'Đang chuẩn bị · đã tìm thấy $count mục';
  @override
  String get diskCleanerScanningSelectedDirs =>
      'Đang quét các thư mục đã chọn...';
  @override
  String get diskCleanerDeletingJunkHint =>
      'Đang xóa các mục đã chọn. Nếu tệp bị lỗi, bạn có thể bỏ qua hoặc thử lại.';
  @override
  String get diskCleanerPermanentDeleteLabel => 'Xóa vĩnh viễn';
  @override
  String get diskCleanerRecycleBinLabel => 'Thùng rác';
  @override
  String get diskCleanerDeletingItems => 'Đang xóa các mục...';
  @override
  String get diskCleanerReviewMode => 'Chế độ xem lại';
  @override
  String get diskCleanerBackToResults => 'Quay lại kết quả';
  @override
  String get diskCleanerReviewByAgent => 'Xem lại bằng CB Agent';
  @override
  String get diskCleanerPermanentlyDeleting => 'Đang xóa vĩnh viễn...';
  @override
  String get diskCleanerMovingToRecycleBin => 'Đang chuyển vào Thùng rác...';
  @override
  String get diskCleanerUpdatingResults => 'Đang cập nhật kết quả...';
  @override
  String get diskCleanerWaitingDecision => 'Đang chờ quyết định của bạn...';
  @override
  String get diskCleanerFileInUse =>
      'Tệp này đang được sử dụng bởi ứng dụng khác.';
  @override
  String get diskCleanerRetryInUseHint =>
      'Thử lại ngay thường sẽ thất bại cho đến khi ứng dụng đang dùng tệp này được đóng.';
  @override
  String get diskCleanerBlockedBy => 'Bị chặn bởi:';
  @override
  String get diskCleanerSkipAllRemaining => 'Bỏ qua tất cả các mục còn lại';
  @override
  String get diskCleanerSkip => 'Bỏ qua';
  @override
  String get diskCleanerTryAgain => 'Thử lại';
  @override
  String get diskCleanerProtectedLabel => 'Không được xoá';
  @override
  String get diskCleanerProtectedReason =>
      'Mục này chứa hoặc thuộc dữ liệu cần thiết của hệ thống. CB Cleaner bảo vệ mục này, kể cả khi có quyền quản trị. Bạn vẫn có thể xem dung lượng và nội dung trong cây thư mục.';
  @override
  String get diskCleanerPermanentDeleteConfirmTitle => 'Xóa vĩnh viễn?';
  @override
  String diskCleanerPermanentDeleteFromBinContent(int count, String size) =>
      'Thao tác này sẽ xóa vĩnh viễn $count mục ($size) khỏi Thùng rác. Chúng không thể được khôi phục.';
  @override
  String diskCleanerPermanentDeleteSelectedContent(int count, String size) =>
      'Thao tác này sẽ xóa vĩnh viễn $count mục đã chọn ($size). Chúng không thể được khôi phục.';
  @override
  String get diskCleanerColumnFileName => 'Tên tệp';
  @override
  String get diskCleanerColumnPath => 'Đường dẫn';
  @override
  String get diskCleanerColumnCategory => 'Danh mục';
  @override
  String get diskCleanerRecycleBinEmpty =>
      'Hiện không có mục nào trong Thùng rác.';
  @override
  String diskCleanerItemsInRecycleBin(int count, String size) =>
      '$count mục trong Thùng rác ($size)';
  @override
  String diskCleanerSkippedInUseSnack(int count) =>
      'Đã bỏ qua $count tệp đang được sử dụng. Chi tiết đã được ghi nhật ký.';
  @override
  String diskCleanerSkippedAfterFailureSnack(int count) =>
      'Đã bỏ qua $count tệp do xóa thất bại.';
  @override
  String diskCleanerFreedBadge(String size, int count) =>
      'Đã giải phóng $size  •  $count mục';
  @override
  String diskCleanerFailedBadge(int count) => '$count thất bại';
  @override
  String diskCleanerInUseBadge(int count) => '$count đang dùng';
  @override
  String diskCleanerSkippedBadge(int count) => '$count đã bỏ qua';
  @override
  String diskCleanerSkippedInUseBanner(int count) =>
      'Đã bỏ qua $count tệp đang được sử dụng. Xem nhật ký để biết danh sách đầy đủ.';
  @override
  String diskCleanerSkippedByUserBanner(int count) =>
      'Đã bỏ qua $count tệp do xóa thất bại vì bạn chọn Bỏ qua.';
  @override
  String diskCleanerDeletedPermanentlyBody(int count) =>
      'Đã xóa vĩnh viễn $count mục.';
  @override
  String diskCleanerFreedSpace(String size) => 'Đã giải phóng $size';
  @override
  String diskCleanerPermanentDeleteFinished(int count) =>
      'Đã xóa vĩnh viễn $count mục.';
  @override
  String diskCleanerPermanentDeletingProgress(int done, int total) =>
      'Đang xóa vĩnh viễn... $done / $total';
  @override
  String get diskCleanerDeletingLabel => 'Đang xóa...';
  @override
  String get diskCleanerRemaining => 'còn lại';
  @override
  String diskCleanerDriveFree(String label, String size) =>
      '$label  còn trống $size';
  @override
  String diskCleanerFilesCount(int count) => '$count tệp';
  @override
  String diskCleanerDirsCount(int count) => '$count thư mục';
  @override
  String get diskCleanerStarting => 'Đang bắt đầu...';
  @override
  String diskCleanerDriveSummary(String path, String size, int count) =>
      '$path  $size  •  $count tệp';
  @override
  String get diskCleanerGrowthTitle => 'Thư mục tăng gần đây';
  @override
  String diskCleanerGrowthFilter(int count) => 'Tăng gần đây ($count)';
  @override
  String diskCleanerGrowthIncrease(String size) => '+$size';
  @override
  String diskCleanerGrowthCurrentSize(String size) =>
      'Dung lượng hiện tại: $size';
  @override
  String diskCleanerAgentPath(String path) => 'CB Agent: $path';
  @override
  String diskCleanerItemsBytes(int count, String size) => '$count mục • $size';
  @override
  String diskCleanerSizeFiles(String size, int files) => '$size • $files tệp';

  @override
  String diskCleanerRolledUpItems(int items) => '$items mục nhỏ hơn';
  @override
  String diskCleanerScannedProgress(String size, int files) =>
      'Đã quét $size • $files tệp';
  @override
  String get diskCleanerPieChartPendingScan =>
      'Biểu đồ sẽ xuất hiện ngay khi quét xong';
  @override
  String get diskCleanerIncrementalScanTitle => 'Quét phần thay đổi';
  @override
  String diskCleanerIncrementalScanProgress(int count) =>
      'Đã cập nhật $count thư mục thay đổi';
  @override
  String get diskCleanerFullScanFallback =>
      'Không thể quét phần thay đổi — đã quét lại toàn bộ ổ đĩa';
  @override
  String get diskCleanerOldLargeTitle =>
      'Tệp và thư mục lớn, lâu không hoạt động';
  @override
  String get diskCleanerOldLargeSubtitle =>
      'Chỉ là gợi ý để xem xét. Dấu thời gian hệ thống không khẳng định mục đó không còn được dùng.';
  @override
  String get diskCleanerOldLargeAll => 'Tất cả';
  @override
  String get diskCleanerOldLargeFiles => 'Tệp';
  @override
  String get diskCleanerOldLargeFolders => 'Thư mục';
  @override
  String diskCleanerOldLargeLastActivity(String date) =>
      'Gợi ý hoạt động gần nhất: $date';
  @override
  String get diskCleanerOldLargeReviewOnly => 'Chỉ xem xét';
  @override
  String get diskCleanerOldLargeEmpty =>
      'Không tìm thấy tệp hoặc thư mục lớn nào lâu không hoạt động.';
  @override
  String diskCleanerScanningPath(String path) => 'Đang quét $path';
  @override
  String diskCleanerProcessedCount(int done, int total) =>
      '$done / $total đã xử lý';
  @override
  String diskCleanerJunkSummary(String size) => 'Rác: $size';
  @override
  String get diskCleanerContinue => 'Xem tiếp';
  @override
  String get diskCleanerAiPanelUnavailable =>
      'Bảng AI không khả dụng trong ngữ cảnh này';
  @override
  String get diskCleanerAskAgentAboutThis => 'Hỏi CB Agent về mục này';
  @override
  String get diskCleanerAiDeleteAnalysisIntro =>
      'Hãy phân tích xem tôi có nên xóa tệp hoặc thư mục này không:';
  @override
  String get diskCleanerAiLabelPath => 'Đường dẫn';
  @override
  String get diskCleanerAiLabelType => 'Loại';
  @override
  String get diskCleanerAiLabelName => 'Tên';
  @override
  String get diskCleanerAiLabelSize => 'Dung lượng';
  @override
  String get diskCleanerAiLabelFiles => 'Số tệp';
  @override
  String get diskCleanerAiTypeFile => 'Tệp';
  @override
  String get diskCleanerAiTypeFolder => 'Thư mục';
  @override
  String diskCleanerAiCategoryMarkedJunk(String category) =>
      'Danh mục: $category (được đánh dấu là rác)';
  @override
  String get diskCleanerAiNotMarkedAsJunk =>
      'Mục này không được quy tắc đánh dấu là rác.';
  @override
  String get diskCleanerAiDeleteAnalysisQuestion =>
      'Hãy giải thích mục này có khả năng dùng để làm gì, có an toàn để xóa không, những rủi ro tôi cần cân nhắc, và đưa ra khuyến nghị rõ ràng: xóa, giữ lại, hoặc tự xem xét thêm.';
  @override
  String diskCleanerScanFailedMsg(String error) => 'Quét thất bại: $error';
  @override
  String diskCleanerCleanupFailedMsg(String error) =>
      'Dọn dẹp thất bại: $error';
  @override
  String diskCleanerPermanentDeleteFailedMsg(String error) =>
      'Xóa vĩnh viễn thất bại: $error';
  @override
  String diskCleanerAgentFoundJunk(int count, String size) =>
      'CB Agent tìm thấy $count mục rác ($size)';
  @override
  String diskCleanerAndMoreItems(int count) => '... và $count mục khác';
  @override
  String diskCleanerSelectedBytes(String size, String total) =>
      'Đã chọn: $size / $total';
  @override
  String diskCleanerReviewModeSelected(String size) =>
      'Chế độ xem lại • Đã chọn: $size';
  @override
  String diskCleanerDeletePermanentlyButton(String size) =>
      'Xóa vĩnh viễn $size';
  @override
  String diskCleanerMoveToRecycleBinButton(String size) =>
      'Chuyển $size vào Thùng rác';
  @override
  String diskCleanerReviewAndClean(String size) => 'Xem lại $size & dọn dẹp';
  @override
  String diskCleanerPermanentDeletedSuccess(int count, String size) =>
      'Đã xóa vĩnh viễn $count mục ($size)';
  @override
  String diskCleanerPermanentDeletedWithInUse(
    int count,
    String size,
    int skipped,
  ) =>
      'Đã xóa vĩnh viễn $count mục ($size). Đã bỏ qua $skipped tệp đang dùng; chi tiết đã được ghi nhật ký.';
  @override
  String diskCleanerPermanentDeletedWithSkipped(
    int count,
    String size,
    int skipped,
  ) =>
      'Đã xóa vĩnh viễn $count mục ($size). Đã bỏ qua $skipped tệp sau khi xóa thất bại.';

  // Cleaner - chon o dia, don nhanh, ly do rac
  @override
  String get diskCleanerDriveLowSpace => 'Sắp đầy';
  @override
  String diskCleanerDriveCapacity(String used, String total, String free) =>
      'Đã dùng $used trên $total · còn trống $free';
  @override
  String diskCleanerLastScanFound(String when, String junk) =>
      'Quét lần trước $when · tìm thấy $junk rác';
  @override
  String get diskCleanerTimeJustNow => 'vừa xong';
  @override
  String get diskCleanerTimeToday => 'hôm nay';
  @override
  String get diskCleanerTimeYesterday => 'hôm qua';
  @override
  String diskCleanerTimeDaysAgo(int days) => '$days ngày trước';
  @override
  String diskCleanerTimeWeeksAgo(int weeks) => '$weeks tuần trước';
  @override
  String diskCleanerTimeMonthsAgo(int months) => '$months tháng trước';
  @override
  String get diskCleanerQuickCleanHint =>
      'Tệp tạm cũ, bộ nhớ đệm của trình duyệt và ứng dụng, báo cáo lỗi. Ứng dụng sẽ tự tạo lại khi cần.';
  @override
  String get diskCleanerQuickCleanButton => 'Dọn nhanh';
  @override
  String get diskCleanerQuickCleanNothing =>
      'Hiện không có mục nào an toàn để dọn';
  @override
  String get diskCleanerQuickCleanRecycleNote =>
      'Tất cả sẽ được chuyển vào Thùng rác, bạn có thể khôi phục từ đó.';
  @override
  String get diskCleanerQuickCleanSafetyNote =>
      'Chỉ gồm file không thay đổi trong 1 ngày; file tạm, cache shader và tải gói cần đủ 1 tuần. Đóng app, chờ cài gói và build xong trước khi dọn. File bị khóa sẽ được bỏ qua.';
  @override
  String get cleanerSmartCleanTitle => 'Dọn dẹp thông minh';
  @override
  String get cleanerSmartCleanUtilityDescription =>
      'Dọn rác an toàn chỉ với một lần bấm';
  @override
  String get cleanerSmartCleanIntro =>
      'Tìm file tạm cũ, cache hệ thống và Electron, cache tải gói và báo cáo lỗi. Cho biết phần nào sẽ tạo hoặc tải lại. Giữ nguyên tài liệu, cài đặt và thư viện đã cài.';
  @override
  String get cleanerSmartCleanScan => 'Quét';
  @override
  String cleanerSmartCleanScanningCategory(String category) =>
      'Đang kiểm tra $category...';
  @override
  String get cleanerSmartCleanPreparing => 'Đang chuẩn bị...';
  @override
  String cleanerSmartCleanItemCount(int count) => '$count mục';
  @override
  String cleanerSmartCleanCleanButton(String size) => 'Dọn $size';
  @override
  String get cleanerSmartCleanAllCleanTitle => 'Máy của bạn đang gọn gàng';
  @override
  String get cleanerSmartCleanPermanentBadge => 'Xóa vĩnh viễn';
  @override
  String get cleanerSmartCleanRecycleBinWarning =>
      'Không được chọn sẵn. Các mục trong Thùng rác sẽ bị xóa vĩnh viễn và không thể khôi phục.';
  @override
  String cleanerSmartCleanMoreItems(int count) => 'và $count mục khác';
  @override
  String get cleanerSmartCleanDoneTitle => 'Đã dọn xong';
  @override
  String cleanerSmartCleanDoneMoved(String size, String destination) =>
      'Đã chuyển $size vào $destination';
  @override
  String cleanerSmartCleanDonePermanent(String size) =>
      'Đã xóa vĩnh viễn $size khỏi Thùng rác';
  @override
  String cleanerSmartCleanDoneSkipped(int count) =>
      'Đã bỏ qua $count mục đang được dùng hoặc không xóa được.';
  @override
  String cleanerSmartCleanDoneHint(String destination) =>
      'Dung lượng chỉ được giải phóng hẳn khi bạn làm trống $destination.';
  @override
  String get cleanerSmartCleanBusy =>
      'Đang có một lần quét khác. Hãy thử lại khi nó hoàn tất.';
  @override
  String get cleanerSmartCleanPermanentConfirmTitle => 'Làm trống Thùng rác?';
  @override
  String cleanerSmartCleanPermanentConfirmBody(String size) =>
      '$size trong Thùng rác sẽ bị xóa vĩnh viễn. Các mục đã chọn khác vẫn được chuyển vào Thùng rác như bình thường.';
  @override
  String get cleanerSmartCleanConfirmClean => 'Dọn';
  @override
  String cleanerSmartCleanReclaimable(String size) =>
      'Tìm thấy $size rác an toàn';
  @override
  String cleanerSmartCleanSelected(String size, int count) =>
      'Đã chọn $size ($count mục)';
  @override
  String get cleanerSmartCleanChecksLabel => 'Sẽ kiểm tra';
  @override
  String cleanerSmartCleanMostlyFrom(String apps) => 'Chủ yếu từ $apps';
  @override
  String get cleanerSmartCleanAskAgentTempTooltip =>
      'Hỏi CB Agent file tạm nào xóa được và ứng dụng nào có thể vẫn đang '
      'dùng';
  @override
  String cleanerSmartCleanAgentTempIntro(int count, String size, int days) =>
      'Dọn dẹp thông minh liệt kê $count mục ($size) trong thư mục tạm của '
      'tôi. Nó chọn các mục có lần thay đổi cuối được ghi nhận cách đây ít '
      'nhất $days ngày; với thư mục, thời gian đó có thể bỏ sót thay đổi ở '
      'các file bên trong.';
  @override
  String get cleanerSmartCleanAgentTempLargest => 'Các mục lớn nhất:';
  @override
  String get cleanerSmartCleanAgentTempRequest =>
      'Hãy gọi get_tool_guide {"topic":"temp"}, rồi analyze_temp_folder. Với '
      'các mục này, cho tôi biết cái nào xóa được, cái nào cần xem kỹ, và '
      'ứng dụng nào có thể vẫn đang dùng. Nói rõ những gì bạn quan sát được '
      '(lần thay đổi cuối, file đang mở, ứng dụng đang chạy); đừng khẳng định '
      'thứ gì là không còn dùng.';
  @override
  String get cleanerSmartCleanUnknownApp => 'Không rõ ứng dụng';
  @override
  String cleanerSmartCleanFolderSource(String folder) => 'Thư mục "$folder"';
  @override
  String cleanerSmartCleanOtherSources(int count) => '$count nguồn khác';
  @override
  String cleanerSmartCleanShowMoreSources(int count, int remaining) =>
      'Hiện thêm $count (còn $remaining)';
  @override
  String get cleanerSmartCleanKindWebCache => 'Bộ nhớ đệm web';
  @override
  String get cleanerSmartCleanKindCodeCache => 'Bộ nhớ đệm mã đã biên dịch';
  @override
  String get cleanerSmartCleanKindGpuCache => 'Bộ nhớ đệm shader GPU';
  @override
  String get cleanerSmartCleanKindAppCache => 'Bộ nhớ đệm ứng dụng';
  @override
  String get cleanerSmartCleanKindThumbnailCache => 'Cơ sở dữ liệu ảnh thu nhỏ';
  @override
  String get cleanerSmartCleanKindTempFile => 'Tệp tạm';
  @override
  String get cleanerSmartCleanKindInstaller => 'Bộ cài còn sót';
  @override
  String get cleanerSmartCleanKindLog => 'Nhật ký (log)';
  @override
  String get cleanerSmartCleanKindCrashReport => 'Báo cáo sự cố';
  @override
  String get cleanerSmartCleanKindDeletedFile => 'Tệp đã xóa';
  @override
  String get cleanerSmartCleanKindOther => 'Tệp khác';
  @override
  String get cleanerSmartCleanKindWebCacheInfo =>
      'Trang, hình ảnh và media đã tải về. Sẽ được tải lại khi cần, nên trang web có thể mở chậm hơn một chút lúc đầu.';
  @override
  String get cleanerSmartCleanKindCodeCacheInfo =>
      'Mã script ứng dụng biên dịch sẵn. Sẽ được biên dịch lại ở lần mở ứng dụng tiếp theo.';
  @override
  String get cleanerSmartCleanKindGpuCacheInfo =>
      'Shader đồ họa đã biên dịch cho GPU. Sẽ tạo lại ở lần khởi động tiếp theo.';
  @override
  String get cleanerSmartCleanKindAppCacheInfo =>
      'Dữ liệu ứng dụng giữ lại để mở hoặc tải nhanh hơn. Ứng dụng tự tải lại hoặc tạo lại khi cần.';
  @override
  String get cleanerSmartCleanKindThumbnailCacheInfo =>
      'Ảnh xem trước File Explorer hiển thị cho ảnh và video. Windows tạo lại khi bạn mở thư mục.';
  @override
  String get cleanerSmartCleanKindTempFileInfo =>
      'Tệp nháp ứng dụng bỏ lại sau khi chạy xong. Không còn gì dùng đến chúng.';
  @override
  String get cleanerSmartCleanKindInstallerInfo =>
      'Gói cài đặt được giải nén trong lúc cài hoặc cập nhật. Nếu cài lại sẽ tải lại.';
  @override
  String get cleanerSmartCleanKindLogInfo =>
      'Bản ghi hoạt động của ứng dụng. Chỉ cần khi đang khắc phục sự cố.';
  @override
  String get cleanerSmartCleanKindCrashReportInfo =>
      'Được lưu khi ứng dụng bị lỗi hoặc treo. Chỉ giữ lại nếu bạn định gửi cho nhà phát triển.';
  @override
  String get cleanerSmartCleanKindDeletedFileInfo =>
      'Các tệp bạn đã xóa trước đó. Dọn Thùng rác sẽ xóa vĩnh viễn.';
  @override
  String get cleanerSmartCleanKindOtherInfo =>
      'Phần nhỏ từ nhiều ứng dụng, mỗi phần quá nhỏ để liệt kê riêng.';
  @override
  String get cleanerSmartCleanImpactRebuilt => 'Tự tạo lại';
  @override
  String get cleanerSmartCleanImpactDiagnostic => 'Chỉ để chẩn đoán lỗi';
  @override
  String get cleanerSmartCleanImpactPermanent => 'Không thể khôi phục';
  @override
  String get cleanerSmartCleanInstalledBadge => 'Đã cài';
  @override
  String get diskCleanerCategoryWindowsTemp => 'Tệp tạm của Windows';
  @override
  String get diskCleanerCategoryBrowserCache => 'Bộ nhớ đệm trình duyệt';
  @override
  String get diskCleanerCategoryRecycleBin => 'Thùng rác';
  @override
  String get diskCleanerCategoryThumbnailCache => 'Bộ nhớ đệm ảnh thu nhỏ';
  @override
  String get diskCleanerCategoryAppCache => 'Bộ nhớ đệm ứng dụng';
  @override
  String get diskCleanerCategoryCrashLogs => 'Tệp sự cố và nhật ký';
  @override
  String get diskCleanerCategoryWindowsUpdate => 'Bộ nhớ đệm Windows Update';
  @override
  String get diskCleanerCategoryPrefetch => 'Dữ liệu Prefetch';
  @override
  String get diskCleanerCategoryDeliveryOptimization =>
      'Tệp Delivery Optimization';
  @override
  String get diskCleanerCategoryDevCache => 'Bộ nhớ đệm lập trình';
  @override
  String get diskCleanerCategorySystemCache => 'Cache shader Windows';
  @override
  String get diskCleanerCategoryPackageDownloads => 'Cache tải gói lập trình';
  @override
  String get diskCleanerCategoryElectronCache => 'Cache ứng dụng Electron';
  @override
  String get diskCleanerReasonSystemCache =>
      'Cache shader DirectX cũ hơn 1 tuần. Game có thể mở chậm hoặc khựng khi biên dịch lại shader. Đóng game trước khi dọn.';
  @override
  String get diskCleanerReasonPackageDownloads =>
      'Cache tải gói npm, pip, Cargo, NuGet HTTP và Composer cũ hơn 1 tuần. Lần cài sau có thể phải tải hoặc build lại và cần internet. Giữ nguyên thư viện đã cài. Chờ cài gói và build xong trước khi dọn.';
  @override
  String get diskCleanerReasonElectronCache =>
      'Cache web, JavaScript và GPU của các app Electron được hỗ trợ. Đóng app trước khi dọn. Cache sẽ tạo lại; giữ nguyên mật khẩu, cài đặt, IndexedDB và dữ liệu ngoại tuyến của service worker.';
  @override
  String get cleanerSmartCleanImpactRedownload => 'Có thể phải tải lại';
  @override
  String get diskCleanerCategoryXcodeBuild => 'File build Xcode cũ';
  @override
  String get diskCleanerReasonXcodeBuild =>
      'Build output, file trung gian, chỉ mục và cache module không thay đổi ít nhất 7 ngày. Đóng Xcode và dừng build trước khi dọn. Giữ nguyên source, package checkout, archive và dSYM. Lần build và lập chỉ mục sau có thể lâu hơn.';
  @override
  String get diskCleanerCategoryXcodeJunk =>
      'Cache Xcode cũ và symbol thiết bị';
  @override
  String get diskCleanerReasonXcodeJunk =>
      'Cache tải về của Xcode, cache và log của Simulator không thay đổi ít nhất 7 ngày, cùng symbol debug thiết bị (DeviceSupport) không thay đổi 90 ngày; bộ symbol mới nhất của mỗi nền tảng được giữ lại. Đóng Xcode và Simulator trước khi dọn. Giữ nguyên project, archive, simulator và ứng dụng trong đó.';
  @override
  String get diskCleanerCategoryXcodeSimulatorData =>
      'Cache và log cũ trong simulator';
  @override
  String get diskCleanerReasonXcodeSimulatorData =>
      'Log hệ thống và cache của iOS bên trong các simulator đang tắt, không thay đổi ít nhất 7 ngày. Đóng Simulator trước khi dọn. Giữ nguyên simulator, ứng dụng đã cài và dữ liệu của chúng; iOS tự tạo lại cache khi cần.';
  @override
  String get cleanerSmartCleanKindDeviceSymbols => 'Symbol debug thiết bị';
  @override
  String get cleanerSmartCleanKindDeviceSymbolsInfo =>
      'Symbol mà Xcode sao chép từ iPhone, iPad, Apple Watch, Apple TV hoặc Vision Pro để debug. Mỗi phiên bản hệ điều hành được xoá trọn hoặc giữ trọn; lần sau debug trên thiết bị đó, Xcode sẽ sao chép lại (mất vài phút).';
  @override
  String get cleanerOldFilesTitle => 'File tải về cũ — chỉ xem lại';
  @override
  String get cleanerOldFilesDescription =>
      'Tối đa 200 file lớn nhất trong thư mục Downloads mặc định không thay đổi ít nhất 90 ngày. Lần sửa đổi không phải lần mở gần nhất và không chứng minh file không còn dùng. Các file này không được chọn để dọn. Mở thư mục để kiểm tra.';
  @override
  String cleanerOldFilesCount(int count) => '$count file cần xem lại';
  @override
  String cleanerOldFilesModified(String date) => 'Sửa đổi lần cuối: $date';
  @override
  String cleanerNewestFileInside(String date) =>
      'File mới nhất bên trong: $date';
  @override
  String get cleanerOldFilesShowMore => 'Xem thêm file';
  @override
  String get diskCleanerReasonWindowsTemp =>
      'Do ứng dụng để lại. Xóa an toàn, không có gì phụ thuộc vào chúng.';
  @override
  String get diskCleanerReasonBrowserCache =>
      'Trình duyệt sẽ tự tạo lại. Lần đầu mở trang có thể chậm hơn một chút.';
  @override
  String get diskCleanerReasonRecycleBin =>
      'Các tệp đã xóa đang chờ được dọn sạch.';
  @override
  String get diskCleanerReasonThumbnailCache =>
      'Windows sẽ tạo lại ảnh thu nhỏ khi bạn mở thư mục lần sau.';
  @override
  String get diskCleanerReasonAppCache =>
      'Dữ liệu tạm của ứng dụng. Ứng dụng sẽ tạo lại và bạn vẫn giữ đăng nhập.';
  @override
  String get diskCleanerReasonCrashLogs =>
      'Tệp chẩn đoán từ các lần treo trước, chỉ hữu ích khi cần gỡ lỗi.';
  @override
  String get diskCleanerReasonWindowsUpdate =>
      'Bộ cài của các bản cập nhật đã được áp dụng xong.';
  @override
  String get diskCleanerReasonPrefetch =>
      'Dữ liệu tăng tốc khởi động. Windows sẽ dựng lại sau vài lần mở ứng dụng.';
  @override
  String get diskCleanerReasonDeliveryOptimization =>
      'Tệp cập nhật lưu sẵn để chia sẻ với máy khác trong mạng của bạn.';
  @override
  String get diskCleanerReasonDevCache =>
      'Bộ nhớ đệm build và gói. Công cụ của bạn sẽ tải lại hoặc dựng lại.';
  @override
  String get diskCleanerReasonGeneric =>
      'Khớp với vị trí rác đã biết và có thể xóa an toàn.';

  // Cleaner - bo loc nhanh cho cay thu muc
  @override
  String get diskCleanerPresetTooltip => 'Lọc cây thư mục';
  @override
  String get diskCleanerPresetAll => 'Tất cả';
  @override
  String get diskCleanerPresetLargeFiles => 'Tệp trên 1 GB';
  @override
  String get diskCleanerPresetLogsCaches => 'Nhật ký và bộ nhớ đệm';
  @override
  String get diskCleanerPresetInstallers => 'Bộ cài và tệp nén';

  // Cleaner - ket qua sau khi don
  @override
  String diskCleanerFreeSpaceBeforeAfter(String before, String after) =>
      'Dung lượng trống: $before → $after';
  @override
  String get diskCleanerGrowthWatchTitle => 'Đang tăng kể từ lần quét trước';
  @override
  String diskCleanerGrowthWatchLine(String path, String size) =>
      '$path  +$size';

  // Cleaner App Insights
  @override
  String get cleanerUtilitiesTitle => 'CB Agent Cleaner';
  @override
  String get cleanerUtilitiesSubtitle =>
      'Các tiện ích giúp máy tính gọn gàng và hoạt động tốt hơn';
  @override
  String get cleanerUtilitiesStorageGroup => 'Dung lượng';
  @override
  String get cleanerDiskUsageTitle => 'Dung lượng ổ đĩa';
  @override
  String get cleanerDiskUtilityDescription =>
      'Xem thư mục lớn và dọn rác đã được xác nhận an toàn';
  @override
  String get cleanerAppsTitle => 'Ứng dụng';
  @override
  String get cleanerAppsUtilityDescription =>
      'Tìm ứng dụng lớn, ít dùng và xem dữ liệu liên quan';

  // Cleaner - space usage causes (Disk usage dashboard)
  @override
  String cleanerSuggestionTitle(String id) => switch (id) {
    'downloads_leftovers' => 'Bộ cài và file nén cũ trong Downloads',
    'old_large_files' => 'File lớn lâu không dùng',
    'node_modules' => 'Thư mục node_modules',
    'hibernation_file' => 'File ngủ đông (hiberfil.sys)',
    'previous_windows' => 'Bản Windows cũ (Windows.old)',
    'wsl_disk' => 'Ổ đĩa Linux của WSL',
    'docker_data' => 'Dữ liệu Docker Desktop',
    'virtual_machine_disk' => 'Ổ đĩa máy ảo',
    'game_library' => 'Game đã cài',
    'phone_backup' => 'Bản sao lưu iPhone / iPad',
    'android_dev' => 'Android SDK và máy ảo Android',
    'ai_models' => 'Model AI đã tải',
    _ => id,
  };
  @override
  String cleanerSuggestionDetail(String id) => switch (id) {
    'downloads_leftovers' =>
      'Bộ cài, file ảnh đĩa và file nén không đụng tới hơn 30 ngày. Thường '
          'chỉ cần dùng một lần.',
    'old_large_files' =>
      'File lớn của bạn lâu rồi không có hoạt động. Cũ không có nghĩa là '
          'không cần: nếu không chắc, hãy chuyển sang ổ khác.',
    'node_modules' =>
      'Thư viện của dự án JavaScript. Xoá ở các dự án không còn làm; chạy '
          '"npm install" để cài lại.',
    'hibernation_file' =>
      'Lưu bộ nhớ cho chế độ ngủ đông và Fast Startup. Nếu không dùng ngủ '
          'đông, chạy "powercfg /h off" trong terminal quyền Admin để gỡ.',
    'previous_windows' =>
      'Được giữ lại sau khi nâng cấp Windows để có thể quay về. Xoá trong '
          'Lưu trữ > File tạm khi bản nâng cấp đã ổn định.',
    'wsl_disk' =>
      'Ổ đĩa ảo Linux không tự co lại. Xoá file bên trong Linux, chạy '
          '"wsl --shutdown", rồi thu gọn ổ đĩa.',
    'docker_data' =>
      'Image, container và build cache. Kiểm tra bằng "docker system df" '
          'rồi dọn những gì không cần.',
    'virtual_machine_disk' =>
      'Ổ đĩa của máy ảo. Xoá máy ảo không dùng trong trình quản lý máy ảo.',
    'game_library' =>
      'Gỡ game không còn chơi từ launcher của game; có thể tải lại sau.',
    'phone_backup' =>
      'Bản sao lưu thiết bị từ Apple Devices / iTunes. Xoá bản cũ trong ứng '
          'dụng đó.',
    'android_dev' =>
      'Xoá system image và máy ảo không dùng trong Android Studio.',
    'ai_models' =>
      'File model từ Ollama, LM Studio... Xoá model không dùng ngay trong '
          'công cụ đó.',
    _ => '',
  };
  @override
  String get cleanerAppsLoading => 'Đang phân tích ứng dụng đã cài...';
  @override
  String get cleanerAppsUnavailable =>
      'Thông tin ứng dụng sẽ có sau khi quét ổ đĩa hoàn tất.';
  @override
  String cleanerAppsLoadFailed(String error) =>
      'Không thể phân tích ứng dụng đã cài: $error';
  @override
  String get cleanerAppsPartialBanner =>
      'Một số thông tin ứng dụng chưa có. Quét lại để cập nhật.';
  @override
  String get cleanerAppsQuickScanHint =>
      'Tải danh sách ứng dụng mà không quét ổ đĩa. Dung lượng dùng ước tính của Windows, hoặc số đo từ lần quét Dung lượng ổ đĩa trước đó.';
  @override
  String get cleanerAppsSearchHint => 'Tìm ứng dụng';
  @override
  String get cleanerAppsFilterAll => 'Tất cả';
  @override
  String get cleanerAppsFilterAttention => 'Nên xem';
  @override
  String get cleanerAppsFilterLarge => 'Nặng';
  @override
  String get cleanerAppsFilterStale => 'Ít mở';
  @override
  String get cleanerAppsFilterCleanable => 'Dọn được';
  @override
  String get cleanerAppsSortLabel => 'Sắp xếp';
  @override
  String get cleanerAppsSortSize => 'Lớn nhất trước';
  @override
  String get cleanerAppsSortName => 'Tên';
  @override
  String get cleanerAppsSortLastOpened => 'Hoạt động cũ nhất';

  @override
  String get cleanerAppsSortInstalledNewest => 'Cài/cập nhật mới nhất';

  @override
  String get cleanerAppsLargeThresholdLabel => 'Ứng dụng lớn';
  @override
  String get cleanerAppsStaleThresholdLabel => 'Lâu chưa thấy';
  @override
  String cleanerAppsDays(int days) => '$days ngày';
  @override
  String get cleanerAppsSummaryFootprint => 'Dung lượng đã xác nhận';
  @override
  String get cleanerAppsSummaryAttention => 'Nên xem lại';
  @override
  String get cleanerAppsSummaryLarge => 'Ứng dụng lớn';
  @override
  String get cleanerAppsSummaryStale => 'Lâu chưa thấy mở';
  @override
  String get cleanerAppsSummaryCleanable => 'Cache có thể dọn';
  @override
  String cleanerAppsThresholdAtLeast(String size) => 'Từ $size trở lên';
  @override
  String cleanerAppsNotSeenForDays(int days) =>
      'Không ghi nhận lần mở trong $days ngày';
  @override
  String get cleanerAppsReviewableCache => 'Có thể xem lại an toàn';
  @override
  String cleanerAppsShowingCount(int count) => 'Đang hiển thị $count ứng dụng';
  @override
  String get cleanerAppsNoResults => 'Không có ứng dụng phù hợp bộ lọc.';
  @override
  String get cleanerAppsUnknown => 'Không rõ';
  @override
  String cleanerAppsLastOpened(String date) => 'Thấy mở gần nhất: $date';
  @override
  String cleanerAppsNotOpenedForDays(int days) => '$days ngày chưa mở';
  @override
  String get cleanerAppsUsageUnknownCompact => 'Chưa có dữ liệu mở';
  @override
  String get cleanerAppsAttentionBadge => 'Nên xem';
  @override
  String get cleanerAppsViewOptions => 'Tùy chọn hiển thị';
  @override
  String cleanerAppsUsageEvidence(String source, String confidence) =>
      '$source • $confidence';
  @override
  String cleanerAppsPossibleSize(String size) => 'Có thể thuộc app: $size';
  @override
  String cleanerAppsCleanableAmount(String size) => 'Có thể dọn: $size';
  @override
  String get cleanerAppsDetails => 'Chi tiết ứng dụng';
  @override
  String get cleanerAppsUsageEvidenceLabel => 'Bằng chứng sử dụng';
  @override
  String get cleanerAppsSelectApp =>
      'Chọn một ứng dụng để xem dung lượng lưu trữ.';
  @override
  String get cleanerAppsConfirmedFootprint => 'Đã xác nhận';
  @override
  String get cleanerAppsPossibleFootprint => 'Có thể thuộc app';
  @override
  String get cleanerAppsStorageBreakdown => 'Phân bổ dung lượng';
  @override
  String get cleanerAppsNoStorageDetails =>
      'Chưa có vị trí lưu trữ đo được cho ứng dụng này.';
  @override
  String get cleanerAppsSharedFolders =>
      'Thư mục lớn dùng chung / chưa xác định';
  @override
  String get cleanerAppsSharedFoldersDescription =>
      'Các thư mục này không được gán cho riêng một ứng dụng và không bao giờ được chọn để dọn.';
  @override
  String get cleanerAppsOpenFolder => 'Mở thư mục';
  @override
  String get cleanerAppsViewFiles => 'Xem file';
  @override
  String get cleanerAppsFilesDescription =>
      'Xem file tại các vị trí liên quan đến ứng dụng. Dữ liệu ứng dụng có thể gồm cài đặt và file cá nhân.';
  @override
  String get cleanerAppsCleanableFilesHint =>
      'Vị trí này khớp quy tắc nhận diện rác. Bấm xem dữ liệu có thể dọn để xem lại toàn bộ vị trí này trước khi dọn.';
  @override
  String get cleanerAppsDataFilesHint =>
      'Các file này chưa được xác định là rác có thể dọn. Mở thư mục để quản lý thủ công.';
  @override
  String cleanerAppsFilesLoadFailed(String error) =>
      'Không đọc được thư mục này: $error';
  @override
  String get cleanerAppsManageInWindows => 'Quản lý trong Windows';
  @override
  String get cleanerUninstallApp => 'Gỡ ứng dụng';
  @override
  String get cleanerUninstallConfirm =>
      'Trình gỡ cài đặt của ứng dụng sẽ mở. Sau khi gỡ xong, Cleaner sẽ quét các thư mục liên quan để bạn xem và chọn xóa.';
  @override
  String get cleanerUninstallReview =>
      'Đã gỡ ứng dụng. Chọn các thư mục còn lại mà bạn muốn chuyển vào Thùng rác.';
  @override
  String get cleanerUninstallDataWarning =>
      'Các thư mục này có thể chứa cài đặt, tài khoản và dữ liệu cá nhân. Hãy xem đường dẫn trước khi chọn xóa.';
  @override
  String get cleanerUninstallRunning =>
      'Đang chờ trình gỡ cài đặt. Hãy hoàn tất hoặc hủy trong cửa sổ của ứng dụng.';
  @override
  String get cleanerUninstallScanning => 'Đang quét các thư mục liên quan…';
  @override
  String get cleanerUninstallNoFiles =>
      'Không còn thư mục liên quan tại những vị trí đã quét.';
  @override
  String get cleanerUninstallPartial =>
      'Không đọc được một số vị trí. Kết quả có thể chưa đầy đủ:';
  @override
  String get cleanerUninstallFilesChanged =>
      'Ứng dụng hoặc thư mục đã thay đổi. Hãy đóng hộp thoại và quét lại trước khi xóa.';
  @override
  String get cleanerUninstallCleanupFailed =>
      'Một số thư mục chưa chuyển được vào Thùng rác. Các đường dẫn còn lại vẫn được hiển thị.';
  @override
  String get cleanerAppsReviewCleanable => 'Xem dữ liệu có thể dọn';
  @override
  String get cleanerAppsAskAgent => 'Hỏi CB Agent';
  @override
  String cleanerAppsVersion(String version) => 'Phiên bản $version';
  @override
  String cleanerAppsInstalledOrUpdated(String date) =>
      'Đã cài hoặc cập nhật: $date';
  @override
  String get cleanerAppsSourceWin32 => 'Ứng dụng Win32';
  @override
  String get cleanerAppsSourceStore => 'Ứng dụng Microsoft Store';
  @override
  String get cleanerAppsMeasurementMeasured => 'Đã đo';
  @override
  String get cleanerAppsMeasurementEstimated => 'Windows ước tính';
  @override
  String get cleanerAppsMeasurementPartial => 'Một phần';
  @override
  String get cleanerAppsMeasurementUnknown => 'Không rõ dung lượng';
  @override
  String get cleanerAppsAttributionConfirmed => 'Đã xác nhận';
  @override
  String get cleanerAppsAttributionPossible => 'Có thể thuộc app';
  @override
  String get cleanerAppsAttributionShared => 'Dùng chung';
  @override
  String get cleanerAppsUsageUserAssist => 'Lịch sử mở của Windows';
  @override
  String get cleanerAppsUsagePrefetch => 'Windows Prefetch';
  @override
  String get cleanerAppsConfidenceHigh => 'Độ tin cậy cao';
  @override
  String get cleanerAppsConfidenceMedium => 'Độ tin cậy trung bình';
  @override
  String get cleanerAppsStorageInstall => 'Thư mục cài đặt';
  @override
  String get cleanerAppsStorageLocalData => 'Dữ liệu ứng dụng cục bộ';
  @override
  String get cleanerAppsStorageRoamingData => 'Dữ liệu ứng dụng roaming';
  @override
  String get cleanerAppsStoragePackageData => 'Dữ liệu gói ứng dụng';
  @override
  String get cleanerAppsStorageProgramData => 'Dữ liệu chương trình dùng chung';
  @override
  String get cleanerAppsStorageCache => 'Bộ nhớ đệm';
  @override
  String get cleanerAppsStorageLogs => 'Nhật ký';
  @override
  String get cleanerAppsStorageShared => 'Dung lượng dùng chung';
  @override
  String get cleanerAppsStorageUnknown => 'Dung lượng khác';
  @override
  String get cleanerAppsCleanableBadge => 'Có thể dọn';

  // Cleaner - leftover app data
  @override
  String get cleanerLeftoversTitle => 'Dữ liệu ứng dụng còn sót';
  @override
  String get cleanerLeftoversUtilityDescription =>
      'Tìm thư mục còn sót lại của ứng dụng đã gỡ hoặc phiên bản cũ';
  @override
  String get cleanerLeftoversLoading =>
      'Đang đọc danh sách ứng dụng và thư mục dữ liệu...';
  @override
  String get cleanerLeftoversIntro =>
      'Các thư mục này không khớp với ứng dụng nào đang cài. Ứng dụng portable và công cụ dòng lệnh có thể không được ghi nhận là đã cài, nên hãy kiểm tra từng thư mục trước khi xoá.';
  @override
  String get cleanerLeftoversInventoryUnavailable =>
      'Không đọc được danh sách ứng dụng đã cài nên không thể xác định dữ liệu còn sót.';
  @override
  String get cleanerLeftoversPartialBanner =>
      'Danh sách ứng dụng hoặc lần quét ổ đĩa chưa đầy đủ. Một số thư mục có thể vẫn đang được dùng.';
  @override
  String get cleanerLeftoversSearchHint => 'Tìm thư mục';
  @override
  String get cleanerLeftoversInactiveLabel => 'Không thay đổi trong';
  @override
  String get cleanerLeftoversInactiveAny => 'Bất kỳ lúc nào';
  @override
  String cleanerLeftoversInactiveDays(int days) => '$days+ ngày';
  @override
  String cleanerLeftoversHiddenRecent(int count) =>
      'Đã ẩn $count thư mục mới được dùng gần đây';
  @override
  String get cleanerLeftoversEmpty => 'Không tìm thấy thư mục còn sót.';
  @override
  String cleanerLeftoversReasonOlderVersion(String app) =>
      'Phiên bản cũ của $app';
  @override
  String cleanerLeftoversLastModified(String date) => 'Thay đổi lần cuối $date';
  @override
  String get cleanerLeftoversActivityUnknown => 'Chưa rõ lần thay đổi cuối';
  @override
  String get cleanerLeftoversPartialSize => 'Đo chưa đủ';
  @override
  String get cleanerLeftoversLocationLocal => 'Local AppData';
  @override
  String get cleanerLeftoversLocationRoaming => 'Roaming AppData';
  @override
  String get cleanerLeftoversLocationLocalLow => 'LocalLow';
  @override
  String get cleanerLeftoversLocationProgramData => 'ProgramData';
  @override
  String get cleanerLeftoversLocationUserPrograms => 'Ứng dụng của người dùng';
  @override
  String get cleanerLeftoversLocationProgramFiles => 'Program Files';
  @override
  String cleanerLeftoversScanProgress(int done, int total) =>
      'Đã kiểm tra $done/$total thư mục';
  @override
  String get cleanerLeftoversConfirmWarning =>
      'Các thư mục này có thể chứa cài đặt, dữ liệu lưu game hoặc thông tin đăng nhập của ứng dụng không còn cài. Ứng dụng nào vẫn dùng chúng sẽ phải thiết lập lại từ đầu.';
  @override
  String get cleanerLeftoversScan => 'Tìm dữ liệu còn sót';
  @override
  String get cleanerLeftoversNormalScan => 'Quét thường';
  @override
  String get cleanerLeftoversDeepScan => 'Quét sâu';
  @override
  String get cleanerLeftoversDeepScanHint =>
      'Kiểm tra thêm các vị trí có tệp ứng dụng, kể cả ứng dụng portable. Quá trình này có thể lâu hơn.';
  @override
  String get cleanerLeftoversDeepScanLoading =>
      'Đang kiểm tra tệp ứng dụng và ứng dụng portable ở nhiều vị trí hơn...';
  @override
  String get cleanerLeftoversDeepScanResult =>
      'Đây là dữ liệu nghi còn sót sau khi kiểm tra thêm các vị trí của ứng dụng đã cài và ứng dụng portable. Hãy kiểm tra từng thư mục trước khi dọn dẹp.';
  @override
  String get cleanerLeftoversDeepScanPartial =>
      'Quét sâu chưa xác minh được tất cả vị trí. Hãy kiểm tra các thư mục còn lại trước khi dọn dẹp.';
  @override
  String get cleanerLeftoversDeepScanNoMatch =>
      'Không tìm thấy ứng dụng tương ứng';
  @override
  String get cleanerLeftoversDeepScanNoMatchHint =>
      'Không tìm thấy ứng dụng đã cài hoặc ứng dụng portable tương ứng tại các vị trí đã kiểm tra.';
  @override
  String cleanerLeftoversPossibleSize(String size) =>
      'Dữ liệu nghi còn sót: $size';
  @override
  String get cleanerLeftoversMeasuring => 'Đang đo các thư mục còn sót...';
  @override
  String get cleanerLeftoversStageReadingApps =>
      'Đang đọc danh sách ứng dụng đã cài...';
  @override
  String get cleanerLeftoversStageListing =>
      'Đang liệt kê các thư mục dữ liệu ứng dụng...';
  @override
  String get cleanerLeftoversStageCandidates =>
      'Đang kiểm tra thư mục còn sót có chứa chương trình không...';
  @override
  String get cleanerLeftoversStagePath =>
      'Đang kiểm tra các thư mục trong PATH (công cụ dòng lệnh)...';
  @override
  String cleanerLeftoversStageDrive(String drive) =>
      'Đang tìm ứng dụng portable trên ổ $drive...';
  @override
  String cleanerLeftoversStageDriveDetail(
    int finished,
    int drives,
    int entries,
  ) => 'Xong $finished/$drives ổ · đã xét $entries mục';
  @override
  String cleanerLeftoversReclaimable(String size) =>
      'Có thể giải phóng tối đa $size';
  @override
  String cleanerLeftoversFound(String size) => 'Đã tìm thấy $size';
  @override
  String cleanerLeftoversSelected(String size, int count) =>
      'Đã chọn $size ($count thư mục)';
  @override
  String get cleanerLeftoversTierNoApp => 'Ứng dụng đã gỡ';
  @override
  String get cleanerLeftoversTierNoAppHint =>
      'Không có ứng dụng hay nhà phát hành nào đang cài khớp với các thư mục này.';
  @override
  String get cleanerLeftoversTierOlder => 'Phiên bản cũ';
  @override
  String get cleanerLeftoversTierOlderHint =>
      'Ứng dụng này đã có phiên bản mới hơn được cài.';
  @override
  String cleanerLeftoversFolderCount(int count) => '$count thư mục';
  @override
  String cleanerLeftoversMoveTo(int count, String size, String destination) =>
      'Chuyển $count thư mục vào $destination ($size)';
  @override
  String cleanerLeftoversConfirmTitle(String destination) =>
      'Chuyển vào $destination?';
  @override
  String cleanerLeftoversConfirmBody(
    int count,
    String size,
    String destination,
  ) =>
      '$count thư mục ($size) sẽ được chuyển vào $destination. Bạn có thể khôi phục lại từ đó.';
  @override
  String cleanerLeftoversCleaned(String size, String destination) =>
      'Đã chuyển $size vào $destination. Dung lượng chỉ được giải phóng khi bạn dọn sạch nó.';
  @override
  String get cleanerLeftoversSelectAll => 'Chọn tất cả';
  @override
  String get cleanerLeftoversColumnFolder => 'Thư mục';
  @override
  String get cleanerLeftoversColumnChanged => 'Thay đổi lần cuối';
  @override
  String get cleanerLeftoversColumnSize => 'Dung lượng';
  @override
  String cleanerLeftoversDaysAgo(int days) => '$days ngày trước';
  @override
  String cleanerLeftoversNewestFile(String path) =>
      'File mới nhất bên trong: $path';
  @override
  String get cleanerLeftoversChangedInFolder =>
      'Thay đổi ở chính thư mục, ví dụ một file bị xóa hoặc đổi tên';

  @override
  String get aiThinking0 => 'Đang suy nghĩ...';
  @override
  String get aiThinking1 => 'Đang phân tích...';
  @override
  String get aiThinking2 => 'Đang tìm kiếm...';
  @override
  String get aiThinking3 => 'Đang tạo phản hồi...';
  @override
  String get aiWaitingApproval => 'Đang chờ bạn phê duyệt...';
  @override
  String aiRunningTool(String toolName) => 'Đang chạy $toolName...';

  // Local AI Advisor
  @override
  String get localAiAdvisor => 'Trợ lý AI nội bộ';
  @override
  String get localAiAdvisorDescription =>
      'Gợi ý dọn dẹp trên thiết bị với mô hình Gemma 4 của bạn';
  @override
  String get huggingFaceToken => 'Token Hugging Face';
  @override
  String get huggingFaceTokenHint =>
      'Tùy chọn: Cho mô hình riêng tư hoặc truy cập catalog mở rộng';
  @override
  String get pasteToken => 'Dán Token';
  @override
  String get tokenSaved => 'Token đã lưu an toàn';
  @override
  String get clearToken => 'Xóa Token';
  @override
  String get browseModels => 'Duyệt mô hình';
  @override
  String get installedModels => 'Mô hình đã cài đặt';
  @override
  String get noModelsInstalled => 'Chưa cài đặt mô hình nào';
  @override
  String get installModel => 'Cài đặt';
  @override
  String get uninstallModel => 'Gỡ cài đặt';
  @override
  String get selectActiveModel => 'Đặt làm mặc định';
  @override
  String get modelInstalling => 'Đang cài đặt mô hình...';
  @override
  String get modelInstalled => 'Đã cài đặt mô hình thành công';
  @override
  String get modelUninstalled => 'Đã gỡ cài đặt mô hình';
  @override
  String get downloadProgress => 'Tiến trình tải xuống';
  @override
  String get noTokenSet => 'Chưa đặt token';
  @override
  String get setTokenFirst => 'Đặt token Hugging Face trước';
  @override
  String get openLocation => 'Mở vị trí';
  @override
  String get localAiIncompatibleArtifact =>
      'Tệp mô hình này không tương thích với trò chuyện trên thiết bị. Cài đặt lại phiên bản LiteRT-LM để bật trò chuyện cục bộ.';
  @override
  String get localAiReinstallCompatible => 'Cài đặt lại mô hình tương thích';
  @override
  String get localAiContextWindow => 'Cửa sổ ngữ cảnh';
  @override
  String get localAiContextWindowHint =>
      'Số token tối đa mỗi lượt trò chuyện (câu hỏi + trả lời). Giá trị cao xử lý được tệp lớn và hội thoại dài hơn nhưng tốn nhiều bộ nhớ hơn.';
  @override
  String get localAiTokensSuffix => 'token';
  @override
  String get localAiInvalidTokenCount => 'Vui lòng nhập số hợp lệ';
  @override
  String get localAiModelStorage => 'Nơi lưu model';
  @override
  String get localAiModelStorageHint =>
      'Model tải về được lưu vào thư mục này. Khi đổi thư mục, các model đã cài sẽ được di chuyển sang.';
  @override
  String get localAiModelStorageReset => 'Dùng vị trí mặc định';
  @override
  String get localAiModelStorageNotWritable =>
      'Không thể lưu model vào thư mục này';
  @override
  String get localAiMovingModels => 'Đang di chuyển model';
  @override
  String get localAiModelsMoved => 'Đã di chuyển model';
  @override
  String get localAiMoveModelsFailed => 'Không thể di chuyển model';
  @override
  String get aiReasoning => 'Suy nghĩ';

  @override
  String get sshLocalConfig => 'Từ ~/.ssh/config';
  @override
  String get sshLocalConfigHint =>
      'Chọn máy chủ có sẵn để tự điền thông tin kết nối.';
  @override
  String get sshNoLocalConfig =>
      'Chưa có máy chủ trong ~/.ssh/config. Nhập máy chủ bên dưới.';
  @override
  String get sshLocalKeys => 'Key trên máy này';
  @override
  String get sshLocalKeysHint =>
      'Tìm thấy trong ~/.ssh. Chọn key để nhập vào kho bảo mật.';
  @override
  String get sshChooseKeyFile => 'Chọn file key';
  @override
  String get sshPasteKey => 'Dán private key';
  @override
  String get sshPassphraseHint =>
      'Chỉ cần nhập nếu private key được mã hóa bằng mật khẩu.';
  @override
  String get sshImportHint =>
      'Chọn file trên máy hoặc dán private key OpenSSH / PEM.';
  @override
  String get sshGenerateHint =>
      'Tạo key Ed25519. Sao chép public key lên máy chủ sau khi lưu.';
  @override
  String get sshKeyImportFailed =>
      'Không thể lưu key. Kiểm tra file, định dạng và mật khẩu của key rồi thử lại.';
  @override
  String get sshConnectionDetails => 'Thông tin kết nối';
  @override
  String get sshLocalKeyPending =>
      'Key trên máy sẽ được nhập khi bạn lưu hoặc kết nối.';
  @override
  String get sshConfigUnsupported =>
      'Máy chủ này dùng proxy hoặc chứng chỉ SSH chưa được hỗ trợ. Kiểm tra cấu hình trước khi kết nối.';
  @override
  String get sshDiscoveryIncomplete =>
      'Một số cấu hình SSH không tải được (file không đọc được hoặc quy tắc Match). Hãy kiểm tra thông tin đã điền.';

  // App updates
  @override
  String get checkForUpdates => 'Kiểm tra cập nhật';
  @override
  String get updateChecking => 'Đang kiểm tra cập nhật…';
  @override
  String get updateUpToDate => 'Bạn đang dùng phiên bản mới nhất';
  @override
  String get updateAvailableTitle => 'Có bản cập nhật mới';
  @override
  String get updateAvailableGeneric => 'Đã có phiên bản mới';
  @override
  String get updateDownload => 'Tải xuống';
  @override
  String get updateDownloading => 'Đang tải bản cập nhật…';
  @override
  String get updateStoreDownloading => 'Cửa hàng đang tải bản cập nhật…';
  @override
  String get updateReadyTitle => 'Bản cập nhật đã sẵn sàng';
  @override
  String get updateReadyMessage =>
      'Ứng dụng sẽ đóng để cài đặt bản cập nhật rồi tự mở lại. Hãy lưu công việc trước khi tiếp tục.';
  @override
  String get updateAdminHint => 'Windows sẽ yêu cầu quyền quản trị viên.';
  @override
  String get updateInstallNow => 'Cài đặt và khởi động lại';
  @override
  String get updateLater => 'Để sau';
  @override
  String get updateInstalling => 'Đang cài đặt bản cập nhật…';
  @override
  String get updateFailed => 'Cập nhật thất bại';
  @override
  String get updateRetry => 'Thử lại';
  @override
  String get updateReleaseNotes => 'Có gì mới';
  @override
  String get updateAction => 'Cập nhật';
  @override
  String updateAvailableVersion(String version) => 'Đã có phiên bản $version';
  @override
  String updateCurrentVersion(String version) => 'Phiên bản hiện tại: $version';
  @override
  String get updateStatusSection => 'Cập nhật ứng dụng';
  @override
  String get updateSectionFeatures => 'Tính năng mới';
  @override
  String get updateSectionFixes => 'Sửa lỗi';
  @override
  String get updateSectionImprovements => 'Cải thiện';
  @override
  String get updateMinorChanges => 'Sửa lỗi nhỏ và cải thiện độ ổn định.';
  @override
  String get updateBackgroundHint =>
      'Bản cập nhật tải trong nền, bạn có thể đóng cửa sổ này và theo dõi ở chuông thông báo.';

  // Hardcoded-string cleanup
  @override
  String get chooseLocation => 'Chọn vị trí';
  @override
  String get navigationHistoryLabel => 'Lịch sử điều hướng';
  @override
  String get selectCommonTagsToRemove => 'Chọn thẻ chung để xóa:';
  @override
  String get streamCreateFailed =>
      'Không thể tạo stream cho file này. Vui lòng kiểm tra kết nối mạng và thử lại.';
  @override
  String errorOpeningVideo(String error) => 'Lỗi mở video: $error';
  @override
  String unexpectedFileOpenError(String error) =>
      'Lỗi không mong muốn khi mở file: $error';
  @override
  String get enterPath => 'Nhập đường dẫn...';
  @override
  String get clearCompleted => 'Xóa mục đã hoàn tất';
  @override
  String get running => 'Đang chạy';
  @override
  String get notifications => 'Thông báo';
  @override
  String get dismiss => 'Bỏ qua';
  @override
  String get openFileLocation => 'Mở vị trí tệp';
  @override
  String get minimize => 'Thu nhỏ';
  @override
  String get maximize => 'Phóng to';
  @override
  String get tabInactiveTooltip =>
      'Không hoạt động (tự động tạm dừng sau 60 phút)';
  @override
  String get closeSplitView => 'Đóng chế độ chia đôi';
  @override
  String get nothingToShow => 'Không có gì để hiển thị';
  @override
  String get albumNotFound => 'Không tìm thấy album';
  @override
  String get invalidAlbumId => 'ID album không hợp lệ';
  @override
  String get videoLibraryNotFound => 'Không tìm thấy thư viện video';
  @override
  String get invalidVideoLibraryId => 'ID thư viện video không hợp lệ';
  @override
  String get vpAdvancedControls => 'Điều khiển nâng cao';
  @override
  String get vpAudioTracks => 'Rãnh âm thanh';
  @override
  String get vpAudioTracksStub =>
      'Tính năng chọn rãnh âm thanh sẽ được thêm vào đây.';
  @override
  String get vpSubtitles => 'Phụ đề';
  @override
  String get vpPlaybackSpeed => 'Tốc độ phát';
  @override
  String vpPlaybackSpeedValue(String speed) => 'Tốc độ phát (${speed}x)';
  @override
  String get vpPictureInPicture => 'Hình trong hình';
  @override
  String get vpExitPip => 'Thoát PiP';
  @override
  String get vpVideoFilters => 'Bộ lọc video';
  @override
  String get vpVrMode => 'Chế độ VR';
  @override
  String get vpVrModeActive => 'Chế độ VR (Đang bật)';
  @override
  String get vpVrResetView => 'Đặt lại góc nhìn VR';
  @override
  String get vpVrDragHint => 'Kéo để xoay góc nhìn · Cuộn chuột để chỉnh FOV';
  @override
  String get questPlayInVr => 'Phát trong VR';
  @override
  String get questOpenInHeadset => 'Mở trong kính';
  @override
  String get questVrLayout => 'Bố cục video';
  @override
  String get questVrFlat2d => 'Màn hình phẳng (2D)';
  @override
  String get questVrFlatSbs => 'Màn hình 3D, cạnh nhau (SBS)';
  @override
  String get questVrFlatTb => 'Màn hình 3D, trên-dưới (OU)';
  @override
  String get questVrControlsHint =>
      'A/X phát/tạm dừng · Cần analog để tua · Nhấn cần analog để đổi chế độ 3D · B/Y để quay lại đây';
  @override
  String get questVrUnsupportedSource =>
      'Chế độ VR chỉ phát được tệp lưu trên kính';
  @override
  String get questVrLaunchFailed => 'Không mở được trình phát VR';
  @override
  String get linkVrHint =>
      'Quest Link / Air Link · Grip mở Cài đặt VR · Giữ cò trên tay nắm để kéo bảng · CC đổi phụ đề · A/X phát hoặc tạm dừng · Cần ←/→ tua, ↑/↓ âm lượng · B quay lại · Y dừng';
  @override
  String get linkVrWaiting =>
      'Đang chờ kính. Hãy đeo Quest và vào Quest Link hoặc Air Link.';
  @override
  String get linkVrPlaying =>
      'Cò mở thanh phát · Grip mở Cài đặt VR · A/X phát hoặc tạm dừng · B quay lại · Y dừng. Trên PC dùng Space, ←/→, Esc.';
  @override
  String get linkVrNoRuntime =>
      'Không tìm thấy runtime PC VR. Hãy cài Meta Horizon Link và đặt nó làm OpenXR runtime.';
  @override
  String get linkVrNoHeadset =>
      'Kính chưa kết nối. Hãy vào Quest Link hoặc Air Link rồi thử lại.';
  @override
  String get linkVrVideoFailed => 'Không mở được video này trong VR';
  @override
  String get linkVrStartFailed => 'Không bật được chế độ VR';
  @override
  String get linkVrMode => 'Hiện CB File Hub trong kính VR (Quest Link)';
  @override
  String get linkVrModeStop => 'Thoát chế độ VR';
  @override
  String get linkVrSettings => 'Cài đặt VR';
  @override
  String get linkVrEnvironment => 'Không gian';
  @override
  String get linkVrSurroundingsPicker => 'Chọn không gian';
  @override
  String get linkVrEnvNone => 'Đen';
  @override
  String get linkVrEnvCinema => 'Rạp phim';
  @override
  String get linkVrEnvSpace => 'Đêm đầy sao';
  @override
  String get linkVrEnvSunset => 'Hồ hoàng hôn';
  @override
  String get linkVrEnvStudio => 'Phòng loft';
  @override
  String get linkVrEnvAurora => 'Hồ tuyết';
  @override
  String get linkVrEnvCity => 'Thành phố đêm';
  @override
  String get linkVrEnvBeach => 'Bãi biển';
  @override
  String get linkVrEnvLight => 'Sáng';
  @override
  String get linkVrEnvPassthrough => 'Passthrough (phòng thật)';
  @override
  String get linkVrPassthroughUnavailable =>
      'Passthrough chưa dùng được nên nền vẫn màu đen. Nếu dùng Quest Link, hãy bật passthrough trong ứng dụng Meta Horizon Link trên PC này (Settings > Developer), rồi vào lại chế độ VR.';
  @override
  String get linkVrRecenter => 'Căn giữa lại';
  @override
  String get linkVrMenu => 'Menu VR';
  @override
  String get linkVrMenuHint =>
      'Nút menu tay trái: mở hoặc đóng menu này · giữ nút: căn giữa lại';
  @override
  String get linkVrMenuOpenInHeadset => 'Menu trong kính';
  @override
  String get linkVrBrowseScreen => 'Màn hình duyệt file';
  @override
  String get linkVrVideoScreen => 'Màn hình video';
  @override
  String get linkVrScreenSize => 'Kích thước';
  @override
  String get linkVrScreenDistance => 'Khoảng cách';
  @override
  String get linkVrScreenHeight => 'Độ cao';
  @override
  String get linkVrScreenCurved => 'Màn hình cong';
  @override
  String get linkVrScreenReset => 'Đặt lại';
  @override
  String get linkVrScreenHint =>
      'Trong kính: bóp giữ cò trên thanh dưới màn hình rồi kéo tay về hoặc đẩy ra để đưa màn hình lại gần/ra xa, chĩa lên/xuống để nâng/hạ. Kéo góc màn hình để đổi kích thước. Cần analog của tay kia cũng đổi kích thước (trái/phải) và dời gần/xa (lên/xuống). Nút menu (☰) để căn giữa lại. Nút A/X mở file hoặc thư mục đang trỏ vào.';
  @override
  String get linkVrShape => 'Dạng hiển thị';
  @override
  String get linkVrShapeFlat => 'Phẳng';
  @override
  String get linkVr3d => '3D';
  @override
  String get linkVr3dOff => 'Tắt';
  @override
  String get linkVr3dSideBySide => 'Cạnh nhau (SBS)';
  @override
  String get linkVr3dTopBottom => 'Trên / dưới (TB)';
  @override
  String get linkVrSwapEyes => 'Đổi mắt trái/phải';
  @override
  String get linkVr3dFrame => 'Khung 3D';
  @override
  String get linkVrAuto => 'Tự động';
  @override
  String get linkVr3dHalf => 'Nửa (Half)';
  @override
  String get linkVr3dFull => 'Đầy đủ (Full)';
  @override
  String get linkVrAspect => 'Tỉ lệ khung hình';
  @override
  String get linkVrBackToFiles => 'Quay lại duyệt file';
  @override
  String get linkVrRemoteTitle => 'Đang phát trong kính';
  @override
  String get linkVrRemoteHint =>
      'Grip hoặc Cài đặt VR mở bảng này · Giữ cò trên tay nắm dưới bảng để di chuyển · Trỏ vào bảng và dùng cần để cuộn · B quay lại · Y dừng video';
  @override
  String get linkVrFollowCaptions => 'Phụ đề theo hướng nhìn';
  @override
  String get vpSleepTimer => 'Hẹn giờ tắt';
  @override
  String get vpSleepTimerActive => 'Hẹn giờ tắt (Đang bật)';
  @override
  String get vpVideoSettings => 'Cài đặt video';
  @override
  String get vpPerformanceOverlay => 'Hiện thông số hiệu năng';
  @override
  String get vpAsrModel => 'Nhận dạng';
  @override
  String get vpMtModel => 'Dịch';
  @override
  String get vpOnGpu => 'Đã nạp lên GPU';
  @override
  String get vpLayerCount => 'lớp';
  @override
  String get vpEncoder => 'Mã hóa âm thanh';
  @override
  String get vpCpuFallback => 'CPU dự phòng';
  @override
  String get vpWarmingGpu => 'CPU · GPU đang khởi động';
  @override
  String get vpNotLoaded => 'Chưa nạp';
  @override
  String get vpLoadingModel => 'Đang nạp…';
  @override
  String get vpDeviceUnknown => 'Đã nạp · chưa rõ thiết bị';
  @override
  String get vpPerformanceHint =>
      'Xem FPS, CPU, RAM và model phụ đề nào đã nạp lên GPU.';
  @override
  String get vpReset => 'Đặt lại';
  @override
  String get vpResetToDefault => 'Đặt lại mặc định';
  @override
  String get vpOff => 'Tắt';
  @override
  String vpHoursOption(int hours) => '$hours giờ';
  @override
  String vpMinutesOption(int minutes) => '$minutes phút';
  @override
  String get vpBrightness => 'Độ sáng';
  @override
  String get vpContrast => 'Độ tương phản';
  @override
  String get vpSaturation => 'Độ bão hòa';
  @override
  String get vpStreamSpeed => 'Tốc độ luồng';
  @override
  String get vpBufferInfo => 'Thông tin bộ đệm';
  @override
  String get vpRewind10 => 'Tua lại 10 giây';
  @override
  String get vpForward10 => 'Tua tới 10 giây';
  @override
  String get vpCodec => 'Codec:';
  @override
  String get vpAuto => 'Tự động';
  @override
  String get vpScaleMode => 'Chế độ co giãn video:';
  @override
  String get vpScaleContain => 'Vừa cửa sổ (giữ tỉ lệ, không cắt)';
  @override
  String get vpScaleCover => 'Phủ kín (lấp đầy và cắt)';
  @override
  String get vpScaleFill => 'Lấp đầy (kéo giãn)';
  @override
  String get vpScaleFitWidth => 'Vừa chiều rộng';
  @override
  String get vpScaleFitHeight => 'Vừa chiều cao';
  @override
  String get vpScaleNone => 'Không (kích thước gốc)';
  @override
  String get vpScaleDown => 'Thu nhỏ';
  @override
  String get vpAudioDecoder => 'Bộ giải mã âm thanh:';
  @override
  String get vpSoftware => 'Phần mềm';
  @override
  String get vpHardware => 'Phần cứng';
  @override
  String vpBufferSize(int mb) => 'Kích thước bộ đệm: ${mb}MB';
  @override
  String vpNetworkTimeout(int seconds) => 'Thời gian chờ mạng: ${seconds}s';
  @override
  String get vpSubtitleEncoding => 'Mã hóa phụ đề:';
  @override
  String get vpOutputFormat => 'Định dạng đầu ra video:';
  @override
  String get remove => 'Gỡ bỏ';
  @override
  String get cancelSelection => 'Hủy chọn';
  @override
  String get deselectAll => 'Bỏ chọn tất cả';
  @override
  String albumRemoveImagesTitle(int count) => 'Gỡ $count ảnh?';
  @override
  String get albumRemoveImagesBody =>
      'Gỡ các ảnh đã chọn khỏi album này? Tệp gốc sẽ không bị xóa.';
  @override
  String get albumNever => 'Chưa bao giờ';
  @override
  String albumSmartStatus(int rules, int sources, String last) =>
      '$rules quy tắc • $sources nguồn • Lần cuối: $last';
  @override
  String get albumScanningFiles => 'Đang quét tệp...';
  @override
  String albumAddingFiles(int current, int total) =>
      'Đang thêm tệp... ($current/$total)';
  @override
  String get albumCompleted => 'Hoàn tất!';
  @override
  String get albumScanning => 'Đang quét...';
  @override
  String get albumNoScanLocations => 'Chưa cấu hình vị trí quét';
  @override
  String albumScanningFound(int count) => 'Đang quét... tìm thấy $count';
  @override
  String albumCompletedFound(int count) => 'Hoàn tất! Tìm thấy $count tệp';
  @override
  String get albumCanceled => 'Đã hủy';
  @override
  String get albumScanLocations => 'Vị trí quét';
  @override
  String get albumNoLocationsSelected =>
      'Chưa chọn vị trí nào. Hãy thêm thư mục để quét cho album này.';
  @override
  String get albumAddFolder => 'Thêm thư mục';
  @override
  String get albumEditAlbum => 'Sửa album';
  @override
  String get albumManageRules => 'Quản lý quy tắc';
  @override
  String get albumShuffle => 'Xáo trộn';
  @override
  String get albumUnshuffle => 'Bỏ xáo trộn';
  @override
  String get albumAddImagesTooltip => 'Thêm ảnh';
  @override
  String get albumRemoveFromAlbum => 'Gỡ khỏi album';
  @override
  String get albumMoveSelectedToTrash => 'Chuyển các tệp đã chọn vào Thùng rác';
  @override
  String albumSearchImagesIn(String name) => 'Tìm ảnh trong $name';
  @override
  String get albumSmartLabel => 'Album thông minh (động theo quy tắc)';
  @override
  String get albumSources => 'Nguồn';
  @override
  String get albumRescan => 'Quét lại';
  @override
  String get albumRules => 'Quy tắc';
  @override
  String get albumNoImages => 'Album này chưa có ảnh';
  @override
  String get albumNoImagesMatch => 'Không có ảnh nào khớp với tìm kiếm';
  @override
  String get albumAddImagesHint => 'Thêm ảnh để bắt đầu xây dựng album';
  @override
  String get albumAddImages => 'Thêm ảnh';
  @override
  String albumDeleteOneConfirm(String name) =>
      'Bạn có chắc muốn xóa album "$name"? Hành động này không thể hoàn tác.';
  @override
  String albumDeleteManyConfirm(int count) =>
      'Bạn có chắc muốn xóa $count album? Hành động này không thể hoàn tác.';
  @override
  String get albumDeletedOne => 'Đã xóa album thành công';
  @override
  String albumDeletedMany(int count) => 'Đã xóa $count album thành công';
  @override
  String albumDeleteFailedCount(int count) => 'Không thể xóa $count album';
  @override
  String albumImageCount(int count) => '$count ảnh';
  @override
  String get albumColumnPrivacy => 'Riêng tư';
  @override
  String get albumPublic => 'Công khai';
  @override
  String albumSourceCount(int count) => '$count nguồn';
  @override
  String get albumSourceSettings => 'Cài đặt nguồn';
  @override
  String get albumEditAlbumLower => 'Sửa album';
  @override
  String get albumSetCover => 'Đặt ảnh bìa…';
  @override
  String get albumRandomCover => 'Ảnh bìa ngẫu nhiên';
  @override
  String get albumOptions => 'Tùy chọn album';
  @override
  String get albumSearchSources => 'Tìm nguồn ảnh';
  @override
  String get albumSearchAlbums => 'Tìm album';
  @override
  String get albumNoMatchingResults => 'Không có kết quả phù hợp';
  @override
  String get albumNoSourcesYet => 'Chưa có nguồn ảnh nào';
  @override
  String get albumNoAlbumsYet => 'Chưa có album nào';
  @override
  String get albumAddSourceHint =>
      'Thêm nguồn để duyệt ảnh từ các thư mục của nó';
  @override
  String get albumCreateFirstHint =>
      'Tạo album đầu tiên để sắp xếp ảnh của bạn';
  @override
  String get albumCreateImageSource => 'Tạo nguồn ảnh';
  @override
  String get albumCreateAlbum => 'Tạo album';
  @override
  String get albumBadgeSource => 'Nguồn';
  @override
  String get albumNoImagesForCover => 'Không có ảnh nào để chọn làm ảnh bìa';
  @override
  String get albumChooseCover => 'Chọn ảnh bìa';
  @override
  String get ruleDeleteTitle => 'Xóa quy tắc';
  @override
  String ruleDeleteConfirm(String name) =>
      'Bạn có chắc muốn xóa quy tắc "$name"?';
  @override
  String get ruleCreateNew => 'Tạo quy tắc mới';
  @override
  String get ruleEmptyTitle => 'Quy tắc album tự động';
  @override
  String get ruleEmptyBody =>
      'Tự động sắp xếp ảnh bằng cách tạo quy tắc\nkhớp với mẫu tên tệp';
  @override
  String get ruleCreateFirst => 'Tạo quy tắc đầu tiên';
  @override
  String get ruleExScreenshots => 'Ảnh chụp màn hình';
  @override
  String get ruleExScreenshotsDesc =>
      'Tệp chứa "screenshot" → album Ảnh chụp màn hình';
  @override
  String get ruleExCamera => 'Ảnh từ máy ảnh';
  @override
  String get ruleExCameraDesc => 'Tệp bắt đầu bằng "IMG_" → album Máy ảnh';
  @override
  String get ruleExEdited => 'Ảnh đã chỉnh sửa';
  @override
  String get ruleExEditedDesc =>
      'Tệp kết thúc bằng "_edited" → album Đã chỉnh sửa';
  @override
  String get rulePopularExamples => 'Ví dụ quy tắc phổ biến';
  @override
  String ruleAlbumLabel(String name) => 'Album: $name';
  @override
  String ruleConditionLabel(String name) => 'Điều kiện: $name';
  @override
  String rulePatternLabel(String pattern) => 'Mẫu: "$pattern"';
  @override
  String get ruleMatches => 'Số khớp';
  @override
  String get ruleLastTriggered => 'Kích hoạt gần nhất';
  @override
  String ruleDaysAgo(int n) => '$n ngày trước';
  @override
  String ruleHoursAgo(int n) => '$n giờ trước';
  @override
  String ruleMinutesAgo(int n) => '$n phút trước';
  @override
  String get ruleJustNow => 'Vừa xong';
  @override
  String get ruleCreateAutoRule => 'Tạo quy tắc tự động';
  @override
  String get ruleCreate => 'Tạo quy tắc';
  @override
  String get ruleQuickTemplates => 'Mẫu nhanh';
  @override
  String get ruleQuickTemplatesHint => 'Chọn một mẫu có sẵn để bắt đầu nhanh';
  @override
  String get ruleExamples => 'Ví dụ:';
  @override
  String get ruleCustom => 'Quy tắc tùy chỉnh';
  @override
  String get ruleName => 'Tên quy tắc';
  @override
  String get ruleNameHint =>
      'VD: Ảnh chụp màn hình vào album Ảnh chụp màn hình';
  @override
  String get ruleTargetAlbum => 'Album đích';
  @override
  String get ruleCondition => 'Điều kiện';
  @override
  String get rulePattern => 'Mẫu';
  @override
  String get rulePreview => 'Xem trước';
  @override
  String get rulePreviewHint => 'Xem những tệp nào sẽ khớp với quy tắc';
  @override
  String get rulePreviewUpdatedHint =>
      'Xem những tệp nào sẽ khớp với quy tắc đã cập nhật';
  @override
  String get ruleTestResults => 'Kết quả kiểm tra:';
  @override
  String get ruleCondContains => 'Chứa';
  @override
  String get ruleCondStartsWith => 'Bắt đầu bằng';
  @override
  String get ruleCondEndsWith => 'Kết thúc bằng';
  @override
  String get ruleCondEquals => 'Bằng';
  @override
  String get ruleCondRegex => 'Mẫu regex';
  @override
  String get ruleHintContains => 'VD: screenshot';
  @override
  String get ruleHintStartsWith => 'VD: IMG_';
  @override
  String get ruleHintEndsWith => 'VD: _edited';
  @override
  String get ruleHintEquals => 'VD: photo';
  @override
  String get ruleHintRegex => r'VD: ^IMG_\d{4}$';
  @override
  String get ruleEditAutoRule => 'Sửa quy tắc tự động';
  @override
  String get ruleSaveChanges => 'Lưu thay đổi';
  @override
  String get ruleDetails => 'Chi tiết quy tắc';
  @override
  String errorWithDetail(String error) => 'Lỗi: $error';
  @override
  String get albumSelectingFiles => 'Đang chọn tệp...';
  @override
  String get albumAddingSelectedFiles => 'Đang thêm các tệp đã chọn...';
  @override
  String get albumAddTo => 'Thêm vào album';
  @override
  String get albumAddFromFolder => 'Thêm từ thư mục';
  @override
  String get albumAddFromFolderDesc => 'Thêm tất cả ảnh từ thư mục đã chọn';
  @override
  String get albumAddSelectedPhotos => 'Thêm ảnh đã chọn';
  @override
  String get albumAddSelectedPhotosDesc => 'Chọn các tệp ảnh cụ thể để thêm';
  @override
  String get albumColorOptional => 'Màu album (Tùy chọn)';
  @override
  String get albumEditTitle => 'Sửa album';
  @override
  String get albumCreateTitle => 'Tạo album mới';
  @override
  String get albumNameRequiredLabel => 'Tên album *';
  @override
  String get albumNameHint => 'Nhập tên album';
  @override
  String get albumNameRequired => 'Cần nhập tên album';
  @override
  String get albumNameTooLong => 'Tên album tối đa 50 ký tự';
  @override
  String get albumDescriptionLabel => 'Mô tả (Tùy chọn)';
  @override
  String get albumDescriptionHint => 'Nhập mô tả album';
  @override
  String get albumDescriptionTooLong => 'Mô tả tối đa 200 ký tự';
  @override
  String get albumDynamicSmart => 'Album động (thông minh)';
  @override
  String get albumDynamicSmartDesc =>
      'Nội dung được xác định bởi Quy tắc tự động. Không lưu tệp một cách cố định.';
  @override
  String get albumAddingFilesToAlbum => 'Đang thêm tệp vào album...';
  @override
  String get albumSearchAndSelect => 'Tìm và chọn ảnh';
  @override
  String get albumSearchForImages => 'Tìm ảnh...';
  @override
  String albumSelectedOfTotal(int selected, int total) =>
      'Đã chọn $selected / $total';
  @override
  String get albumDeselectAllCaps => 'Bỏ chọn tất cả';
  @override
  String get albumLoadingImages => 'Đang tải ảnh...';
  @override
  String get albumNoImagesFound => 'Không tìm thấy ảnh';
  @override
  String get albumTryDifferentSearch => 'Thử một từ khóa khác';
  @override
  String albumAddNImages(int count) => 'Thêm $count ảnh';
  @override
  String get albumAddFolderToAlbum => 'Thêm thư mục vào album';
  @override
  String get albumAddAllFromFolder =>
      'Thêm tất cả ảnh từ thư mục này vào album?';
  @override
  String albumFolderName(String name) => 'Thư mục: $name';
  @override
  String get albumIncludeSubfolders => 'Bao gồm ảnh từ thư mục con';
  @override
  String get albumAddFolderButton => 'Thêm thư mục';
  @override
  String get albumAddingFolder => 'Đang thêm thư mục vào album...';
  @override
  String albumImagesCountShort(int count) => '$count ảnh';
  @override
  String get albumNoImagesShort => 'Không có ảnh';
  @override
  String get albumCounting => 'Đang đếm...';
  @override
  String get albumGoUp => 'Lên một cấp';
  @override
  String get albumSelectFolderTitle => 'Chọn thư mục';
  @override
  String get albumNoFoldersFound => 'Không tìm thấy thư mục';
  @override
  String albumCurrentFolder(String name) => 'Hiện tại: $name';
  @override
  String get albumAddThisFolder => 'Thêm thư mục này';
  @override
  String ivShareFailed(String error) => 'Không thể chia sẻ ảnh: $error';
  @override
  String get ivPrintSent => 'Đã gửi ảnh tới máy in';
  @override
  String get ivPrintFailed => 'Không thể bắt đầu in ảnh này';
  @override
  String get ivDisplayFailed => 'Không thể hiển thị ảnh';
  @override
  String get ivNoImages => 'Không có ảnh để hiển thị';
  @override
  String get previous => 'Trước';
  @override
  String get next => 'Tiếp';
  @override
  String get ivInfo => 'Thông tin (I)';
  @override
  String get ivMore => 'Thêm';
  @override
  String get ivZoomOut => 'Thu nhỏ';
  @override
  String get ivZoomIn => 'Phóng to';
  @override
  String get ivRotateLeft => 'Xoay trái';
  @override
  String get ivRotateRight => 'Xoay phải';
  @override
  String get ivEditImage => 'Chỉnh sửa ảnh';
  @override
  String get ivPauseSlideshow => 'Tạm dừng trình chiếu';
  @override
  String get ivPlaySlideshow => 'Phát trình chiếu';
  @override
  String get ivExitFullscreen => 'Thoát toàn màn hình';
  @override
  String get ivFullscreen => 'Toàn màn hình';
  @override
  String get ivPrint => 'In (Ctrl+P)';
  @override
  String get ivResetZoom => 'Đặt lại thu phóng (0)';
  @override
  String get ivCopyPath => 'Sao chép đường dẫn tệp';
  @override
  String get ivHideThumbnails => 'Ẩn ảnh thu nhỏ';
  @override
  String get ivShowThumbnails => 'Hiện ảnh thu nhỏ';
  @override
  String get edDiscardTitle => 'Hủy các thay đổi?';
  @override
  String get edDiscardBody => 'Các chỉnh sửa của bạn chưa được lưu.';
  @override
  String get edDiscard => 'Hủy bỏ';
  @override
  String get edSaveDialogTitle => 'Lưu bản sao đã chỉnh sửa';
  @override
  String get edSavedCopy => 'Đã lưu bản sao đã chỉnh sửa';
  @override
  String edSaveFailed(String error) => 'Không thể lưu ảnh: $error';
  @override
  String edEraseFailed(String error) => 'Không thể xóa vùng chọn: $error';
  @override
  String get edAddText => 'Thêm văn bản';
  @override
  String get edTypeSomething => 'Nhập nội dung';
  @override
  String get add => 'Thêm';
  @override
  String get edCloseEditor => 'Đóng trình chỉnh sửa (Esc)';
  @override
  String get edTitle => 'Chỉnh sửa';
  @override
  String get edUndo => 'Hoàn tác (Ctrl+Z)';
  @override
  String get edRedo => 'Làm lại (Ctrl+Y)';
  @override
  String get edHoldToCompare => 'Giữ để so sánh';
  @override
  String get edSaving => 'Đang lưu...';
  @override
  String get edSaveCopy => 'Lưu bản sao';
  @override
  String get edToolCrop => 'Cắt';
  @override
  String get edToolAdjust => 'Điều chỉnh';
  @override
  String get edToolFilters => 'Bộ lọc';
  @override
  String get edToolMarkup => 'Chú thích';
  @override
  String get edToolErase => 'Xóa vật thể';
  @override
  String get edAspectRatio => 'Tỉ lệ khung hình';
  @override
  String get edAspectFree => 'Tự do';
  @override
  String get edAspectOriginal => 'Gốc';
  @override
  String get edRotateFlip => 'Xoay và lật';
  @override
  String get edFlipHorizontal => 'Lật ngang';
  @override
  String get edFlipVertical => 'Lật dọc';
  @override
  String get edLightColour => 'Ánh sáng và màu sắc';
  @override
  String get edExposure => 'Độ phơi sáng';
  @override
  String get edWarmth => 'Độ ấm';
  @override
  String get edTint => 'Sắc thái';
  @override
  String get edVignette => 'Làm tối viền';
  @override
  String get edStrength => 'Cường độ';
  @override
  String get edFilterVivid => 'Rực rỡ';
  @override
  String get edFilterWarm => 'Ấm';
  @override
  String get edFilterCool => 'Lạnh';
  @override
  String get edFilterFade => 'Phai màu';
  @override
  String get edFilterDramatic => 'Kịch tính';
  @override
  String get edFilterMono => 'Đơn sắc';
  @override
  String get edFilterNoir => 'Đen trắng cổ điển';
  @override
  String get edFilterSepia => 'Nâu cổ điển';
  @override
  String get edTool => 'Công cụ';
  @override
  String get edPen => 'Bút';
  @override
  String get edHighlighter => 'Bút dạ quang';
  @override
  String get edArrow => 'Mũi tên';
  @override
  String get edLine => 'Đường thẳng';
  @override
  String get edRectangle => 'Hình chữ nhật';
  @override
  String get edEllipse => 'Hình elip';
  @override
  String get edText => 'Văn bản';
  @override
  String get edEraseMarkup => 'Xóa chú thích';
  @override
  String get edColour => 'Màu';
  @override
  String get edTextSize => 'Cỡ chữ';
  @override
  String get edSize => 'Kích thước';
  @override
  String get edTextHint => 'Nhấp vào ảnh nơi bạn muốn đặt văn bản.';
  @override
  String get edEraseTitle => 'Xóa vật thể';
  @override
  String get edEraseHint =>
      'Tô lên phần bạn muốn xóa. Vùng đó sẽ được lấp đầy từ xung quanh. Hiệu quả nhất với vật nhỏ và vết xước.';
  @override
  String get edBrush => 'Cọ';
  @override
  String edOpenFailed(String error) =>
      'Không thể mở ảnh này để chỉnh sửa.\n$error';
  @override
  String get edErasing => 'Đang xóa...';
  @override
  String get edOriginal => 'Gốc';
  @override
  String get edDoubleClickReset => 'Nhấp đúp để đặt lại';
  @override
  String get cachePhotoThumbs => 'Ảnh thu nhỏ của ảnh';
  @override
  String get cachePhotoThumbsDesc =>
      'Bản xem trước JPEG được tạo cho lưới ảnh và trình xem ảnh';
  @override
  String get cacheVideoThumbs => 'Ảnh thu nhỏ của video';
  @override
  String get cacheVideoThumbsDesc =>
      'Khung hình xem trước của video được lưu đệm';
  @override
  String get cacheNetworkThumbs => 'Ảnh thu nhỏ mạng';
  @override
  String get cacheNetworkThumbsDesc =>
      'Bộ nhớ đệm ảnh thu nhỏ SMB / FTP / WebDAV';
  @override
  String get cacheLibrary => 'Bộ nhớ đệm thư viện video';
  @override
  String get cacheLibraryDesc =>
      'Siêu dữ liệu thư viện video và dữ liệu đã lưu đệm';
  @override
  String get cacheTempFiles => 'Tệp tạm';
  @override
  String get cacheTempFilesDesc => 'Tệp tải xuống tạm thời và tệp làm việc';
  @override
  String cacheLoadFailed(String error) =>
      'Không thể tải thông tin bộ nhớ đệm: $error';
  @override
  String get cacheOpenFolderFailed =>
      'Không thể mở thư mục trong trình quản lý tệp của hệ thống';
  @override
  String cacheEntryCleared(String name) => 'Đã xóa $name';
  @override
  String cacheEntryClearFailed(String name, String error) =>
      'Không thể xóa $name: $error';
  @override
  String get cacheAllCleared => 'Đã xóa toàn bộ bộ nhớ đệm';
  @override
  String cacheClearFailed(String error) => 'Không thể xóa bộ nhớ đệm: $error';
  @override
  String get cacheTotalSize => 'Tổng dung lượng';
  @override
  String get cacheFilesLabel => 'Tệp';
  @override
  String get cacheBuckets => 'Nhóm';
  @override
  String cacheFilesCount(int count) => '$count tệp';
  @override
  String cachePercentOfTotal(String percent) => '$percent% tổng bộ nhớ đệm';
  @override
  String dbLoadPrefsFailed(String error) =>
      'Lỗi khi tải tùy chọn cơ sở dữ liệu: $error';
  @override
  String get dbClearAllWarning =>
      'Thao tác này sẽ xóa mọi cài đặt ứng dụng gồm giao diện, ngôn ngữ và tùy chọn hiển thị. Ứng dụng có thể khởi động lại.';
  @override
  String get dbNoPrefs => 'Chưa có tùy chọn nào được lưu.';
  @override
  String dbRowsCount(int count) => '$count dòng';
  @override
  String dbRangeOfTotal(int start, int end, int total) =>
      '$start-$end / $total';
  @override
  String get dbRowsPerPage => 'Số dòng mỗi trang';
  @override
  String dbPageOf(int page, int total) => 'Trang $page / $total';
  @override
  String get faNoData => 'Không có dữ liệu';
  @override
  String get faShowInHub => 'Hiện album nổi bật trong Trung tâm thư viện ảnh';
  @override
  String get faAutoSelect => 'Tự động chọn album gần đây';
  @override
  String get faAutoSelectDesc => 'Tự động làm nổi bật các album gần đây nhất';
  @override
  String get faMax => 'Số album nổi bật tối đa';
  @override
  String get faManual => 'Chọn album nổi bật thủ công';
  @override
  String get laNoTokenInClipboard => 'Không tìm thấy token trong bộ nhớ tạm';
  @override
  String get laRemoveModelConfirm => 'Gỡ mô hình này khỏi thiết bị?';
  @override
  String laOpenLocationFailed(String error) => 'Không thể mở vị trí: $error';
  @override
  String get laRuntimePending => 'Chờ môi trường chạy';
  @override
  String get laRequiresGguf => 'Cần định dạng GGUF';
  @override
  String get laInstallFailed => 'Cài đặt thất bại';
  @override
  String get laDownloading => 'Đang tải xuống...';
  @override
  String tagTabName(String tag) => 'Tag: $tag';
  @override
  String tagThumbnailSet(String tag) => 'Đã đặt ảnh thu nhỏ cho "$tag"';
  @override
  String get tagThumbnailSetFailed => 'Không thể đặt ảnh thu nhỏ';
  @override
  String tagThumbnailRemoved(String tag) => 'Đã gỡ ảnh thu nhỏ của "$tag"';
  @override
  String get tagThumbnailRemoveFailed => 'Không thể gỡ ảnh thu nhỏ';
  @override
  String tagHasChildren(int count, String children) =>
      'Tag này có $count tag con: $children';
  @override
  String get tagWhatToDo => 'Bạn muốn làm gì?';
  @override
  String get tagDeleteParentOnly => 'Chỉ xóa tag cha';
  @override
  String get tagDeleteParentAndChildren => 'Xóa tag cha và tag con';
  @override
  String tagsDeletedList(int count, String tags) => 'Đã xóa $count tag: $tags';
  @override
  String tagCannotAddChild(String name) =>
      'Không thể thêm "$name" - tham chiếu vòng hoặc lỗi';
  @override
  String tagCannotSetParent(String name) =>
      'Không thể đặt "$name" làm tag cha - tham chiếu vòng hoặc lỗi';
  @override
  String tagHierarchyTitle(String tag) => 'Phân cấp: "$tag"';
  @override
  String get tagNoParents => 'Không có tag cha';
  @override
  String get tagNoChildren => 'Không có tag con';
  @override
  String get tagAddParentHint => 'Thêm tag cha...';
  @override
  String get tagAddChildHint => 'Thêm tag con... (phân tách bằng dấu phẩy)';
  @override
  String get tagQuickPicks => 'Chọn nhanh';
  @override
  String get tagQuickPicksDesc => 'Chọn từ các tag phổ biến và dùng gần đây';
  @override
  String get tagBrowseTreeDesc =>
      'Duyệt cây tag — mở rộng tag cha để chọn tag con.';
  @override
  String get tagSearchTitle => 'Tìm kiếm theo tag';
  @override
  String get tagSearchInputLabel => 'Nhập tag để tìm kiếm';
  @override
  String get tagSearchInputHint => 'Ví dụ: important, work, personal';
  @override
  String get tagSearchGlobal => 'Tìm kiếm toàn cục';
  @override
  String get tagSearchGlobalDesc => 'Tìm kiếm bất kỳ đâu trên thiết bị của bạn';
  @override
  String get tagSearchNoTags => 'Không có tag nào hiện có';
  @override
  String get newMenu => 'Mới';
  @override
  String get customizeMenu => 'Tùy chỉnh...';
  @override
  String get fileCreateFailedDetail =>
      'Tệp có thể đã tồn tại hoặc không thể ghi vào đích';
  @override
  String get customizeNewMenuTitle => 'Tùy chỉnh menu Mới';
  @override
  String folderFilesFolders(int files, int folders) =>
      '$files tệp, $folders thư mục';
  @override
  String dndMoved(int count) => 'Đã di chuyển $count mục';
  @override
  String get dndFolderIntoItself => 'Không thể di chuyển thư mục vào chính nó';
  @override
  String get dndLocalOnly => 'Kéo thả chỉ hỗ trợ đường dẫn cục bộ';
  @override
  String get dndDestinationMissing => 'Thư mục đích không khả dụng';
  @override
  String get dndMoveFailed => 'Di chuyển thất bại';
  @override
  String get toggleView => 'Chuyển chế độ xem';
  @override
  String get folderNameLabelShort => 'Tên thư mục';
  @override
  String get vfPickFrame => 'Chọn khung hình từ video';
  @override
  String get vfExtractFailed =>
      'Không thể trích xuất khung hình. Hãy thử vị trí khác.';
  @override
  String get pause => 'Tạm dừng';
  @override
  String get play => 'Phát';
  @override
  String vfPreviewAt(String time) => 'Xem trước tại $time';
  @override
  String get preview => 'Xem trước';
  @override
  String get vfUseFrame => 'Dùng khung hình này';
  @override
  String get cfCsvSpreadsheet => 'Bảng tính CSV';
  @override
  String get cfNoTemplates => 'Không có mẫu nào';
  @override
  String cfNoResultsFor(String query) => 'Không có kết quả cho "$query"';
  @override
  String cfExtension(String ext) => 'Phần mở rộng: $ext';
  @override
  String cfCreatesFile(String ext) => 'Tạo tệp $ext';
  @override
  String mpDriveSystem(String letter) => '$letter (Hệ thống)';
  @override
  String mpDriveOther(String letter) => '$letter (Ổ đĩa)';
  @override
  String get tagManageHierarchy => 'Quản lý phân cấp';
  @override
  String get tagFilterParent => 'Tag cha';
  @override
  String get tagFilterChild => 'Tag con';
  @override
  String get tagFilterStandalone => 'Độc lập';
  @override
  String get tagFilterHasThumb => 'Có ảnh thu nhỏ';
  @override
  String get tagFilterNoThumb => 'Không có ảnh thu nhỏ';
  @override
  String get tagFilterAll => 'Tất cả';
  @override
  String get tagFilterTitle => 'Lọc tag';
  @override
  String get tagManageHierarchyTooltip => 'Quản lý phân cấp (cha/con)';
  @override
  String get tagDoubleClickChildren => 'Nhấp đúp để mở các tag con';
  @override
  String get tagDoubleClickFiles => 'Nhấp đúp để mở các tệp';
  @override
  String get tagHierarchyFormatHelp =>
      'Dùng định dạng cha:con để tạo phân cấp\nVD: Actress:Hung hoặc Actress:Hung,Van';
  @override
  String get tagInvalidFormat =>
      'Định dạng không hợp lệ. Dùng cha:con hoặc cha:con1,con2';
  @override
  String get tagNoChildSpecified => 'Chưa chỉ định tag con';
  @override
  String tagRelationFailed(String parent, String child) =>
      'Không thể tạo quan hệ: $parent -> $child (tham chiếu vòng?)';
  @override
  String tagHierarchyCreated(String parent, String children, int count) =>
      'Đã tạo phân cấp: $parent -> $children ($count quan hệ)';
  @override
  String get tagCircularHierarchy => 'Không thể tạo phân cấp tag vòng';
  @override
  String tagMovedUnder(String child, String parent) =>
      'Đã chuyển "$child" vào dưới "$parent"';
  @override
  String get aiViewRawPayload => 'Xem payload thô';
  @override
  String get aiViewPayload => 'Xem payload';
  @override
  String get aiProviderError => 'Lỗi nhà cung cấp';
  @override
  String get aiToolActivity => 'Hoạt động công cụ';
  @override
  String aiContextInfo(int messages, String chars) =>
      '$messages tin nhắn · $chars ký tự\nNgữ cảnh bắt đầu bị cắt bớt từ ~24K ký tự';
  @override
  String get aiAllDrives => 'Tất cả ổ đĩa';
  @override
  String aiLocalContextFull(int tokens) =>
      'Cửa sổ ngữ cảnh của model cục bộ ($tokens token) đã đầy. Hãy tăng Cửa sổ ngữ cảnh trong Cài đặt > Trợ lý AI nội bộ, hoặc bắt đầu cuộc trò chuyện mới.';
  @override
  String get aiContextWorkingIn => 'Đang làm việc trong';
  @override
  String get aiContextCleanerScan => 'Kết quả quét Dọn dẹp';
  @override
  String get aiContextNetwork => 'Thư mục mạng';
  @override
  String get aiContextAppScreen => 'Màn hình ứng dụng';
  @override
  String aiContextDefaultFolder(String folder) => 'thư mục mặc định: $folder';
  @override
  String aiContextFolderHint(String path) =>
      'CB Agent tìm, đọc và thay đổi file trong thư mục này và các thư mục con; đường dẫn tương đối tính từ đây.\n$path';
  @override
  String aiContextDrivesHint(String path) =>
      'CB Agent thấy mọi ổ đĩa. Nếu tin nhắn không nêu thư mục, nó làm việc trong:\n$path';
  @override
  String aiContextCleanerHint(String path) =>
      'CB Agent đọc kết quả quét Dọn dẹp đang mở ở tab này. Với các file khác, nó làm việc trong:\n$path';
  @override
  String aiContextScreenHint(String path) =>
      'Màn hình này không phải thư mục nên CB Agent làm việc trong:\n$path\nHãy nêu tên thư mục trong tin nhắn nếu muốn làm việc ở chỗ khác.';
  @override
  String aiContextNetworkHint(String path) =>
      'CB Agent chưa đọc được thư mục mạng (SMB, FTP...), nên nó làm việc trong:\n$path';
  @override
  String get aiThinking => 'Đang suy nghĩ...';
  @override
  String get aiDropToMention => 'Thả để nhắc đến';
  @override
  String aiFilesAttached(int count) => 'Đã đính kèm $count tệp';
  @override
  String get aiStopGeneration => 'Dừng tạo';
  @override
  String aiLinkCopied(String href) => 'Đã sao chép liên kết: $href';
  @override
  String get aiJustNow => 'Vừa xong';
  @override
  String aiMinutesAgo(int n) => '$n phút trước';
  @override
  String aiHoursAgo(int n) => '$n giờ trước';
  @override
  String aiDaysAgo(int n) => '$n ngày trước';
  @override
  String get aiFileNotFound => 'Không tìm thấy tệp';
  @override
  String get aiOpenFolderTooltip => 'Mở thư mục';
  @override
  String get aiOpenFileTooltip => 'Mở tệp';
  @override
  String get aiNoPayload =>
      'Chưa ghi nhận payload nào. Hãy gửi một tin nhắn để xem yêu cầu.';
  @override
  String get aiRawApiPayload => 'Payload API thô';
  @override
  String get aiCopiedToClipboard => 'Đã sao chép vào bộ nhớ tạm';
  @override
  String get aiStreaming => 'truyền trực tuyến';
  @override
  String get aiNonStreaming => 'không truyền trực tuyến';
  @override
  String get aiLoadingContent => 'Đang tải nội dung...';
  @override
  String aiMoreLines(int count) => '... (còn $count dòng)';
  @override
  String get aiToolOk => 'OK';
  @override
  String get aiToolFailed => 'THẤT BẠI';
  @override
  String foErrorCopying(String error) => 'Lỗi khi sao chép: $error';
  @override
  String foErrorCutting(String error) => 'Lỗi khi cắt: $error';
  @override
  String foErrorPasting(String error) => 'Lỗi khi dán: $error';
  @override
  String foErrorRenaming(String error) => 'Lỗi khi đổi tên: $error';
  @override
  String get foNothingToPaste => 'Không có gì để dán — bộ nhớ tạm trống';
  @override
  String foMovingOne(String name) => 'Đang di chuyển "$name"';
  @override
  String foCopyingOne(String name) => 'Đang sao chép "$name"';
  @override
  String foMovingMany(int count) => 'Đang di chuyển $count mục';
  @override
  String foCopyingMany(int count) => 'Đang sao chép $count mục';
  @override
  String foMoveProgress(int done, int total, String dest) =>
      'Đang di chuyển mục $done / $total tới $dest';
  @override
  String foCopyProgress(int done, int total, String dest) =>
      'Đang sao chép mục $done / $total tới $dest';
  @override
  String foMovedItems(int count, String dest) =>
      'Đã di chuyển $count mục tới $dest';
  @override
  String foCopiedItems(int count, String dest) =>
      'Đã sao chép $count mục tới $dest';
  @override
  String get foMovingVerb => 'Đang di chuyển';
  @override
  String get foCopyingVerb => 'Đang sao chép';
  @override
  String foPasteDetailNoSource(String action, int count, String dest) =>
      '$action $count mục tới $dest';
  @override
  String foPasteDetail(
    String action,
    String source,
    String from,
    String dest,
  ) => '$action $source từ $from tới $dest';
  @override
  String foAndMore(String name, int more) => '$name và $more mục khác';
  @override
  String foDeleteDetail(String action, String item, String parent) =>
      '$action: $item từ $parent';
  @override
  String get foActionPermanentDelete => 'Xóa vĩnh viễn';
  @override
  String get foActionMoveToTrash => 'Chuyển vào Thùng rác';
  @override
  String foDeletingOnePerm(String name) => 'Đang xóa vĩnh viễn "$name"';
  @override
  String foDeletingOneTrash(String name) => 'Đang chuyển "$name" vào Thùng rác';
  @override
  String foDeletingFilesPerm(int count) => 'Đang xóa vĩnh viễn $count tệp';
  @override
  String foDeletingFilesTrash(int count) =>
      'Đang chuyển $count tệp vào Thùng rác';
  @override
  String foDeletingItemsPerm(int count) => 'Đang xóa vĩnh viễn $count mục';
  @override
  String foMovingOneTrash(String name) => 'Đang chuyển "$name" vào Thùng rác';
  @override
  String foMovingItemsTrash(int count) =>
      'Đang chuyển $count mục vào Thùng rác';
  @override
  String foPermDeletedProgress(int done, int total) =>
      'Đã xóa vĩnh viễn $done / $total';
  @override
  String foTrashedProgress(int done, int total) =>
      'Đã chuyển vào Thùng rác $done / $total';
  @override
  String foPermDeletedFiles(int count) => 'Đã xóa vĩnh viễn $count tệp';
  @override
  String foTrashedFiles(int count) => 'Đã chuyển $count tệp vào Thùng rác';
  @override
  String foPermDeletedItems(int count) => 'Đã xóa vĩnh viễn $count mục';
  @override
  String foTrashedItems(int count) => 'Đã chuyển $count mục vào Thùng rác';
  @override
  String foAdminDeletingOne(String name) =>
      'Đang xóa "$name" với quyền quản trị';
  @override
  String foAdminDeletingMany(int count) =>
      'Đang xóa $count mục với quyền quản trị';
  @override
  String get foAdminWaiting => 'Đang chờ Windows cấp quyền quản trị';
  @override
  String foAdminDeletedOne(String path) => 'Đã xóa "$path" với quyền quản trị.';
  @override
  String foAdminDeletedMany(int count) =>
      'Đã xóa $count mục với quyền quản trị.';
  @override
  String foAdminFailedOne(String path) =>
      'Xóa với quyền quản trị đã bị hủy hoặc thất bại với "$path".';
  @override
  String foAdminFailedMany(int count) =>
      'Xóa với quyền quản trị đã bị hủy hoặc thất bại với $count mục.';
  @override
  String get foDeleteFailed => 'Xóa thất bại';
  @override
  String foFirstFailureItems(int count, String path) =>
      '$count mục; lỗi đầu tiên: "$path"';
  @override
  String foCouldNotDeleteAccessDenied(String item) =>
      'Không thể xóa $item: Truy cập bị từ chối. Hãy kiểm tra quyền thư mục hoặc chạy ứng dụng với quyền quản trị.';
  @override
  String foCouldNotDeleteReason(String item, String reason) =>
      'Không thể xóa $item: $reason.';
  @override
  String foCouldNotDelete(String item) => 'Không thể xóa $item.';
  @override
  String get fnDirNotExist => 'Thư mục không tồn tại';
  @override
  String get fnStoragePermission => 'Cần quyền truy cập bộ nhớ';
  @override
  String fnErrorSorting(String error) => 'Lỗi khi sắp xếp: $error';
  @override
  String fnInvalidRegex(String error) => 'Regex không hợp lệ: $error';
  @override
  String folderAccessDenied(String path) =>
      'Không có quyền truy cập thư mục: $path';
  @override
  String get openInAdministratorWindow => 'Mở với quyền quản trị';
  @override
  String tsErrorLoadingTags(String error) => 'Lỗi khi tải tag: $error';
  @override
  String tsErrorAddingTag(String error) => 'Lỗi khi thêm tag: $error';
  @override
  String tsErrorRemovingTag(String error) => 'Lỗi khi gỡ tag: $error';
  @override
  String tsErrorBatchAdding(String error) =>
      'Lỗi khi thêm tag hàng loạt: $error';
  @override
  String tsTagSearchError(String error) => 'Lỗi tìm kiếm theo tag: $error';
  @override
  String tsGlobalTagSearchError(String error) =>
      'Lỗi tìm kiếm tag toàn cục: $error';
  @override
  String tsMultiTagSearchError(String error) =>
      'Lỗi tìm kiếm nhiều tag: $error';
  @override
  String tsGlobalMultiTagSearchError(String error) =>
      'Lỗi tìm kiếm nhiều tag toàn cục: $error';
  @override
  String get jlTemp => 'TẠM';
  @override
  String get jlBrowser => 'TRÌNH DUYỆT';
  @override
  String get jlRecycle => 'THÙNG RÁC';
  @override
  String get jlThumbs => 'ẢNH NHỎ';
  @override
  String get jlAppCache => 'CACHE ỨNG DỤNG';
  @override
  String get jlCrashLog => 'LỖI/LOG';
  @override
  String get jlWinUpdate => 'CẬP NHẬT WIN';
  @override
  String get jlPrefetch => 'KHỞI CHẠY';
  @override
  String get jlDelivery => 'PHÂN PHỐI';
  @override
  String get jlDevCache => 'CACHE DEV';
  @override
  String get jlJunk => 'RÁC';
  @override
  String get treeLoadFailedRetry => 'Không tải được. Chạm để thử lại.';
  @override
  String cleanerRefreshFailed(String error) => 'Làm mới thất bại: $error';
  @override
  String cleanerLoadPropsFailed(String error) =>
      'Không thể tải thuộc tính: $error';
  @override
  String get aiProviderNameHint => 'OpenAI của tôi';
  @override
  String get aiSystemPromptHint =>
      'Lời nhắc hệ thống tùy chỉnh (không bắt buộc)...';
  @override
  String get vlNameHint => 'Phim của tôi';
  @override
  String get vlDescriptionHint => 'Bộ sưu tập phim cá nhân';

  @override
  String get cleanerReviewSectionsTitle => 'Xem xét trước khi dọn';
  @override
  String cleanerScanWarnings(int count) => 'Cảnh báo khi quét ($count)';
  @override
  String cleanerReviewTitle(String name) => '$name (chỉ xem xét)';
  @override
  String cleanerReviewSummary(int count, String size) => '$count mục · $size';
  @override
  String get cleanerDeveloperAnalysisTitle =>
      'Bộ nhớ đệm phân tích và biên dịch';
  @override
  String get cleanerDeveloperAnalysisReason =>
      'Bộ nhớ đệm phân tích Dart, header biên dịch sẵn C/C++, bản dựng Go và Gradle không thay đổi ít nhất 7 ngày. Đóng trình soạn thảo, máy chủ ngôn ngữ và dừng biên dịch trước. Lần phân tích hoặc biên dịch tiếp theo có thể lâu hơn.';
  @override
  String get cleanerDeveloperDownloadsTitle =>
      'Tệp tải về của công cụ lập trình';
  @override
  String get cleanerDeveloperDownloadsReason =>
      'Tệp tải về được lưu đệm của công cụ lập trình không thay đổi ít nhất 7 ngày. Hoàn tất cài đặt, cập nhật và biên dịch trước. Lần cài sau có thể cần Internet; tiện ích đã cài, môi trường và mô hình được giữ lại.';
  @override
  String get cleanerDeveloperLogsTitle => 'Nhật ký của công cụ lập trình';
  @override
  String get cleanerDeveloperLogsReason =>
      'Nhật ký phiên của trình soạn thảo (VS Code, Cursor và tương tự), nhật ký gỡ lỗi npm và nhật ký daemon Gradle/Kotlin không thay đổi ít nhất 7 ngày. Giữ lại nhật ký còn cần để chẩn đoán. Cài đặt, tiện ích và dự án được giữ nguyên.';
  @override
  String get cleanerElectronCrashTitle => 'Báo cáo sự cố Electron';
  @override
  String get cleanerElectronCrashReason =>
      'Tệp minidump Crashpad không thay đổi ít nhất 7 ngày. Giữ báo cáo còn cần để chẩn đoán và đóng ứng dụng liên quan trước.';
  @override
  String get cleanerCppDatabaseReason =>
      'Cơ sở dữ liệu mã C/C++. Chỉ xem xét; tạo lại có thể mất thời gian. Các tệp này không bao giờ được chọn để dọn.';
  @override
  String get cleanerVcpkgReason =>
      'Tệp biên dịch, tệp tải về và gói vcpkg. Chỉ xem xét; có thể cần cho bản dựng hiện tại hoặc cài đặt ngoại tuyến. Không bao giờ được chọn để dọn.';
  @override
  String get cleanerNvidiaReason =>
      'Bộ nhớ đệm shader NVIDIA. Chỉ xem xét; tạo lại shader có thể gây giật. Không bao giờ được chọn để dọn.';
  @override
  String get cleanerUnrealReason =>
      'Bộ nhớ đệm Zen và dữ liệu dẫn xuất Unreal. Chỉ xem xét; tạo lại dữ liệu dự án có thể mất thời gian. Không bao giờ được chọn để dọn.';
  @override
  String get cleanerPikPakReason =>
      'Bộ nhớ đệm trình phát PikPak. Chỉ xem xét; có thể chứa nội dung cần để phát. Không bao giờ được chọn để dọn.';
  @override
  String get cleanerInstallerReason =>
      'Gói cài đặt Visual Studio và Windows. Chỉ xem xét; có thể cần để sửa chữa, cập nhật hoặc gỡ phần mềm. Không bao giờ được chọn để dọn.';

  // Command palette (Ctrl+K)
  @override
  String get commandPaletteTitle => 'Bảng lệnh';
  @override
  String get commandPaletteHint => 'Tìm tab, vị trí và lệnh…';
  @override
  String get commandPaletteGoTo => 'Đi tới';
  @override
  String get commandPalettePlaces => 'Vị trí';
  @override
  String get commandPaletteCommands => 'Lệnh';
  @override
  String get commandPaletteNavigate => 'Di chuyển';
  @override
  String get commandPaletteTabLabel => 'Tab';
  @override
  String get commandPaletteFolderLabel => 'Thư mục';
  @override
  String get commandPaletteToggleTheme => 'Chuyển giao diện sáng / tối';
  @override
  String get commandPaletteToggleSplit => 'Bật/tắt chia đôi màn hình';
  @override
  String get commandPaletteOpenPath => 'Mở đường dẫn này';

  // Keyboard shortcuts reference and the Home keyboard tip
  @override
  String get shortcutsTitle => 'Phím tắt';
  @override
  String get shortcutsSubtitle => 'Xem tất cả phím tắt trong ứng dụng';
  @override
  String get shortcutsSearchHint => 'Tìm phím tắt…';
  @override
  String get shortcutsGroupTabs => 'Tab & cửa sổ';
  @override
  String get shortcutsGroupFiles => 'Trong danh sách file';
  @override
  String get shortcutsGroupImageViewer => 'Trình xem ảnh';
  @override
  String get shortcutsGroupVideoPlayer => 'Trình phát video';
  @override
  String get shortcutsGroupImageEditor => 'Trình chỉnh sửa ảnh';
  @override
  String get shortcutNextTab => 'Tab kế tiếp';
  @override
  String get shortcutPreviousTab => 'Tab trước';
  @override
  String get shortcutSwitchToTab => 'Chuyển tới tab 1–9';
  @override
  String get shortcutPaste => 'Dán';
  @override
  String get shortcutRedo => 'Làm lại';
  @override
  String get shortcutDeletePermanently => 'Xoá vĩnh viễn';
  @override
  String get shortcutOpenSelected => 'Mở mục đang chọn';
  @override
  String get shortcutOpenInNewWindow => 'Mở trong cửa sổ mới';
  @override
  String get shortcutMoveSelection => 'Di chuyển vùng chọn';
  @override
  String get shortcutTypeToFind => 'Gõ tên để nhảy tới mục';
  @override
  String get shortcutPreviousNext => 'Trước / sau';
  @override
  String get shortcutFirstLast => 'Đầu / cuối';
  @override
  String get shortcutZoomIn => 'Phóng to';
  @override
  String get shortcutZoomOut => 'Thu nhỏ';
  @override
  String get shortcutZoomReset => 'Đặt lại thu phóng';
  @override
  String get shortcutRotate => 'Xoay phải / trái';
  @override
  String get shortcutInfo => 'Hiện thông tin';
  @override
  String get shortcutFullscreen => 'Toàn màn hình';
  @override
  String get shortcutExitFullscreen => 'Thoát toàn màn hình';
  @override
  String get shortcutSlideshow => 'Trình chiếu';
  @override
  String get shortcutPrint => 'In';
  @override
  String get shortcutPlayPause => 'Phát / tạm dừng';
  @override
  String get shortcutSeek => 'Tua lùi / tới';
  @override
  String get shortcutSeekFar => 'Tua 30 giây';
  @override
  String get shortcutVolume => 'Tăng / giảm âm lượng';
  @override
  String get shortcutMute => 'Tắt tiếng';
  @override
  String get shortcutRunSelected => 'Chạy mục đang chọn';
  @override
  String get homeTipTitle => 'Làm việc nhanh hơn với bàn phím';
  @override
  String get homeTipPalette => 'Tới nhanh tab, thư mục hoặc lệnh bất kỳ';
  @override
  String get homeTipOpenPalette => 'Mở bảng lệnh';
  @override
  String get homeTipShowOnHome => 'Hiện mẹo bàn phím trên trang chủ';

  // Cleaner - code editors
  @override
  @override
  @override
  @override
  String get cleanerEditorsScan => 'Phân tích';
  @override
  @override
  @override
  String cleanerEditorsRunning(String editor) =>
      '$editor đang chạy nên cache được giữ lại. Thoát $editor rồi phân tích lại để dọn cache.';
  @override
  String cleanerEditorsTotal(String size) => '$size trên đĩa';
  @override
  String get cleanerEditorsCleanableSection => 'Dọn được an toàn';
  @override
  String get cleanerEditorsExtensionsSection => 'Extension theo dung lượng';
  @override
  String get cleanerEditorsReviewSection => 'Chỉ để xem';
  @override
  String cleanerEditorsObsoleteExtensions(int count) =>
      'Bản extension cũ ($count)';
  @override
  String get cleanerEditorsObsoleteExtensionsHint =>
      'Bản đã gỡ hoặc đã được cập nhật; editor sẽ tự xoá ở lần mở tiếp theo.';
  @override
  String get cleanerEditorsKindCache => 'Cache web, script và GPU';
  @override
  String get cleanerEditorsKindCacheHint =>
      'Sẽ được tạo lại ở lần mở tiếp theo.';
  @override
  String get cleanerEditorsKindDownloads => 'File cài extension đã tải (VSIX)';
  @override
  String get cleanerEditorsKindDownloadsHint =>
      'Cũ hơn một ngày; sẽ tải lại khi cần.';
  @override
  String get cleanerEditorsKindLogs => 'Log của các phiên cũ';
  @override
  String get cleanerEditorsKindLogsHint => 'Mọi phiên trừ phiên hiện tại.';
  @override
  String get cleanerEditorsKindCrash => 'Báo cáo lỗi (crash)';
  @override
  String get cleanerEditorsKindCrashHint =>
      'File minidump của Crashpad cũ hơn một ngày.';
  @override
  String cleanerEditorsMissingWorkspaces(int count) =>
      'Dữ liệu của workspace đã xoá ($count)';
  @override
  String get cleanerEditorsMissingWorkspacesHint =>
      'Thư mục không còn tồn tại. Dữ liệu này có thể gồm lịch sử chat và trạng thái editor của thư mục đó, nên hãy xem trước khi dọn.';
  @override
  String get cleanerEditorsKindWebStorage =>
      'Web storage của giao diện extension';
  @override
  String get cleanerEditorsKindHistory =>
      'Local History (bản lưu file của bạn)';
  @override
  String get cleanerEditorsKindSettings => 'Cài đặt và trạng thái editor';
  @override
  String get cleanerEditorsKindOther => 'Dữ liệu khác của editor';
  @override
  String cleanerEditorsOrphanData(int count) =>
      'Dữ liệu của extension tích hợp sẵn hoặc đã gỡ ($count)';
  @override
  String cleanerEditorsActiveWorkspaces(int count) =>
      'Dữ liệu của workspace còn tồn tại ($count)';
  @override
  String cleanerEditorsOtherWorkspaces(int count) =>
      'Workspace từ xa hoặc trên ổ đang rút ra ($count)';
  @override
  String get cleanerEditorsInstallColumn => 'Cài đặt';
  @override
  String get cleanerEditorsDataColumn => 'Dữ liệu';
  @override
  String get cleanerEditorsObsoleteBadge => 'Bản cũ';
  @override
  String get cleanerEditorsUnregisteredBadge => 'Chưa đăng ký';
  @override
  String cleanerEditorsShowAll(int count) => 'Hiện tất cả $count';
  @override
  String cleanerEditorsSelected(String size) => 'Đã chọn $size';
  @override
  String cleanerEditorsClean(String size) => 'Dọn $size';
  @override
  String cleanerEditorsConfirmTitle(String destination) =>
      'Chuyển vào $destination?';
  @override
  @override
  String get cleanerEditorsStatExtensions => 'Extension';
  @override
  @override
  @override
  String get cleanerEditorsStatCleanable => 'Có thể giải phóng';
  @override
  String get cleanerEditorsRunningBadge => 'Đang chạy';

  // Cleaner - app storage
  @override
  String get cleanerAppStorageTitle => 'Dung lượng ứng dụng';
  @override
  String get cleanerAppStorageUtilityDescription =>
      'Mỗi ứng dụng đang chiếm gì và phần nào xoá an toàn';
  @override
  String get cleanerAppStorageIntro =>
      'Đo dung lượng mỗi ứng dụng đã cài đang chiếm: bản thân ứng dụng, cache, log, báo cáo lỗi, web storage và dữ liệu riêng. Trình soạn thảo code còn liệt kê từng extension. Chỉ những gì ứng dụng tự tạo lại được mới được đề xuất dọn, và không có gì thay đổi cho đến khi bạn bấm dọn.';
  @override
  String cleanerAppStorageMeasuring(int done, int total) =>
      'Đang đo thư mục ứng dụng... $done/$total';
  @override
  String get cleanerAppStorageMeasuringApps =>
      'Đang đo bản thân các ứng dụng; dung lượng sẽ hiện khi xong.';
  @override
  String get cleanerAppStorageStatApps => 'Ứng dụng';
  @override
  String get cleanerAppStorageStatTotal => 'Trên đĩa';
  @override
  String cleanerAppStorageSafe(String size) => '$size an toàn';
  @override
  String get cleanerAppStorageKindInstall => 'Bản thân ứng dụng';
  @override
  String get cleanerAppStorageKindUserData => 'Tài liệu và dữ liệu ứng dụng';
  @override
  String get cleanerAppStorageKindShared => 'Dùng chung với ứng dụng cùng hãng';
  @override
  String get cleanerXcodeDeviceSupport => 'Device Support';
  @override
  String get cleanerXcodeDeviceSupportHint =>
      'Symbol gỡ lỗi sao chép từ thiết bị. Xcode sẽ sao chép lại khi bạn gỡ lỗi trên thiết bị đó.';
  @override
  String get cleanerXcodeArchives => 'Archives';
  @override
  String get cleanerXcodeArchivesHint =>
      'Các bản build đã lưu trữ kèm symbol gỡ lỗi, cần để đọc báo cáo lỗi của bản đã phát hành. Xcode không tạo lại được.';
  @override
  String get cleanerXcodeDerivedData => 'Derived Data';
  @override
  String get cleanerXcodeDerivedDataHint =>
      'Kết quả build, chỉ mục và mã nguồn package đã tải. Lần build tiếp theo sẽ lâu hơn.';
  @override
  String get cleanerXcodeDocumentationCache => 'Cache tài liệu';
  @override
  String get cleanerXcodeDocumentationCacheHint =>
      'Các trang tài liệu đã tải. Xcode sẽ tải lại khi cần.';
  @override
  String get cleanerXcodeOldLogs => 'Log cũ';
  @override
  String get cleanerXcodeOldLogsHint =>
      'Log và báo cáo lỗi sao chép từ thiết bị.';
  @override
  String get cleanerXcodeOldDocumentationDownloads => 'Tài liệu cũ đã tải';
  @override
  String get cleanerXcodeOldDocumentationDownloadsHint =>
      'Bộ tài liệu do các phiên bản Xcode cũ tải về.';
  @override
  String get cleanerAppStorageCacheOptionalHint =>
      'Toàn bộ thư mục cache. Ứng dụng sẽ tạo lại hoặc tải lại nên có thể mở chậm hơn.';
  @override
  String get cleanerAppStorageLogsOptionalHint =>
      'Toàn bộ thư mục log. Hãy giữ lại nếu đang cần tìm lỗi của ứng dụng này.';
  @override
  String get cleanerAppStorageLeftoversHint =>
      'Thư mục không thuộc ứng dụng nào đã cài được liệt kê ở Dữ liệu ứng dụng còn sót.';
  @override
  String get cleanerAppStorageNoneFound =>
      'Không tìm thấy dữ liệu ứng dụng nào.';
  @override
  String cleanerAppStorageUnreadable(int count) =>
      'Không đọc được $count thư mục nên một số dung lượng bị thiếu. Cấp quyền Full Disk Access cho CB File Hub để đo được.';
  @override
  String cleanerAppStorageConfirmBody(
    int count,
    String size,
    String destination,
  ) =>
      '$count mục ($size) sẽ được chuyển vào $destination. Hãy thoát các ứng dụng này trước để chúng không giữ hoặc tạo lại các mục đó.';
  @override
  String cleanerAppStorageShowAll(int count) => 'Hiện tất cả $count ứng dụng';
  @override
  String get cleanerAppStorageCleanableOnly => 'Chỉ ứng dụng có thể dọn';
  @override
  String get cleanerAppStorageAppsNotMeasured =>
      'Chưa đo bản thân các ứng dụng. Quét lại để tính cả dung lượng này.';
  @override
  String cleanerAppStorageUnreadableGeneric(int count) =>
      'Không đọc được $count thư mục nên một số dung lượng bị thiếu.';
  @override
  String get cleanerAppsShowInFinder => 'Hiện trong Finder';
  @override
  String cleanerAppsMacUninstallTitle(String app) =>
      'Chuyển $app vào Thùng rác?';
  @override
  String get cleanerAppsMacUninstallBody =>
      'Ứng dụng được chuyển vào Thùng rác nên có thể khôi phục. Cache và dữ liệu của nó vẫn còn; sau đó chúng được liệt kê ở Dữ liệu ứng dụng còn sót để bạn xem và dọn.';
  @override
  String cleanerAppsMacUninstallRunning(String app) =>
      '$app đang chạy. Hãy thoát ứng dụng trước.';
  @override
  String get cleanerAppsMacUninstallProtected =>
      'Ứng dụng này thuộc macOS hoặc chính là CB File Hub nên không gỡ ở đây.';
  @override
  String cleanerAppsMacUninstallDone(String app) =>
      'Đã chuyển $app vào Thùng rác. Dữ liệu còn sót của nó nằm ở Dữ liệu ứng dụng còn sót.';
  @override
  String cleanerAppsMacUninstallFailed(String app) =>
      'Không chuyển được $app vào Thùng rác. Có thể cần quyền quản trị: hãy kéo nó vào Thùng rác trong Finder.';
  @override
  String get cleanerAppsOpenLeftovers => 'Xem dữ liệu còn sót';
  @override
  String get cleanerAppsPosixScanHint =>
      'Dung lượng lấy từ trang Dung lượng ứng dụng: bản thân ứng dụng, cache và dữ liệu của nó trong thư mục người dùng. Lệnh dòng lệnh không có ứng dụng riêng không được liệt kê.';

  // Cleaner - Docker
  @override
  String get cleanerDockerTitle => 'Docker';
  @override
  String get cleanerDockerNotRunning =>
      'Docker chưa chạy. Hãy mở Docker Desktop (hoặc dịch vụ Docker) rồi quét lại để xem image, container, volume và build cache.';
  @override
  String cleanerDockerFailed(String error) => 'Docker không phản hồi: $error';
  @override
  String get cleanerDockerImages => 'Image';
  @override
  String get cleanerDockerContainers => 'Container';
  @override
  String get cleanerDockerVolumes => 'Volume';
  @override
  String get cleanerDockerBuildCache => 'Build cache';
  @override
  String cleanerDockerStoppedContainers(int count) =>
      'Container đã dừng ($count)';
  @override
  String get cleanerDockerStoppedContainersHint =>
      'Container không chạy, kèm file đã ghi bên trong. Khi cần có thể tạo lại từ image.';
  @override
  String cleanerDockerDanglingImages(int count) =>
      'Image không có tag ($count)';
  @override
  String get cleanerDockerDanglingImagesHint =>
      'Phần còn sót của image đã build lại. Không còn gì dùng đến.';
  @override
  String cleanerDockerUnusedImages(int count) => 'Image không dùng ($count)';
  @override
  String get cleanerDockerUnusedImagesHint =>
      'Image không container nào dùng. Docker sẽ tải hoặc build lại khi cần.';
  @override
  String get cleanerDockerBuildCacheHint =>
      'Các layer giữ lại để build nhanh hơn. Lần build tiếp theo của mỗi dự án sẽ lâu hơn.';
  @override
  String cleanerDockerUnusedVolumes(int count) => 'Volume không dùng ($count)';
  @override
  String get cleanerDockerUnusedVolumesHint =>
      'Volume không container nào dùng. Dữ liệu bên trong (database, file tải lên) sẽ bị xoá vĩnh viễn.';
  @override
  String cleanerDockerClean(String size) => 'Dọn Docker ($size)';
  @override
  String get cleanerDockerConfirmTitle => 'Xoá khỏi Docker?';
  @override
  String get cleanerSimulatorsTitle => 'Simulator';
  @override
  String get cleanerSimulatorsUnusableRuntimes => 'Runtime hỏng';
  @override
  String get cleanerSimulatorsUnsupportedRuntimes =>
      'Runtime Xcode hiện tại không dùng';
  @override
  String get cleanerSimulatorsInstalledRuntimes =>
      'Runtime đang dùng · tải lại khi cần';
  @override
  String get cleanerSimulatorsOrphanDevices => 'Simulator đã mất runtime';
  @override
  String get cleanerSimulatorsUnsupportedDevices =>
      'Simulator Xcode hiện tại không chạy được';
  @override
  String cleanerSimulatorsClean(String size) => 'Xoá ($size)';
  @override
  String get cleanerSimulatorsConfirmTitle => 'Xoá bằng simctl?';
  @override
  String get cleanerSimulatorsConfirmBody =>
      'Xoá vĩnh viễn, như trong mục Components của Xcode. App và dữ liệu trong các simulator này sẽ mất.';
  @override
  String get cleanerSimulatorsRunning => 'Đang xoá bằng simctl…';
  @override
  String cleanerSimulatorsFreed(String size) => 'Đã giải phóng khoảng $size';
  @override
  String cleanerSimulatorsFailed(String error) =>
      'simctl không xoá được: $error';
  @override
  String get cleanerDockerConfirmBody =>
      'Docker xoá vĩnh viễn các mục này, không chuyển vào Thùng rác. Image và build cache có thể tải hoặc build lại, còn dữ liệu trong volume thì không.';
  @override
  String cleanerDockerRunning(String command) => 'Đang chạy $command...';
  @override
  String cleanerDockerFreed(String size) =>
      'Docker đã giải phóng $size. Docker Desktop sẽ trả lại dung lượng cho ổ đĩa ngay sau đó.';

  // AI subtitle queue
  @override
  String get subtitleQueueTitle => 'Hàng đợi phụ đề AI';
  @override
  String get subtitleQueueDesktopOnly =>
      'Hàng đợi phụ đề chỉ có trên ứng dụng máy tính.';
  @override
  String get subtitleQueueTabQueue => 'Hàng đợi';
  @override
  String get subtitleQueueTabRules => 'Quy tắc';
  @override
  String get subtitleQueueStart => 'Bắt đầu';
  @override
  String get subtitleQueuePause => 'Tạm dừng';
  @override
  String get subtitleQueueStatePaused => 'Đã tạm dừng';
  @override
  String get subtitleQueueStateIdle => 'Đang chạy · chờ video mới';
  @override
  String get subtitleQueueStateRunning => 'Đang tạo phụ đề';
  @override
  String get subtitleQueueStateWatching => 'Đang nhường cho video bạn đang xem';
  @override
  String subtitleQueueStateBlocked(String model) => 'Chưa cài model: $model';
  @override
  String get subtitleQueueStateOtherWindow => 'Đang chạy ở cửa sổ khác';
  @override
  String get subtitleQueuePauseWhileWatching => 'Tạm dừng khi đang xem video';
  @override
  String get subtitleQueuePauseWhileWatchingHint =>
      'Nhường GPU cho trình phát; video đang làm dở sẽ tiếp tục từ chỗ đã dừng.';
  @override
  String get subtitleQueueScanAll => 'Quét tất cả quy tắc';
  @override
  String get subtitleQueueAddVideos => 'Thêm video';
  @override
  String get subtitleQueueRetryFailed => 'Thử lại mục lỗi';
  @override
  String get subtitleQueueClearFinished => 'Xoá mục đã xong';
  @override
  String get subtitleQueueClearAll => 'Dọn toàn bộ hàng đợi';
  @override
  String subtitleQueueClearAllConfirm(int count) =>
      'Dừng các tác vụ đang chạy và gỡ cả $count tác vụ của mọi quy tắc, kể cả các mục đang ẩn? Video, tệp SRT, thông tin mô hình, bộ nhớ đệm và quy tắc vẫn được giữ lại.';
  @override
  String get subtitleQueueNoMatchingModels =>
      'Không tìm thấy thông tin mô hình khớp với tệp SRT này.';
  @override
  String get subtitleQueueCleanGenerated => 'Dọn phụ đề đã tạo';
  @override
  String get subtitleQueueCleanPause =>
      'Hãy tạm dừng queue và chờ các job đang chạy dừng trước khi dọn.';
  @override
  String subtitleQueueCleanConfirm(String scope) =>
      'Xoá phụ đề đã sinh và cache xác định được của $scope? Các job đã dọn sẽ trở về hàng chờ. Video gốc và phụ đề đã sửa hoặc không xác minh được sẽ được giữ lại.';
  @override
  String subtitleQueueCleanResult(int cleaned, int retained, int failed) =>
      'Đã dọn $cleaned · Giữ lại $retained · Lỗi $failed';
  @override
  String get subtitleQueueGeneratedModels => 'Metadata model đã tạo';
  @override
  String get subtitleQueueLegacyModels =>
      'Cấu hình của job cũ; chưa có metadata xác minh lần tạo.';
  @override
  String get subtitleQueueEmpty =>
      'Hàng đợi trống. Hãy tạo quy tắc rồi quét, hoặc thêm video trực tiếp.';
  @override
  String get subtitleQueueStatusPending => 'Đang chờ';
  @override
  String get subtitleQueueStatusRunning => 'Đang xử lý';
  @override
  String get subtitleQueueStatusDone => 'Xong';
  @override
  String get subtitleQueueStatusSkipped => 'Bỏ qua';
  @override
  String get subtitleQueueStatusFailed => 'Lỗi';
  @override
  String get subtitleQueueStatusCancelled => 'Đã huỷ';
  @override
  String get subtitleQueueAll => 'Tất cả';
  @override
  String subtitleQueueScanResult(int added, int queued, int skipped) =>
      'Đã thêm $added video · $queued đã có trong hàng đợi của quy tắc · $skipped đã có phụ đề';
  @override
  String get subtitleQueueChooseRule => 'Dùng cài đặt của quy tắc';
  @override
  String get subtitleQueueNeedRule =>
      'Hãy tạo một quy tắc trước: video thêm vào sẽ dùng cài đặt phụ đề của nó.';
  @override
  String get subtitleRuleNew => 'Tạo quy tắc';
  @override
  String get subtitleRuleEdit => 'Sửa quy tắc';
  @override
  String get subtitleRuleName => 'Tên quy tắc';
  @override
  String get subtitleRuleDefaultName => 'Quy tắc phụ đề';
  @override
  String get subtitleRuleEnabled => 'Có trong “Quét tất cả quy tắc”';
  @override
  String get subtitleRuleSources => 'Nguồn video';
  @override
  String get subtitleRuleAddFolder => 'Thêm thư mục';
  @override
  String get subtitleRuleAddLibrary => 'Thêm thư viện video';
  @override
  String get subtitleRuleNoSources =>
      'Hãy thêm ít nhất một thư mục hoặc thư viện video.';
  @override
  String get subtitleRuleIncludeSubfolders => 'Gồm cả thư mục con';
  @override
  String get subtitleRuleFilters => 'Bộ lọc';
  @override
  String get subtitleRuleExtensions => 'Loại tệp';
  @override
  String get subtitleRuleExtensionsHint =>
      'Ví dụ: mp4, mkv. Để trống để lấy mọi loại video.';
  @override
  String get subtitleRuleNamePattern => 'Tên tệp';
  @override
  String get subtitleRuleNamePatternHint =>
      'Chuỗi có trong tên, hoặc mẫu có *, ví dụ *S01E*';
  @override
  String get subtitleRuleSkipExisting =>
      'Bỏ qua video đã có phụ đề ngôn ngữ đích';
  @override
  String get subtitleRuleScanNow => 'Quét ngay';
  @override
  String subtitleRuleDeleteConfirm(String name) =>
      'Xoá “$name” cùng các video của nó trong hàng đợi? Các file phụ đề đã tạo vẫn được giữ.';
  @override
  String get subtitleRuleEmpty =>
      'Chưa có quy tắc. Mỗi quy tắc chọn thư mục hoặc thư viện video và cài đặt phụ đề để tạo.';
  @override
  String subtitleRuleSourceCount(int count) => '$count nguồn';
  @override
  String get subtitleRuleModelMissing =>
      'Chưa cài. Hãy tải model trong cài đặt phụ đề AI trước khi chạy hàng đợi.';
  @override
  String get subtitleRuleAutoDetect => 'Tự nhận diện';
  @override
  String get subtitleRuleFollowApp => 'Theo ngôn ngữ ứng dụng';
  @override
  String get subtitleRuleGlobalModels => 'Dùng cấu hình model chung';
  @override
  String subtitleQueueWaitingCount(int count) => '$count video đang chờ';
  @override
  String get subtitleQueueAllDone =>
      'Không còn video nào chờ. Quét quy tắc hoặc thêm video để tiếp tục.';
  @override
  String get subtitleQueueGuideTitle => 'Tạo phụ đề cho nhiều video cùng lúc';
  @override
  String get subtitleQueueGuideStep1 =>
      'Tạo quy tắc: chọn thư mục hoặc thư viện video, ngôn ngữ và nơi lưu phụ đề.';
  @override
  String get subtitleQueueGuideStep2 =>
      'Video khớp quy tắc được đưa vào hàng đợi ngay. Quét lại quy tắc sau này để lấy video mới.';
  @override
  String get subtitleQueueGuideStep3 =>
      'Bấm Bắt đầu. Video được xử lý lần lượt ở chế độ nền, kể cả khi đóng tab này.';
  @override
  String get subtitleRuleSourcesHint =>
      'Video trong các thư mục hoặc thư viện video này sẽ được đưa vào hàng đợi.';
  @override
  String get subtitleRuleSaveAndScan => 'Lưu và quét';
  @override
  String get subtitleQueueSortQueue => 'Thứ tự hàng đợi';
  @override
  String get subtitleQueueColumnStatus => 'Trạng thái';
  @override
  String get subtitleQueueColumnProgress => 'Tiến độ';
  @override
  String get subtitleQueueColumnAdded => 'Ngày thêm';
  @override
  String get subtitleQueueColumnUpdated => 'Cập nhật';
  @override
  String get subtitleQueueColumnRule => 'Quy tắc';
  @override
  String get subtitleQueueSearchHint => 'Tìm video trong hàng đợi';
  @override
  String get subtitleQueueAllRules => 'Tất cả quy tắc';
  @override
  String subtitleRuleVideoCount(int count) => '$count video';
  @override
  String subtitleQueueStartRule(String name) => 'Chạy “$name”';
  @override
  String subtitleQueueRunScope(String name) => 'Đang chạy: $name';
  @override
  String get subtitleQueueProcessingOrder => 'Thứ tự tạo phụ đề';
  @override
  String get subtitleQueueProcessingOrderHint => 'Theo ngày sửa đổi video gốc';
  @override
  String get subtitleQueueOldestFirst => 'Cũ nhất trước';
  @override
  String get subtitleQueueNewestFirst => 'Mới nhất trước';
  @override
  String get subtitleQueueParallelJobs => 'Số video chạy cùng lúc';
  @override
  String get subtitleQueueParallelHint =>
      'Mỗi video nạp riêng mô hình: tốn thêm RAM và VRAM';
  @override
  String subtitleQueueParallelOption(int count) => '$count video';
  @override
  String subtitleQueueRunningCount(int count) => '$count video đang tạo';
  @override
  String get subtitleQueueParallelAuto => 'Tự động (đề xuất)';
  @override
  String get subtitleQueueErrorDetails => 'Chi tiết lỗi';
  @override
  String get subtitleQueueTechnicalDetails => 'Chi tiết kỹ thuật';
  @override
  String get subtitleQueueResources => 'Tài nguyên Subtitle Queue (ASR + dịch)';
  @override
  String get subtitleQueueDisk => 'Ổ đĩa';
  @override
  String subtitleQueueAutoLimit(int count) => 'Tự động: $count video cùng lúc';
  @override
  String get subtitleQueueSpeed => 'Tốc độ';
  @override
  String get subtitleQueueSpeedTooltip =>
      'Thời lượng video xử lý được trong mỗi giây thực, tính trong phút gần nhất. '
      '10× xong video 10 phút trong khoảng 1 phút.';
  @override
  String subtitleQueueRetrying(int attempt, int max) =>
      'Đang chờ thử lại ($attempt/$max)';
  @override
  String subtitleBatchFailureTitle(String kind) => switch (kind) {
    'slowRead' => 'Đọc file quá chậm',
    'fileMissing' => 'Không tìm thấy file',
    'unreadable' => 'Không đọc được âm thanh',
    'noAudio' => 'Video không có âm thanh',
    'language' => 'Không nhận ra ngôn ngữ',
    'speechModel' => 'Không nạp được mô hình giọng nói',
    'translation' => 'Lỗi khi dịch',
    'runtimeMissing' => 'Thiếu bộ xử lý phụ đề',
    'runtimeCrashed' => 'Bộ xử lý phụ đề bị dừng',
    'stalledIdle' => 'Bị kẹt trước khi xong',
    'stalledSlow' => 'Không tiến triển trong 10 phút',
    'unknown' => 'Lỗi không xác định',
    _ => 'Lỗi không xác định',
  };
  @override
  String subtitleBatchFailureHint(String kind) => switch (kind) {
    'slowRead' =>
      'Đọc đoạn này của file mất quá lâu: ổ đĩa đang bận, hoặc file lớn khó tua tới. Lỗi mới sẽ được tự thử lại; bấm Thử lại.',
    'fileMissing' =>
      'File đã bị chuyển, đổi tên hoặc xoá, hoặc ổ đĩa chưa kết nối.',
    'unreadable' => 'File bị hỏng hoặc dùng định dạng âm thanh chưa hỗ trợ.',
    'noAudio' => 'Video này không có rãnh âm thanh để nhận dạng.',
    'language' => 'Chọn ngôn ngữ nói trong quy tắc thay vì Tự nhận diện.',
    'speechModel' =>
      'Tệp mô hình có thể bị hỏng, hoặc thiếu RAM/VRAM. Tải lại mô hình trong Cài đặt phụ đề AI.',
    'translation' =>
      'Mô hình dịch không chạy được, thường do thiếu RAM hoặc VRAM. Giải phóng bớt bộ nhớ rồi thử lại.',
    'runtimeMissing' => 'Cài lại hoặc build lại ứng dụng.',
    'runtimeCrashed' =>
      'Thường do hết RAM/VRAM hoặc GPU quá tải. Ứng dụng đã tự thử lại; hãy giảm số video chạy cùng lúc.',
    'stalledIdle' =>
      'Phần còn lại của video không được xếp lịch. Bấm Thử lại: phần đã làm được giữ lại.',
    'stalledSlow' =>
      'Máy đang quá tải (game hoặc ứng dụng khác đang dùng GPU). Thử lại khi máy rảnh hơn.',
    'unknown' => 'Xem chi tiết kỹ thuật bên dưới.',
    _ => 'Xem chi tiết kỹ thuật bên dưới.',
  };
  @override
  String subtitleQueueAutoReason(String reason) => switch (reason) {
    'measuring' => 'đang đo tốc độ',
    'probing' => 'đang thử thêm 1 video',
    'faster' => 'chạy thêm nhanh hơn nên giữ',
    'noGain' => 'chạy thêm không nhanh hơn',
    'lowMemory' => 'không đủ RAM/VRAM trống',
    'failures' => 'đọc file lỗi nên giảm bớt',
    _ => '',
  };

  @override
  String get fileBrowserSettings => 'Duyệt tệp';
  @override
  String get showFileExtensions => 'Hiển thị phần mở rộng tệp';
  @override
  String get showFileExtensionsDescription =>
      'Hiển thị tên tệp đầy đủ, bao gồm phần mở rộng.';
  @override
  String get showHiddenItems => 'Hiển thị mục ẩn';
  @override
  String get showHiddenItemsDescription =>
      'Hiển thị mục có thuộc tính ẩn hoặc tên bắt đầu bằng dấu chấm trên Unix.';
  @override
  String get showSystemItems => 'Hiển thị mục hệ thống Windows';
  @override
  String get showSystemItemsDescription =>
      'Bao gồm các mục có thuộc tính hệ thống của Windows.';
  @override
  String get fileSelectionCheckboxes => 'Hộp kiểm chọn mục';
  @override
  String get fileSelectionCheckboxesDescription =>
      'Chọn hoặc bỏ chọn nhiều mục mà không cần giữ Ctrl hoặc Command.';
  @override
  String get singleClickToOpen => 'Nhấp một lần để mở';
  @override
  String get singleClickToOpenDescription =>
      'Mở mục bằng một lần nhấp thay vì nhấp đúp; phím bổ trợ vẫn dùng để chọn.';
  @override
  String get fileBrowserSaveFailed => 'Không thể lưu tùy chọn duyệt tệp.';
  @override
  String get fileBrowserRenameExtensionDescription =>
      'Cho phép sửa phần mở rộng khi đổi tên; nếu tắt, phần mở rộng luôn được giữ nguyên.';

  // Cleaner - memory (RAM)
  @override
  String get cleanerMemoryGroup => 'Hiệu năng';
  @override
  String get cleanerMemoryTitle => 'Bộ nhớ RAM';
  @override
  String get cleanerMemoryDescription => 'Ứng dụng nào đang dùng RAM';
  @override
  String get cleanerMemoryReading => 'Đang đọc mức dùng RAM…';
  @override
  String cleanerMemoryFailed(String error) =>
      'Không đọc được mức dùng RAM: $error';
  @override
  String cleanerMemoryUsed(String used, String total) =>
      'Đang dùng $used / $total';
  @override
  String get cleanerMemoryApps => 'Ứng dụng';
  @override
  String get cleanerMemoryWired => 'Hệ thống (cố định)';
  @override
  String get cleanerMemoryCompressed => 'Đã nén';
  @override
  String get cleanerMemoryCached => 'Cache file';
  @override
  String get cleanerMemoryFree => 'Còn trống';
  @override
  String cleanerMemorySwap(String used, String total) =>
      'Swap trên ổ đĩa: $used / $total';
  @override
  String get cleanerMemoryPressureNormal => 'Bình thường';
  @override
  String get cleanerMemoryPressureWarning => 'Sắp thiếu';
  @override
  String get cleanerMemoryPressureCritical => 'Thiếu nghiêm trọng';
  @override
  String cleanerMemorySwapNote(String size) =>
      '$size bộ nhớ đã phải chuyển xuống ổ đĩa vì các ứng dụng đang mở không vừa RAM. Việc này làm máy chậm. Hãy thoát những ứng dụng lớn nhất mà bạn không dùng.';
  @override
  String get cleanerMemoryPressureNote =>
      'RAM còn lại rất ít. Hãy thoát những ứng dụng lớn nhất mà bạn không dùng.';
  @override
  String get cleanerMemoryAppsTitle => 'Ứng dụng dùng nhiều nhất';
  @override
  String get cleanerMemoryAppsHint =>
      'Tính cả bộ nhớ đã nén và đã chuyển ra swap, nên tổng có thể lớn hơn RAM.';
  @override
  String get cleanerMemorySystem => 'Hệ điều hành';
  @override
  String cleanerMemoryProcesses(int count) => '$count tiến trình';
  @override
  String cleanerMemoryMoreProcesses(int count) => 'và $count tiến trình khác';
  @override
  String cleanerMemoryShowAll(int count) => 'Hiện tất cả $count';
}
