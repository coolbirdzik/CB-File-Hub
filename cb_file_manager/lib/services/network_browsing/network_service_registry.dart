// For Uri encoding
import 'dart:convert';
import 'dart:io';
import '../../models/database/network_credentials.dart';
import '../network_credentials_service.dart';
import 'ftp_client/ftp_client.dart' show FtpClient;
import 'network_service_base.dart';
import 'smb_service.dart'; // Reverted back to the original smb_service
import 'mobile_smb_service.dart'; // Mobile SMB service for Android/iOS
import 'ftp_service.dart';
import 'webdav_service.dart';
import 'sftp_service.dart';
import 'pc_link_service.dart';

/// Saved logins of one service type (`FTP`, `SMB`, ...).
typedef SavedLogins = List<NetworkCredentials> Function(String serviceType);

/// Registry for managing all network service providers
class NetworkServiceRegistry {
  static final NetworkServiceRegistry _instance = NetworkServiceRegistry._();

  factory NetworkServiceRegistry() => _instance;

  /// An independent registry, useful for embedded sessions and tests without
  /// loading platform-native providers.
  NetworkServiceRegistry.withServices(
    Iterable<NetworkServiceBase> services, {
    SavedLogins? savedLogins,
  }) : _savedLogins = savedLogins ?? _storedLogins {
    for (final service in services) {
      _registerService(service);
    }
  }

  NetworkServiceRegistry._() : _savedLogins = _storedLogins {
    // Register all available services
    // Use MobileSMBService for mobile platforms, SMBService for desktop
    if (Platform.isAndroid || Platform.isIOS) {
      _registerService(MobileSMBService());
    } else {
      _registerService(SMBService()); // Original SMBService for Windows/Desktop
    }
    _registerService(FTPService());
    _registerService(SFTPService());
    _registerService(WebDAVService());
    _registerService(PcLinkService());
  }

  final List<NetworkServiceBase> _services = [];
  // Key: The service's internal basePath (e.g., smb://host/share)
  // Value: The service instance
  final Map<String, NetworkServiceBase> _activeConnections = {};

  final SavedLogins _savedLogins;

  /// One restore per server: a second connect to the same FTP server would
  /// disconnect the first and strand the tab that was using it.
  final Map<String, Future<ConnectionResult?>> _restoring = {};

  static List<NetworkCredentials> _storedLogins(String serviceType) {
    try {
      return NetworkCredentialsService().getCredentialsByServiceType(
        serviceType,
      );
    } catch (_) {
      // The store is not open yet (early startup, tests): nothing saved.
      return const [];
    }
  }

  /// Register a new network service
  void _registerService(NetworkServiceBase service) {
    if (service.isAvailable()) {
      _services.add(service);
    }
  }

  /// Get all available network services
  List<NetworkServiceBase> get availableServices =>
      List.unmodifiable(_services);

  /// Get active connections
  Map<String, NetworkServiceBase> get activeConnections =>
      Map.unmodifiable(_activeConnections);

  /// Get a network service by name
  NetworkServiceBase? getServiceByName(String name) {
    try {
      return _services.firstWhere((service) => service.serviceName == name);
    } catch (_) {
      return null;
    }
  }

  /// Connect to a network location
  /// Returns a connection result and saves the connection with a unique ID
  Future<ConnectionResult> connect({
    required String serviceName,
    required String host, // For SMB, this might be host or host/share
    required String username,
    String? password,
    int? port,
    Map<String, dynamic>? additionalOptions,
  }) async {
    final prototype = getServiceByName(serviceName);
    final NetworkServiceBase? service = switch (prototype) {
      FTPService() => FTPService(),
      SFTPService() => SFTPService(),
      // One instance per server: reusing the shared one would repoint every
      // open WebDAV tab at the newest server.
      WebDAVService() => WebDAVService(),
      PcLinkService() => PcLinkService(),
      _ => prototype,
    };
    if (service == null) {
      return ConnectionResult(
        success: false,
        errorMessage: 'Service not found: $serviceName',
      );
    }

    // The service.connect() method will establish the connection
    // and its ConnectionResult.connectedPath will be the service's internal base path (e.g., smb://host/share)
    final serviceConnectionResult = await service.connect(
      host: host, // SMBService will parse host/share from this
      username: username,
      password: password,
      port: port,
      additionalOptions: additionalOptions,
    );

    if (serviceConnectionResult.success &&
        serviceConnectionResult.connectedPath != null) {
      String serviceBasePath = serviceConnectionResult.connectedPath!;
      final replaced = _activeConnections.entries
          .where(
            (entry) =>
                entry.key == serviceBasePath ||
                (serviceName == 'FTP' &&
                    entry.value.serviceName == 'FTP' &&
                    Uri.parse(entry.key).authority ==
                        Uri.parse(serviceBasePath).authority),
          )
          .toList();
      for (final entry in replaced) {
        if (!identical(entry.value, service)) await entry.value.disconnect();
        _activeConnections.remove(entry.key);
      }
      _activeConnections[serviceBasePath] =
          service; // Store with its native base path as key

      // Construct the tab-friendly path
      String type = service.serviceName.toUpperCase(); // SMB, FTP, WEBDAV

      // For FTP, SFTP and PC, always use encoded host:port format
      if (type == "FTP" || type == "SFTP" || type == "PC") {
        String hostComponent = Uri.encodeComponent(
          Uri.parse(serviceBasePath).authority,
        );
        String tabPath = '#network/$type/$hostComponent/';
        return ConnectionResult(success: true, connectedPath: tabPath);
      }

      // Legacy format for other services
      Uri parsedBasePath = Uri.parse(serviceBasePath);
      String hostComponent = Uri.encodeComponent(parsedBasePath.host);

      // Đơn giản hóa đường dẫn tab
      String tabPath = '#network/$type/$hostComponent/';

      return ConnectionResult(
        success: true,
        connectedPath: tabPath, // Return the transformed #network/... path
      );
    } else {
      return serviceConnectionResult; // Return original error result
    }
  }

