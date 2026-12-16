import 'dart:async';

/// One time limit shared by every step of a sign-in, counted from creation.
///
/// A timeout per step would add up, and a step without one could hang the
/// whole sign-in.
class SignInDeadline {
  SignInDeadline(this._limit);

  final Duration _limit;
  final Stopwatch _clock = Stopwatch()..start();

  /// [step], or a [TimeoutException] once the limit is used up. [onExpired]
  /// can then stop the work; whatever [step] still returns is ignored.
  Future<T> bound<T>(Future<T> step, {void Function()? onExpired}) {
    final left = _limit - _clock.elapsed;
    return step.timeout(
      left.isNegative ? Duration.zero : left,
      onTimeout: () {
        onExpired?.call();
        throw TimeoutException('Sign-in timed out');
      },
    );
  }
}
