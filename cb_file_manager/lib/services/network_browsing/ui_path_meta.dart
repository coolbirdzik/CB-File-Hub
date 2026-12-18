import 'ftp_service.dart';
import 'pc_link_service.dart';

/// Size (-1 for folders) and date of a listed entry, for services that key
/// their listing metadata by UI path (`#network/FTP/...`, `#network/PC/...`).
typedef UiPathMeta = ({int size, DateTime? modified});

/// Null when [service] keeps no metadata by UI path, or has none for
/// [uiPath].
UiPathMeta? uiPathMeta(Object? service, String uiPath) {
  switch (service) {
    case FTPService():
      final meta = service.getMeta(uiPath);
      return meta == null ? null : (size: meta.size, modified: meta.modified);
    case PcLinkService():
      final meta = service.getMeta(uiPath);
      return meta == null ? null : (size: meta.size, modified: meta.modified);
    default:
      return null;
  }
}

/// Whether [service] names remote files by their UI path, so a row's path is
/// also its remote path.
bool usesUiPathAsRemotePath(Object? service) =>
    service is FTPService || service is PcLinkService;