  /// The saved login an FTP or WebDAV tab [tabPath] was opened with, if any.
  /// A tab reopened after a restart points at a server with no live
  /// connection.
  NetworkCredentials? savedLoginForPath(String tabPath) {
    final parts = tabPath.startsWith('#network/')
        ? tabPath.substring('#network/'.length).split('/')
        : const <String>[];
    if (parts.length < 2) return null;
    final Uri target;
    try {
      // FTP paths carry `user@host:port`; WebDAV paths only the host.
      target = Uri.parse('network://${Uri.decodeComponent(parts[1])}');
    } on FormatException {
      return null;
    }
    if (target.host.isEmpty) return null;
    final (String serviceType, String? user) = switch (parts[0].toUpperCase()) {
      'FTP' => ('FTP', Uri.decodeComponent(target.userInfo)),
      'WEBDAV' => ('WebDAV', null),
      'PC' => ('PC', null),
      _ => ('', null),
    };
    if (serviceType.isEmpty) return null;
    NetworkCredentials? best;
    for (final saved in _savedLogins(serviceType)) {
      if (saved.normalizedHost.toLowerCase() != target.host.toLowerCase()) {
        continue;
      }
      if (user != null && user.isNotEmpty) {
        // A blank saved FTP username logs in as `anonymous`, as the path shows.
        final login = FtpClient.loginCredentials(
          saved.username,
          saved.password,
        );
        if (login.username != user) continue;
      }
      if (target.hasPort && saved.port != null && saved.port != target.port) {
        continue;
      }
      if (best == null || saved.lastConnected.isAfter(best.lastConnected)) {
        best = saved;
      }
    }
    return best;
  }

  /// Reconnects the FTP or WebDAV tab [tabPath] from its saved login. Returns
  /// null when there is no saved login. Concurrent calls for one server share
  /// a single connect.
  Future<ConnectionResult?> restoreConnectionForPath(String tabPath) {
    final saved = savedLoginForPath(tabPath);
    if (saved == null) return Future.value(null);
    final key = '${saved.uniqueKey}:${saved.port}';
    return _restoring[key] ??=
        () async {
          Map<String, dynamic>? options;
          try {
            final decoded = saved.additionalOptions == null
                ? null
                : jsonDecode(saved.additionalOptions!);
            if (decoded is Map) options = Map<String, dynamic>.from(decoded);
          } on FormatException {
            options = null;
          }
          return connect(
            serviceName: saved.serviceType,
            host: saved.host,
            username: saved.username,
            password: saved.password,
            port: saved.port,
            additionalOptions: options,
          );
        }().whenComplete(() {
          // A block body: `remove` returns this very future, and whenComplete
          // would wait on it and never finish.
          _restoring.remove(key);
        });
  }

