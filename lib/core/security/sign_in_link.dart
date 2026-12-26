import 'package:flutter/services.dart' show appFlavor;

/// The one address sign-in may return to: the app's own ID. Another app could claim it too, which PKCE makes useless.
const signInReturn = appFlavor == 'prod' ? 'io.github.navarojreddy48.samvahi://auth/callback' : 'local.samvahi.dev://auth/callback';

/// The one-time code in a returning sign-in link, or null when the link must be ignored. Only the code is ever taken:
/// tokens in a link are never read. [waiting] is true only while a sign-in that this app started is unfinished.
String? signInCode(Uri link, {required bool waiting}) {
  final expected = Uri.parse(signInReturn);
  if (!waiting ||
      link.scheme != expected.scheme ||
      link.authority != expected.authority ||
      link.path != expected.path) {
    return null;
  }
  final codes = link.queryParametersAll['code'];
  return codes == null || codes.length != 1 || codes.single.isEmpty ? null : codes.single;
}
