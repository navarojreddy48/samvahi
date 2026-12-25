import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/security/sign_in_link.dart';

void main() {
  String? code(String link, {bool waiting = true}) => signInCode(Uri.parse(link), waiting: waiting);

  test('the code is taken from the exact return address', () {
    expect(code('$signInReturn?code=invented'), 'invented');
    expect(code('$signInReturn?code=invented#sb='), 'invented');
  });

  test('nothing is taken when no sign-in was started', () {
    expect(code('$signInReturn?code=invented', waiting: false), isNull);
  });

  test('tokens in a link are never taken', () {
    expect(
      code('$signInReturn#access_token=invented&refresh_token=invented&expires_in=3600&token_type=bearer'),
      isNull,
    );
    expect(code('$signInReturn?access_token=invented&refresh_token=invented'), isNull);
    expect(code('$signInReturn#code=invented'), isNull);
  });

  test('any other address is ignored', () {
    for (final link in [
      'other.app://auth/callback?code=invented',
      'https://auth/callback?code=invented',
      'local.samvahi.dev://other/callback?code=invented',
      'local.samvahi.dev://auth/callback/more?code=invented',
      'local.samvahi.dev://auth?code=invented',
      'local.samvahi.dev://auth:8080/callback?code=invented',
      'local.samvahi.dev://user@auth/callback?code=invented',
    ]) {
      expect(code(link), isNull, reason: link);
    }
  });

  test('a cancelled, empty or doubled answer gives no code', () {
    expect(code('$signInReturn?error=access_denied&error_description=invented'), isNull);
    expect(code(signInReturn), isNull);
    expect(code('$signInReturn?code='), isNull);
    expect(code('$signInReturn?code=one&code=two'), isNull);
  });
}
