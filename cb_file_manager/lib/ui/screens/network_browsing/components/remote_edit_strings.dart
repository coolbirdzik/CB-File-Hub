import 'package:material_ui/material_ui.dart';

/// Strings scoped to the remote edit workflow, not the shared app interface.
class RemoteEditStrings {
  const RemoteEditStrings(
    this.title,
    this.changedTitle,
    this.confirmUpload,
    this.synced,
    this.conflict,
    this.stop,
    this.stoppedCopy,
    this.yes,
    this.no,
    this.tooLarge,
  );

  final String title, changedTitle, confirmUpload, synced, conflict;
  final String stop, stoppedCopy, yes, no;
  final String tooLarge;

  static RemoteEditStrings of(BuildContext context) {
    return switch (Localizations.localeOf(context).languageCode) {
      'vi' => const RemoteEditStrings(
        'Chỉnh sửa file trên FTP',
        'File đã thay đổi',
        'Bạn có muốn tải phiên bản đã sửa lên máy chủ FTP không?',
        'Đã đồng bộ với máy chủ',
        'File trên máy chủ đã thay đổi hoặc không còn tồn tại. Không ghi đè; bản đã sửa vẫn được giữ trên máy.',
        'Dừng chỉnh sửa trên FTP',
        'Đã dừng theo dõi. Bản sao được giữ tại',
        'Có',
        'Không',
        'File lớn hơn 32 MB sẽ được mở dưới dạng bản tải về, không theo dõi Save.',
      ),
      'zh' => const RemoteEditStrings(
        '编辑 FTP 文件',
        '文件已更改',
        '是否将修改后的版本上传到 FTP 服务器？',
        '已与服务器同步',
        '服务器文件已更改或不存在。未覆盖文件，本地副本已保留。',
        '停止编辑 FTP 文件',
        '已停止监视，本地副本保留于',
        '是',
        '否',
        '超过 32 MB 的文件将作为下载副本打开，不监视保存。',
      ),
      'tr' => const RemoteEditStrings(
        'FTP dosyasını düzenle',
        'Dosya değiştirildi',
        'Düzenlenen sürüm FTP sunucusuna yüklensin mi?',
        'Sunucu ile eşitlendi',
        'Sunucudaki dosya değişti veya silindi. Üzerine yazılmadı; yerel kopya saklandı.',
        'FTP düzenlemeyi durdur',
        'İzleme durduruldu. Yerel kopya',
        'Evet',
        'Hayır',
        '32 MB üzerindeki dosyalar indirilmiş kopya olarak açılır; kaydetme izlenmez.',
      ),
      _ => const RemoteEditStrings(
        'Edit file on FTP',
        'File has changed',
        'Upload the edited version to the FTP server?',
        'Synced with server',
        'The server file changed or no longer exists. It was not overwritten; the edited local copy is retained.',
        'Stop editing on FTP',
        'Stopped watching. Local copy retained at',
        'Yes',
        'No',
        'Files larger than 32 MB open as download copies without save monitoring.',
      ),
    };
  }
}
