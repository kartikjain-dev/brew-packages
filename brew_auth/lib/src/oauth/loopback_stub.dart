import 'deadline.dart';

/// Web stub; see `loopback_io.dart`.
Future<T> runLoopbackRedirect<T>({
  required Future<void> Function(String redirectTo) launch,
  required Future<T> Function(Uri callback) complete,
  required SignInDeadline deadline,
  required String appName,
  int port = 0,
}) => throw UnsupportedError('Loopback OAuth is not available on web');
