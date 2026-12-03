import 'package:flutter_test/flutter_test.dart';
import 'package:itone/features/whatsapp/patient_profile.dart';

void main() {
  test('history proposes explicit documents and contextual EPS without inventing appointments', () {
    Map<String, dynamic> message(String id, String direction, String body) => {
      'id': id,
      'direction': direction,
      'body': body,
      'message_type': 'text',
    };
    final suggestions = patientHistorySuggestions([
      message('1', 'inbound', 'Mi cédula es 12345678'),
      message('2', 'outbound', '¿Cuál es tu EPS?'),
      message('3', 'inbound', 'EPS ficticia'),
      message('4', 'outbound', '¿Tu atención es EPS o particular?'),
      message('5', 'inbound', 'Particular'),
      message('6', 'inbound', 'Me gustaría el 10 de diciembre'),
      {
        ...message('7', 'inbound', 'Mi cédula es 99999999'),
        'original_message_id': '1',
      },
    ]);
    expect(suggestions.map((s) => (s.field, s.value, s.messageId)), [
      ('document', '12345678', '1'),
      ('eps', 'EPS ficticia', '3'),
      ('coverage', 'Particular', '5'),
    ]);
    expect(
      patientHistorySuggestions([
        message('1', 'inbound', '12345678'),
        message('2', 'inbound', 'Sura'),
        message('3', 'outbound', 'Mensaje normal'),
        message('4', 'inbound', 'EPS'),
      ]),
      isEmpty,
    );
  });
}
