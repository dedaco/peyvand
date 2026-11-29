class AppConst {
  /// TCP transfer port (matches mockup: FTPS : 2121)
  static const int tcpPort = 2121;
  static const int tcpPortTries = 20;

  /// UDP discovery port (Windows ↔ Windows)
  static const int udpPort = 2122;

  /// File chunk size (bytes) — sent as base64 JSON frames
  static const int chunkSize = 128 * 1024;

  /// Max simultaneous clients on one server session
  static const int maxPeers = 6;

  /// Hotspot safety: auto-close after idle without any peer
  static const Duration hotspotIdleWarn = Duration(minutes: 3);
  static const Duration hotspotIdleClose = Duration(minutes: 5);

  /// Auth handshake timeout
  static const Duration authTimeout = Duration(seconds: 12);

  /// Poll interval while waiting for hotspot/Wi-Fi interface to appear
  static const Duration ifacePoll = Duration(seconds: 2);

  /// Max time to wait for a network interface before giving up
  static const Duration ifacePollDeadline = Duration(minutes: 6);

  static const int protocolVersion = 1;
  static const String appTag = 'peyvand';
}
