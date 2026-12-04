// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

class PasswordRecoveryMarker {
  static const _key = 'itone_password_recovery_user';

  String? get userId => html.window.sessionStorage[_key];

  set userId(String? value) {
    if (value == null) {
      clear();
    } else {
      html.window.sessionStorage[_key] = value;
    }
  }

  void clear() => html.window.sessionStorage.remove(_key);
}
