import 'dart:async';

/// One time limit shared by every step of a sign-in, counted from creation.
///
/// A timeout per step would add up, and a step without one could hang the
/// whole sign-in.
class SignInDeadline {
  SignInDeadline(this._limit);

  final Duration _limit;
  final Stopwatch _clock = Stopwatch()..start();
  bool _expired = false;

  /// Runs [step], or throws a [TimeoutException] once the limit is used up.
  /// After that, no further step is started. [onExpired] can stop the work;
  /// whatever [step] still returns is ignored.
  Future<T> bound<T>(
    Future<T> Function() step, {
    void Function()? onExpired,
  }) async {
    final left = _limit - _clock.elapsed;
    if (_expired || left <= Duration.zero) throw _expire();
    return step().timeout(
      left,
      onTimeout: () {
        onExpired?.call();
        throw _expire();
      },
    );
  }

  TimeoutException _expire() {
    _expired = true;
    return TimeoutException('Sign-in timed out');
  }
}