  /// Get a connected service by its path prefix
  NetworkServiceBase? getServiceForPath(String tabPath) {
    if (!tabPath.startsWith('#network/')) {
      return null;
    }

    final parts = tabPath.substring('#network/'.length).split('/');
    if (parts.length < 2) {
      return null; // Needs at least Type and Host
    }

    String serviceType = parts[0].toUpperCase(); // SMB, FTP, WEBDAV
    String hostComponent = Uri.decodeComponent(parts[1]);

    if (serviceType == 'FTP' || serviceType == 'SFTP' || serviceType == 'PC') {
      final matches = _activeConnections.entries.where((entry) {
        if (entry.value.serviceName.toUpperCase() != serviceType) return false;
        final uri = Uri.parse(entry.key);
        if (uri.authority == hostComponent) return true;
        final requested = Uri.tryParse('network://$hostComponent');
        return requested != null &&
            requested.host.toLowerCase() == uri.host.toLowerCase() &&
            (!requested.hasPort || requested.port == uri.port) &&
            (requested.userInfo.isEmpty || requested.userInfo == uri.userInfo);
      }).toList();
      return matches.length == 1 ? matches.single.value : null;
    }
    // For other services, do standard matching
    else {
      for (var entry in _activeConnections.entries) {
        final serviceBasePath = entry.key;
        final service = entry.value;

        String serviceTypeInBasePath = "";
        if (serviceBasePath.contains("://")) {
          serviceTypeInBasePath = serviceBasePath.split("://")[0].toUpperCase();
        }

        String actualServiceName = service.serviceName.toUpperCase();
        bool typeMatches =
            serviceType == actualServiceName ||
            serviceType == serviceTypeInBasePath;

        bool hostMatches = false;
        if (serviceBasePath.contains(hostComponent)) {
          hostMatches = true;
        } else {
          // Try URI parsing for better host comparison
          try {
            final uri = Uri.tryParse(serviceBasePath);
            if (uri != null) {
              hostMatches =
                  uri.host == hostComponent ||
                  uri.host.contains(hostComponent) ||
                  hostComponent.contains(uri.host);
            }
          } catch (_) {}
        }

        // Special handling for SMB services without share in connectedPath
        // but with share in the requested path
        if (!hostMatches && serviceType == "SMB") {
          try {
            final uri = Uri.tryParse(serviceBasePath);
            if (uri != null) {
              if (uri.host == hostComponent) {
                // Host matches exactly, this is likely the right service
                // even if the share part doesn't match (share might be in the path)
                hostMatches = true;
              }
            }
          } catch (_) {}
        }

        if (typeMatches && hostMatches) {
          return service;
        }
      }
    }

    return null;
  }

  /// Disconnect from a specific network path
  Future<void> disconnect(String tabPath) async {
    // We need to find the original serviceBasePath from the tabPath to remove it
    final service = getServiceForPath(
      tabPath,
    ); // This should now correctly find the service
    if (service != null) {
      // Find the key (serviceBasePath) associated with this service instance IF NEEDED.
      // However, service.basePath should give the original key if service instances are unique per connection.
      // Let's assume service.basePath is the key used in _activeConnections.
      String? serviceKeyToRemove;
      _activeConnections.forEach((key, value) {
        if (value == service) {
          // relies on service instances being unique per active connection
          // A more robust way would be if getServiceForPath could also return the key it found.
          // For now, if SmbService holds its host/share, its basePath should be smb://host/share
          serviceKeyToRemove = key;
        }
      });

      if (serviceKeyToRemove != null) {
        await service.disconnect();
        _activeConnections.remove(serviceKeyToRemove);
      } else {
        // Fallback to use service.basePath
        await service.disconnect();
        _activeConnections.remove(service.basePath);
      }
    }
  }

  /// Disconnect from all network locations
  Future<void> disconnectAll() async {
    for (final service in _activeConnections.values) {
      await service.disconnect();
    }
    _activeConnections.clear();
  }

  /// Check if a path belongs to a network service
  bool isNetworkPath(String tabPath) {
    // First check the basic format condition
    if (!tabPath.startsWith('#network/')) {
      return false;
    }

    // Get the service type from the path
    final parts = tabPath.substring('#network/'.length).split('/');
    if (parts.isEmpty) {
      return false;
    }

    String serviceType = parts[0].toUpperCase();

    // For newly navigated paths that haven't connected yet, check if service type exists
    for (var service in _services) {
      if (service.serviceName.toUpperCase() == serviceType) {
        // Check if we're already connected to this service via getServiceForPath
        final connectedService = getServiceForPath(tabPath);
        if (connectedService != null) {
          return true;
        }

        // Service type exists but not connected yet - still a valid network path
        return true;
      }
    }

    // No matching service found
    return false;
  }

  // New utility method to get the tab path for a given native service path
  String? getTabPathForNativeServiceBasePath(String nativeServiceBasePath) {
    final service = _activeConnections[nativeServiceBasePath];
    if (service == null) return null;

    Uri parsedBasePath = Uri.parse(nativeServiceBasePath);
    String type = service.serviceName.toUpperCase(); // SMB, FTP, WEBDAV
    String hostComponent = Uri.encodeComponent(
      type == 'FTP' || type == 'SFTP' || type == 'PC'
          ? parsedBasePath.authority
          : parsedBasePath.host,
    );
    return '#network/$type/$hostComponent/';
  }
}
